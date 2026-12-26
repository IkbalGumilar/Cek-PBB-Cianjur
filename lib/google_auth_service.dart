import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'cloud_sync/google_account_store.dart';
import 'cloud_sync/google_account_sync_service.dart';
import 'cloud_sync/google_auth_strategy.dart';
import 'google_drive_backup_policy.dart';

export 'cloud_sync/google_auth_strategy.dart' show GoogleAuthUser;

/// Facade otentikasi Google lintas platform yang mendelegasikan alur login/token ke
/// [GoogleAuthStrategy] ([MobileGoogleAuthStrategy] atau [DesktopLoopbackAuthStrategy]).
class GoogleAuthService {
  GoogleAuthService._()
    : _accountStore = GoogleAccountStore.instance,
      _mobileStrategy = MobileGoogleAuthStrategy(
        scopes: _scopes,
        accountStore: GoogleAccountStore.instance,
      ),
      _desktopStrategy = DesktopLoopbackAuthStrategy(
        scopes: _scopes,
        clientId: _envDesktopClientId.isNotEmpty
            ? _envDesktopClientId
            : defaultDesktopClientId,
        clientSecret: _envDesktopClientSecret,
        accountStore: GoogleAccountStore.instance,
      );

  static final instance = GoogleAuthService._();

  /// Default Client ID untuk aplikasi Desktop (Linux, Windows, macOS)
  /// yang terdaftar di Google Cloud Console.
  static const String defaultDesktopClientId =
      '291477165913-abopbq9ng6lkivd3egpdu598m3utq3sh.apps.googleusercontent.com';

  static const String _envDesktopClientId = String.fromEnvironment(
    'GOOGLE_DESKTOP_CLIENT_ID',
  );
  static const String _envDesktopClientSecret = String.fromEnvironment(
    'GOOGLE_DESKTOP_CLIENT_SECRET',
  );

  static const List<String> _scopes = [
    'email',
    'profile',
    GoogleDriveBackupPolicy.allowedScopeDriveFile,
    GoogleDriveBackupPolicy.allowedScopeAppData,
  ];

  final GoogleAccountStore _accountStore;
  final MobileGoogleAuthStrategy _mobileStrategy;
  final DesktopLoopbackAuthStrategy _desktopStrategy;

  late final GoogleAuthStrategy _strategy = _isDesktopPlatform
      ? _desktopStrategy
      : _mobileStrategy;

  static bool get _isDesktopPlatform =>
      !kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS);

  /// Menunjukkan apakah kredensial OAuth Desktop (Client ID & Client Secret)
  /// sudah terpasang saat build/konfigurasi.
  bool get hasDesktopOAuthCredentials => _desktopStrategy.hasCredentials;

  /// Mengonfigurasi instance GoogleSignIn atau kredensial OAuth Desktop jika diperlukan.
  void configure({
    String? clientId,
    String? serverClientId,
    String? desktopClientId,
    String? desktopClientSecret,
  }) {
    _desktopStrategy.configure(
      clientId: desktopClientId,
      clientSecret: desktopClientSecret,
    );
    _mobileStrategy.configure(
      clientId: clientId,
      serverClientId: serverClientId,
    );
  }

  /// Membatalkan sesi tunggu callback OAuth Desktop yang sedang berjalan (jika ada).
  Future<void> cancelPendingDesktopSignIn() =>
      _desktopStrategy.cancelPendingSignIn();

  /// Memeriksa apakah platform saat ini didukung untuk Google Sign In.
  bool get isSupportedPlatform {
    if (kIsWeb) return true;
    return Platform.isAndroid ||
        Platform.isIOS ||
        Platform.isLinux ||
        Platform.isWindows ||
        Platform.isMacOS;
  }

  /// Mendapatkan akun Google yang saat ini terhubung di sesi aktif.
  GoogleSignInAccount? get currentGoogleAccount =>
      _mobileStrategy.currentGoogleAccount;

  @visibleForTesting
  static GoogleAuthUser? mockUser;

  @visibleForTesting
  static void resetForTesting() {
    mockUser = null;
  }

  /// Memeriksa apakah izin Google Drive saat ini telah disetujui pengguna.
  Future<bool> hasDrivePermission() async {
    if (mockUser != null) return true;
    return _strategy.hasDrivePermission();
  }

  /// Membuka alur masuk Akun Google sesuai platform aktif sekaligus meminta izin Google Drive.
  Future<GoogleAuthUser?> signIn() async {
    if (mockUser != null) {
      await _accountStore.setGoogleAccountDetails(
        email: mockUser!.email,
        displayName: mockUser!.displayName,
        photoUrl: mockUser!.photoUrl,
      );
      return mockUser;
    }

    if (!isSupportedPlatform) {
      throw Exception(
        'Masuk dengan Akun Google tidak tersedia pada perangkat ini.',
      );
    }

    final user = await _strategy.signIn();
    if (user == null) return null;

    await _accountStore.setGoogleAccountDetails(
      email: user.email,
      displayName: user.displayName,
      photoUrl: user.photoUrl,
    );
    unawaited(GoogleAccountSyncService.instance.syncAllAfterSignIn());
    return user;
  }

  /// Memutuskan sambungan akun Google (Sign Out).
  Future<void> signOut() async {
    await _strategy.signOut();
    await GoogleAccountSyncService.instance.clearLocalBackupMasterKey();
    await _accountStore.setGoogleAccountDetails(email: '');
  }

  /// Memperbarui access token desktop menggunakan refresh token tersimpan.
  Future<String?> refreshDesktopAccessToken() async {
    if (!_isDesktopPlatform) return null;
    return _desktopStrategy.refreshAccessToken();
  }

  /// Mendapatkan HTTP headers otentikasi (Bearer token) untuk sinkronisasi Google Drive.
  Future<Map<String, String>?> getAuthHeaders({
    bool interactiveIfNeeded = false,
    bool forceRefresh = false,
  }) => _strategy.getAuthHeaders(
    interactiveIfNeeded: interactiveIfNeeded,
    forceRefresh: forceRefresh,
  );

  @visibleForTesting
  static String generateRandomString(int length) =>
      DesktopLoopbackAuthStrategy.generateRandomString(length);

  @visibleForTesting
  static String generateCodeChallenge(String verifier) =>
      DesktopLoopbackAuthStrategy.generateCodeChallenge(verifier);

  @visibleForTesting
  static Future<String> waitForOAuthCallback(
    HttpServer server, {
    required String expectedState,
    Duration timeout = const Duration(minutes: 3),
  }) => DesktopLoopbackAuthStrategy.waitForOAuthCallback(
    server,
    expectedState: expectedState,
    timeout: timeout,
  );

  @visibleForTesting
  static Map<String, String> buildDesktopTokenExchangeParams({
    required String clientId,
    required String clientSecret,
    required String authCode,
    required String codeVerifier,
    required String redirectUri,
  }) => DesktopLoopbackAuthStrategy.buildTokenExchangeParams(
    clientId: clientId,
    clientSecret: clientSecret,
    authCode: authCode,
    codeVerifier: codeVerifier,
    redirectUri: redirectUri,
  );

  @visibleForTesting
  static Map<String, String> buildDesktopRefreshTokenParams({
    required String clientId,
    required String clientSecret,
    required String refreshToken,
  }) => DesktopLoopbackAuthStrategy.buildRefreshTokenParams(
    clientId: clientId,
    clientSecret: clientSecret,
    refreshToken: refreshToken,
  );
}
