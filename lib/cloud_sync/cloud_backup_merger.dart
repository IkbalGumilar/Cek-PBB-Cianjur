import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../base_preferences_store.dart';
import '../blok_catatan_screen.dart';
import '../blok_data_store.dart';
import '../dkhp_package_helper.dart';
import 'google_account_store.dart';
import 'google_account_sync_service.dart';
import 'google_drive_service.dart';

/// Pengelola pengecekan berkala (tiap 3 jam), pengunggahan, dan penggabungan
/// (merger) cadangan delta DHKP antar-perangkat melalui [CloudDriveClient].
class CloudBackupMerger extends BasePreferencesStore {
  static const Duration checkInterval = Duration(hours: 3);

  static const _lastCloudMergeCheckTimeKey =
      'blok_cloud_merge_last_check_time_ms';
  static const _lastMergedCloudFileIdKey =
      'blok_cloud_merge_last_merged_file_id';
  static const _lastMergedCloudModifiedMsKey =
      'blok_cloud_merge_last_merged_mod_ms';
  static const _lastUploadedCloudFileIdKey =
      'blok_cloud_merge_last_uploaded_file_id';

  final CloudDriveClient _driveClient;
  final GoogleAccountStore _accountStore;

  Timer? _timer;
  bool _isChecking = false;

  CloudBackupMerger({
    CloudDriveClient? driveClient,
    GoogleAccountStore? accountStore,
  }) : _driveClient = driveClient ?? GoogleDriveService.instance,
       _accountStore = accountStore ?? GoogleAccountStore.instance;

  void reset() {
    _timer?.cancel();
    _timer = null;
    _isChecking = false;
  }

  @visibleForTesting
  void resetForTesting() {
    reset();
    resetPrefsForTesting();
  }

  /// Mencatat ID berkas cadangan yang baru saja diunggah oleh perangkat ini sendiri
  /// agar pengecekan merger 3 jam tidak mengunduh ulang berkas miliknya sendiri.
  Future<void> recordUploadedCloudFile({
    required String fileId,
    DateTime? modifiedTime,
  }) async {
    if (fileId.isEmpty) return;
    await setString(_lastUploadedCloudFileIdKey, fileId);
    await setString(_lastMergedCloudFileIdKey, fileId);
    if (modifiedTime != null) {
      await setInt(
        _lastMergedCloudModifiedMsKey,
        modifiedTime.millisecondsSinceEpoch,
      );
    }
  }

  Future<DateTime?> getLastCheckTime() async {
    final ms = await getInt(_lastCloudMergeCheckTimeKey);
    if (ms == null || ms <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  bool isCheckDue({required DateTime now, required DateTime? lastCheckTime}) {
    if (lastCheckTime == null) return true;
    return now.difference(lastCheckTime) >= checkInterval;
  }

  void startPeriodicChecker() {
    _timer?.cancel();
    _timer = Timer.periodic(checkInterval, (_) {
      unawaited(checkAndMergeIfNeeded());
    });
    unawaited(checkAndMergeIfNeeded());
  }

  void stopPeriodicChecker() {
    _timer?.cancel();
    _timer = null;
  }

  /// Mengunggah berkas cadangan ke subfolder backup Google Drive (bila akun terhubung)
  /// lalu mencatat ID berkas hasil unggahan.
  Future<void> uploadAndRecordBackup(
    File file, {
    required DateTime modifiedTime,
  }) async {
    if ((await _accountStore.getGoogleAccount()).isEmpty) return;
    try {
      final mainFolderId = await _driveClient.ensureDedicatedFolder();
      final backupFolderId = await _driveClient.ensureBackupSubfolder(
        parentFolderId: mainFolderId,
      );
      final uploadedFileId = await _driveClient.uploadFile(
        file: file,
        folderId: backupFolderId,
      );
      if (uploadedFileId != null && uploadedFileId.isNotEmpty) {
        await recordUploadedCloudFile(
          fileId: uploadedFileId,
          modifiedTime: modifiedTime,
        );
      }
    } catch (_) {}
  }

  /// Pengecekan ringan ke folder backup cloud dan merger delta terbaru bila ada
  /// pembaruan dari perangkat lain pada akun Google yang sama.
  Future<int> checkAndMergeIfNeeded({
    DateTime? now,
    bool force = false,
  }) async {
    if (_isChecking) return 0;
    final current = now ?? DateTime.now();

    if ((await _accountStore.getGoogleAccount()).isEmpty) return 0;

    if (!force) {
      final lastCheck = await getLastCheckTime();
      if (!isCheckDue(now: current, lastCheckTime: lastCheck)) return 0;
    }

    final localRecords = await BlokDataStore.instance.loadAll();
    if (localRecords.isEmpty) return 0;

    _isChecking = true;
    try {
      final mainFolderId = await _driveClient.ensureDedicatedFolder();
      final backupFolderId = await _driveClient.ensureBackupSubfolder(
        parentFolderId: mainFolderId,
      );
      if (backupFolderId == null || backupFolderId.isEmpty) return 0;

      final items = await _driveClient.listDkhpFiles(folderId: backupFolderId);
      await setInt(_lastCloudMergeCheckTimeKey, current.millisecondsSinceEpoch);

      final candidates = items
          .where(
            (item) =>
                !item.isFolder &&
                (item.name.toLowerCase().endsWith('.dkhp') ||
                    item.name.toLowerCase().endsWith('.dat')),
          )
          .toList();
      if (candidates.isEmpty) return 0;

      candidates.sort((a, b) {
        final aMs = a.modifiedTime?.millisecondsSinceEpoch ?? 0;
        final bMs = b.modifiedTime?.millisecondsSinceEpoch ?? 0;
        return bMs.compareTo(aMs);
      });

      final newest = candidates.first;
      final lastUploadedId =
          (await getString(_lastUploadedCloudFileIdKey)) ?? '';
      final lastMergedId = (await getString(_lastMergedCloudFileIdKey)) ?? '';
      final lastMergedModMs =
          (await getInt(_lastMergedCloudModifiedMsKey)) ?? 0;
      final newestModMs = newest.modifiedTime?.millisecondsSinceEpoch ?? 0;

      if (newest.id == lastUploadedId ||
          newest.id == lastMergedId ||
          (lastMergedModMs > 0 &&
              newestModMs > 0 &&
              newestModMs <= lastMergedModMs)) {
        return 0;
      }

      final downloadedFile = await _driveClient.downloadFile(
        fileId: newest.id,
        fileName: newest.name,
      );
      final masterKey = await GoogleAccountSyncService.instance
          .getOrCreateBackupMasterKey();

      final mergedList = await DhkpPackageHelper.unpackDkhp(
        downloadedFile.path,
        password: masterKey,
        requireBaseDhkp: true,
      );

      await setString(_lastMergedCloudFileIdKey, newest.id);
      if (newestModMs > 0) {
        await setInt(_lastMergedCloudModifiedMsKey, newestModMs);
      }

      if (mergedList.isNotEmpty) {
        BlokCatatanScreen.refreshIfOpen();
      }
      return mergedList.length;
    } catch (e) {
      debugPrint('Cloud merge check (3h) skipped/failed: $e');
      return 0;
    } finally {
      _isChecking = false;
    }
  }
}
