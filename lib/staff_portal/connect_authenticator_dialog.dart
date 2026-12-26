import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../user_friendly_error.dart';
import 'staff_authenticator_store.dart';
import 'totp_helper.dart';
import 'totp_ticker_controller.dart';

/// Dialog untuk memasukkan Kode Rahasia Authenticator, tautan ekspor,
/// atau impor gambar QR dengan pratinjau kode TOTP langsung.
class ConnectAuthenticatorDialog extends StatefulWidget {
  final StaffAuthenticatorStore store;
  final String? initialKey;
  final bool enablePeriodicTimer;

  const ConnectAuthenticatorDialog({
    super.key,
    required this.store,
    this.initialKey,
    this.enablePeriodicTimer = true,
  });

  @override
  State<ConnectAuthenticatorDialog> createState() =>
      _ConnectAuthenticatorDialogState();
}

class _ConnectAuthenticatorDialogState
    extends State<ConnectAuthenticatorDialog> {
  late final TextEditingController _keyController;
  late final TotpTickerController _previewTicker;
  final _labelController = TextEditingController();

  List<TotpAccount> _parsedAccounts = [];
  TotpAccount? _selectedAccount;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _keyController = TextEditingController(text: widget.initialKey);
    _previewTicker = TotpTickerController(
      enablePeriodicTimer: widget.enablePeriodicTimer,
    );
    if (widget.initialKey != null && widget.initialKey!.isNotEmpty) {
      _processInput(widget.initialKey!);
    }
    _previewTicker.start();
  }

  @override
  void dispose() {
    _previewTicker.dispose();
    _keyController.dispose();
    _labelController.dispose();
    super.dispose();
  }

  void _processInput(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      _previewTicker.setSecret(null);
      setState(() {
        _parsedAccounts = [];
        _selectedAccount = null;
        _validationError = null;
      });
      return;
    }

    try {
      final accounts = TotpHelper.parseImportInput(text);
      final first = accounts.first;
      // Validasi generasi kode sebelum memperbarui state.
      TotpHelper.generateTotp(secretBase32: first.secret);
      _previewTicker.setSecret(first.secret);

      setState(() {
        _parsedAccounts = accounts;
        _selectedAccount = first;
        _validationError = null;
        if (_labelController.text.trim().isEmpty) {
          _labelController.text = first.displayName;
        }
      });
    } on FormatException catch (e) {
      _previewTicker.setSecret(null);
      setState(() {
        _parsedAccounts = [];
        _selectedAccount = null;
        _validationError = e.message;
      });
    } catch (e) {
      _previewTicker.setSecret(null);
      setState(() {
        _parsedAccounts = [];
        _selectedAccount = null;
        _validationError = friendlyErrorMessage(
          e,
          fallback: 'Kode rahasia tidak valid. Periksa kembali lalu coba lagi.',
        );
      });
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    if (data?.text != null) {
      final text = data!.text!.trim();
      _keyController.text = text;
      _processInput(text);
    }
  }

  Future<void> _pickQrImage() async {
    final result = await TotpQrImporter.pickAndDecode(
      notFoundMessage:
          'Tidak ditemukan kode QR yang terbaca pada gambar tersebut. '
          'Pastikan gambar jelas dan memuat kode QR Google Authenticator yang utuh.',
    );
    if (!mounted || result.cancelled) return;

    if (!result.hasText) {
      _previewTicker.setSecret(null);
      setState(() {
        _validationError = result.errorMessage;
        _selectedAccount = null;
        _parsedAccounts = [];
      });
      return;
    }

    _keyController.text = result.qrText!;
    _processInput(result.qrText!);
  }

  Future<void> _save() async {
    if (_selectedAccount == null) return;
    final label = _labelController.text.trim();

    await widget.store.saveSecret(
      _selectedAccount!.secret,
      accountName: label.isNotEmpty ? label : _selectedAccount!.name,
      issuer: _selectedAccount!.issuer.isNotEmpty
          ? _selectedAccount!.issuer
          : 'BAPENDA',
    );

    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isValid = _selectedAccount != null;

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.vpn_key_rounded),
          SizedBox(width: 8),
          Expanded(child: Text('Hubungkan Authenticator')),
        ],
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Tempelkan kode rahasia / tautan ekspor Authenticator, atau pilih berkas gambar kode QR:',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _keyController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Kode Rahasia Authenticator',
                  hintText:
                      'Tempel kode kunci atau tautan dari Google Authenticator',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear_rounded),
                    tooltip: 'Hapus Teks',
                    onPressed: _keyController.text.isEmpty
                        ? null
                        : () {
                            _keyController.clear();
                            _processInput('');
                          },
                  ),
                ),
                onChanged: _processInput,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.content_paste_rounded, size: 18),
                      label: const Text('Tempel Teks'),
                      onPressed: _pasteFromClipboard,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.image_search_rounded, size: 18),
                      label: const Text('Pilih Gambar QR'),
                      onPressed: _pickQrImage,
                    ),
                  ),
                ],
              ),
              if (_parsedAccounts.length > 1) ...[
                const SizedBox(height: 12),
                Text(
                  'Ditemukan ${_parsedAccounts.length} akun dalam data ekspor. Pilih akun:',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                DropdownButtonFormField<TotpAccount>(
                  initialValue: _selectedAccount,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  items: _parsedAccounts.map((acc) {
                    return DropdownMenuItem(
                      value: acc,
                      child: Text(acc.displayName),
                    );
                  }).toList(),
                  onChanged: (acc) {
                    if (acc != null) {
                      _previewTicker.setSecret(acc.secret);
                      setState(() {
                        _selectedAccount = acc;
                        _labelController.text = acc.displayName;
                      });
                    }
                  },
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _labelController,
                decoration: const InputDecoration(
                  labelText: 'Label Akun (Opsional)',
                  hintText: 'Misal: BAPENDA (admin)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              if (isValid)
                ListenableBuilder(
                  listenable: _previewTicker,
                  builder: (context, _) {
                    final code = _previewTicker.currentCode;
                    if (code == null) return const SizedBox.shrink();
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer.withValues(
                          alpha: 0.4,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                color: colorScheme.primary,
                                size: 18,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Kunci Valid — Pratinjau Kode:',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            TotpHelper.formatCodeWithSpace(code),
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2,
                              color: colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Pastikan angka ini sesuai dengan yang tampil di aplikasi Google Authenticator Anda saat ini.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                )
              else if (_validationError != null)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: colorScheme.error,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _validationError!,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: isValid ? _save : null,
          child: const Text('Simpan Kunci'),
        ),
      ],
    );
  }
}
