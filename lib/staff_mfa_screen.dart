import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'monitoring_hub_screen.dart';
import 'staff_portal/connect_authenticator_dialog.dart';
import 'staff_portal/mfa_token_card.dart';
import 'staff_portal/staff_authenticator_store.dart';
import 'staff_portal/totp_ticker_controller.dart';
import 'staff_portal_client.dart';
import 'theme_controller.dart';
import 'ui/app_design_system.dart';
import 'user_friendly_error.dart';

/// Layar verifikasi MFA (kode Google Authenticator) — tahap kedua login
/// portal staf, dibuka setelah [StaffLoginScreen] berhasil lolos tahap
/// username/password/captcha. Memakai instance [StaffPortalClient] yang sama
/// supaya sesi (cookie) yang sudah terbentuk tetap tersambung.
///
/// Mengomposisikan [TotpTickerController], [TotpQrImporter], [MfaTokenCard],
/// [MfaConnectPromoCard], dan [ConnectAuthenticatorDialog] untuk generator
/// TOTP lokal (RFC 6238), impor kunci via teks/QR, serta Auto-Fill & Auto-Verify.
class StaffMfaScreen extends StatefulWidget {
  final StaffPortalClient client;
  final ThemeController themeController;
  final StaffAuthenticatorStore? authenticatorStore;
  final bool enablePeriodicTimer;

  const StaffMfaScreen({
    super.key,
    required this.client,
    required this.themeController,
    this.authenticatorStore,
    this.enablePeriodicTimer = true,
  });

  @override
  State<StaffMfaScreen> createState() => _StaffMfaScreenState();
}

class _StaffMfaScreenState extends State<StaffMfaScreen> {
  late final StaffAuthenticatorStore _authStore;
  late final TotpTickerController _ticker;
  final _otpController = TextEditingController();

  bool _submitting = false;
  String? _errorText;

  bool _hasSecret = false;
  String _accountLabel = '';
  bool _autoVerifyEnabled = true;
  bool _autoVerifyTriggered = false;

  @override
  void initState() {
    super.initState();
    _authStore = widget.authenticatorStore ?? StaffAuthenticatorStore();
    _ticker = TotpTickerController(
      enablePeriodicTimer: widget.enablePeriodicTimer,
      codeProvider: _authStore.getCurrentCode,
    );
    _loadAuthenticatorState();
    _ticker.start();
  }

  Future<void> _loadAuthenticatorState() async {
    try {
      final hasSecret = await _authStore.hasSecret();
      final autoVerify = await _authStore.isAutoVerifyEnabled();
      final label = await _authStore.getAccountLabel();

      if (!mounted) return;
      setState(() {
        _hasSecret = hasSecret;
        _autoVerifyEnabled = autoVerify;
        _accountLabel = label;
      });

      if (hasSecret) {
        await _ticker.refresh(forceNewCode: true);
        _maybeTriggerAutoVerify();
      } else {
        _ticker.setSecret(null);
      }
    } catch (_) {}
  }

