import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_security_service.dart';
import '../user_friendly_error.dart';

/// Kontrak polimorfik (Strategy) untuk tiap metode kunci keamanan aplikasi
/// ([AppLockType.device], [AppLockType.pin], [AppLockType.password]).
abstract interface class LockCredentialStrategy {
  AppLockType get type;

  /// Label tampilan metode kunci sesuai platform saat ini.
  String get label;

  /// Apakah opsi metode ini ditampilkan di dialog pemilih pada platform aktif.
  bool get isVisibleOnCurrentPlatform;

  /// Apakah metode ini memiliki kredensial khusus yang dapat diatur/diubah.
  bool get supportsReconfigure;

  /// Ikon untuk baris pengaturan ulang kredensial (PIN/Sandi).
  IconData? get reconfigureIcon;

  /// Teks baris pengaturan/pengubahan kredensial berdasarkan status [isConfigured].
  String reconfigureLabel({required bool isConfigured});

  /// Apakah opsi metode dapat dipilih pada perangkat saat ini.
  bool isAvailable({required bool biometricSupported});

  /// Deskripsi subjudul opsi metode di dialog pemilih.
  String optionSubtitle({required bool biometricSupported});

  /// Memeriksa apakah kredensial untuk metode ini sudah tersimpan/siap pakai.
  Future<bool> isConfigured(AppSecurityService service);

  /// Menjalankan dialog/alur pembuatan atau pembaruan kredensial.
  Future<bool> configure(BuildContext context, AppSecurityService service);

  /// Mengaktifkan kunci menggunakan strategi ini. Mengembalikan [AppLockType]
  /// efektif yang berhasil diaktifkan (dapat beralih fallback ke PIN jika
  /// biometrik tidak didukung), atau `null` bila dibatalkan/gagal.
  Future<AppLockType?> activate(
    BuildContext context,
    AppSecurityService service, {
    required bool biometricSupported,
  });

  /// Menyiapkan/memverifikasi kredensial saat pengguna mengganti metode kunci.
  Future<bool> prepareForSwitch(
    BuildContext context,
    AppSecurityService service,
  );

  /// Memverifikasi kredensial saat ini (misalnya sebelum mematikan kunci).
  Future<bool> verify(BuildContext context, AppSecurityService service);
}

/// Kelas dasar Template Method untuk strategi kredensial berbasis teks
/// (PIN 6 Angka dan Kata Sandi) guna menyatukan dialog pembuatan serta dialog
/// verifikasi kredensial.
abstract class TextCredentialLockStrategy implements LockCredentialStrategy {
  const TextCredentialLockStrategy();

  @override
  bool get isVisibleOnCurrentPlatform => true;

  @override
  bool get supportsReconfigure => true;

  @override
  bool isAvailable({required bool biometricSupported}) => true;

  String get verifyDialogTitle;
  String get verifyFieldLabel;
  String get verifyMismatchError;

  String get setupDialogTitle;
  String get setupPrimaryLabel;
  String get setupConfirmLabel;
  String get setupSaveButtonLabel;
  String get setupSuccessMessage;
  String get setupErrorPrefix;
  String get confirmMismatchError;

  TextInputType get keyboardType;
  int? get maxLength;
  List<TextInputFormatter>? get inputFormatters;

  /// Memvalidasi kredensial baru; kembalikan pesan galat jika tidak valid.
  String? validateNewCredential(String value);

  Future<void> saveCredential(AppSecurityService service, String value);

  Future<bool> verifyCredential(AppSecurityService service, String value);

