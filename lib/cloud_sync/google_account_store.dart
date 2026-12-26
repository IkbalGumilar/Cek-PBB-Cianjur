import 'package:flutter/foundation.dart';

import '../base_preferences_store.dart';
import '../google_drive_backup_policy.dart';

/// Penyimpanan terpusat untuk identitas akun Google, konfigurasi folder Google Drive,
/// dan token OAuth desktop (tersimpan di [FlutterSecureStorage]).
class GoogleAccountStore extends BasePreferencesStore {
  GoogleAccountStore._();
  static final instance = GoogleAccountStore._();

  static const _googleAccountKey = 'blok_backup_google_account';
  static const _googleDisplayNameKey = 'blok_backup_google_display_name';
  static const _googlePhotoUrlKey = 'blok_backup_google_photo_url';
  static const _googleDriveFolderLinkKey =
      'blok_backup_google_drive_folder_link';
  static const _googleDriveFolderIdKey = 'blok_backup_google_drive_folder_id';
  static const _googleDesktopAccessTokenKey =
      'blok_backup_google_desktop_access_token';
  static const _googleDesktopRefreshTokenKey =
      'blok_backup_google_desktop_refresh_token';

  String get googleDriveDedicatedFolder =>
      GoogleDriveBackupPolicy.dedicatedFolderName;

  List<String> get googleDriveAllowedScopes =>
      GoogleDriveBackupPolicy.allowedScopes;

  @visibleForTesting
  void resetForTesting() => resetPrefsForTesting();

  Future<String> getGoogleAccount() async =>
      (await getString(_googleAccountKey)) ?? '';

  Future<void> setGoogleAccount(String email) async {
    final trimmed = email.trim();
    await setString(_googleAccountKey, trimmed);
    if (trimmed.isEmpty) {
      // Lepas akun Google -> bersihkan profil, folder bersama, & token desktop
      await remove(_googleDisplayNameKey);
      await remove(_googlePhotoUrlKey);
      await remove(_googleDriveFolderLinkKey);
      await remove(_googleDriveFolderIdKey);
      await deleteSecureOnly(_googleDesktopAccessTokenKey);
      await deleteSecureOnly(_googleDesktopRefreshTokenKey);
    }
  }

  Future<String> getGoogleDisplayName() async =>
      (await getString(_googleDisplayNameKey)) ?? '';

  Future<String> getGooglePhotoUrl() async =>
      (await getString(_googlePhotoUrlKey)) ?? '';

  Future<String> getGoogleDesktopAccessToken() async =>
      (await readSecureWithMigration(_googleDesktopAccessTokenKey)) ?? '';

  Future<String> getGoogleDesktopRefreshToken() async =>
      (await readSecureWithMigration(_googleDesktopRefreshTokenKey)) ?? '';

  Future<void> setGoogleDesktopTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    await writeSecureOnly(_googleDesktopAccessTokenKey, accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await writeSecureOnly(_googleDesktopRefreshTokenKey, refreshToken);
    }
  }

  Future<void> setGoogleAccountDetails({
    required String email,
    String? displayName,
    String? photoUrl,
  }) async {
    await setGoogleAccount(email);
    if (email.trim().isNotEmpty) {
      if (displayName != null && displayName.isNotEmpty) {
        await setString(_googleDisplayNameKey, displayName);
      }
      if (photoUrl != null && photoUrl.isNotEmpty) {
        await setString(_googlePhotoUrlKey, photoUrl);
      }
    }
  }

  Future<String> getGoogleDriveFolderLink() async {
    if ((await getGoogleAccount()).isEmpty) return '';
    return (await getString(_googleDriveFolderLinkKey)) ?? '';
  }

  Future<String> getEffectiveGoogleDriveFolder() async {
    if ((await getGoogleAccount()).isEmpty) {
      return GoogleDriveBackupPolicy.dedicatedFolderName;
    }
    final folderId = await getString(_googleDriveFolderIdKey);
    if (folderId != null && folderId.trim().isNotEmpty) {
      return folderId.trim();
    }
    return GoogleDriveBackupPolicy.dedicatedFolderName;
  }

  Future<bool> setGoogleDriveFolderLink(String link) async {
    if ((await getGoogleAccount()).isEmpty) return false;

    final trimmed = link.trim();
    if (trimmed.isEmpty) {
      await remove(_googleDriveFolderLinkKey);
      await remove(_googleDriveFolderIdKey);
      return true;
    }

    final folderId = GoogleDriveBackupPolicy.extractFolderId(trimmed);
    if (folderId != null && folderId.isNotEmpty) {
      await setString(_googleDriveFolderLinkKey, trimmed);
      await setString(_googleDriveFolderIdKey, folderId);
      return true;
    }
    return false;
  }

  Future<String?> getGoogleDriveFolderId() => getString(_googleDriveFolderIdKey);

  Future<void> setGoogleDriveFolderId(String folderId) async {
    final trimmed = folderId.trim();
    if (trimmed.isEmpty) {
      await remove(_googleDriveFolderIdKey);
    } else {
      await setString(_googleDriveFolderIdKey, trimmed);
    }
  }
}
