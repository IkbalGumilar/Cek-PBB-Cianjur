import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';

import '../blok_record.dart';
import '../blok_report_pdf.dart'
    show BlokPrintCancelToken, BlokPrintCancelledException;
import '../calculator/pbb_calculator_models.dart';
import '../tagihan_result.dart' show formatRupiah;
import '../unity_lerp_widgets.dart';
import 'blok_catatan_models.dart';

export '../blok_report_pdf.dart'
    show BlokPrintCancelToken, BlokPrintCancelledException;

class BlokCatatanLoadingView extends StatelessWidget {
  final String title;

  const BlokCatatanLoadingView({
    super.key,
    this.title = 'Memuat Data DHKP & Status Bayar',
  });

  @override
  Widget build(BuildContext context) {
    return SmoothLoadingCard(
      icon: Icons.receipt_long_rounded,
      title: title,
      subtitle: 'Menyiapkan seluruh catatan blok, bukti STTS, dan rekapitulasi data...',
      badgeText: 'Memastikan semua data termuat',
    );
  }
}

/// Header standar berisi Nama Wajib Pajak & identitas NOP/Blok pada dialog DHKP.
class DhkpRecordDialogHeader extends StatelessWidget {
  final BlokRecord record;
  final bool showNamaWp;
  final bool includeBlokWilayah;

  const DhkpRecordDialogHeader({
    super.key,
    required this.record,
    this.showNamaWp = true,
    this.includeBlokWilayah = true,
  });

