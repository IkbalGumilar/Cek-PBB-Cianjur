import 'package:material_ui/material_ui.dart';

import 'totp_helper.dart';

/// Kartu status token aktif Google Authenticator dengan hitung mundur 30 detik,
/// tombol isi otomatis / salin kode, menu kelola kunci, dan sakelar Masuk Otomatis.
class MfaTokenCard extends StatelessWidget {
  final String accountLabel;
  final String? currentCode;
  final int remainingSeconds;
  final double progressRatio;
  final bool autoVerifyEnabled;
  final VoidCallback onFillCode;
  final VoidCallback onCopyCode;
  final ValueChanged<bool> onAutoVerifyChanged;
  final VoidCallback onEditKey;
  final VoidCallback onImportQr;
  final VoidCallback onDeleteKey;

  const MfaTokenCard({
    super.key,
    required this.accountLabel,
    required this.currentCode,
    required this.remainingSeconds,
    required this.progressRatio,
    required this.autoVerifyEnabled,
    required this.onFillCode,
    required this.onCopyCode,
    required this.onAutoVerifyChanged,
    required this.onEditKey,
    required this.onImportQr,
    required this.onDeleteKey,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isUrgent = remainingSeconds <= 5;
    final countdownColor = isUrgent ? Colors.red : colorScheme.primary;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      color: colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.verified_user_rounded,
                    color: colorScheme.onPrimaryContainer,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Google Authenticator Terhubung',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      if (accountLabel.isNotEmpty)
                        Text(
                          accountLabel,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded),
                  tooltip: 'Opsi Kunci Authenticator',
                  onSelected: (val) {
                    if (val == 'edit') {
                      onEditKey();
                    } else if (val == 'qr') {
                      onImportQr();
                    } else if (val == 'delete') {
                      onDeleteKey();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit_rounded, size: 18),
                          SizedBox(width: 8),
                          Text('Ganti / Tempel Kunci'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'qr',
                      child: Row(
                        children: [
                          Icon(Icons.qr_code_scanner_rounded, size: 18),
                          SizedBox(width: 8),
                          Text('Ganti via Gambar QR'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: Colors.red,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Hapus Kunci',
                            style: TextStyle(color: Colors.red),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'KODE KEAMANAN AKTIF',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        InkWell(
                          onTap: onFillCode,
                          borderRadius: BorderRadius.circular(6),
                          child: Text(
                            currentCode != null
                                ? TotpHelper.formatCodeWithSpace(currentCode!)
                                : '------',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: progressRatio,
                          strokeWidth: 3.5,
                          backgroundColor: colorScheme.outlineVariant
                              .withValues(alpha: 0.5),
                          color: countdownColor,
                        ),
                        Text(
                          '$remainingSeconds',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: countdownColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              runSpacing: 4,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.input_rounded, size: 18),
                      label: const Text('Isi ke Kolom'),
                      onPressed: onFillCode,
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      tooltip: 'Salin Kode',
                      onPressed: onCopyCode,
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Masuk Otomatis',
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Switch(
                      value: autoVerifyEnabled,
                      onChanged: onAutoVerifyChanged,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu promosi saat kode rahasia Authenticator belum tersimpan di perangkat.
class MfaConnectPromoCard extends StatelessWidget {
  final VoidCallback onConnectKey;
  final VoidCallback onImportQr;

  const MfaConnectPromoCard({
    super.key,
    required this.onConnectKey,
    required this.onImportQr,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      color: colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.lock_clock_rounded,
                    color: colorScheme.onSecondaryContainer,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Hubungkan Google Authenticator',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Simpan kode rahasia atau impor gambar kode QR agar kode 6 digit terisi dan terverifikasi otomatis setiap kali masuk Portal Petugas.',
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: const Text('Tempel Kunci Rahasia'),
                  onPressed: onConnectKey,
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: const Text('Impor Gambar QR'),
                  onPressed: onImportQr,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
