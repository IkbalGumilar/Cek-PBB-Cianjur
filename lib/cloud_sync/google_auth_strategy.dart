import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_security_service.dart';
import 'google_account_store.dart';

/// Model sederhana untuk representasi akun Google yang terhubung.
class GoogleAuthUser {
  final String email;
  final String displayName;
  final String? photoUrl;
  final String id;

  const GoogleAuthUser({
    required this.email,
    required this.displayName,
    this.photoUrl,
    required this.id,
  });
}

/// Kontrak strategi otentikasi Google berbasis platform (Mobile/Web vs Desktop Loopback).
abstract interface class GoogleAuthStrategy {
  Future<bool> hasDrivePermission();
  Future<GoogleAuthUser?> signIn();
  Future<void> signOut();
  Future<Map<String, String>?> getAuthHeaders({
    bool interactiveIfNeeded = false,
    bool forceRefresh = false,
  });
}

/// Strategi Google Sign-In memakai SDK native (`google_sign_in`) untuk Android, iOS, dan Web.
class MobileGoogleAuthStrategy implements GoogleAuthStrategy {
  final List<String> _scopes;
  final GoogleAccountStore _accountStore;
  GoogleSignIn _googleSignIn;

  MobileGoogleAuthStrategy({
    required List<String> scopes,
    GoogleAccountStore? accountStore,
  }) : _scopes = scopes,
       _accountStore = accountStore ?? GoogleAccountStore.instance,
       _googleSignIn = GoogleSignIn(scopes: scopes);

  GoogleSignInAccount? get currentGoogleAccount => _googleSignIn.currentUser;

  void configure({String? clientId, String? serverClientId}) {
    _googleSignIn = GoogleSignIn(
      scopes: _scopes,
      clientId: clientId,
      serverClientId: serverClientId,
    );
  }

  Future<T> _withLockBypass<T>(Future<T> Function() action) async {
    AppSecurityService.instance.setTemporaryLockBypass(true);
    try {
      return await action();
    } finally {
      AppSecurityService.instance.setTemporaryLockBypass(false);
    }
  }

  @override
  Future<bool> hasDrivePermission() async {
    if (kIsWeb) {
      try {
        return await _googleSignIn.canAccessScopes(_scopes);
      } catch (_) {
        return false;
      }
    }
    return _googleSignIn.currentUser != null;
  }

  @override
  Future<GoogleAuthUser?> signIn() async {
    try {
      return await _withLockBypass(() async {
        final account = await _googleSignIn.signIn();
        if (account == null) return null;

        // canAccessScopes & requestScopes hanya didukung pada platform Web.
        // Pada Android & iOS, seluruh scope di _scopes sudah diotorisasi saat signIn().
        if (kIsWeb) {
          final hasDrive = await _googleSignIn.canAccessScopes(_scopes);
          if (!hasDrive) {
            final granted = await _googleSignIn.requestScopes(_scopes);
            if (!granted) {
              throw Exception(
                'Izin akses Google Drive ditolak. Cadangan data DHKP '
                'membutuhkan izin akses folder Google Drive agar dapat disinkronkan.',
              );
            }
          }
        }

        return GoogleAuthUser(
          email: account.email,
          displayName: account.displayName ?? account.email.split('@').first,
          photoUrl: account.photoUrl,
          id: account.id,
        );
      });
    } on PlatformException catch (e) {
      debugPrint('Google Sign-In PlatformException: ${e.code} - ${e.message}');
      if (e.code == 'sign_in_canceled' ||
          e.message?.contains('12501') == true) {
        return null;
      }
      rethrow;
    } catch (e) {
      debugPrint('Google Sign-In Error: $e');
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    if (kIsWeb || Platform.isAndroid || Platform.isIOS) {
      try {
        await _googleSignIn.signOut();
      } catch (e) {
        debugPrint('Gagal sign out dari Google: $e');
      }
    }
  }

  @override
  Future<Map<String, String>?> getAuthHeaders({
    bool interactiveIfNeeded = false,
    bool forceRefresh = false,
  }) async {
    var account =
        _googleSignIn.currentUser ?? await _googleSignIn.signInSilently();
    if (account == null && interactiveIfNeeded) {
      final savedEmail = await _accountStore.getGoogleAccount();
      if (savedEmail.isNotEmpty) {
        try {
          account = await _withLockBypass(_googleSignIn.signIn);
        } catch (_) {}
      }
    }
    if (account == null) return null;

    if (forceRefresh) {
      try {
        await account.clearAuthCache();
      } catch (_) {}
    }

    if (interactiveIfNeeded &&
        !kIsWeb &&
        (Platform.isAndroid || Platform.isIOS)) {
      try {
        await _withLockBypass(() async {
          await _googleSignIn.requestScopes(_scopes);
          final refreshed = _googleSignIn.currentUser;
          if (refreshed != null) {
            account = refreshed;
          }
        });
      } catch (_) {}
    }
    return account?.authHeaders;
  }
}

/// Strategi Google OAuth 2.0 Desktop via Loopback Server (RFC 8252 + PKCE)
/// untuk Linux, Windows, dan macOS.
class DesktopLoopbackAuthStrategy implements GoogleAuthStrategy {
  static final Uri _tokenEndpoint = Uri.parse(
    'https://oauth2.googleapis.com/token',
  );
  static final Uri _userInfoEndpoint = Uri.parse(
    'https://www.googleapis.com/oauth2/v3/userinfo',
  );

