import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../user_friendly_error.dart';
import 'totp_helper.dart';

/// Pengendali timer 1 detik dan penyegaran kode TOTP terpusat untuk layar MFA
/// maupun dialog pratinjau kunci Authenticator.
///
/// Mendukung dua sumber kode:
/// - [codeProvider]: pembacaan asinkron dari penyimpanan aman ([StaffAuthenticatorStore])
/// - [setSecret]: generasi sinkron dari kunci Base32 sementara (untuk pratinjau)
class TotpTickerController extends ChangeNotifier {
  final bool enablePeriodicTimer;
  final Future<String?> Function()? codeProvider;

  Timer? _timer;
  String? _secret;
  String? _currentCode;
  int _remainingSeconds = 30;
  double _progressRatio = 1.0;
  bool _disposed = false;

  TotpTickerController({
    this.enablePeriodicTimer = true,
    this.codeProvider,
    String? initialSecret,
  }) {
    if (initialSecret != null && initialSecret.isNotEmpty) {
      _secret = initialSecret;
      _computeFromSecret();
    }
  }

  String? get currentCode => _currentCode;
  int get remainingSeconds => _remainingSeconds;
  double get progressRatio => _progressRatio;
  bool get isUrgent => _remainingSeconds <= 5;

  /// Mulai timer periodik 1 detik (tidak berjalan bila [enablePeriodicTimer] false).
  void start() {
    _timer?.cancel();
    if (!enablePeriodicTimer || _disposed) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed) return;
      refresh();
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Setel atau bersihkan kunci Base32 langsung (mode pratinjau/dialog).
  void setSecret(String? secret) {
    _secret = (secret == null || secret.trim().isEmpty) ? null : secret.trim();
    _computeFromSecret();
    if (!_disposed) notifyListeners();
  }

  void _computeFromSecret() {
    _remainingSeconds = TotpHelper.getRemainingSeconds();
    _progressRatio = TotpHelper.getProgressRatio();
    if (_secret == null) {
      _currentCode = null;
      return;
    }
    try {
      _currentCode = TotpHelper.generateTotp(secretBase32: _secret!);
    } catch (_) {
      _currentCode = null;
    }
  }

  /// Perbarui hitung mundur 30 detik dan regenerasi kode TOTP bila perlu.
  Future<void> refresh({bool forceNewCode = false}) async {
    if (_disposed) return;
    final rem = TotpHelper.getRemainingSeconds();
    final ratio = TotpHelper.getProgressRatio();

    String? code = _currentCode;
    final shouldRegenerate = forceNewCode || _currentCode == null || rem == 30;

    if (_secret != null) {
      if (shouldRegenerate) {
        try {
          code = TotpHelper.generateTotp(secretBase32: _secret!);
        } catch (_) {
          code = null;
        }
      }
    } else if (codeProvider != null && shouldRegenerate) {
      code = await codeProvider!();
    }

    if (_disposed) return;
    _remainingSeconds = rem;
    _progressRatio = ratio;
    _currentCode = code;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}

/// Hasil pemilihan & pembacaan berkas gambar QR Code Authenticator.
class TotpQrImportResult {
  final String? qrText;
  final String? errorMessage;
  final bool cancelled;

  const TotpQrImportResult.success(String text)
    : qrText = text,
      errorMessage = null,
      cancelled = false;

  const TotpQrImportResult.cancelled()
    : qrText = null,
      errorMessage = null,
      cancelled = true;

  const TotpQrImportResult.error(String message)
    : qrText = null,
      errorMessage = message,
      cancelled = false;

  bool get hasText => qrText != null && qrText!.isNotEmpty;
}

/// Utilitas bersama untuk memilih berkas gambar QR Code dan mendekode teks
/// TOTP-nya — dipakai bersama oleh [StaffMfaScreen] dan [ConnectAuthenticatorDialog].
class TotpQrImporter {
  const TotpQrImporter._();

  static Future<TotpQrImportResult> pickAndDecode({
    String notFoundMessage =
        'Tidak ditemukan kode QR yang terbaca pada berkas gambar. '
        'Pastikan gambar memuat kode QR Google Authenticator yang jelas dan utuh.',
    String fallbackErrorMessage = 'Gagal membaca gambar kode QR.',
  }) async {
    try {
      final res = await FilePicker.pickFiles(type: FileType.image);
      if (res.isEmpty || res.first.path == null) {
        return const TotpQrImportResult.cancelled();
      }
      final bytes = await File(res.first.path!).readAsBytes();
      if (bytes.isEmpty) {
        return const TotpQrImportResult.cancelled();
      }

      final qrText = TotpHelper.decodeQrFromImageBytes(bytes);
      if (qrText == null || qrText.trim().isEmpty) {
        return TotpQrImportResult.error(notFoundMessage);
      }
      return TotpQrImportResult.success(qrText);
    } catch (e) {
      return TotpQrImportResult.error(
        friendlyErrorMessage(e, fallback: fallbackErrorMessage),
      );
    }
  }
}
