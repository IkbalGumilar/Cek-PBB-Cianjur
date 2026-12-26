import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'app_storage.dart';
import 'base_preferences_store.dart';
import 'blok_data_store.dart';
import 'blok_record.dart';
import 'cloud_sync/cloud_backup_merger.dart';
import 'cloud_sync/google_account_store.dart';
import 'cloud_sync/google_account_sync_service.dart';
import 'dkhp_package_helper.dart';

/// Pengelola & penjadwal cadangan data DHKP lokal dengan komposisi:
/// - [GoogleAccountStore] untuk identitas akun Google, folder Drive, & token desktop.
/// - [CloudBackupMerger] untuk sinkronisasi/merger berkas cadangan antar-perangkat.
class BlokBackupScheduler extends BasePreferencesStore {
  BlokBackupScheduler._({
    GoogleAccountStore? accountStore,
    CloudBackupMerger? cloudMerger,
  }) : _accountStore = accountStore ?? GoogleAccountStore.instance,
       _cloudMerger =
           cloudMerger ??
           CloudBackupMerger(
             accountStore: accountStore ?? GoogleAccountStore.instance,
           );

  static final instance = BlokBackupScheduler._();

  static const int maxRetainedBackups = 3;

  /// Interval pengecekan ringan merger data antar-perangkat di Google Drive (setiap 3 jam).
  static const Duration cloudMergeCheckInterval =
      CloudBackupMerger.checkInterval;

  static const _backupExtensions = ['.dat', '.dkhp', '.dhkp', '.bak'];

  static const _frequencyDaysKey = 'blok_backup_frequency_days';
  static const _onlyDkhpKey = 'blok_backup_only_dkhp_data';
  static const _overCellularKey = 'blok_backup_over_cellular';
  static const _lastBackupTimeKey = 'blok_backup_last_time_millis';
  static const _lastBackupSizeKey = 'blok_backup_last_size_bytes';
  static const _lastBackupPathKey = 'blok_backup_last_path';
  static const _dirtyKey = 'blok_data_dirty';

  final GoogleAccountStore _accountStore;
  final CloudBackupMerger _cloudMerger;

  /// Folder khusus terisolasi di Google Drive (aplikasi dilarang mengakses folder lain).
  String get googleDriveDedicatedFolder =>
      _accountStore.googleDriveDedicatedFolder;

  /// Scope Google Drive yang diizinkan (Least-Privilege).
  List<String> get googleDriveAllowedScopes =>
      _accountStore.googleDriveAllowedScopes;

  @visibleForTesting
  void resetForTesting() {
    _cloudMerger.reset();
    resetPrefsForTesting();
  }

  /// Preferensi frekuensi cadangan dalam satuan hari (0=Manual, 1=Harian, 7, 14, 30).
  Future<int> getFrequencyDays() async =>
      (await getInt(_frequencyDaysKey)) ?? 1;

  Future<void> setFrequencyDays(int days, {bool syncCloud = true}) async {
    await setInt(_frequencyDaysKey, days);
    if (syncCloud) {
      unawaited(GoogleAccountSyncService.instance.pushPreferencesToCloud());
    }
  }

  /// Preferensi cadangan hanya data DHKP (tanpa foto). Default: true.
  Future<bool> getOnlyDkhpData() => getBool(_onlyDkhpKey, defaultValue: true);

  Future<void> setOnlyDkhpData(bool value) => setBool(_onlyDkhpKey, value);

  // --- Delegating facades ke GoogleAccountStore ---

  Future<String> getGoogleAccount() => _accountStore.getGoogleAccount();

  Future<void> setGoogleAccount(String email) =>
      _accountStore.setGoogleAccount(email);

  Future<String> getGoogleDisplayName() => _accountStore.getGoogleDisplayName();

  Future<String> getGooglePhotoUrl() => _accountStore.getGooglePhotoUrl();

  Future<String> getGoogleDesktopAccessToken() =>
      _accountStore.getGoogleDesktopAccessToken();

  Future<String> getGoogleDesktopRefreshToken() =>
      _accountStore.getGoogleDesktopRefreshToken();

  Future<void> setGoogleDesktopTokens({
    required String accessToken,
    String? refreshToken,
  }) => _accountStore.setGoogleDesktopTokens(
    accessToken: accessToken,
    refreshToken: refreshToken,
  );