  final List<String> _scopes;
  final GoogleAccountStore _accountStore;
  String _clientId;
  String _clientSecret;

  HttpServer? _activeAuthServer;
  bool _signInCancelled = false;

  DesktopLoopbackAuthStrategy({
    required this._scopes,
    required this._clientId,
    required this._clientSecret,
    GoogleAccountStore? accountStore,
  }) : _accountStore = accountStore ?? GoogleAccountStore.instance;

  bool get hasCredentials =>
      _clientId.trim().isNotEmpty && _clientSecret.trim().isNotEmpty;

  void configure({String? clientId, String? clientSecret}) {
    if (clientId != null && clientId.trim().isNotEmpty) {
      _clientId = clientId.trim();
    }
    if (clientSecret != null && clientSecret.trim().isNotEmpty) {
      _clientSecret = clientSecret.trim();
    }
  }

  Future<void> cancelPendingSignIn() async {
    final server = _activeAuthServer;
    if (server != null) {
      _signInCancelled = true;
      _activeAuthServer = null;
      try {
        await server.close(force: true);
      } catch (_) {}
    }
  }

  @override
  Future<bool> hasDrivePermission() async =>
      (await _accountStore.getGoogleDesktopAccessToken()).isNotEmpty;

  @override
  Future<GoogleAuthUser?> signIn() async {
    if (!hasCredentials) {
      throw Exception(
        'Layanan masuk Akun Google belum tersedia pada versi aplikasi desktop ini.',
      );
    }

    await cancelPendingSignIn();
    _signInCancelled = false;

    final codeVerifier = generateRandomString(64);
    final codeChallenge = generateCodeChallenge(codeVerifier);
    final state = generateRandomString(16);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _activeAuthServer = server;
    final redirectUri = 'http://127.0.0.1:${server.port}';

    final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': _clientId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': _scopes.join(' '),
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
      'state': state,
      'access_type': 'offline',
      'prompt': 'consent',
    });

    final String authCode;
    try {
      final launched = await launchUrl(
        authUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw Exception(
          'Gagal membuka peramban di perangkat untuk masuk Akun Google.',
        );
      }
      authCode = await waitForOAuthCallback(
        server,
        expectedState: state,
        timeout: const Duration(minutes: 3),
      );
    } catch (_) {
      if (_signInCancelled) return null;
      rethrow;
    } finally {
      if (identical(_activeAuthServer, server)) {
        _activeAuthServer = null;
      }
      _signInCancelled = false;
      await server.close(force: true);
    }

