import 'dart:io';

import '../blok_backup_scheduler.dart';
import '../blok_data_store.dart';
import '../cloud_sync/google_account_sync_service.dart';
import '../cloud_sync/google_drive_service.dart';
import '../dkhp_package_helper.dart';
import '../google_auth_service.dart';
import '../native_file_helper.dart';
import '../user_friendly_error.dart';

/// Ringkasan status pencadangan DHKP saat ini yang dimuat untuk antarmuka.
class BackupSettingsSnapshot {
  final int frequencyDays;
  final String googleAccount;
  final String googleDisplayName;
  final String googlePhotoUrl;
  final bool overCellular;
  final String dhkpFingerprint;
  final int totalNop;
  final int changedNopCount;
  final DateTime? lastBackupTime;
  final int? lastBackupSize;
  final List<File> localBackups;

  const BackupSettingsSnapshot({
    this.frequencyDays = 1,
    this.googleAccount = '',
    this.googleDisplayName = '',
    this.googlePhotoUrl = '',
    this.overCellular = true,
    this.dhkpFingerprint = '',
    this.totalNop = 0,
    this.changedNopCount = 0,
    this.lastBackupTime,
    this.lastBackupSize,
    this.localBackups = const [],
  });
}

/// Hasil eksekusi operasi pencadangan DHKP (lokal + sinkronisasi Google Drive).
sealed class BackupExecutionResult {
  const BackupExecutionResult();
}

final class BackupExecutionSuccess extends BackupExecutionResult {
  final int fileSizeBytes;
  final String cloudStatusSuffix;

  const BackupExecutionSuccess({
    required this.fileSizeBytes,
    required this.cloudStatusSuffix,
  });
}

final class BackupExecutionDhkpMismatch extends BackupExecutionResult {
  final String message;

  const BackupExecutionDhkpMismatch(this.message);
}

final class BackupExecutionFailure extends BackupExecutionResult {
  final String message;
  final bool isErrorStyle;

  const BackupExecutionFailure(this.message, {this.isErrorStyle = true});
}

/// Hasil eksekusi pemulihan berkas cadangan DHKP.
sealed class RestoreExecutionResult {
  const RestoreExecutionResult();
}

final class RestoreExecutionSuccess extends RestoreExecutionResult {
  final int restoredCount;

  const RestoreExecutionSuccess(this.restoredCount);
}

final class RestoreExecutionPasswordRequired extends RestoreExecutionResult {
  const RestoreExecutionPasswordRequired();
}

final class RestoreExecutionFailure extends RestoreExecutionResult {
  final String message;

  const RestoreExecutionFailure(this.message);
}

/// Koordinator operasi pencadangan, pengunggahan/penggabungan Google Drive,
/// dan pemulihan cadangan DHKP (termasuk fallback Master Key Akun Google).
class BackupOperationsCoordinator {
  const BackupOperationsCoordinator();

  static const List<String> _monthNames = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  /// Memuat seluruh konfigurasi cadangan, statistik DHKP, dan daftar berkas lokal.
  Future<BackupSettingsSnapshot> loadSnapshot() async {
    final scheduler = BlokBackupScheduler.instance;
    final freq = await scheduler.getFrequencyDays();
    final acc = await scheduler.getGoogleAccount();
    final name = await scheduler.getGoogleDisplayName();
    final photo = await scheduler.getGooglePhotoUrl();
    final cell = await scheduler.getOverCellular();
    final records = await BlokDataStore.instance.loadAll();
    final fingerprint = DhkpPackageHelper.computeDhkpFingerprint(records);
    final changedCount = DhkpPackageHelper.extractChangedRecords(
      records,
    ).length;
    final lastTime = await scheduler.getLastBackupTime();
    final lastSize = await scheduler.getLastBackupSize();
    final localFiles = await scheduler.getLocalBackups();

    return BackupSettingsSnapshot(
      frequencyDays: freq,
      googleAccount: acc,
      googleDisplayName: name,
      googlePhotoUrl: photo,
      overCellular: cell,
      dhkpFingerprint: fingerprint,
      totalNop: records.length,
      changedNopCount: changedCount,
      lastBackupTime: lastTime,
      lastBackupSize: lastSize,
      localBackups: localFiles,
    );
  }

