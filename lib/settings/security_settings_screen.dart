import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_security_service.dart';
import '../backup_password_store.dart';
import '../blok_backup_scheduler.dart';
import '../user_friendly_error.dart';
import 'lock_credential_strategy.dart';
import 'settings_components.dart';

/// Halaman terpisah untuk pengaturan Keamanan Aplikasi.
class SecuritySettingsScreen extends StatelessWidget {
  const SecuritySettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SettingsPageScaffold(
      title: 'Keamanan Aplikasi',
      children: [SecuritySettingsSection()],
    );
  }
}

/// Widget terpisah untuk pengaturan Keamanan Aplikasi.
class SecuritySettingsSection extends StatefulWidget {
  const SecuritySettingsSection({super.key});

  static String methodLabel(AppLockType method) =>
      LockCredentialStrategyRegistry.forType(method).label;

  @override
  State<SecuritySettingsSection> createState() =>
      _SecuritySettingsSectionState();
}

class _SecuritySettingsSectionState extends State<SecuritySettingsSection> {
  bool _enabled = false;
  AppLockType _method = Platform.isLinux ? AppLockType.pin : AppLockType.device;
  int _timeoutSeconds = 0;
  bool _biometricSupported = false;
  bool _isActiveCredentialConfigured = false;
  bool _hasBackupPassword = false;
  String _googleAccount = '';

  LockCredentialStrategy get _activeStrategy =>
      LockCredentialStrategyRegistry.forType(_method);

  @override
  void initState() {
    super.initState();
    _loadSecuritySettings();
  }