  @override
  Widget build(BuildContext context) {
    final nopLabel = includeBlokWilayah
        ? 'NOP: ${record.formattedNop} (Blok ${record.blok} No ${record.wilayah})'
        : 'NOP: ${record.formattedNop}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showNamaWp)
          Text(
            record.namaWajibPajak,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
        Text(
          nopLabel,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey,
            fontWeight: showNamaWp ? FontWeight.normal : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

/// Kotak informasi/peringatan berwarna yang konsisten di seluruh dialog & layar DHKP.
class DhkpDialogInfoBanner extends StatelessWidget {
  final IconData icon;
  final String message;
  final String? title;
  final Color backgroundColor;
  final Color? borderColor;
  final Color iconColor;
  final Color textColor;
  final Color? titleColor;
  final double iconSize;
  final double fontSize;
  final double titleFontSize;
  final FontWeight fontWeight;
  final double? textHeight;
  final double borderRadius;
  final double borderWidth;
  final double iconSpacing;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final CrossAxisAlignment crossAxisAlignment;
  final Widget? trailing;
  final VoidCallback? onTap;

  const DhkpDialogInfoBanner({
    super.key,
    required this.icon,
    required this.message,
    required this.backgroundColor,
    required this.iconColor,
    required this.textColor,
    this.title,
    this.borderColor,
    this.titleColor,
    this.iconSize = 16,
    this.fontSize = 12,
    this.titleFontSize = 13,
    this.fontWeight = FontWeight.normal,
    this.textHeight,
    this.borderRadius = 8,
    this.borderWidth = 1.0,
    this.iconSpacing = 8,
    this.padding = const EdgeInsets.all(10),
    this.margin,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.trailing,
    this.onTap,
  });

  /// Membuat banner dengan skema warna otomatis dari satu [MaterialColor] aksen.
  factory DhkpDialogInfoBanner.tinted({
    Key? key,
    required MaterialColor color,
    required IconData icon,
    required String message,
    String? title,
    Color? backgroundColor,
    Color? borderColor,
    Color? iconColor,
    Color? textColor,
    Color? titleColor,
    double backgroundAlpha = 0.12,
    double iconSize = 16,
    double fontSize = 12,
    double titleFontSize = 13,
    FontWeight fontWeight = FontWeight.normal,
    double? textHeight,
    double borderRadius = 8,
    double borderWidth = 1.0,
    double iconSpacing = 8,
    EdgeInsetsGeometry padding = const EdgeInsets.all(10),
    EdgeInsetsGeometry? margin,
    CrossAxisAlignment crossAxisAlignment = CrossAxisAlignment.center,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return DhkpDialogInfoBanner(
      key: key,
      icon: icon,
      message: message,
      title: title,
      backgroundColor:
          backgroundColor ?? color.withValues(alpha: backgroundAlpha),
      borderColor: borderColor ?? color.shade300,
      iconColor: iconColor ?? color.shade700,
      textColor: textColor ?? color.shade900,
      titleColor: titleColor ?? color.shade900,
      iconSize: iconSize,
      fontSize: fontSize,
      titleFontSize: titleFontSize,
      fontWeight: fontWeight,
      textHeight: textHeight,
      borderRadius: borderRadius,
      borderWidth: borderWidth,
      iconSpacing: iconSpacing,
      padding: padding,
      margin: margin,
      crossAxisAlignment: crossAxisAlignment,
      trailing: trailing,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = Container(
      margin: onTap == null ? margin : null,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: borderColor != null
            ? Border.all(color: borderColor!, width: borderWidth)
            : null,
      ),
      child: Row(
        crossAxisAlignment: crossAxisAlignment,
        children: [
          Icon(icon, size: iconSize, color: iconColor),
          SizedBox(width: iconSpacing),
          Expanded(
            child: title == null
                ? Text(
                    message,
                    style: TextStyle(
                      fontSize: fontSize,
                      fontWeight: fontWeight,
                      color: textColor,
                      height: textHeight,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title!,
                        style: TextStyle(
                          fontSize: titleFontSize,
                          fontWeight: FontWeight.bold,
                          color: titleColor ?? textColor,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        message,
                        style: TextStyle(
                          fontSize: fontSize,
                          fontWeight: fontWeight,
                          color: textColor,
                          height: textHeight,
                        ),
                      ),
                    ],
                  ),
          ),
          if (trailing != null) ...[const SizedBox(width: 6), trailing!],
        ],
      ),
    );

    if (onTap == null) return content;
    final tappable = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(borderRadius),
      child: content,
    );
    return margin != null
        ? Padding(padding: margin!, child: tappable)
        : tappable;
  }
}

class _StatusBadgeStyle {
  final Color backgroundColor;
  final Color textColor;
  final Color borderColor;
  final String label;

  const _StatusBadgeStyle({
    required this.backgroundColor,
    required this.textColor,
    required this.borderColor,
    required this.label,
  });

  factory _StatusBadgeStyle.resolve(BlokRecord record, {required bool isDark}) {
    var displayStatus = record.isPaid ? 'Sudah Bayar' : record.statusBayar;

    if (record.isBlacklist) {
      final lower = displayStatus.toLowerCase();
      if (!lower.contains('black') && !lower.contains('daftar')) {
        displayStatus = 'Blacklist (≥ 5 Thn)';
      }
      return _StatusBadgeStyle(
        backgroundColor: isDark ? Colors.white : Colors.black87,
        textColor: isDark ? Colors.black87 : Colors.white,
        borderColor: isDark ? Colors.white : Colors.black,
        label: displayStatus,
      );
    }
    if (record.isBermasalah) {
      return _StatusBadgeStyle(
        backgroundColor: Colors.red.withValues(alpha: 0.15),
        textColor: isDark ? Colors.red.shade300 : Colors.red.shade900,
        borderColor: Colors.red,
        label: 'Bermasalah',
      );
    }
    if (record.isPaid) {
      return _StatusBadgeStyle(
        backgroundColor: Colors.green.withValues(alpha: 0.15),
        textColor: isDark ? Colors.green.shade300 : Colors.green.shade800,
        borderColor: Colors.green,
        label: displayStatus,
      );
    }
    return _StatusBadgeStyle(
      backgroundColor: Colors.orange.withValues(alpha: 0.15),
      textColor: isDark ? Colors.orange.shade300 : Colors.orange.shade900,
      borderColor: Colors.orange,
      label: displayStatus,
    );
  }
}

class DhkpStatusBadge extends StatelessWidget {
  final BlokRecord record;

  const DhkpStatusBadge({super.key, required this.record});

  @override
  Widget build(BuildContext context) {
    final style = _StatusBadgeStyle.resolve(
      record,
      isDark: Theme.of(context).brightness == Brightness.dark,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: style.backgroundColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: style.borderColor),
      ),
      child: Text(
        style.label,
        style: TextStyle(
          color: style.textColor,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }
}

class BlokCatatanPaginationBar extends StatelessWidget {
  final int startIndex;
  final int endIndex;
  final int totalRecords;
  final int safePage;
  final int totalPages;
  final int rowsPerPage;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onRowsPerPageChanged;

  const BlokCatatanPaginationBar({
    super.key,
    required this.startIndex,
    required this.endIndex,
    required this.totalRecords,
    required this.safePage,
    required this.totalPages,
    required this.rowsPerPage,
    required this.onPageChanged,
    required this.onRowsPerPageChanged,
  });

  static const List<(int, String)> _pageSizeOptions = [
    (25, '25 / hal'),
    (50, '50 / hal'),
    (100, '100 / hal'),
    (200, '200 / hal'),
    (-1, 'Semua'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border(
          top: BorderSide(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.3),
          ),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 620;

          final infoWidget = Text(
            'Menampilkan ${startIndex + 1}-$endIndex dari $totalRecords data',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          );

          final controlsWidget = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildNavButton(
                icon: Icons.first_page,
                tooltip: 'Halaman Pertama',
                onPressed: safePage > 0 ? () => onPageChanged(0) : null,
              ),
              _buildNavButton(
                icon: Icons.chevron_left,
                tooltip: 'Halaman Sebelumnya',
                onPressed: safePage > 0
                    ? () => onPageChanged(safePage - 1)
                    : null,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'Hal ${safePage + 1} / $totalPages',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              _buildNavButton(
                icon: Icons.chevron_right,
                tooltip: 'Halaman Berikutnya',
                onPressed: safePage < totalPages - 1
                    ? () => onPageChanged(safePage + 1)
                    : null,
              ),
              _buildNavButton(
                icon: Icons.last_page,
                tooltip: 'Halaman Terakhir',
                onPressed: safePage < totalPages - 1
                    ? () => onPageChanged(totalPages - 1)
                    : null,
              ),
              const SizedBox(width: 6),
              DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: rowsPerPage,
                  isDense: true,
                  items: [
                    for (final (value, label) in _pageSizeOptions)
                      DropdownMenuItem(
                        value: value,
                        child: Text(
                          label,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      onRowsPerPageChanged(val);
                    }
                  },
                ),
              ),
            ],
          );

          if (isCompact) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                infoWidget,
                const SizedBox(height: 4),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: controlsWidget,
                ),
              ],
            );
          }

          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [infoWidget, controlsWidget],
          );
        },
      ),
    );
  }

  Widget _buildNavButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: Icon(icon, size: 20),
      tooltip: tooltip,
      onPressed: onPressed,
    );
  }
}

