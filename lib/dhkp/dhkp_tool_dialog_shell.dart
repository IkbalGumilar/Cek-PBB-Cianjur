import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../native_file_helper.dart';

/// Utilitas papan klip & notifikasi standar untuk dialog alat bantu DHKP.
final class DhkpClipboardHelper {
  DhkpClipboardHelper._();

  /// Menyalin [text] ke clipboard lalu menampilkan SnackBar hijau standar.
  static void copyWithFeedback(
    BuildContext context, {
    required String text,
    required String label,
  }) {
    Clipboard.setData(ClipboardData(text: text));
    showFeedbackSnackBar(
      context,
      message: '$label berhasil disalin ke papan klip!',
    );
  }

  /// Menampilkan SnackBar status (sukses hijau / galat merah) yang konsisten.
  static void showFeedbackSnackBar(
    BuildContext context, {
    required String message,
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.warning_amber_rounded
                  : Icons.check_circle_outline,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: isError ? Colors.red[800] : Colors.green[800],
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

/// Utilitas parsing input angka dari [TextEditingController] pada form kalkulator.
final class DhkpNumericInputParser {
  DhkpNumericInputParser._();

  static int parseInt(TextEditingController ctrl, [int defaultValue = 0]) {
    final clean = ctrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(clean) ?? defaultValue;
  }

  static double parseDouble(
    TextEditingController ctrl, [
    double defaultValue = 0.0,
  ]) {
    final clean = ctrl.text.replaceAll(',', '.');
    return double.tryParse(clean) ?? defaultValue;
  }

  /// Format tanggal + jam lokal `dd/MM/yyyy HH:mm`.
  static String formatNow() {
    final now = DateTime.now();
    final d = now.day.toString().padLeft(2, '0');
    final m = now.month.toString().padLeft(2, '0');
    final y = now.year.toString();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    return '$d/$m/$y $hh:$mm';
  }
}

/// Base class abstrak bagi tab kalkulator agar state input tetap terjaga
/// saat pengguna berpindah antar tab.
abstract class DhkpKeepAliveTabState<T extends StatefulWidget> extends State<T>
    with AutomaticKeepAliveClientMixin<T> {
  @override
  bool get wantKeepAlive => true;
}

/// Kerangka dialog alat bantu DHKP dengan header berwarna, tombol tutup,
/// area konten fleksibel, serta opsional [headerBottom] dan [footer].
class DhkpToolDialogScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget body;
  final Widget? headerBottom;
  final Widget? footer;
  final double maxWidth;
  final double maxHeight;
  final double titleFontSize;
  final double? titleLetterSpacing;
  final Color? headerColor;
  final Color? headerForegroundColor;
  final Color? backgroundColor;
  final EdgeInsets? insetPadding;
  final String? closeTooltip;

  const DhkpToolDialogScaffold({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.icon,
    this.headerBottom,
    this.footer,
    this.maxWidth = 540,
    this.maxHeight = 680,
    this.titleFontSize = 14,
    this.titleLetterSpacing = 0.5,
    this.headerColor,
    this.headerForegroundColor,
    this.backgroundColor,
    this.insetPadding,
    this.closeTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bgColor = headerColor ?? scheme.primary;
    final fgColor = headerForegroundColor ?? scheme.onPrimary;

    return Dialog(
      backgroundColor: backgroundColor,
      insetPadding: insetPadding,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: bgColor,
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: fgColor),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: fgColor,
                            fontSize: titleFontSize,
                            fontWeight: FontWeight.bold,
                            letterSpacing: titleLetterSpacing,
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: fgColor.withValues(alpha: 0.85),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: fgColor),
                    tooltip: closeTooltip,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            ?headerBottom,
            Flexible(child: body),
            ?footer,
          ],
        ),
      ),
    );
  }
}

/// Baris tombol Salin ke papan klip + tombol Bagikan (khusus Android).
class DhkpCopyShareBar extends StatelessWidget {
  final String Function() buildText;
  final String copyButtonLabel;
  final String clipboardLabel;
  final String shareTitle;
  final String shareTooltip;

  const DhkpCopyShareBar({
    super.key,
    required this.buildText,
    required this.copyButtonLabel,
    required this.clipboardLabel,
    required this.shareTitle,
    this.shareTooltip = 'Bagikan',
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: () {
              DhkpClipboardHelper.copyWithFeedback(
                context,
                text: buildText(),
                label: clipboardLabel,
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: Text(copyButtonLabel),
          ),
        ),
        if (Platform.isAndroid) ...[
          const SizedBox(width: 8),
          IconButton.filledTonal(
            onPressed: () {
              NativeFileHelper.shareText(text: buildText(), title: shareTitle);
            },
            icon: const Icon(Icons.share_rounded, size: 18),
            tooltip: shareTooltip,
          ),
        ],
      ],
    );
  }
}

/// Baris ringkasan key-value yang konsisten pada kartu hasil kalkulator.
class DhkpCalculatorSummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? labelColor;
  final Color? valueColor;
  final double labelFontSize;
  final double valueFontSize;
  final FontWeight labelFontWeight;
  final FontWeight valueFontWeight;

  const DhkpCalculatorSummaryRow({
    super.key,
    required this.label,
    required this.value,
    this.labelColor,
    this.valueColor,
    this.labelFontSize = 12,
    this.valueFontSize = 12,
    this.labelFontWeight = FontWeight.normal,
    this.valueFontWeight = FontWeight.bold,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: labelFontSize,
              fontWeight: labelFontWeight,
              color: labelColor,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: valueFontSize,
            fontWeight: valueFontWeight,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}