  void _maybeTriggerAutoVerify() {
    final code = _ticker.currentCode;
    if (_hasSecret &&
        _autoVerifyEnabled &&
        !_autoVerifyTriggered &&
        code != null) {
      _autoVerifyTriggered = true;
      _otpController.text = code;
      // Panggil auto-verify pada frame berikutnya setelah widget terpasang sempurna
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_submitting) {
          _verify();
        }
      });
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final otp = _otpController.text.trim();
    if (otp.isEmpty) {
      setState(() => _errorText = 'Kode verifikasi wajib diisi.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      final result = await widget.client.verifyMfa(otp);
      if (!mounted) return;
      if (result.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Berhasil masuk ke Portal Petugas.'),
            duration: Duration(seconds: 2),
          ),
        );
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (_) => MonitoringHubScreen(
              client: widget.client,
              themeController: widget.themeController,
            ),
          ),
          (route) => route.isFirst,
        );
      } else {
        setState(() {
          _errorText = result.errorMessage;
          _otpController.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _errorText = friendlyErrorMessage(
            e,
            fallback: 'Gagal memverifikasi kode. Silakan coba lagi.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showConnectDialog({String? initialKey}) async {
    final success = await showDialog<bool>(
      context: context,
      builder: (ctx) => ConnectAuthenticatorDialog(
        store: _authStore,
        initialKey: initialKey,
        enablePeriodicTimer: widget.enablePeriodicTimer,
      ),
    );

    if (success == true) {
      await _loadAuthenticatorState();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kunci Google Authenticator berhasil dihubungkan.'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _importQrFromImage() async {
    final result = await TotpQrImporter.pickAndDecode();
    if (!mounted || result.cancelled) return;

    if (!result.hasText) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.errorMessage ?? 'Gagal membaca gambar kode QR.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    await _showConnectDialog(initialKey: result.qrText);
  }

  Future<void> _confirmDeleteSecret() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Kunci Authenticator?'),
        content: const Text(
          'Kunci verifikasi 2 langkah akan dihapus dari perangkat ini. '
          'Anda harus memasukkan kode secara manual dari aplikasi Authenticator di kemudian hari.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _authStore.clearSecret();
      await _loadAuthenticatorState();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kunci Authenticator telah dihapus.')),
      );
    }
  }

  void _copyTotpCode() {
    final code = _ticker.currentCode;
    if (code != null) {
      Clipboard.setData(ClipboardData(text: code));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Kode $code disalin ke papan klip.'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _fillTotpCode() {
    final code = _ticker.currentCode;
    if (code != null) {
      _otpController.text = code;
      setState(() => _errorText = null);
    }
  }

  Future<void> _onAutoVerifyChanged(bool val) async {
    await _authStore.setAutoVerifyEnabled(val);
    if (!mounted) return;
    setState(() => _autoVerifyEnabled = val);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Verifikasi 2 Langkah')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ResponsivePageContainer(
            isCompactForm: true,
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_hasSecret)
                  ListenableBuilder(
                    listenable: _ticker,
                    builder: (context, _) => MfaTokenCard(
                      accountLabel: _accountLabel,
                      currentCode: _ticker.currentCode,
                      remainingSeconds: _ticker.remainingSeconds,
                      progressRatio: _ticker.progressRatio,
                      autoVerifyEnabled: _autoVerifyEnabled,
                      onFillCode: _fillTotpCode,
                      onCopyCode: _copyTotpCode,
                      onAutoVerifyChanged: _onAutoVerifyChanged,
                      onEditKey: _showConnectDialog,
                      onImportQr: _importQrFromImage,
                      onDeleteKey: _confirmDeleteSecret,
                    ),
                  )
                else
                  MfaConnectPromoCard(
                    onConnectKey: _showConnectDialog,
                    onImportQr: _importQrFromImage,
                  ),
                const SizedBox(height: 20),
                Text(
                  'Masukkan kode 6 digit yang dihasilkan aplikasi Google Authenticator:',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _otpController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  style: const TextStyle(
                    fontSize: 22,
                    letterSpacing: 4,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    labelText: 'Kode Verifikasi 6 Digit',
                    hintText: '000000',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.pin),
                    suffixIcon: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _otpController,
                      builder: (context, value, _) {
                        if (value.text.isEmpty) return const SizedBox.shrink();
                        return IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: _otpController.clear,
                        );
                      },
                    ),
                  ),
                  onSubmitted: (_) => _submitting ? null : _verify(),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  icon: _submitting
                      ? const SizedBox.shrink()
                      : const Icon(Icons.login_rounded),
                  label: _submitting
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colorScheme.onPrimary,
                          ),
                        )
                      : const Text('Verifikasi & Masuk'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _submitting ? null : _verify,
                ),
                if (_errorText != null) ...[
                  const SizedBox(height: 12),
                  AppAlertBanner(
                    message: _errorText!,
                    tone: AppStatusTone.danger,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
