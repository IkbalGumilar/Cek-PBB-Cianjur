import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../blok_data_store.dart';
import '../cloud_sync/google_account_sync_service.dart';
import '../cloud_sync/google_drive_service.dart';
import '../dkhp_package_helper.dart';
import '../file_importer.dart';
import '../google_auth_service.dart';
import '../nop_helper.dart';
import '../services/location_service.dart';
import '../user_friendly_error.dart';
import '../wilayah/wilayah_selection_controller.dart';

/// Metadata cadangan DHKP terbaru yang ditemukan di Google Drive saat onboarding.
class CloudBackupCandidate {
  final GoogleDriveItem driveItem;
  final File? downloadedFile;
  final String? fingerprint;
  final String? wilayahLabel;
  final String? masterKey;

  const CloudBackupCandidate({
    required this.driveItem,
    this.downloadedFile,
    this.fingerprint,
    this.wilayahLabel,
    this.masterKey,
  });
}

enum LocationDetectStatus { success, permissionDenied, notFound, error }

class LocationDetectOutcome {
  final LocationDetectStatus status;
  final WilayahDetectionResult? result;
  final String? errorMessage;

  const LocationDetectOutcome({
    required this.status,
    this.result,
    this.errorMessage,
  });
}

enum GoogleOnboardingStatus { cancelled, connectedWithBackup, connectedNoBackup, error }

class GoogleOnboardingOutcome {
  final GoogleOnboardingStatus status;
  final GoogleAuthUser? user;
  final String? errorMessage;

  const GoogleOnboardingOutcome({
    required this.status,
    this.user,
    this.errorMessage,
  });
}

class OnboardingCompleteOutcome {
  final bool success;
  final String? successMessage;
  final String? errorMessage;

  const OnboardingCompleteOutcome({
    required this.success,
    this.successMessage,
    this.errorMessage,
  });
}

/// Koordinator alur bisnis Wizard Setup Awal (`StartupSetupScreen`).
///
/// Mengenkapsulasi pemilihan wilayah melalui [WilayahSelectionController],
/// deteksi lokasi otomatis, autentikasi & pemulihan Google Drive, impor DHKP,
/// serta penyimpanan status selesai setup (`startup_setup_completed`).
class StartupOnboardingCoordinator extends ChangeNotifier {
  static const _prefSetupKey = 'startup_setup_completed';

  final WilayahSelectionController wilayahController =
      WilayahSelectionController();

  int _currentStep;
  bool _isDetectingLocation = false;
  File? _pickedDhkpFile;
  bool _saving = false;
  bool _googleSigningIn = false;
  String? _googleStatusText;
  String? _statusMessage;
  GoogleAuthUser? _signedInGoogleUser;
  CloudBackupCandidate? _cloudBackup;
  bool _disposed = false;

  StartupOnboardingCoordinator({required int initialStep})
    : _currentStep = initialStep;

  int get currentStep => _currentStep;
  bool get isDetectingLocation => _isDetectingLocation;
  File? get pickedDhkpFile => _pickedDhkpFile;
  bool get saving => _saving;
  bool get googleSigningIn => _googleSigningIn;
  String? get googleStatusText => _googleStatusText;
  String? get statusMessage => _statusMessage;
  GoogleAuthUser? get signedInGoogleUser => _signedInGoogleUser;
  CloudBackupCandidate? get cloudBackup => _cloudBackup;

  Future<void> initialize() async {
    await wilayahController.loadSavedSelection();
  }

  void setStep(int step) {
    if (step < 0 || step > 2 || step == _currentStep) return;
    _currentStep = step;
    _notify();
  }

  void clearPickedDhkpFile() {
    _pickedDhkpFile = null;
    _notify();
  }

  void cancelGoogleSignIn() {
    unawaited(GoogleAuthService.instance.cancelPendingDesktopSignIn());
    _googleSigningIn = false;
    _googleStatusText = null;
    _notify();
  }

  Future<LocationDetectOutcome> detectLocation() async {
    _isDetectingLocation = true;
    _notify();
    try {
      if (isMobilePlatform) {
        final perms = await LocationService.instance.requestAllAppPermissions();
        if (!perms.locationGranted) {
          return const LocationDetectOutcome(
            status: LocationDetectStatus.permissionDenied,
          );
        }
      }

      final result = await LocationService.instance.detectCurrentWilayah();
      if (_disposed) {
        return const LocationDetectOutcome(
          status: LocationDetectStatus.notFound,
        );
      }

      if (result != null) {
        wilayahController.applyDetectedWilayah(
          kecCode: result.kecCode,
          desaCode: result.desaCode,
          desaName: result.desaName,
        );
        return LocationDetectOutcome(
          status: LocationDetectStatus.success,
          result: result,
        );
      }
      return const LocationDetectOutcome(status: LocationDetectStatus.notFound);
    } catch (e) {
      return LocationDetectOutcome(
        status: LocationDetectStatus.error,
        errorMessage: friendlyErrorMessage(e),
      );
    } finally {
      _isDetectingLocation = false;
      _notify();
    }
  }