  @override
  Future<bool> configure(
    BuildContext context,
    AppSecurityService service,
  ) async {
    final firstController = TextEditingController();
    final confirmController = TextEditingController();
    String? errorText;
    bool isSubmitting = false;

    bool? result;
    try {
      result = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: Text(setupDialogTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: firstController,
                  obscureText: true,
                  enabled: !isSubmitting,
                  keyboardType: keyboardType,
                  maxLength: maxLength,
                  inputFormatters: inputFormatters,
                  decoration: InputDecoration(
                    labelText: setupPrimaryLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmController,
                  obscureText: true,
                  enabled: !isSubmitting,
                  keyboardType: keyboardType,
                  maxLength: maxLength,
                  inputFormatters: inputFormatters,
                  decoration: InputDecoration(
                    labelText: setupConfirmLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorText!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting
                    ? null
                    : () => Navigator.of(ctx).pop(false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        final p1 = firstController.text.trim();
                        final p2 = confirmController.text.trim();
                        final validationError = validateNewCredential(p1);
                        if (validationError != null) {
                          setDialogState(() => errorText = validationError);
                          return;
                        }
                        if (p1 != p2) {
                          setDialogState(
                            () => errorText = confirmMismatchError,
                          );
                          return;
                        }
                        setDialogState(() {
                          isSubmitting = true;
                          errorText = null;
                        });
                        try {
                          await saveCredential(service, p1);
                          if (ctx.mounted) Navigator.of(ctx).pop(true);
                        } catch (e) {
                          if (!ctx.mounted) return;
                          setDialogState(() {
                            isSubmitting = false;
                            errorText =
                                '$setupErrorPrefix: ${friendlyErrorMessage(e)}';
                          });
                        }
                      },
                child: isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(setupSaveButtonLabel),
              ),
            ],
          ),
        ),
      );
    } finally {
      firstController.dispose();
      confirmController.dispose();
    }

    if (result == true && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(setupSuccessMessage)));
      return true;
    }
    return false;
  }

  @override
  Future<AppLockType?> activate(
    BuildContext context,
    AppSecurityService service, {
    required bool biometricSupported,
  }) async {
    if (!await isConfigured(service)) {
      if (!context.mounted) return null;
      final configured = await configure(context, service);
      if (!configured) return null;
    }
    return type;
  }

  @override
  Future<bool> prepareForSwitch(
    BuildContext context,
    AppSecurityService service,
  ) async {
    if (await isConfigured(service)) return true;
    if (!context.mounted) return false;
    return configure(context, service);
  }

  @override
  Future<bool> verify(BuildContext context, AppSecurityService service) async {
    final controller = TextEditingController();
    String? errorText;
    bool isSubmitting = false;

    bool? ok;
    try {
      ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: Text(verifyDialogTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: controller,
                  obscureText: true,
                  autofocus: true,
                  enabled: !isSubmitting,
                  keyboardType: keyboardType,
                  maxLength: maxLength,
                  inputFormatters: inputFormatters,
                  decoration: InputDecoration(
                    labelText: verifyFieldLabel,
                    border: const OutlineInputBorder(),
                    errorText: errorText,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting
                    ? null
                    : () => Navigator.of(ctx).pop(false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        final val = controller.text.trim();
                        setDialogState(() {
                          isSubmitting = true;
                          errorText = null;
                        });
                        try {
                          final valid = await verifyCredential(service, val);
                          if (!ctx.mounted) return;
                          if (valid) {
                            Navigator.of(ctx).pop(true);
                          } else {
                            setDialogState(() {
                              isSubmitting = false;
                              errorText = verifyMismatchError;
                            });
                          }
                        } catch (e) {
                          if (!ctx.mounted) return;
                          setDialogState(() {
                            isSubmitting = false;
                            errorText =
                                'Gagal memverifikasi: ${friendlyErrorMessage(e)}';
                          });
                        }
                      },
                child: isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Konfirmasi'),
              ),
            ],
          ),
        ),
      );
    } finally {
      controller.dispose();
    }
    return ok == true;
  }
}

/// Strategi kredensial PIN 6 Angka.
class PinLockStrategy extends TextCredentialLockStrategy {
  const PinLockStrategy();

  @override
  AppLockType get type => AppLockType.pin;