  /// Menjalankan alur pencadangan lengkap:
  /// 1. Merge pembaruan cloud Google Drive jika akun terhubung.
  /// 2. Membuat berkas cadangan lokal terenkripsi.
  /// 3. Mengunggah berkas ke subfolder `backup` Google Drive & mencatat metadata.
  Future<BackupExecutionResult> performBackup({
    required String googleAccount,
    bool enforcePreviousDhkpMatch = true,
    void Function(String statusMessage)? onProgress,
  }) async {
    try {
      if (googleAccount.isNotEmpty) {
        onProgress?.call(
          'Mengecek & menggabungkan data terbaru dari perangkat lain...',
        );
        await BlokBackupScheduler.instance.checkAndMergeCloudUpdatesIfNeeded(
          force: true,
        );
      }

      onProgress?.call('Menyimpan cadangan perubahan DHKP...');
      final file = await BlokBackupScheduler.instance.performBackup(
        enforcePreviousDhkpMatch: enforcePreviousDhkpMatch,
      );

      if (file == null) {
        return const BackupExecutionFailure(
          'Gagal membuat berkas cadangan.',
          isErrorStyle: false,
        );
      }

      final size = file.existsSync() ? file.lengthSync() : 0;
      String cloudInfo = '';
      if (googleAccount.isNotEmpty) {
        onProgress?.call('Mengunggah berkas cadangan ke Google Drive...');
        cloudInfo = await _uploadToGoogleDrive(
          file: file,
          googleAccount: googleAccount,
        );
      }

      return BackupExecutionSuccess(
        fileSizeBytes: size,
        cloudStatusSuffix: cloudInfo,
      );
    } on DhkpBackupValidationException catch (e) {
      if (enforcePreviousDhkpMatch && e.message.contains('berbeda')) {
        return BackupExecutionDhkpMismatch(e.message);
      }
      return BackupExecutionFailure(e.message);
    } catch (e) {
      return BackupExecutionFailure(
        'Gagal membuat cadangan: ${friendlyErrorMessage(e)}',
      );
    }
  }

  Future<String> _uploadToGoogleDrive({
    required File file,
    required String googleAccount,
  }) async {
    try {
      final mainFolderId = await GoogleDriveService.instance
          .ensureDedicatedFolder();
      final backupFolderId = await GoogleDriveService.instance
          .ensureBackupSubfolder(parentFolderId: mainFolderId);
      final uploadedFileId = await GoogleDriveService.instance.uploadFile(
        file: file,
        folderId: backupFolderId,
      );
      if (uploadedFileId != null && uploadedFileId.isNotEmpty) {
        await BlokBackupScheduler.instance.recordUploadedCloudFile(
          fileId: uploadedFileId,
          modifiedTime: DateTime.now(),
        );
        return '\nDisinkronkan ke Google Drive ($googleAccount/backup)';
      }
      return '\n(Tersimpan di perangkat, gagal unggah ke Google Drive)';
    } catch (cloudErr) {
      return '\n(Tersimpan di perangkat, kendala Drive: ${friendlyErrorMessage(cloudErr, fallback: 'Gagal mengunggah ke Google Drive.')})';
    }
  }

  /// Memulihkan berkas DHKP dari [path]. Saat [password] null, mencoba
  /// mendekripsi dengan Master Key Akun Google terlebih dahulu lalu fallback
  /// ke kunci default / sandi tersimpan sebelum meminta sandi manual.
  Future<RestoreExecutionResult> restoreFromFile(
    String path, {
    String? password,
  }) async {
    try {
      int count;
      if (password == null) {
        final masterKey = await GoogleAccountSyncService.instance
            .getOrCreateBackupMasterKey();
        if (masterKey != null && masterKey.isNotEmpty) {
          try {
            count = await BlokDataStore.instance.importCsv(
              path,
              password: masterKey,
              requireBaseDhkp: true,
            );
          } on DkhpPasswordException {
            // Fallback untuk cadangan lama (sebelum Master Key akun Google)
            // atau berkas .dkhp dengan sandi manual.
            count = await BlokDataStore.instance.importCsv(
              path,
              requireBaseDhkp: true,
            );
          }
        } else {
          count = await BlokDataStore.instance.importCsv(
            path,
            requireBaseDhkp: true,
          );
        }
      } else {
        count = await BlokDataStore.instance.importCsv(
          path,
          password: password,
          requireBaseDhkp: true,
        );
      }
      return RestoreExecutionSuccess(count);
    } on DkhpPasswordException {
      return const RestoreExecutionPasswordRequired();
    } catch (e) {
      return RestoreExecutionFailure(
        'Gagal memulihkan cadangan: ${friendlyErrorMessage(e)}',
      );
    }
  }

  Future<void> setFrequencyDays(int days) =>
      BlokBackupScheduler.instance.setFrequencyDays(days);

  Future<void> setOverCellular(bool value) =>
      BlokBackupScheduler.instance.setOverCellular(value);

  Future<void> disconnectGoogleAccount() => GoogleAuthService.instance.signOut();

  Future<void> connectGoogleAccount(String email) =>
      BlokBackupScheduler.instance.setGoogleAccount(email);

  Future<void> deleteLocalBackup(File file) async {
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<bool> openBackupLocation(File file) async {
    if (!await file.exists()) return false;
    await NativeFileHelper.showInFileManager(file.path);
    return true;
  }

  Future<void> shareBackupFile(File file) async {
    if (!await file.exists()) return;
    final bytes = await file.readAsBytes();
    final fileName = friendlyFileName(file.path);
    if (Platform.isAndroid) {
      await NativeFileHelper.shareBytes(
        bytes: bytes,
        fileName: fileName,
        mimeType: 'application/octet-stream',
      );
    } else {
      await NativeFileHelper.showInFileManager(file.path);
    }
  }

  String formatBackupDate(DateTime? dt) {
    if (dt == null) return 'Belum pernah dicadangkan';
    final d = dt.day;
    final m = _monthNames[dt.month - 1];
    final y = dt.year;
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$d $m $y, $hh.$mm';
  }

  String formatBackupFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB';
  }
}