  Future<void> setGoogleAccountDetails({
    required String email,
    String? displayName,
    String? photoUrl,
  }) => _accountStore.setGoogleAccountDetails(
    email: email,
    displayName: displayName,
    photoUrl: photoUrl,
  );

  Future<String> getGoogleDriveFolderLink() =>
      _accountStore.getGoogleDriveFolderLink();

  Future<String> getEffectiveGoogleDriveFolder() =>
      _accountStore.getEffectiveGoogleDriveFolder();

  Future<bool> setGoogleDriveFolderLink(String link) =>
      _accountStore.setGoogleDriveFolderLink(link);

  Future<String?> getGoogleDriveFolderId() =>
      _accountStore.getGoogleDriveFolderId();

  Future<void> setGoogleDriveFolderId(String folderId) =>
      _accountStore.setGoogleDriveFolderId(folderId);

  // --- Pengaturan jaringan & status cadangan lokal ---

  /// Izinkan pencadangan melalui data seluler atau hanya Wi-Fi. Default: false.
  Future<bool> getOverCellular() =>
      getBool(_overCellularKey, defaultValue: false);

  Future<void> setOverCellular(bool value, {bool syncCloud = true}) async {
    await setBool(_overCellularKey, value);
    if (syncCloud) {
      unawaited(GoogleAccountSyncService.instance.pushPreferencesToCloud());
    }
  }

  Future<DateTime?> getLastBackupTime() async {
    final millis = await getInt(_lastBackupTimeKey);
    if (millis == null || millis <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(millis);
  }

  Future<int?> getLastBackupSize() => getInt(_lastBackupSizeKey);

  Future<String?> getLastBackupPath() => getString(_lastBackupPathKey);

  Future<void> markDirty() => setBool(_dirtyKey, true);

  Future<void> clearDirty() => setBool(_dirtyKey, false);

  Future<bool> isDirty() => getBool(_dirtyKey, defaultValue: false);

  /// Logika evaluasi apakah jadwal cadangan sudah jatuh tempo.
  bool isBackupDue({
    required DateTime now,
    required DateTime? lastBackupTime,
    required int frequencyDays,
  }) {
    if (frequencyDays <= 0) return false;
    if (lastBackupTime == null) return true;

    if (frequencyDays == 1) {
      final isSameDay =
          now.year == lastBackupTime.year &&
          now.month == lastBackupTime.month &&
          now.day == lastBackupTime.day;
      if (isSameDay) return false;

      // Checkpoint pk 02:00 pagi ala WhatsApp
      if (now.hour >= 2) return true;
      return now.difference(lastBackupTime).inHours >= 24;
    }

    return now.difference(lastBackupTime).inDays >= frequencyDays;
  }

  static DateTime _safeLastModified(File file) {
    try {
      return file.lastModifiedSync();
    } catch (_) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
  }

  /// Ambil daftar semua berkas cadangan lokal yang ada di direktori cadangan,
  /// terurut dari yang paling baru ke yang paling lama.
  Future<List<File>> getLocalBackups() async {
    final dir = await AppStorage.getBackupsDirectory();
    if (!dir.existsSync()) return [];

    final list = <File>[];
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is File &&
          _backupExtensions.any(entity.path.toLowerCase().endsWith)) {
        list.add(entity);
      }
    }