    final httpClient = HttpClient();
    try {
      final tokenResult = await _postTokenEndpoint(
        httpClient,
        buildTokenExchangeParams(
          clientId: _clientId,
          clientSecret: _clientSecret,
          authCode: authCode,
          codeVerifier: codeVerifier,
          redirectUri: redirectUri,
        ),
      );
      final tokenJson = tokenResult.json ?? const <String, dynamic>{};
      if (tokenResult.statusCode != 200 ||
          !tokenJson.containsKey('access_token')) {
        final err =
            tokenJson['error_description'] ??
            tokenJson['error'] ??
            'token exchange failed';
        debugPrint('Google Desktop token exchange failed: $err');
        throw Exception(
          'Gagal menyelesaikan proses masuk Akun Google. Silakan coba lagi.',
        );
      }

      final accessToken = tokenJson['access_token'] as String;
      final refreshToken = tokenJson['refresh_token'] as String?;
      final grantedScope = tokenJson['scope'] as String? ?? '';

      if (!grantedScope.contains('drive.file') &&
          !grantedScope.contains('drive.appdata')) {
        throw Exception(
          'Izin akses Google Drive ditolak. Cadangan data DHKP '
          'membutuhkan izin akses folder Google Drive agar dapat disinkronkan.',
        );
      }

      final user = await _fetchUserInfo(httpClient, accessToken);
      await _accountStore.setGoogleDesktopTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
      return user;
    } finally {
      httpClient.close();
    }
  }

  @override
  Future<void> signOut() => cancelPendingSignIn();

  Future<String?> refreshAccessToken() async {
    final refreshToken = await _accountStore.getGoogleDesktopRefreshToken();
    if (refreshToken.isEmpty) return null;

    final httpClient = HttpClient();
    try {
      final result = await _postTokenEndpoint(
        httpClient,
        buildRefreshTokenParams(
          clientId: _clientId,
          clientSecret: _clientSecret,
          refreshToken: refreshToken,
        ),
        timeout: const Duration(seconds: 15),
      );
      if (result.statusCode != 200 || result.json == null) {
        debugPrint(
          'Gagal refresh token Google Desktop (${result.statusCode})',
        );
        return null;
      }

      final newAccessToken = result.json!['access_token'] as String? ?? '';
      final newRefreshToken = result.json!['refresh_token'] as String?;
      if (newAccessToken.isEmpty) return null;

      await _accountStore.setGoogleDesktopTokens(
        accessToken: newAccessToken,
        refreshToken: (newRefreshToken != null && newRefreshToken.isNotEmpty)
            ? newRefreshToken
            : refreshToken,
      );
      return newAccessToken;
    } catch (e) {
      debugPrint('Error saat refresh token Google Desktop: $e');
      return null;
    } finally {
      httpClient.close(force: true);
    }
  }

  @override
  Future<Map<String, String>?> getAuthHeaders({
    bool interactiveIfNeeded = false,
    bool forceRefresh = false,
  }) async {
    var token = forceRefresh
        ? (await refreshAccessToken() ?? '')
        : await _accountStore.getGoogleDesktopAccessToken();
    if (token.isEmpty && !forceRefresh) {
      token = await refreshAccessToken() ?? '';
    }
    if (token.isEmpty) return null;
    return {'Authorization': 'Bearer $token'};
  }

  Future<({int statusCode, Map<String, dynamic>? json})> _postTokenEndpoint(
    HttpClient httpClient,
    Map<String, String> params, {
    Duration? timeout,
  }) async {
    final request = await httpClient.postUrl(_tokenEndpoint);
    request.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
      charset: 'utf-8',
    );
    request.write(_encodeFormBody(params));
    final responseFuture = request.close();
    final response = timeout != null
        ? await responseFuture.timeout(timeout)
        : await responseFuture;
    final body = await response.transform(utf8.decoder).join();
    Map<String, dynamic>? parsed;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) parsed = decoded;
    } catch (_) {}
    return (statusCode: response.statusCode, json: parsed);
  }

  Future<GoogleAuthUser> _fetchUserInfo(
    HttpClient httpClient,
    String accessToken,
  ) async {
    final request = await httpClient.getUrl(_userInfoEndpoint);
    request.headers.set('Authorization', 'Bearer $accessToken');
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    final userJson = jsonDecode(body) as Map<String, dynamic>;

    final email = userJson['email'] as String? ?? '';
    if (email.isEmpty) {
      throw Exception('Gagal membaca informasi email Akun Google Anda.');
    }
    return GoogleAuthUser(
      email: email,
      displayName: userJson['name'] as String? ?? email.split('@').first,
      photoUrl: userJson['picture'] as String? ?? '',
      id: userJson['sub'] as String? ?? '',
    );
  }

  /// Menghasilkan string acak aman untuk PKCE verifier dan state.
  static String generateRandomString(int length) {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~';
    final rand = Random.secure();
    return List.generate(
      length,
      (_) => chars[rand.nextInt(chars.length)],
    ).join();
  }

  /// Menghasilkan SHA-256 Code Challenge dari verifier sesuai RFC 7636 (PKCE).
  static String generateCodeChallenge(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64Url.encode(digest.bytes).replaceAll('=', '');
  }

  /// Menunggu request callback OAuth 2.0 yang valid pada [server] loopback.
  static Future<String> waitForOAuthCallback(
    HttpServer server, {
    required String expectedState,
    Duration timeout = const Duration(minutes: 3),
  }) async {
    Future<String> listenLoop() async {
      await for (final request in server) {
        if (request.uri.path == '/favicon.ico') {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          continue;
        }

        final queryParams = request.uri.queryParameters;
        final hasCode = queryParams.containsKey('code');
        final hasError = queryParams.containsKey('error');
        if (!hasCode && !hasError) {
          request.response.statusCode = HttpStatus.notFound;
          request.response.headers.contentType = ContentType.text;
          request.response.write('Menunggu konfirmasi masuk Akun Google...');
          await request.response.close();
          continue;
        }

        if (hasError) {
          final rawError = queryParams['error'] ?? 'access_denied';
          await _sendHtmlResponse(
            request.response,
            isSuccess: false,
            message: 'Otorisasi dibatalkan: $rawError',
          );
          throw Exception('Proses masuk Akun Google dibatalkan di browser.');
        }

        final returnedState = queryParams['state'];
        final authCode = queryParams['code'];
        if (returnedState != expectedState ||
            authCode == null ||
            authCode.trim().isEmpty) {
          await _sendHtmlResponse(
            request.response,
            isSuccess: false,
            message: 'Sesi otorisasi tidak valid atau sudah kedaluwarsa.',
          );
          throw Exception(
            'Sesi masuk Akun Google tidak valid atau kedaluwarsa. Silakan coba lagi.',
          );
        }

        await _sendHtmlResponse(request.response, isSuccess: true);
        return authCode.trim();
      }
      throw Exception(
        'Proses masuk Akun Google terhenti sebelum selesai. Silakan coba lagi.',
      );
    }

    try {
      return await listenLoop().timeout(
        timeout,
        onTimeout: () => throw TimeoutException(
          'Waktu tunggu masuk Akun Google di browser telah habis. Silakan coba lagi.',
        ),
      );
    } finally {
      await server.close(force: true);
    }
  }

  static Map<String, String> _baseTokenParams(
    String clientId,
    String clientSecret,
  ) => <String, String>{
    'client_id': clientId,
    if (clientSecret.trim().isNotEmpty) 'client_secret': clientSecret.trim(),
  };

  /// Menyusun parameter form-urlencoded untuk penukaran authorization code OAuth Desktop.
  static Map<String, String> buildTokenExchangeParams({
    required String clientId,
    required String clientSecret,
    required String authCode,
    required String codeVerifier,
    required String redirectUri,
  }) => <String, String>{
    ..._baseTokenParams(clientId, clientSecret),
    'code': authCode,
    'code_verifier': codeVerifier,
    'grant_type': 'authorization_code',
    'redirect_uri': redirectUri,
  };

  /// Menyusun parameter form-urlencoded untuk refresh access token OAuth Desktop.
  static Map<String, String> buildRefreshTokenParams({
    required String clientId,
    required String clientSecret,
    required String refreshToken,
  }) => <String, String>{
    ..._baseTokenParams(clientId, clientSecret),
    'refresh_token': refreshToken,
    'grant_type': 'refresh_token',
  };

  static String _encodeFormBody(Map<String, String> params) => params.entries
      .map(
        (e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
      )
      .join('&');

  /// Mengirimkan halaman HTML informatif ke browser setelah proses otentikasi.
  /// Seluruh nilai dinamis di-escape dengan [HtmlEscape] untuk mencegah Reflected XSS.
  static Future<void> _sendHtmlResponse(
    HttpResponse response, {
    required bool isSuccess,
    String? message,
  }) async {
    response.statusCode = isSuccess ? HttpStatus.ok : HttpStatus.badRequest;
    response.headers.contentType = ContentType(
      'text',
      'html',
      charset: 'utf-8',
    );

    const htmlEscape = HtmlEscape();
    final title = htmlEscape.convert(
      isSuccess ? 'Otorisasi Berhasil' : 'Otorisasi Dibatalkan',
    );
    final heading = htmlEscape.convert(
      isSuccess
          ? '✅ Otorisasi Akun Google Berhasil'
          : '⚠️ Otorisasi Dibatalkan',
    );
    final desc = message != null
        ? htmlEscape.convert(message)
        : (isSuccess
              ? 'Aplikasi <strong>Cek PBB Cianjur</strong> telah terhubung dengan akun Google dan Google Drive Anda.<br><br><strong>Silakan tutup tab atau jendela browser ini dan kembali ke aplikasi.</strong>'
              : 'Proses otorisasi akun Google dibatalkan atau ditolak. Anda dapat menutup tab ini.');

    response.write('''<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Cek PBB Cianjur - $title</title>
  <style>
    body{font-family:system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Ubuntu,sans-serif;background:${isSuccess ? '#f0fdf4' : '#fff1f2'};color:#1e293b;display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0;padding:16px;box-sizing:border-box}
    .card{background:#fff;border-radius:16px;padding:36px 28px;max-width:440px;width:100%;text-align:center;box-shadow:0 10px 25px -5px rgba(0,0,0,.05);border:1px solid ${isSuccess ? '#bbf7d0' : '#fecdd3'}}
    h1{font-size:20px;color:${isSuccess ? '#166534' : '#9f1239'};margin:0 0 12px}
    p{font-size:14px;color:#475569;line-height:1.6;margin:0}
  </style>
</head>
<body><div class="card"><h1>$heading</h1><p>$desc</p></div></body>
</html>''');
    await response.close();
  }
}
