import 'package:material_ui/material_ui.dart';

/// Varian tata letak untuk [SyncMetricTile].
enum SyncMetricTileStyle { compact, card, badge }

/// Kartu/badge metrik bersama untuk dialog konfigurasi, lembaran progres,
/// dan dialog laporan hasil sinkronisasi Portal Staf.
class SyncMetricTile extends StatelessWidget {
  final String label;
  final String value;
  final MaterialColor color;
  final IconData? icon;
  final SyncMetricTileStyle style;

  const SyncMetricTile.compact({
    super.key,
    required this.label,
    required this.value,
    required this.color,
  }) : icon = null,
       style = SyncMetricTileStyle.compact;

  const SyncMetricTile.card({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    required IconData this.icon,
  }) : style = SyncMetricTileStyle.card;

  const SyncMetricTile.badge({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    required IconData this.icon,
  }) : style = SyncMetricTileStyle.badge;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    switch (style) {
      case SyncMetricTileStyle.compact:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color.shade700,
              ),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
            ),
          ],
        );

      case SyncMetricTileStyle.card:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          decoration: BoxDecoration(
            color: isDark
                ? color.shade900.withValues(alpha: 0.3)
                : color.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isDark ? color.shade700 : color.shade200),
          ),
          child: Column(
            children: [
              Icon(icon, size: 20, color: color.shade700),
              const SizedBox(height: 6),
              Text(
                value,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : color.shade900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                ),
              ),
            ],
          ),
        );

      case SyncMetricTileStyle.badge:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: isDark
                ? color.shade900.withValues(alpha: 0.25)
                : color.shade50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: isDark ? color.shade700 : color.shade200),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 14, color: color.shade700),
                  const SizedBox(width: 4),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : color.shade900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                ),
              ),
            ],
          ),
        );
    }
  }
}

/// Banner status & info seragam yang dipakai pada dialog dan lembaran sinkronisasi DHKP.
class SyncStatusBanner extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String message;
  final Color backgroundColor;
  final Color? borderColor;
  final Color textColor;
  final double iconSize;
  final double fontSize;
  final FontWeight fontWeight;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final double iconSpacing;
  final CrossAxisAlignment crossAxisAlignment;

  const SyncStatusBanner({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.message,
    required this.backgroundColor,
    this.borderColor,
    required this.textColor,
    this.iconSize = 22,
    this.fontSize = 12,
    this.fontWeight = FontWeight.w500,
    this.padding = const EdgeInsets.all(12),
    this.borderRadius = 12,
    this.iconSpacing = 10,
    this.crossAxisAlignment = CrossAxisAlignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Row(
        crossAxisAlignment: crossAxisAlignment,
        children: [
          Icon(icon, color: iconColor, size: iconSize),
          SizedBox(width: iconSpacing),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: fontSize,
                color: textColor,
                fontWeight: fontWeight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