    list.sort((a, b) => _safeLastModified(b).compareTo(_safeLastModified(a)));
    return list;
  }

  /// Memangkas berkas cadangan lokal lama agar jumlahnya tidak melebihi [maxFiles] (default: 3).
  Future<List<File>> pruneOldBackups({
    int maxFiles = maxRetainedBackups,
  }) async {
    // getLocalBackups() mengembalikan urutan terbaru -> terlama; balikkan ke terlama -> terbaru.
    final files = (await getLocalBackups()).reversed.toList();
    while (files.length > maxFiles) {
      final oldest = files.removeAt(0);
      try {
        if (oldest.existsSync()) {
          oldest.deleteSync();
        }
      } catch (_) {}
    }
    return files;
  }

  /// Eksekusi pembuatan cadangan perubahan (baik manual maupun otomatis).
  Future<File?> performBackup({
    bool? onlyDkhpData,
    String? customPrefix,
    Future<String> Function(String fileName)? customExporter,
    bool enforcePreviousDhkpMatch = false,
  }) async {
    final now = DateTime.now();
    String pad2(int n) => n.toString().padLeft(2, '0');
    final dateStr =
        '${now.year}${pad2(now.month)}${pad2(now.day)}_${pad2(now.hour)}${pad2(now.minute)}${pad2(now.second)}';
    final fileName = '${customPrefix ?? 'cadangan_perubahan'}_$dateStr';

    final String filePath;
    if (customExporter != null) {
      filePath = await customExporter(fileName);
    } else {
      final currentRecords = await BlokDataStore.instance.loadAll();
      if (currentRecords.isEmpty) {
        throw const DhkpBackupValidationException(
          'Tidak dapat membuat cadangan: Belum ada berkas DHKP yang dimuat di aplikasi.',
        );
      }

      final masterKey = await GoogleAccountSyncService.instance
          .getOrCreateBackupMasterKey();

      if (enforcePreviousDhkpMatch) {
        await _verifyMatchesPreviousDhkp(
          currentRecords: currentRecords,
          masterKey: masterKey,
        );
      }

      filePath = await BlokDataStore.instance.exportDkhp(
        fileName: fileName,
        includePhotos: true,
        deltaOnly: true,
        password: masterKey,
      );
    }

    final file = File(filePath);
    if (!file.existsSync()) return null;

    await setInt(_lastBackupTimeKey, now.millisecondsSinceEpoch);
    await setInt(_lastBackupSizeKey, file.lengthSync());
    await setString(_lastBackupPathKey, file.path);
    await clearDirty();
    await pruneOldBackups(maxFiles: maxRetainedBackups);
    return file;
  }

  Future<void> _verifyMatchesPreviousDhkp({
    required List<BlokRecord> currentRecords,
    required String? masterKey,
  }) async {
    final existingBackups = await getLocalBackups();
    if (existingBackups.isEmpty) return;

    final prevPath = existingBackups.first.path;
    final prevManifest =
        await DhkpPackageHelper.readBackupManifest(
          prevPath,
          password: masterKey,
        ) ??
        (masterKey != null
            ? await DhkpPackageHelper.readBackupManifest(prevPath)
            : null);
    final prevFp = (prevManifest?['dhkpFingerprint'] as String?)?.trim() ?? '';
    final currentFp = DhkpPackageHelper.computeDhkpFingerprint(currentRecords);
    if (prevFp.isNotEmpty && currentFp.isNotEmpty && prevFp != currentFp) {
      throw const DhkpBackupValidationException(
        'Tidak dapat membuat cadangan: Berkas DHKP saat ini berbeda dengan berkas DHKP pada cadangan sebelumnya.',
      );
    }
  }

  /// Pengecekan startup aplikasi: dijalankan otomatis saat aplikasi dibuka.
  Future<bool> runIfNeeded({
    DateTime? now,
    Future<String> Function(String fileName)? exportCsv,
  }) async {
    final current = now ?? DateTime.now();
    final frequency = await getFrequencyDays();
    if (frequency <= 0) return false;

    final lastTime = await getLastBackupTime();
    if (!isBackupDue(
      now: current,
      lastBackupTime: lastTime,
      frequencyDays: frequency,
    )) {
      return false;
    }

    final dirty = await isDirty();
    final existingBackups = await getLocalBackups();
    if (!dirty && existingBackups.isNotEmpty) return false;

    try {
      await _cloudMerger.checkAndMergeIfNeeded(now: current, force: true);
      final result = await performBackup(customExporter: exportCsv);
      if (result != null) {
        await _cloudMerger.uploadAndRecordBackup(result, modifiedTime: current);
      }
      return result != null;
    } catch (_) {
      return false;
    }
  }

  // --- Delegating facades ke CloudBackupMerger ---

  Future<void> recordUploadedCloudFile({
    required String fileId,
    DateTime? modifiedTime,
  }) => _cloudMerger.recordUploadedCloudFile(
    fileId: fileId,
    modifiedTime: modifiedTime,
  );

  Future<DateTime?> getLastCloudMergeCheckTime() =>
      _cloudMerger.getLastCheckTime();

  bool isCloudMergeCheckDue({
    required DateTime now,
    required DateTime? lastCheckTime,
  }) => _cloudMerger.isCheckDue(now: now, lastCheckTime: lastCheckTime);

  void startPeriodicCloudMergeChecker() => _cloudMerger.startPeriodicChecker();

  void stopPeriodicCloudMergeChecker() => _cloudMerger.stopPeriodicChecker();

  Future<int> checkAndMergeCloudUpdatesIfNeeded({
    DateTime? now,
    bool force = false,
  }) => _cloudMerger.checkAndMergeIfNeeded(now: now, force: force);
}
