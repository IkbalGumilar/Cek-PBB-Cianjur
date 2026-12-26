import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../unity_lerp_widgets.dart' show unityLerp;
import 'dhkp_chart_painters.dart';
import 'dhkp_grafik_analytics.dart';

/// Widget diagram donat interaktif DHKP yang mengenkapsulasi hit-testing polar
/// (deteksi radius lubang tengah, konversi sudut `atan2`, umpan balik haptik)
/// dan bingkai [ContributionPiePainter] untuk digunakan bersama oleh
/// [renderDhkpPieChart] maupun [renderDhkpDonutTwoSlice].
class DhkpInteractiveDonutChart extends StatelessWidget {
  final List<DhkpPieSliceInfo> slices;
  final String? selectedLabel;
  final double progress;
  final bool isDark;
  final ValueChanged<String?> onSelectLabel;
  final Widget centerChild;
  final double size;
  final double innerClearRadius;

  const DhkpInteractiveDonutChart({
    super.key,
    required this.slices,
    required this.selectedLabel,
    required this.progress,
    required this.isDark,
    required this.onSelectLabel,
    required this.centerChild,
    this.size = 150.0,
    this.innerClearRadius = 26.0,
  });

  /// Menguji koordinat sentuhan lokal pada lingkaran donat secara polar.
  /// - `(hit: false, label: null)` bila titik di luar lingkaran luar.
  /// - `(hit: true, label: null)` bila lubang tengah diketuk (hapus seleksi).
  /// - `(hit: true, label: slice.label)` bila segmen cincin donat diketuk.
  ({bool hit, String? label}) hitTestPolar(Offset localPosition) {
    final outerRadius = size / 2.0;
    final dx = localPosition.dx - outerRadius;
    final dy = localPosition.dy - outerRadius;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist > outerRadius) {
      return (hit: false, label: null);
    }
    if (dist < innerClearRadius) {
      return (hit: true, label: null);
    }

    final tapAngle = math.atan2(dy, dx);
    var angleFromTop = (tapAngle - (-math.pi / 2)) % (2 * math.pi);
    if (angleFromTop < 0) angleFromTop += 2 * math.pi;

    var accumulated = 0.0;
    DhkpPieSliceInfo? lastPositiveSlice;
    for (final slice in slices) {
      if (slice.ratio <= 0) continue;
      lastPositiveSlice = slice;
      final sweep = 2 * math.pi * slice.ratio;
      if (angleFromTop >= accumulated && angleFromTop < accumulated + sweep) {
        return (hit: true, label: slice.label);
      }
      accumulated += sweep;
    }

    if (lastPositiveSlice != null && angleFromTop <= accumulated + 1e-6) {
      return (hit: true, label: lastPositiveSlice.label);
    }
    return (hit: false, label: null);
  }

  void _handleTapUp(TapUpDetails details) {
    final result = hitTestPolar(details.localPosition);
    if (!result.hit) return;
    HapticFeedback.selectionClick();
    final tappedLabel = result.label;
    if (tappedLabel == null) {
      onSelectLabel(null);
    } else {
      onSelectLabel(selectedLabel == tappedLabel ? null : tappedLabel);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: _handleTapUp,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: ContributionPiePainter(
            slices: slices,
            selectedLabel: selectedLabel,
            progress: progress,
            isDark: isDark,
          ),
          child: Center(child: centerChild),
        ),
      ),
    );
  }
}

