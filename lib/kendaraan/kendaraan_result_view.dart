import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../currency_format.dart';
import '../ui/app_design_system.dart';
import 'kendaraan_client.dart';

/// Tampilan hasil pemeriksaan Pajak Kendaraan Bermotor (Sambara Bapenda Jabar).
class KendaraanResultView extends StatelessWidget {
  final KendaraanInfo result;
  final Key? titleKey;
  final String plateColorCode;

  const KendaraanResultView({
    super.key,
    required this.result,
    this.titleKey,
    this.plateColorCode = '1',
  });

  void _copySummary(BuildContext context) {
    final buf = StringBuffer()
      ..writeln('INFO PAJAK KENDARAAN BERMOTOR (JABAR)')
      ..writeln('Nomor Polisi : ${result.nomorPolisi}')
      ..writeln(
        'Kendaraan    : ${result.merk} ${result.model} (${result.tahunBuatan})',
      )
      ..writeln('Wilayah      : ${result.wilayah}')
      ..writeln('Jatuh Tempo  : ${result.tanggalPajak}')
      ..writeln('Akhir STNK   : ${result.tanggalStnk}')
      ..writeln('Total Biaya  : ${formatRupiah(result.total)}');
    Clipboard.setData(ClipboardData(text: buf.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Ringkasan pajak kendaraan disalin ke papan klip.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isRed = plateColorCode == '2';
    final isYellow = plateColorCode == '3';
    final plateBg = isRed
        ? const Color(0xFFB71C1C)
        : isYellow
        ? const Color(0xFFF59E0B)
        : const Color(0xFF111827);
    final plateFg = isYellow ? const Color(0xFF111827) : Colors.white;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Hero Summary Banner Kendaraan + Count-Up Estimasi Total Pajak
        AppAnimatedReveal(
          duration: const Duration(milliseconds: 220),
          child: Card(
            elevation: 0,
            color: scheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: scheme.primary.withValues(alpha: 0.35)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          key: titleKey,
                          'Detail Kendaraan Anda',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton.filledTonal(
                        onPressed: () => _copySummary(context),
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        tooltip: 'Salin Ringkasan Pajak',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: plateBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: plateFg.withValues(alpha: 0.7),
                                width: 1.4,
                              ),
                            ),
                            child: Text(
                              result.nomorPolisi,
                              style: TextStyle(
                                color: plateFg,
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${result.merk} ${result.model}'.trim(),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${result.jenis} • Tahun ${result.tahunBuatan} • ${result.wilayah}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: scheme.primary.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TOTAL ESTIMASI PAJAK',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            TweenAnimationBuilder<double>(
                              tween: Tween<double>(
                                begin: 0,
                                end: result.total.toDouble(),
                              ),
                              duration: const Duration(milliseconds: 650),
                              curve: Curves.easeOutCubic,
                              builder: (context, val, _) => Text(
                                formatRupiah(val.round()),
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),

        if (result.keterangan case final message?) ...[
          const SizedBox(height: 10),
          AppAnimatedReveal(
            duration: const Duration(milliseconds: 260),
            child: AppAlertBanner(message: message, tone: AppBadgeTone.warning),
          ),
        ],
        const SizedBox(height: 12),

        // 2. Tiga Kartu Detail Beranimasi Bertingkat
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 840;
            final cards = [
              AppAnimatedReveal(
                duration: const Duration(milliseconds: 280),
                child: _KendaraanInfoCard(
                  title: 'Informasi Kendaraan',
                  icon: Icons.directions_car_outlined,
                  rows: {
                    'Nomor Polisi': result.nomorPolisi,
                    'Warna KB': result.warna,
                    'Merek': result.merk,
                    'Model': result.model,
                    'Wilayah': result.wilayah,
                    'Jenis': result.jenis,
                    'Tahun': result.tahunBuatan,
                  },
                ),
              ),
              AppAnimatedReveal(
                duration: const Duration(milliseconds: 350),
                child: _KendaraanInfoCard(
                  title: 'Informasi Pajak dan PNBP',
                  icon: Icons.event_note_rounded,
                  rows: {
                    'Masa berlaku pajak': result.masaPajak,
                    'Tanggal pajak': result.tanggalPajak,
                    'Tanggal akhir STNK': result.tanggalStnk,
                    'Proses': result.tanggalProses,
                    'Milik ke': result.milikKe,
                  },
                ),
              ),
              AppAnimatedReveal(
                duration: const Duration(milliseconds: 420),
                child: _KendaraanInfoCard(
                  title: 'Informasi Biaya',
                  icon: Icons.receipt_long_rounded,
                  rows: {
                    for (final entry in result.biaya.entries)
                      if (entry.key != 'total')
                        _costLabel(entry.key): formatRupiah(entry.value),
                    'Total': formatRupiah(result.total),
                  },
                  emphasizeLast: true,
                ),
              ),
            ];
            if (!wide) {
              return Column(
                children: [
                  for (final card in cards) ...[
                    card,
                    const SizedBox(height: 12),
                  ],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(child: cards[i]),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  static String _costLabel(String key) {
    const labels = {
      'pkb-pokok': 'PKB Pokok',
      'pkb-denda': 'PKB Denda',
      'opsen-pkb-pokok': 'Opsen PKB Pokok',
      'opsen-pkb-denda': 'Opsen PKB Denda',
      'swdkllj-pokok': 'SWDKLLJ Pokok',
      'swdkllj-denda': 'SWDKLLJ Denda',
      'pnbp-stnk': 'PNBP STNK',
      'pnbp-tnkb': 'PNBP TNKB',
      'total': 'Total',
    };
    return labels[key] ?? key;
  }
}

class _KendaraanInfoCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Map<String, String> rows;
  final bool emphasizeLast;

  const _KendaraanInfoCard({
    required this.title,
    required this.icon,
    required this.rows,
    this.emphasizeLast = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final entries = rows.entries.toList();

    return Card(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.55)),
      ),
      clipBehavior: Clip.antiAlias,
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
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < entries.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 14,
                  color: scheme.outlineVariant.withValues(alpha: 0.45),
                ),
              if (emphasizeLast && i == entries.length - 1)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Text(
                          entries[i].key,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 6,
                        child: SelectableText(
                          entries[i].value,
                          textAlign: TextAlign.right,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Text(
                        entries[i].key,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 6,
                      child: SelectableText(
                        entries[i].value,
                        textAlign: TextAlign.right,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}