class _SummaryMetricSpec {
  final String label;
  final int count;
  final int nominal;
  final Color color;
  final IconData icon;
  final String? percentage;

  const _SummaryMetricSpec({
    required this.label,
    required this.count,
    required this.nominal,
    required this.color,
    required this.icon,
    this.percentage,
  });
}

class DhkpSummaryFooterCard extends StatelessWidget {
  final DhkpSummaryMetrics metrics;

  const DhkpSummaryFooterCard({super.key, required this.metrics});

  List<_SummaryMetricSpec> _buildSpecs({required bool isDark}) {
    return [
      _SummaryMetricSpec(
        label: 'Sudah Bayar',
        count: metrics.sudahBayarCount,
        nominal: metrics.sudahBayarNominal,
        percentage: metrics.pctSudah,
        color: isDark ? Colors.green.shade400 : Colors.green.shade700,
        icon: Icons.check_circle_outline,
      ),
      _SummaryMetricSpec(
        label: 'Belum Bayar',
        count: metrics.belumBayarCount,
        nominal: metrics.belumBayarNominal,
        percentage: metrics.pctBelum,
        color: isDark ? Colors.orange.shade300 : Colors.orange.shade800,
        icon: Icons.pending_actions_outlined,
      ),
      _SummaryMetricSpec(
        label: 'Target Pemda',
        count: metrics.targetPemdaCount,
        nominal: metrics.targetPemdaNominal,
        color: isDark ? Colors.red.shade300 : Colors.red.shade700,
        icon: Icons.track_changes,
      ),
      _SummaryMetricSpec(
        label: 'Total Keseluruhan',
        count: metrics.totalCount,
        nominal: metrics.totalNominal,
        percentage: metrics.pctTotal,
        color: isDark ? Colors.lightBlue.shade300 : Colors.blue.shade800,
        icon: Icons.account_balance_wallet_outlined,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dividerColor = Colors.grey.withValues(alpha: 0.3);
    final items = [
      for (final spec in _buildSpecs(isDark: isDark))
        _SummaryMetricTile(spec: spec),
    ];

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(top: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: LayoutBuilder(
          builder: (context, constraints) => _buildResponsiveMetricLayout(
            items,
            isCompact: constraints.maxWidth < 480,
            dividerColor: dividerColor,
          ),
        ),
      ),
    );
  }

  Widget _buildResponsiveMetricLayout(
    List<Widget> items, {
    required bool isCompact,
    required Color dividerColor,
  }) {
    if (isCompact) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildDividedRow(
            items.sublist(0, 2),
            dividerHeight: 36,
            dividerColor: dividerColor,
          ),
          Divider(height: 12, color: dividerColor),
          _buildDividedRow(
            items.sublist(2, 4),
            dividerHeight: 36,
            dividerColor: dividerColor,
          ),
        ],
      );
    }
    return _buildDividedRow(
      items,
      dividerHeight: 38,
      dividerColor: dividerColor,
    );
  }

  Widget _buildDividedRow(
    List<Widget> rowItems, {
    required double dividerHeight,
    required Color dividerColor,
  }) {
    return Row(
      children: [
        for (var i = 0; i < rowItems.length; i++) ...[
          if (i > 0)
            Container(width: 1, height: dividerHeight, color: dividerColor),
          Expanded(child: rowItems[i]),
        ],
      ],
    );
  }
}