Widget renderDhkpPieChart({
  required List<DhkpPieSliceInfo> slices,
  required String centerLabel,
  required String centerSub,
  required MaterialColor centerColor,
  required bool isDark,
  required String? selectedItemLabel,
  required double animationValue,
  required ValueChanged<String?> onSelectLabel,
  String Function(double t)? animatedCenterLabelBuilder,
}) {
  if (slices.isEmpty) {
    return const SizedBox(
      height: 150,
      child: Center(child: Text('Belum ada data untuk ditampilkan.')),
    );
  }

  final t = animationValue.clamp(0.0, 1.0);
  final selectedSlice = slices
      .where((s) => s.label == selectedItemLabel)
      .firstOrNull;
  final activeCenterLabel = selectedSlice != null
      ? '${unityLerp(0.0, selectedSlice.ratio * 100, t).toStringAsFixed(1)}%'
      : (animatedCenterLabelBuilder != null
            ? animatedCenterLabelBuilder(t)
            : centerLabel);
  final activeCenterSub = selectedSlice != null
      ? selectedSlice.label.toUpperCase()
      : centerSub;

  return Row(
    children: [
      DhkpInteractiveDonutChart(
        slices: slices,
        selectedLabel: selectedItemLabel,
        progress: animationValue,
        isDark: isDark,
        onSelectLabel: onSelectLabel,
        centerChild: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                activeCenterLabel,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: selectedSlice?.color ?? centerColor.shade700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                activeCenterSub,
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.7,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final s in slices.take(8)) ...[
              InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelectLabel(selectedItemLabel == s.label ? null : s.label);
                },
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 4.5,
                    horizontal: 6,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: s.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: selectedItemLabel == s.label
                                ? FontWeight.bold
                                : FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${unityLerp(0.0, s.ratio * 100, t).toStringAsFixed(1)}%',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '(${formatShortRupiah(unityLerp(0.0, s.nominal.toDouble(), t).round())})',
                        style: TextStyle(
                          fontSize: 9,
                          color: isDark
                              ? Colors.grey.shade400
                              : Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (slices.length > 8)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 4),
                child: Text(
                  '+ ${slices.length - 8} wilayah lainnya (lihat tabel di bawah)',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontStyle: FontStyle.italic,
                    color: Colors.grey.shade500,
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

Widget renderDhkpDonutTwoSlice({
  required double achievedPct,
  required String achievedLabel,
  required String remainingLabel,
  required Color achievedColor,
  required Color remainingColor,
  required String centerLabel,
  required String centerSub,
  required bool isDark,
  required String? selectedItemLabel,
  required double animationValue,
  required ValueChanged<String?> onSelectLabel,
  String Function(double animatedPct)? animatedCenterLabelBuilder,
}) {
  final t = animationValue.clamp(0.0, 1.0);
  final safePct = achievedPct.clamp(0.0, 100.0);
  final lerpedPct = unityLerp(0.0, safePct, t);
  final lerpedRemPct = unityLerp(0.0, 100.0 - safePct, t);
  final activeCenterLabel = animatedCenterLabelBuilder != null
      ? animatedCenterLabelBuilder(lerpedPct)
      : centerLabel;
  final ratio = safePct / 100.0;
  final slices = [
    DhkpPieSliceInfo(
      label: achievedLabel,
      nominal: safePct,
      ratio: ratio,
      color: achievedColor,
    ),
    DhkpPieSliceInfo(
      label: remainingLabel,
      nominal: 100.0 - safePct,
      ratio: 1.0 - ratio,
      color: remainingColor,
    ),
  ];

  return Row(
    children: [
      DhkpInteractiveDonutChart(
        slices: slices,
        selectedLabel: selectedItemLabel,
        progress: animationValue,
        isDark: isDark,
        onSelectLabel: onSelectLabel,
        centerChild: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              activeCenterLabel,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: achievedColor,
              ),
            ),
            Text(
              centerSub,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 20),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTwoSliceLegend(
              color: achievedColor,
              label: achievedLabel,
              pct: '${lerpedPct.toStringAsFixed(1)}%',
              desc: 'Sudah lunas dibayarkan',
              isDark: isDark,
              selectedItemLabel: selectedItemLabel,
              onSelectLabel: onSelectLabel,
            ),
            const SizedBox(height: 12),
            _buildTwoSliceLegend(
              color: remainingColor,
              label: remainingLabel,
              pct: '${lerpedRemPct.toStringAsFixed(1)}%',
              desc: 'Target yang belum tercapai',
              isDark: isDark,
              selectedItemLabel: selectedItemLabel,
              onSelectLabel: onSelectLabel,
            ),
          ],
        ),
      ),
    ],
  );
}

Widget _buildTwoSliceLegend({
  required Color color,
  required String label,
  required String pct,
  required String desc,
  required bool isDark,
  required String? selectedItemLabel,
  required ValueChanged<String?> onSelectLabel,
}) {
  final isSelected = selectedItemLabel == label;
  return InkWell(
    onTap: () {
      HapticFeedback.selectionClick();
      onSelectLabel(isSelected ? null : label);
    },
    borderRadius: BorderRadius.circular(6),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      child: Row(
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w600,
                        color: isSelected ? color : null,
                      ),
                    ),
                    Text(
                      pct,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ],
                ),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 9,
                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
