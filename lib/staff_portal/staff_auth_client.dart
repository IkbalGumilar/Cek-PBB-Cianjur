import 'dart:typed_data';

import 'staff_portal_models.dart';
import 'staff_portal_parser.dart';
import 'staff_portal_session.dart';

/// Kontrak gerbang autentikasi & manajemen sesi Portal Petugas (`v-tax.id`).
abstract interface class IStaffAuthGateway {
  /// Cek apakah sesi yang tersimpan (dari login sebelumnya) masih aktif di
  /// server, tanpa perlu username/password/captcha.
  Future<bool> hasActiveSession();

  /// Keluar dari sesi — hubungi link logout asli di server (`logout=1`) lalu
  /// hapus cookie & cache lokal.
  Future<void> logout();

  /// Ambil gambar captcha login.
  Future<Uint8List> fetchLoginCaptcha();

  /// Login tahap 1 (username + password + captcha).
  Future<StaffLoginResult> login({
    required String username,
    required String password,
    required String captchaCode,
  });

  /// Verifikasi kode MFA (OTP 6 digit dari Google Authenticator).
  Future<StaffMfaResult> verifyMfa(String otp);
}

/// Implementasi [IStaffAuthGateway] berbasis [StaffPortalSession].
class StaffAuthClient implements IStaffAuthGateway {
  final StaffPortalSession _session;

  StaffAuthClient(this._session);

  @override
  Future<bool> hasActiveSession() async {
    await _session.ensureCookieManager();
    try {
      final jar = _session.resolveCookieJar();
      final cookies = await jar.loadForRequest(
        Uri.parse('${StaffPortalSession.baseUrl}/main.php'),
      );
      final hasSessionCookie = cookies.any(
        (c) => c.name == 'centraldata' || c.name == 'PHPSESSID',
      );
      if (!hasSessionCookie) {
        return false;
      }

      final response = await _session.getPlain('/main.php');
      var html = response.data ?? '';
      if (html.isEmpty && response.statusCode == 302) {
        html = await _session.followAndRead(response);
      }
      return html.contains('user-menu') && html.contains('logout');
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> logout() async {
    await _session.ensureCookieManager();
    try {
      await _session.getPlain(
        '/main.php',
        queryParameters: {'param': 'bG9nb3V0PTE='},
      );
    } catch (_) {
      // Best-effort — tetap lanjut bersihkan sesi lokal walau request gagal.
    }
    await _session.clearSession();
  }

  @override
  Future<Uint8List> fetchLoginCaptcha() async {
    await _session.getPlain('/main.php');
    return _session.getBytes('/captcha2.php');
  }

  @override
  Future<StaffLoginResult> login({
    required String username,
    required String password,
    required String captchaCode,
  }) async {
    final response = await _session.postForm(
      '/plogin.php',
      data: {
        'login': '1',
        'mac': '',
        'usr': username,
        'pwd': password,
        'cImage': captchaCode,
      },
    );

    final location = response.headers.value('location') ?? '';
    if (response.statusCode == 302 && location.contains('mfa.php')) {
      return const StaffLoginResult(needsMfa: true);
    }

    final page = await _session.followAndRead(response);
    return StaffLoginResult(
      needsMfa: false,
      errorMessage:
          StaffPortalParser.extractErrorMessage(page) ??
          'Login gagal — periksa username, password, dan kode verifikasi.',
    );
  }

  @override
  Future<StaffMfaResult> verifyMfa(String otp) async {
    final response = await _session.postForm(
      '/mfa.php',
      data: {'otp': otp, 'verify': 'Verifikasi'},
    );

    final location = response.headers.value('location');
    if (response.statusCode == 302 &&
        (location == null || !location.contains('mfa.php'))) {
      return const StaffMfaResult(success: true);
    }

    final page = await _session.followAndRead(response);
    return StaffMfaResult(
      success: false,
      errorMessage:
          StaffPortalParser.extractErrorMessage(page) ??
          'Kode verifikasi salah atau sudah kedaluwarsa.',
    );
  }
}