  Future<String?> pickDhkpFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls', 'csv', 'dat', 'dkhp', 'txt'],
      );
      if (_disposed) return null;
      if (files.isNotEmpty && files.first.path != null) {
        _pickedDhkpFile = File(files.first.path!);
        _notify();
      }
      return null;
    } catch (e) {
      return friendlyErrorMessage(e);
    }
  }

  Future<GoogleOnboardingOutcome> signInWithGoogleAndDiscoverBackup() async {
    if (_googleSigningIn) {
      return const GoogleOnboardingOutcome(
        status: GoogleOnboardingStatus.cancelled,
      );
    }
    _googleSigningIn = true;
    _googleStatusText = 'Menghubungkan akun Google...';
    _notify();

    try {
      final user = await GoogleAuthService.instance.signIn();
      if (_disposed || user == null) {
        _googleSigningIn = false;
        _googleStatusText = null;
        _notify();
        return const GoogleOnboardingOutcome(
          status: GoogleOnboardingStatus.cancelled,
        );
      }

      _signedInGoogleUser = user;
      _googleStatusText = 'Menyinkronkan tema & kunci cadangan...';
      _notify();

      await GoogleAccountSyncService.instance.syncAllAfterSignIn();
      final masterKey = await GoogleAccountSyncService.instance
          .getOrCreateBackupMasterKey(allowCloudSync: false);
      if (_disposed) {
        return const GoogleOnboardingOutcome(
          status: GoogleOnboardingStatus.cancelled,
        );
      }

      _googleStatusText = 'Memeriksa cadangan DHKP di Google Drive...';
      _notify();

      final candidate = await _discoverLatestCloudBackup(masterKey);
      if (_disposed) {
        return const GoogleOnboardingOutcome(
          status: GoogleOnboardingStatus.cancelled,
        );
      }

      _googleSigningIn = false;
      _googleStatusText = null;
      _cloudBackup = candidate;
      _notify();

      if (isMobilePlatform) {
        LocationService.instance.requestAllAppPermissions().ignore();
      }

      return GoogleOnboardingOutcome(
        status: candidate != null
            ? GoogleOnboardingStatus.connectedWithBackup
            : GoogleOnboardingStatus.connectedNoBackup,
        user: user,
      );
    } catch (e) {
      _googleSigningIn = false;
      _googleStatusText = null;
      _notify();
      return GoogleOnboardingOutcome(
        status: GoogleOnboardingStatus.error,
        errorMessage: friendlyErrorMessage(e),
      );
    }
  }

  Future<CloudBackupCandidate?> _discoverLatestCloudBackup(
    String? masterKey,
  ) async {
    try {
      final mainFolderId = await GoogleDriveService.instance
          .ensureDedicatedFolder();
      if (mainFolderId == null || mainFolderId.isEmpty) return null;

      final backupFolderId = await GoogleDriveService.instance
          .ensureBackupSubfolder(parentFolderId: mainFolderId);
      final backupItems = await GoogleDriveService.instance.listDkhpFiles(
        folderId: backupFolderId ?? mainFolderId,
      );
      var latestBackup = _firstBackupItem(backupItems);

      if (latestBackup == null &&
          backupFolderId != null &&
          backupFolderId != mainFolderId) {
        final rootItems = await GoogleDriveService.instance.listDkhpFiles(
          folderId: mainFolderId,
        );
        latestBackup = _firstBackupItem(rootItems);
      }
      if (latestBackup == null) return null;

      final downloadedFile = await GoogleDriveService.instance.downloadFile(
        fileId: latestBackup.id,
        fileName: latestBackup.name,
      );
      String? backupFp;
      String? backupWilayah;
      if (downloadedFile.existsSync()) {
        final manifest =
            await DhkpPackageHelper.readBackupManifest(
              downloadedFile.path,
              password: masterKey,
            ) ??
            (masterKey != null
                ? await DhkpPackageHelper.readBackupManifest(
                    downloadedFile.path,
                  )
                : null);
        backupFp = (manifest?['dhkpFingerprint'] as String?)?.trim();
        final desa = (manifest?['desaName'] as String?)?.trim() ?? '';
        final kec = (manifest?['kecamatanName'] as String?)?.trim() ?? '';
        if (desa.isNotEmpty || kec.isNotEmpty) {
          backupWilayah = [
            if (desa.isNotEmpty) desa,
            if (kec.isNotEmpty) 'Kec. $kec',
          ].join(' • ');
        }
      }

      return CloudBackupCandidate(
        driveItem: latestBackup,
        downloadedFile: downloadedFile,
        fingerprint: backupFp,
        wilayahLabel: backupWilayah,
        masterKey: masterKey,
      );
    } catch (e) {
      debugPrint('Startup Drive backup check error: $e');
      return null;
    }
  }

  static GoogleDriveItem? _firstBackupItem(List<GoogleDriveItem> items) {
    for (final item in items) {
      final lower = item.name.toLowerCase();
      if (!item.isFolder &&
          (lower.endsWith('.dkhp') || lower.endsWith('.dat'))) {
        return item;
      }
    }
    return null;
  }

  /// Memeriksa apakah berkas DHKP baru berbeda fingerprint dengan cadangan cloud.
  Future<bool> isNewDhkpDifferentFromCloud(File newFile) async {
    final cloudFp = _cloudBackup?.fingerprint;
    if (cloudFp == null || cloudFp.isEmpty) return true;
    try {
      final newManifest = await DhkpPackageHelper.readBackupManifest(
        newFile.path,
      );
      final newFp = (newManifest?['dhkpFingerprint'] as String?)?.trim();
      if (newFp != null && newFp.isNotEmpty && newFp == cloudFp) {
        return false;
      }
    } catch (_) {}
    return true;
  }

  Future<OnboardingCompleteOutcome> restoreCloudBackup() async {
    final backup = _cloudBackup;
    if (backup == null) {
      return completeSetup(skipDhkpImport: true);
    }

    _saving = true;
    _statusMessage =
        'Memulihkan cadangan "${backup.driveItem.name}" seutuhnya...';
    _notify();

    try {
      File? file = backup.downloadedFile;
      if (file == null || !file.existsSync()) {
        file = await GoogleDriveService.instance.downloadFile(
          fileId: backup.driveItem.id,
          fileName: backup.driveItem.name,
        );
      }
      if (!file.existsSync()) {
        throw Exception('Berkas cadangan Google Drive tidak dapat diunduh.');
      }

      final masterKey = backup.masterKey;
      int restoredCount;
      if (masterKey != null && masterKey.isNotEmpty) {
        try {
          restoredCount = await BlokDataStore.instance.importCsv(
            file.path,
            password: masterKey,
            requireBaseDhkp: false,
          );
        } on DkhpPasswordException {
          restoredCount = await BlokDataStore.instance.importCsv(
            file.path,
            requireBaseDhkp: false,
          );
        }
      } else {
        restoredCount = await BlokDataStore.instance.importCsv(
          file.path,
          requireBaseDhkp: false,
        );
      }

      await _persistCurrentActiveWilayahAndMarkDone();

      final greeting = _signedInGoogleUser?.displayName.isNotEmpty == true
          ? 'Selamat datang kembali, ${_signedInGoogleUser!.displayName}! '
          : '';
      return OnboardingCompleteOutcome(
        success: true,
        successMessage:
            '$greeting$restoredCount data DHKP & kondisi cadangan berhasil dipulihkan.',
      );
    } catch (e) {
      _saving = false;
      _statusMessage = null;
      _notify();
      return OnboardingCompleteOutcome(
        success: false,
        errorMessage:
            'Gagal memulihkan cadangan Google Drive: ${friendlyErrorMessage(e)}',
      );
    }
  }

  Future<OnboardingCompleteOutcome> completeSetup({
    required bool skipDhkpImport,
  }) async {
    final fileToImport = skipDhkpImport ? null : _pickedDhkpFile;

    _saving = true;
    _statusMessage = 'Menyiapkan wilayah kerja & basis data...';
    _notify();

    try {
      await wilayahController.persistSelection(fallbackToActive: true);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefSetupKey, true);

      if (fileToImport != null) {
        _statusMessage = 'Mengimpor data master DHKP...';
        _notify();
        try {
          final importPath = fileToImport.path;
          if (DhkpPackageHelper.isDkhpArchivePath(importPath)) {
            await BlokDataStore.instance.importCsv(
              importPath,
              requireBaseDhkp: false,
            );
          } else {
            final imported = await FileImporter.importBlokRecordsFrom(
              importPath,
            );
            if (imported.isNotEmpty) {
              await BlokDataStore.instance.upsertAll(imported);
            }
          }
          // Sinkronkan preferensi wilayah bila manifest DHKP memperbarui wilayah aktif
          await saveActiveWilayah(
            kecCode: activeKecamatanCode,
            kelCode: activeKelurahanCode,
            desaName: activeDesaName,
            kecName: activeKecamatanName,
          );
        } catch (e) {
          debugPrint('DHKP import error on startup: $e');
        }
      }

      return const OnboardingCompleteOutcome(success: true);
    } catch (e) {
      _saving = false;
      _statusMessage = null;
      _notify();
      return OnboardingCompleteOutcome(
        success: false,
        errorMessage:
            'Terjadi kendala saat menyimpan pengaturan awal: ${friendlyErrorMessage(e)}',
      );
    }
  }

  Future<void> _persistCurrentActiveWilayahAndMarkDone() async {
    await saveActiveWilayah(
      kecCode: activeKecamatanCode,
      kelCode: activeKelurahanCode,
      desaName: activeDesaName,
      kecName: activeKecamatanName,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefSetupKey, true);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_googleSigningIn) {
      unawaited(GoogleAuthService.instance.cancelPendingDesktopSignIn());
    }
    wilayahController.dispose();
    super.dispose();
  }
}