  Future<void> _loadSecuritySettings() async {
    final service = AppSecurityService.instance;
    final enabled = await service.isLockEnabled();
    final rawMethod = await service.getLockType();
    final effectiveMethod = (Platform.isLinux && rawMethod == AppLockType.device)
        ? AppLockType.pin
        : rawMethod;
    final timeout = await service.getTimeoutSeconds();
    final bioSupported = await service.isDeviceSupported();
    final activeStrategy = LockCredentialStrategyRegistry.forType(
      effectiveMethod,
    );
    final isConfigured = await activeStrategy.isConfigured(service);
    final hasBackupPass = await BackupPasswordStore.instance.hasPassword();
    final googleAcc = await BlokBackupScheduler.instance.getGoogleAccount();

    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _method = effectiveMethod;
      _timeoutSeconds = timeout;
      _biometricSupported = bioSupported;
      _isActiveCredentialConfigured = isConfigured;
      _hasBackupPassword = hasBackupPass;
      _googleAccount = googleAcc;
    });
  }

  static String methodLabel(AppLockType method) =>
      SecuritySettingsSection.methodLabel(method);

  static String timeoutLabel(int seconds) => switch (seconds) {
    0 => 'Langsung saat keluar aplikasi',
    30 => 'Setelah 30 detik',
    60 => 'Setelah 1 menit',
    300 => 'Setelah 5 menit',
    900 => 'Setelah 15 menit',
    1800 => 'Setelah 30 menit',
    _ => 'Langsung saat keluar aplikasi',
  };

  Future<void> _toggleLock(bool enable) async {
    final service = AppSecurityService.instance;
    if (!enable) {
      final verified = await _activeStrategy.verify(context, service);
      if (!verified || !mounted) return;
      await service.setLockEnabled(false);
      await _loadSecuritySettings();
      return;
    }

    final effectiveType = await _activeStrategy.activate(
      context,
      service,
      biometricSupported: _biometricSupported,
    );
    if (effectiveType == null || !mounted) return;
    await service.setLockType(effectiveType);
    await service.setLockEnabled(true);
    service.unlock();
    await _loadSecuritySettings();
  }

  Future<void> _showMethodDialog() async {
    final visibleStrategies = LockCredentialStrategyRegistry.all
        .where((strategy) => strategy.isVisibleOnCurrentPlatform)
        .toList();

    final chosen = await showSettingsRadioDialog<AppLockType>(
      context,
      title: 'Pilih Cara Buka Kunci',
      groupValue: _method,
      options: visibleStrategies
          .map(
            (strategy) => SettingsRadioOption<AppLockType>(
              value: strategy.type,
              title: strategy.label,
              subtitle: strategy.optionSubtitle(
                biometricSupported: _biometricSupported,
              ),
              enabled: strategy.isAvailable(
                biometricSupported: _biometricSupported,
              ),
            ),
          )
          .toList(),
    );

    if (chosen == null || chosen == _method || !mounted) return;

    final service = AppSecurityService.instance;
    final targetStrategy = LockCredentialStrategyRegistry.forType(chosen);
    final ready = await targetStrategy.prepareForSwitch(context, service);
    if (!ready || !mounted) return;

    await service.setLockType(chosen);
    service.unlock();
    await _loadSecuritySettings();
  }

  Future<void> _reconfigureActiveCredential() async {
    final configured = await _activeStrategy.configure(
      context,
      AppSecurityService.instance,
    );
    if (configured && mounted) {
      await _loadSecuritySettings();
    }
  }

  Future<void> _showTimeoutDialog() async {
    const options = [0, 30, 60, 300];
    final chosen = await showSettingsRadioDialog<int>(
      context,
      title: 'Waktu Kunci Otomatis',
      groupValue: _timeoutSeconds,
      options: options
          .map(
            (sec) => SettingsRadioOption<int>(
              value: sec,
              title: timeoutLabel(sec),
            ),
          )
          .toList(),
    );

    if (chosen != null && chosen != _timeoutSeconds) {
      await AppSecurityService.instance.setTimeoutSeconds(chosen);
      if (mounted) setState(() => _timeoutSeconds = chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasGoogleAccount = _googleAccount.isNotEmpty;
    final strategy = _activeStrategy;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SettingsSectionHeader(
                icon: Icons.lock_outline,
                title: 'Keamanan Aplikasi',
                description:
                    'Lindungi data pajak warga di perangkat Anda agar tidak dibuka orang lain.',
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(
                  _enabled ? Icons.lock_outlined : Icons.lock_open_outlined,
                  color: _enabled ? Colors.green : null,
                ),
                title: const Text('Kunci Pengaman Aplikasi'),
                subtitle: Text(
                  _enabled
                      ? 'Aktif • Menggunakan ${methodLabel(_method)}'
                      : 'Nonaktif • Aplikasi dapat langsung dibuka',
                ),
                value: _enabled,
                onChanged: _toggleLock,
              ),
            ],
          ),
        ),
        if (_enabled) ...[
          const SizedBox(height: 14),
          SettingsSectionCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Platform.isLinux
                        ? Icons.pin_outlined
                        : (Platform.isWindows
                              ? Icons.verified_user_outlined
                              : Icons.fingerprint),
                  ),
                  title: const Text('Cara Buka Kunci'),
                  subtitle: Text(strategy.label),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _showMethodDialog,
                ),
                if (strategy.supportsReconfigure) ...[
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(strategy.reconfigureIcon),
                    title: Text(
                      strategy.reconfigureLabel(
                        isConfigured: _isActiveCredentialConfigured,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _reconfigureActiveCredential,
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Waktu Kunci Otomatis'),
                  subtitle: Text(timeoutLabel(_timeoutSeconds)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _showTimeoutDialog,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        SettingsSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SettingsSectionHeader(
                icon: Icons.enhanced_encryption_outlined,
                title: 'Keamanan & Pemulihan Cadangan (.dkhp)',
                description: hasGoogleAccount
                    ? 'Setiap berkas cadangan (.dkhp) dilindungi enkripsi secara otomatis. Karena Akun Google ($_googleAccount) sedang terhubung, cadangan dari menu Pencadangan Data diamankan dengan kunci cadangan Akun Google agar dapat langsung dipulihkan saat Anda berganti perangkat. Kata Sandi Cadangan kustom atau Kunci Pemulihan di bawah digunakan untuk ekspor paket lokal dan cadangan tanpa Akun Google.'
                    : 'Setiap berkas cadangan (.dkhp) dilindungi enkripsi secara otomatis menggunakan Kata Sandi Cadangan kustom Anda (jika diatur) atau Kunci Pemulihan perangkat ini. Anda juga dapat menghubungkan Akun Google di menu Pencadangan Data agar kunci cadangan tersinkron otomatis antarperangkat.',
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.vpn_key_outlined),
                title: Text(
                  _hasBackupPassword
                      ? 'Ubah Kata Sandi Cadangan (.dkhp)'
                      : 'Atur Kata Sandi Cadangan (.dkhp)',
                ),
                subtitle: Text(
                  _hasBackupPassword
                      ? 'Aktif • Ekspor lokal & cadangan non-Google hanya dapat dibuka dengan kata sandi ini'
                      : (hasGoogleAccount
                            ? 'Tidak diatur • Cadangan Google memakai kunci Akun Google; ekspor lokal memakai Kunci Pemulihan'
                            : 'Tidak diatur • Cadangan baru diamankan dengan Kunci Pemulihan perangkat ini'),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _showBackupPasswordSetupDialog,
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.key_rounded),
                title: const Text('Lihat Kunci Pemulihan'),
                subtitle: Text(
                  _hasBackupPassword
                      ? 'Hanya untuk membuka cadangan lama yang dibuat tanpa kata sandi kustom'
                      : 'Simpan di tempat aman untuk membuka cadangan perangkat ini di perangkat lain',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _showRecoveryKeyDialog,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showRecoveryKeyDialog() async {
    String recoveryKey;
    try {
      recoveryKey = await BackupPasswordStore.instance.ensureRecoveryKey();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gagal mengakses Kunci Pemulihan dari penyimpanan aman perangkat: ${friendlyErrorMessage(e)}',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.key_rounded, size: 36),
        title: const Text('Kunci Pemulihan Cadangan'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Simpan Kunci Pemulihan ini di tempat aman. Kunci ini dipakai untuk membuka berkas cadangan (.dkhp) lokal yang dibuat tanpa Kata Sandi Kustom saat dipulihkan di perangkat lain. Jika kunci ini hilang, berkas tersebut tidak dapat dibuka. (Catatan: Berkas yang dibuat dengan Kata Sandi Kustom hanya dapat dibuka dengan kata sandi tersebut, dan cadangan saat Akun Google terhubung terbuka otomatis dengan Akun Google yang sama.)',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            SelectableText(
              recoveryKey,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: recoveryKey));
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Kunci Pemulihan disalin ke papan klip.'),
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Salin Kunci'),
          ),
        ],
      ),
    );
  }

  Future<void> _showBackupPasswordSetupDialog() async {
    final controller = TextEditingController();
    var obscure = true;
    String? errorText;
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: const Text('Kata Sandi Cadangan (.dkhp)'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Masukkan kata sandi minimal 8 karakter untuk mengamankan berkas cadangan .dkhp Anda:',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  obscureText: obscure,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Kata Sandi Cadangan (min. 8 karakter)',
                    errorText: errorText,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscure ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: () =>
                          setDialogState(() => obscure = !obscure),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              if (_hasBackupPassword)
                TextButton(
                  onPressed: () async {
                    await BackupPasswordStore.instance.clear();
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
                  child: const Text('Gunakan Kunci Pemulihan'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () async {
                  final text = controller.text.trim();
                  if (text.length < 8) {
                    setDialogState(() => errorText = 'Minimal 8 karakter.');
                    return;
                  }
                  await BackupPasswordStore.instance.save(text);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                },
                child: const Text('Simpan'),
              ),
            ],
          ),
        ),
      );
      if (saved == true && mounted) {
        await _loadSecuritySettings();
      }
    } finally {
      controller.dispose();
    }
  }
}