  @override
  String get label => 'PIN 6 Angka';

  @override
  IconData get reconfigureIcon => Icons.dialpad;

  @override
  String reconfigureLabel({required bool isConfigured}) =>
      isConfigured ? 'Ubah PIN 6 Angka' : 'Atur PIN 6 Angka';

  @override
  String optionSubtitle({required bool biometricSupported}) =>
      'Buka cepat dengan 6 angka pilihan Anda';

  @override
  String get verifyDialogTitle => 'Masukkan PIN Saat Ini';

  @override
  String get verifyFieldLabel => 'PIN 6 Angka';

  @override
  String get verifyMismatchError => 'PIN tidak sesuai.';

  @override
  String get setupDialogTitle => 'Buat PIN 6 Angka';

  @override
  String get setupPrimaryLabel => 'Masukkan 6 angka PIN baru';

  @override
  String get setupConfirmLabel => 'Ketik ulang 6 angka PIN';

  @override
  String get setupSaveButtonLabel => 'Simpan PIN';

  @override
  String get setupSuccessMessage => 'PIN 6 angka berhasil disimpan.';

  @override
  String get setupErrorPrefix => 'Gagal menyimpan PIN';

  @override
  String get confirmMismatchError => 'Konfirmasi PIN tidak cocok.';

  @override
  TextInputType get keyboardType => TextInputType.number;

  @override
  int get maxLength => 6;

  @override
  List<TextInputFormatter> get inputFormatters => [
    FilteringTextInputFormatter.digitsOnly,
  ];

  @override
  String? validateNewCredential(String value) =>
      RegExp(r'^\d{6}$').hasMatch(value)
      ? null
      : 'PIN harus terdiri dari tepat 6 angka.';

  @override
  Future<bool> isConfigured(AppSecurityService service) =>
      service.hasCustomPin();

  @override
  Future<void> saveCredential(AppSecurityService service, String value) =>
      service.setCustomPin(value);

  @override
  Future<bool> verifyCredential(AppSecurityService service, String value) =>
      service.verifyCustomPin(value);
}

/// Strategi kredensial Kata Sandi teks bebas (minimal 4 karakter).
class PasswordLockStrategy extends TextCredentialLockStrategy {
  const PasswordLockStrategy();

  @override
  AppLockType get type => AppLockType.password;

  @override
  String get label => 'Kata Sandi';

  @override
  IconData get reconfigureIcon => Icons.password_outlined;

  @override
  String reconfigureLabel({required bool isConfigured}) =>
      isConfigured ? 'Ubah Kata Sandi' : 'Atur Kata Sandi';

  @override
  String optionSubtitle({required bool biometricSupported}) =>
      'Gunakan kombinasi huruf dan angka';

  @override
  String get verifyDialogTitle => 'Masukkan Kata Sandi';

  @override
  String get verifyFieldLabel => 'Kata Sandi';

  @override
  String get verifyMismatchError => 'Kata sandi salah.';

  @override
  String get setupDialogTitle => 'Buat Kata Sandi Kunci';

  @override
  String get setupPrimaryLabel => 'Kata sandi baru (minimal 4 karakter)';

  @override
  String get setupConfirmLabel => 'Ketik ulang kata sandi';

  @override
  String get setupSaveButtonLabel => 'Simpan Sandi';

  @override
  String get setupSuccessMessage => 'Kata sandi berhasil disimpan.';

  @override
  String get setupErrorPrefix => 'Gagal menyimpan kata sandi';

  @override
  String get confirmMismatchError => 'Konfirmasi kata sandi tidak cocok.';

  @override
  TextInputType get keyboardType => TextInputType.text;

  @override
  int? get maxLength => null;

  @override
  List<TextInputFormatter>? get inputFormatters => null;

  @override
  String? validateNewCredential(String value) =>
      value.length >= 4 ? null : 'Kata sandi minimal 4 karakter.';