class _SummaryMetricTile extends StatelessWidget {
  final _SummaryMetricSpec spec;

  const _SummaryMetricTile({required this.spec});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(spec.icon, size: 13, color: spec.color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  spec.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: spec.color,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (spec.percentage != null) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: spec.color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    spec.percentage!,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: spec.color,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          LerpAnimatedCounter(
            value: spec.nominal,
            duration: const Duration(milliseconds: 1500),
            curve: const UnityAnimationCurve(),
            resetToZeroOnUpdate: true,
            formatter: (v) => formatRupiah(v.round()),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
          LerpAnimatedCounter(
            value: spec.count,
            duration: const Duration(milliseconds: 1500),
            curve: const UnityAnimationCurve(),
            resetToZeroOnUpdate: true,
            formatter: (v) => '${v.round()} WP',
            style: const TextStyle(fontSize: 10, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

/// Tombol aksi Celengan / Tabungan PBB per baris DHKP.
///
/// Baris yang sejak awal berstatus Sudah Bayar tanpa data celengan disembunyikan,
/// sedangkan baris yang memiliki atau dilunasi lewat celengan tetap ditampilkan
/// (ikon hijau saat lunas).
class DhkpRowCelenganButton extends StatelessWidget {
  final BlokRecord record;
  final VoidCallback onPressed;

  const DhkpRowCelenganButton({
    super.key,
    required this.record,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tabungan = PbbTabunganHelper.extractTabungan(
      record.catatan,
      defaultTarget: record.jumlahPbbValue > 0 ? record.jumlahPbbValue : 50000,
    );
    final hasTabungan = tabungan.saldo > 0;
    final isLunas = tabungan.isLunas;
    if (record.isBermasalah || (record.isPaid && !hasTabungan)) {
      return const SizedBox.shrink();
    }

    return IconButton(
      onPressed: onPressed,
      icon: Icon(
        hasTabungan ? Icons.savings_rounded : Icons.savings_outlined,
        color: isLunas
            ? Colors.green.shade700
            : (hasTabungan ? Colors.pink.shade600 : Colors.grey.shade500),
      ),
      tooltip: isLunas
          ? (tabungan.hasKelebihan
                ? 'Celengan Warga: LUNAS (${tabungan.persentase.toStringAsFixed(0)}% • Lebih ${formatRupiah(tabungan.kelebihanSaldo)}${tabungan.kelebihanAlokasi != null ? ' • ${tabungan.kelebihanAlokasi!.label}' : ''})'
                : 'Celengan Warga: LUNAS (${formatRupiah(tabungan.saldo)})')
          : (hasTabungan
                ? 'Celengan Warga: ${formatRupiah(tabungan.saldo)} / ${formatRupiah(tabungan.target)} (${tabungan.persentase.toStringAsFixed(0)}%)'
                : 'Mulai Tabungan / Cicilan PBB Warga'),
    );
  }
}

/// Kondisi progres penyusunan PDF cetak DHKP.
class DhkpPrintProgressState {
  final String message;
  final int current;
  final int total;

  const DhkpPrintProgressState({
    required this.message,
    this.current = 0,
    this.total = 0,
  });

  double? get fraction => total > 0 ? (current / total).clamp(0.0, 1.0) : null;
}

/// Menjalankan pembuatan PDF DHKP di dalam dialog progres dengan tombol
/// "Batal Cetak" agar pengguna dapat membatalkan penyusunan laporan kapan saja
/// sebelum dokumen dikirim ke printer. Mengembalikan `null` jika dibatalkan.
Future<T?> runCancellableDhkpPrint<T>({
  required BuildContext context,
  required BlokPrintCancelToken cancelToken,
  required String title,
  required String initialMessage,
  String? subtitle,
  required Future<T> Function(
    void Function(int current, int total, {String? message}) onProgress,
  )
  task,
}) async {
  final progress = ValueNotifier<DhkpPrintProgressState>(
    DhkpPrintProgressState(message: initialMessage),
  );
  BuildContext? dialogContext;
  var dialogClosed = false;

  void closeDialog() {
    if (dialogClosed) return;
    dialogClosed = true;
    final ctx = dialogContext;
    if (ctx != null && ctx.mounted && Navigator.of(ctx).canPop()) {
      Navigator.of(ctx).pop();
    }
  }

  void cancelPrint() {
    cancelToken.cancel();
    closeDialog();
  }

  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dCtx) {
        dialogContext = dCtx;
        if (dialogClosed) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (dCtx.mounted && Navigator.of(dCtx).canPop()) {
              Navigator.of(dCtx).pop();
            }
          });
          return const SizedBox.shrink();
        }
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              cancelPrint();
            }
          },
          child: AlertDialog(
            title: Row(
              children: [
                Icon(
                  Icons.print_rounded,
                  color: Theme.of(dCtx).colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(title)),
              ],
            ),
            content: ValueListenableBuilder<DhkpPrintProgressState>(
              valueListenable: progress,
              builder: (ctx, state, _) {
                final scheme = Theme.of(ctx).colorScheme;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      state.message,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: state.fraction,
                        minHeight: 6,
                      ),
                    ),
                    if (subtitle != null && subtitle.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        subtitle,
                        style: Theme.of(ctx).textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ],
                );
              },
            ),
            actions: [
              FilledButton.tonalIcon(
                key: const ValueKey('dhkp_cancel_print_btn'),
                onPressed: cancelPrint,
                style: FilledButton.styleFrom(
                  foregroundColor: Theme.of(dCtx).colorScheme.error,
                ),
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('Batal Cetak'),
              ),
            ],
          ),
        );
      },
    ).whenComplete(() {
      dialogClosed = true;
      progress.dispose();
    }),
  );

  try {
    final result = await task((current, total, {String? message}) {
      if (cancelToken.isCancelled || dialogClosed) return;
      progress.value = DhkpPrintProgressState(
        message: message ?? 'Menyusun halaman $current dari $total...',
        current: current,
        total: total,
      );
    });
    closeDialog();
    if (cancelToken.isCancelled) return null;
    return result;
  } on BlokPrintCancelledException {
    closeDialog();
    return null;
  } catch (e) {
    closeDialog();
    rethrow;
  }
}