  @override
  Future<bool> isConfigured(AppSecurityService service) =>
      service.hasCustomPassword();

  @override
  Future<void> saveCredential(AppSecurityService service, String value) =>
      service.setCustomPassword(value);

  @override
  Future<bool> verifyCredential(AppSecurityService service, String value) =>
      service.verifyCustomPassword(value);
}

/// Strategi autentikasi biometrik / kunci perangkat bawaan (Sidik Jari,
/// Pengenalan Wajah, atau Windows Hello).
class DeviceBiometricLockStrategy implements LockCredentialStrategy {
  const DeviceBiometricLockStrategy();

  @override
  AppLockType get type => AppLockType.device;

  @override
  String get label => Platform.isWindows
      ? 'Windows Hello / Kunci Perangkat'
      : 'Sidik Jari / Kunci Perangkat';

  @override
  bool get isVisibleOnCurrentPlatform => !Platform.isLinux;

  @override
  bool get supportsReconfigure => false;

  @override
  IconData? get reconfigureIcon => null;

  @override
  String reconfigureLabel({required bool isConfigured}) => '';

  @override
  bool isAvailable({required bool biometricSupported}) =>
      !Platform.isLinux && biometricSupported;

  @override
  String optionSubtitle({required bool biometricSupported}) {
    if (!biometricSupported) return 'Tidak tersedia di perangkat ini';
    return Platform.isWindows
        ? 'Gunakan Windows Hello atau kunci layar perangkat'
        : 'Gunakan sidik jari, wajah, atau kunci bawaan perangkat';
  }

  @override
  Future<bool> isConfigured(AppSecurityService service) =>
      service.isDeviceSupported();

  @override
  Future<bool> configure(BuildContext context, AppSecurityService service) =>
      prepareForSwitch(context, service);

  @override
  Future<AppLockType?> activate(
    BuildContext context,
    AppSecurityService service, {
    required bool biometricSupported,
  }) async {
    if (Platform.isLinux || !biometricSupported) {
      if (!context.mounted) return null;
      const pinStrategy = PinLockStrategy();
      final configured = await pinStrategy.configure(context, service);
      return configured ? AppLockType.pin : null;
    }

    final ok = await service.authenticateWithDevice(
      reason: Platform.isWindows
          ? 'Konfirmasi Windows Hello atau kunci perangkat untuk mengaktifkan Kunci Aplikasi'
          : 'Konfirmasi kunci perangkat untuk mengaktifkan Kunci Aplikasi',
    );
    if (!context.mounted) return null;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Gagal verifikasi kunci perangkat. Gunakan PIN 6 Angka sebagai gantinya.',
          ),
        ),
      );
      return null;
    }
    return AppLockType.device;
  }

  @override
  Future<bool> prepareForSwitch(
    BuildContext context,
    AppSecurityService service,
  ) {
    return service.authenticateWithDevice(
      reason: Platform.isWindows
          ? 'Verifikasi Windows Hello atau kunci perangkat'
          : 'Verifikasi sidik jari atau kunci perangkat',
    );
  }

  @override
  Future<bool> verify(BuildContext context, AppSecurityService service) {
    return service.authenticateWithDevice(
      reason: 'Verifikasi identitas untuk mematikan Kunci Aplikasi',
    );
  }
}

/// Registri & pemetaan terpusat dari [AppLockType] ke implementasi
/// [LockCredentialStrategy].
abstract final class LockCredentialStrategyRegistry {
  static const List<LockCredentialStrategy> all = [
    DeviceBiometricLockStrategy(),
    PinLockStrategy(),
    PasswordLockStrategy(),
  ];

  static LockCredentialStrategy forType(AppLockType type) => switch (type) {
    AppLockType.device => const DeviceBiometricLockStrategy(),
    AppLockType.pin => const PinLockStrategy(),
    AppLockType.password => const PasswordLockStrategy(),
  };
}
