import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../unity_lerp_widgets.dart' show unityLerp;
import 'dhkp_chart_painters.dart';
import 'dhkp_grafik_analytics.dart';
import 'dhkp_kpi_cards.dart';

export 'dhkp_chart_painters.dart';
export 'dhkp_interactive_donut.dart';
export 'dhkp_kpi_cards.dart';

Widget buildDhkpEmptyCard() {
  return const Card(
    child: Padding(
      padding: EdgeInsets.all(32),
      child: Center(
        child: Text('Tidak ada data catatan blok untuk ditampilkan.'),
      ),
    ),
  );
}

/// Kontainer gulir horizontal khusus diagram yang mendukung:
/// 1. Sentuhan layar sentuh (mobile/tablet)
/// 2. Drag / seret mouse (desktop)
/// 3. Roda putar mouse (mouse wheel) horizontal di desktop
/// 4. Scrollbar interaktif yang terlihat jelas
class DhkpScrollableBars extends StatefulWidget {
  final Widget child;

  const DhkpScrollableBars({super.key, required this.child});

  @override
  State<DhkpScrollableBars> createState() => _DhkpScrollableBarsState();
}

class _DhkpScrollableBarsState extends State<DhkpScrollableBars> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent && _scrollController.hasClients) {
      final double delta = event.scrollDelta.dy != 0
          ? event.scrollDelta.dy
          : event.scrollDelta.dx;
      if (delta != 0) {
        final newOffset = (_scrollController.offset + delta).clamp(
          0.0,
          _scrollController.position.maxScrollExtent,
        );
        _scrollController.jumpTo(newOffset);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: _handlePointerSignal,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {
            PointerDeviceKind.touch,
            PointerDeviceKind.mouse,
            PointerDeviceKind.trackpad,
            PointerDeviceKind.stylus,
          },
        ),
        child: Scrollbar(
          controller: _scrollController,
          thumbVisibility: true,
          thickness: 4.5,
          radius: const Radius.circular(3),
          child: SingleChildScrollView(
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

Widget renderDhkpColumnBars({
  required List<DhkpGroupInfo> groups,
  required double Function(DhkpGroupInfo) valueExtractor,
  required double maxVal,
  required String Function(DhkpGroupInfo) topLabelExtractor,
  required String Function(DhkpGroupInfo) subLabelExtractor,
  required Color color1,
  required Color color2,
  required bool isDark,
  required String? selectedItemLabel,
  required double animationValue,
  required ValueChanged<String?> onSelectLabel,
  String Function(double)? yAxisFormatter,
  String Function(DhkpGroupInfo group, double t)? animatedTopLabelBuilder,
  bool fitScreen = true,
}) {
  if (groups.isEmpty) return buildDhkpEmptyCard();

  final effectiveMax = maxVal > 0 ? maxVal : 1.0;
  final n = groups.length;

  return SizedBox(
    height: 255,
    child: LayoutBuilder(
      builder: (context, constraints) {
        const leftMargin = 42.0;
        const rightMargin = 20.0;
        const topOffset = 28.0;

        // Jika jumlah data > 7 atau lebar slot per item < 48 px, miringkan label sumbu X 45 derajat (seperti Word/Excel)
        final totalWidth = constraints.maxWidth;
        final chartAvailableWidth = math.max(
          0.0,
          totalWidth - leftMargin - rightMargin,
        );
        final rawSlotWidth = n > 0
            ? (chartAvailableWidth / n)
            : chartAvailableWidth;
        final rotateLabels = n > 7 || rawSlotWidth < 48.0;
        final bottomOffset = rotateLabels ? 54.0 : 26.0;

        // Batas kenyamanan visual:
        // Jika data sedikit (<= 7 seperti Dusun), selalu muat 100% penuh tanpa scroll.
        // Jika fitScreen == true:
        //   - Pada layar Desktop/Tablet (rawSlotWidth >= 16.0 px), otomatis pas 100% layar (dirapatkan).
        //   - Pada layar sempit HP (rawSlotWidth < 16.0 px), otomatis scrollable agar tidak berdempetan.
        // Jika fitScreen == false:
        //   - Selalu scrollable dengan lebar slot lega (46 px) agar batang tebal & nyaman di-scroll.
        final bool isScrollable;
        final double slotWidth;
        if (n <= 7) {
          isScrollable = false;
          slotWidth = rawSlotWidth;
        } else if (fitScreen) {
          if (rawSlotWidth >= 16.0) {
            isScrollable = false;
            slotWidth = rawSlotWidth;
          } else {
            isScrollable = true;
            slotWidth = 44.0;
          }
        } else {
          isScrollable = rawSlotWidth < 46.0;
          slotWidth = isScrollable ? 46.0 : rawSlotWidth;
        }

        // Batang proporsional & nyaman disentuh
        final double barWidth;
        if (n <= 7) {
          barWidth = math.min(28.0, math.max(16.0, slotWidth * 0.45));
        } else {
          barWidth = (slotWidth * 0.46).clamp(8.0, 24.0);
        }

        // Tampilkan label angka di atas batang jika ruang mencukupi
        final canShowTopLabels = slotWidth >= 22.0;

        Widget buildBarItem(DhkpGroupInfo g) {
          final t = animationValue.clamp(0.0, 1.0);
          final isSelected = selectedItemLabel == g.label;
          final val = valueExtractor(g);
          final heightRatio = (val / effectiveMax).clamp(0.0, 1.0);
          final chartHeight = math.max(10.0, 255.0 - topOffset - bottomOffset);
          final lerpedRatio = unityLerp(0.0, heightRatio, t);
          final barHeight = heightRatio <= 0.0
              ? 0.0
              : math.max(3.0 * t, chartHeight * lerpedRatio);
          final displayTopLabel = animatedTopLabelBuilder != null
              ? animatedTopLabelBuilder(g, t)
              : topLabelExtractor(g);

          final subLabel = subLabelExtractor(g);
          final tooltipMessage =
              '${g.label}\n${topLabelExtractor(g)}${subLabel.isNotEmpty ? '\n$subLabel' : ''}';

          return Tooltip(
            message: tooltipMessage,
            waitDuration: const Duration(milliseconds: 250),
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                onSelectLabel(isSelected ? null : g.label);
              },
              borderRadius: BorderRadius.circular(6),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: isScrollable ? slotWidth : null,
                decoration: BoxDecoration(
                  color: isSelected
                      ? color1.withValues(alpha: isDark ? 0.22 : 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: isSelected
                      ? Border.all(color: color1, width: 1.2)
                      : null,
                ),
                child: Column(
                  children: [
                    // 1. Area Label Atas (Nilai / Persentase)
                    SizedBox(
                      height: topOffset,
                      child: Center(
                        child: (canShowTopLabels || isSelected)
                            ? (isSelected && !canShowTopLabels
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: color1,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        displayTopLabel,
                                        style: const TextStyle(
                                          fontSize: 8.5,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                        maxLines: 1,
                                      ),
                                    )
                                  : Text(
                                      displayTopLabel,
                                      style: TextStyle(
                                        fontSize: isSelected
                                            ? 10.0
                                            : (slotWidth < 28
                                                  ? 7.5
                                                  : (slotWidth < 46
                                                        ? 8.5
                                                        : 9.5)),
                                        fontWeight: FontWeight.bold,
                                        color: isSelected
                                            ? color1
                                            : (isDark ? Colors.white : color2),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ))
                            : const SizedBox.shrink(),
                      ),
                    ),

                    // 2. Batang Vertikal (Align Bottom)
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          width: barWidth,
                          height: barHeight,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: isSelected
                                  ? [color1, color2]
                                  : [
                                      color1.withValues(
                                        alpha: isDark ? 0.85 : 0.95,
                                      ),
                                      color2.withValues(
                                        alpha: isDark ? 0.90 : 1.0,
                                      ),
                                    ],
                            ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: color2.withValues(
                                  alpha: isSelected ? 0.45 : 0.20,
                                ),
                                blurRadius: isSelected ? 6 : 2,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // 3. Area Label Sumbu X (Bawah) - 100% Simetris dengan sumbu tengah batang
                    SizedBox(
                      height: bottomOffset,
                      child: CustomPaint(
                        painter: SlantedLabelPainter(
                          label: g.label,
                          rotate: rotateLabels,
                          isSelected: isSelected,
                          isDark: isDark,
                          color1: color1,
                          fontSize: n > 25
                              ? (slotWidth < 26.0 ? 8.0 : 8.5)
                              : 9.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final barsRow = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (int i = 0; i < n; i++) ...[
              if (!isScrollable)
                Expanded(child: buildBarItem(groups[i]))
              else
                SizedBox(width: slotWidth, child: buildBarItem(groups[i])),
            ],
          ],
        );

        return Stack(
          children: [
            // Layer 1: Garis Grid Horizontal & Sumbu Y (ala Word)
            Positioned.fill(
              child: CustomPaint(
                painter: ColumnChartGridPainter(
                  maxVal: effectiveMax,
                  isDark: isDark,
                  topOffset: topOffset,
                  bottomOffset: bottomOffset,
                  leftMargin: leftMargin,
                  rightMargin: rightMargin,
                  yAxisFormatter: yAxisFormatter,
                ),
              ),
            ),

            // Layer 2: Batang Diagram
            Positioned(
              left: leftMargin,
              right: rightMargin,
              top: 0,
              bottom: 0,
              child: isScrollable
                  ? DhkpScrollableBars(child: barsRow)
                  : barsRow,
            ),
          ],
        );
      },
    ),
  );
}

Widget renderDhkpHorizontalBars({
  required List<DhkpGroupInfo> groups,
  required double Function(DhkpGroupInfo) valueExtractor,
  required double maxVal,
  required String Function(DhkpGroupInfo) labelRight,
  required String Function(DhkpGroupInfo) subRight,
  required Color color1,
  required Color color2,
  required bool isDark,
  required String? selectedItemLabel,
  required double animationValue,
  required GrafikSortMode sortMode,
  required ValueChanged<String?> onSelectLabel,
  bool useSemanticPercentageColor = false,
  bool showRankNumber = true,
  String Function(DhkpGroupInfo group, double t)? animatedLabelRightBuilder,
}) {
  final effectiveMax = maxVal > 0 ? maxVal : 1.0;
  final t = animationValue.clamp(0.0, 1.0);
  return Column(
    children: [
      for (int idx = 0; idx < groups.length; idx++) ...[
        Builder(
          builder: (context) {
            final g = groups[idx];
            final isSelected = selectedItemLabel == g.label;

            Color barC1 = color1;
            Color barC2 = color2;
            if (useSemanticPercentageColor) {
              if (g.lunasPct >= 75) {
                barC1 = Colors.green.shade400;
                barC2 = Colors.green.shade700;
              } else if (g.lunasPct >= 50) {
                barC1 = Colors.teal.shade400;
                barC2 = Colors.teal.shade700;
              } else if (g.lunasPct >= 25) {
                barC1 = Colors.amber.shade500;
                barC2 = Colors.orange.shade700;
              } else {
                barC1 = Colors.orange.shade400;
                barC2 = Colors.red.shade600;
              }
            }

            return InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                onSelectLabel(isSelected ? null : g.label);
              },
              borderRadius: BorderRadius.circular(8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                  vertical: 7.5,
                  horizontal: 6,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? barC1.withValues(alpha: isDark ? 0.18 : 0.1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    if (showRankNumber &&
                        sortMode != GrafikSortMode.wilayah) ...[
                      Container(
                        width: 22,
                        height: 20,
                        alignment: Alignment.center,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: idx < 3
                              ? barC2.withValues(alpha: 0.2)
                              : (isDark
                                    ? Colors.white10
                                    : Colors.grey.shade200),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          '#${idx + 1}',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: idx < 3 ? barC2 : Colors.grey,
                          ),
                        ),
                      ),
                    ],
                    SizedBox(
                      width: 68,
                      child: Text(
                        g.label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Stack(
                        children: [
                          Container(
                            height: 18,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.grey.shade800
                                  : Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final val = valueExtractor(g);
                              final widthRatio = (val / effectiveMax).clamp(
                                0.0,
                                1.0,
                              );
                              final barW =
                                  constraints.maxWidth *
                                  unityLerp(0.0, widthRatio, t);
                              return Container(
                                height: 18,
                                width: math.max(0, barW),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [barC1, barC2],
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 98,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            animatedLabelRightBuilder != null
                                ? animatedLabelRightBuilder(g, t)
                                : labelRight(g),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            subRight(g),
                            style: TextStyle(
                              fontSize: 9,
                              color: isDark
                                  ? Colors.grey.shade400
                                  : Colors.grey.shade600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    ],
  );
}

Widget buildDhkpDetailTableContent({
  required List<DhkpGroupInfo> groups,
  required String col1,
  required String col2,
  required String col3,
  required String col4,
  required String Function(DhkpGroupInfo) col2Val,
  required String Function(DhkpGroupInfo) col3Val,
  required String Function(DhkpGroupInfo) col4Val,
  required bool isDark,
  required String? selectedItemLabel,
  required MaterialColor accentColor,
  required ValueChanged<String?> onSelectLabel,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
        decoration: BoxDecoration(
          color: isDark ? Colors.white10 : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text(
                col1,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                col2,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(
                col3,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                col4,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 4),
      for (int i = 0; i < groups.length; i++) ...[
        Builder(
          builder: (context) {
            final g = groups[i];
            final isSelected = selectedItemLabel == g.label;
            return InkWell(
              onTap: () {
                onSelectLabel(isSelected ? null : g.label);
              },
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 7,
                  horizontal: 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? accentColor.withValues(alpha: isDark ? 0.2 : 0.1)
                      : (i.isOdd
                            ? (isDark
                                  ? Colors.white.withValues(alpha: 0.02)
                                  : Colors.grey.shade50)
                            : Colors.transparent),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        g.label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        col2Val(g),
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        col3Val(g),
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        col4Val(g),
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    ],
  );
}

/// Widget grafik garis tren bulanan beranimasi halus dari titik awal hingga akhir,
/// mendukung garis tunggal maupun multi-seri perbandingan dengan legend interaktif.
class DhkpTrendLineChart extends StatefulWidget {
  final List<DhkpGroupInfo> monthGroups;
  final int maxMonthVal;
  final bool isDark;
  final String? selectedItemLabel;
  final ValueChanged<String?> onSelectLabel;
  final String? tahun;
  final bool forceCompleteAnimation;
  final List<DhkpTrendSeries>? seriesList;
  final Widget? footerTrailing;

  const DhkpTrendLineChart({
    super.key,
    required this.monthGroups,
    required this.maxMonthVal,
    required this.isDark,
    required this.selectedItemLabel,
    required this.onSelectLabel,
    this.tahun,
    this.forceCompleteAnimation = false,
    this.seriesList,
    this.footerTrailing,
  });

  @override
  State<DhkpTrendLineChart> createState() => _DhkpTrendLineChartState();
}

class _DhkpTrendLineChartState
    extends DhkpZeroOriginAnimState<DhkpTrendLineChart> {
  int? _hoveredIndex;
  double? _hoveredLocalY;
  double? _selectedLocalY;
  String? _focusedSeriesId;
  String? _hoveredSeriesId;
  final Set<String> _hiddenSeriesIds = {};

  @override
  Duration get animationDuration => kDhkpTrendDrawDuration;

  @override
  bool get forceComplete => widget.forceCompleteAnimation;

  List<DhkpTrendSeries>? get _customSeries =>
      (widget.seriesList != null && widget.seriesList!.isNotEmpty)
      ? widget.seriesList
      : null;

  @override
  String computeDataSignature() {
    final series = _customSeries;
    if (series != null) {
      final body = series
          .map(
            (s) =>
                '${s.id}:${s.isPrimary}:${s.isDashed}:${s.monthlyNominal.join(",")}',
          )
          .join('|');
      return 'multi|${widget.tahun ?? ""}|$body';
    }
    return 'single|${widget.tahun ?? ""}|${widget.maxMonthVal}|${widget.monthGroups.map((g) => g.lunasNominal).join(",")}';
  }

  @override
  void didUpdateWidget(covariant DhkpTrendLineChart oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.selectedItemLabel == null && _selectedLocalY != null) {
      _selectedLocalY = null;
    }

    final validIds =
        _customSeries?.map((s) => s.id).toSet() ?? const <String>{};
    if (_focusedSeriesId != null && !validIds.contains(_focusedSeriesId)) {
      _focusedSeriesId = null;
    }
    if (_hoveredSeriesId != null && !validIds.contains(_hoveredSeriesId)) {
      _hoveredSeriesId = null;
    }
    _hiddenSeriesIds.removeWhere((id) => !validIds.contains(id));
  }

  int? _indexForOffset(Offset localPos, double width, int count) {
    if (count <= 0) return null;
    const leftMargin = 54.0;
    const rightMargin = 16.0;
    if (localPos.dx < leftMargin - 14 ||
        localPos.dx > width - rightMargin + 14) {
      return null;
    }
    final chartW = math.max(0.0, width - leftMargin - rightMargin);
    if (chartW <= 0) return null;
    final slotW = chartW / count;
    final relX = localPos.dx - leftMargin;
    return (relX / slotW).floor().clamp(0, count - 1);
  }

  int? _updateHover(Offset localPos, double width, int slotCount) {
    final idx = _indexForOffset(localPos, width, slotCount);
    final nextY = idx != null ? localPos.dy : null;
    final yMoved = nextY == null
        ? _hoveredLocalY != null
        : (_hoveredLocalY == null || (nextY - _hoveredLocalY!).abs() >= 2.0);
    if (idx != _hoveredIndex || yMoved) {
      setState(() {
        _hoveredIndex = idx;
        _hoveredLocalY = nextY;
      });
    }
    return idx;
  }

  void _clearHover() {
    if (_hoveredIndex != null || _hoveredLocalY != null) {
      setState(() {
        _hoveredIndex = null;
        _hoveredLocalY = null;
      });
    }
  }

  void _selectIndex(int? idx, {required bool toggleSame, double? pointerY}) {
    if (idx == null || idx < 0 || idx >= widget.monthGroups.length) return;
    final label = idx < DhkpGrafikAnalytics.monthNames.length
        ? DhkpGrafikAnalytics.monthNames[idx]
        : widget.monthGroups[idx].label;
    if (widget.selectedItemLabel == label) {
      if (toggleSame) {
        HapticFeedback.selectionClick();
        setState(() => _selectedLocalY = null);
        widget.onSelectLabel(null);
      } else if (pointerY != null &&
          (_selectedLocalY == null ||
              (pointerY - _selectedLocalY!).abs() >= 2.0)) {
        setState(() => _selectedLocalY = pointerY);
      }
    } else {
      HapticFeedback.selectionClick();
      setState(() => _selectedLocalY = pointerY);
      widget.onSelectLabel(label);
    }
  }

  void _toggleFocusSeries(String id) {
    if (_hiddenSeriesIds.contains(id)) {
      setState(() {
        _hiddenSeriesIds.remove(id);
        _focusedSeriesId = id;
      });
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _focusedSeriesId = _focusedSeriesId == id ? null : id;
    });
  }

  void _toggleHideSeries(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_hiddenSeriesIds.contains(id)) {
        _hiddenSeriesIds.remove(id);
      } else {
        _hiddenSeriesIds.add(id);
        if (_focusedSeriesId == id) _focusedSeriesId = null;
        if (_hoveredSeriesId == id) _hoveredSeriesId = null;
      }
    });
  }

  Widget _buildLegendChip(DhkpTrendSeries s) {
    final isHidden = _hiddenSeriesIds.contains(s.id);
    final isFocused = !isHidden && _focusedSeriesId == s.id;
    final hasAnyFocus = _focusedSeriesId != null;
    final isMuted = isHidden || (hasAnyFocus && !isFocused);

    return MouseRegion(
      onEnter: (_) {
        if (!isHidden && _hoveredSeriesId != s.id) {
          setState(() => _hoveredSeriesId = s.id);
        }
      },
      onExit: (_) {
        if (_hoveredSeriesId == s.id) {
          setState(() => _hoveredSeriesId = null);
        }
      },
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _toggleFocusSeries(s.id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: isFocused
                  ? s.color.withValues(alpha: widget.isDark ? 0.24 : 0.14)
                  : (widget.isDark
                        ? Colors.white.withValues(alpha: isHidden ? 0.02 : 0.05)
                        : Colors.black.withValues(
                            alpha: isHidden ? 0.02 : 0.04,
                          )),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isFocused
                    ? s.color
                    : (isHidden
                          ? (widget.isDark ? Colors.white12 : Colors.black12)
                          : s.color.withValues(
                              alpha: widget.isDark ? 0.42 : 0.35,
                            )),
                width: isFocused ? 1.4 : 1.0,
              ),
            ),
            child: Opacity(
              opacity: isMuted ? 0.52 : 1.0,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SeriesLineSwatch(color: s.color, isDashed: s.isDashed),
                  const SizedBox(width: 6),
                  Text(
                    s.label,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: isFocused ? FontWeight.bold : FontWeight.w600,
                      decoration: isHidden ? TextDecoration.lineThrough : null,
                      color: widget.isDark
                          ? Colors.grey.shade200
                          : Colors.grey.shade900,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    formatShortRupiah(s.totalNominal),
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: widget.isDark
                          ? Colors.grey.shade400
                          : Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _toggleHideSeries(s.id),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        isHidden
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        size: 13,
                        color: isHidden
                            ? Colors.grey.shade500
                            : s.color.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const monthNames = DhkpGrafikAnalytics.monthNames;
    final customSeries = _customSeries;
    final monthlyNominal = widget.monthGroups
        .map((g) => g.lunasNominal)
        .toList();
    final monthlyCounts = widget.monthGroups.map((g) => g.lunasNop).toList();
    final hasAnyData = customSeries != null
        ? customSeries.any((s) => s.totalNominal > 0)
        : monthlyNominal.any((v) => v > 0);
    final trendColor = customSeries != null && customSeries.length == 1
        ? customSeries.first.color
        : (widget.isDark ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED));

    final selIndex = widget.selectedItemLabel != null
        ? monthNames.indexOf(widget.selectedItemLabel!)
        : null;
    final effectiveFocus = _focusedSeriesId ?? _hoveredSeriesId;
    final slotCount = widget.monthGroups.isNotEmpty
        ? widget.monthGroups.length
        : (customSeries != null && customSeries.isNotEmpty
              ? customSeries.first.monthlyNominal.length
              : 12);

    return Column(
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            return RepaintBoundary(
              child: MouseRegion(
                cursor: _hoveredIndex != null
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                onHover: (event) => _updateHover(
                  event.localPosition,
                  w,
                  slotCount,
                ),
                onExit: (_) => _clearHover(),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _selectIndex(
                    _indexForOffset(d.localPosition, w, slotCount),
                    toggleSame: true,
                    pointerY: d.localPosition.dy,
                  ),
                  onHorizontalDragUpdate: (d) {
                    final idx = _updateHover(d.localPosition, w, slotCount);
                    _selectIndex(
                      idx,
                      toggleSame: false,
                      pointerY: d.localPosition.dy,
                    );
                  },
                  onHorizontalDragEnd: (_) => _clearHover(),
                  child: SizedBox(
                    height: 236,
                    width: w,
                    child: AnimatedBuilder(
                      animation: curved,
                      builder: (context, _) {
                        final p = resolveAnimationProgress(context);
                        return CustomPaint(
                          size: Size(w, 236),
                          painter: ComboBarLineTrendPainter(
                            data: monthlyNominal,
                            counts: monthlyCounts,
                            monthNames: monthNames,
                            maxVal: widget.maxMonthVal > 0
                                ? widget.maxMonthVal
                                : 1,
                            progress: p,
                            lineColor: trendColor,
                            isDark: widget.isDark,
                            selectedIndex: selIndex != null && selIndex >= 0
                                ? selIndex
                                : null,
                            hoveredIndex: _hoveredIndex,
                            hoverY: _hoveredLocalY,
                            selectedY: _selectedLocalY,
                            tahunLabel: widget.tahun,
                            seriesList: customSeries,
                            focusedSeriesId: effectiveFocus,
                            hiddenSeriesIds: _hiddenSeriesIds,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Builder(
            builder: (context) {
              final footerTrailing = widget.footerTrailing;
              Widget buildLegend({required bool alignStart}) {
                if (customSeries != null && customSeries.length > 1) {
                  return Column(
                    crossAxisAlignment: alignStart
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Wrap(
                        alignment: alignStart
                            ? WrapAlignment.start
                            : WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final s in customSeries) _buildLegendChip(s),
                          if (_focusedSeriesId != null ||
                              _hiddenSeriesIds.isNotEmpty)
                            ActionChip(
                              avatar: const Icon(
                                Icons.refresh_rounded,
                                size: 14,
                              ),
                              label: Text(
                                _hiddenSeriesIds.isNotEmpty
                                    ? 'Tampilkan Semua'
                                    : 'Reset Fokus',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _focusedSeriesId = null;
                                  _hiddenSeriesIds.clear();
                                });
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Ketuk item legend untuk fokus 1 garis • Ikon mata untuk sembunyikan/tampilkan',
                        textAlign: alignStart
                            ? TextAlign.start
                            : TextAlign.center,
                        style: TextStyle(
                          fontSize: 9.5,
                          color: widget.isDark
                              ? Colors.grey.shade500
                              : Colors.grey.shade600,
                        ),
                      ),
                    ],
                  );
                }

                return Wrap(
                  alignment: alignStart
                      ? WrapAlignment.start
                      : WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 20,
                          height: 3.2,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Color.lerp(trendColor, Colors.white, 0.25)!,
                                trendColor,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          customSeries != null && customSeries.length == 1
                              ? 'Garis Tren: ${customSeries.first.label} (Jan - Des)'
                              : 'Garis Tren: Penerimaan Bulanan (Jan - Des)',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: widget.isDark
                                ? Colors.grey.shade300
                                : Colors.grey.shade800,
                          ),
                        ),
                      ],
                    ),
                    if (hasAnyData)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 18,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (int i = 0; i < 3; i++)
                                  Container(
                                    width: 4,
                                    height: 1.5,
                                    color: trendColor.withValues(alpha: 0.65),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Rata-rata Bulanan',
                            style: TextStyle(
                              fontSize: 10,
                              color: widget.isDark
                                  ? Colors.grey.shade400
                                  : Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                  ],
                );
              }

              if (footerTrailing == null) {
                return buildLegend(alignStart: false);
              }

              return LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 520) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: buildLegend(alignStart: true)),
                        const SizedBox(width: 12),
                        footerTrailing,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: buildLegend(alignStart: false)),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: footerTrailing,
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SeriesLineSwatch extends StatelessWidget {
  final Color color;
  final bool isDashed;

  const _SeriesLineSwatch({required this.color, required this.isDashed});

  @override
  Widget build(BuildContext context) {
    if (!isDashed) {
      return Container(
        width: 14,
        height: 3.0,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      );
    }
    return SizedBox(
      width: 15,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (int i = 0; i < 3; i++)
            Container(
              width: 3.8,
              height: 2.2,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
        ],
      ),
    );
  }
}

/// Helper pembangun widget grafik garis tren bulanan halus (Jan–Des)
/// yang mendukung perbandingan multi-seri.
Widget renderDhkpComboBarLineTrend({
  required List<DhkpGroupInfo> monthGroups,
  required int maxMonthVal,
  required double animationValue,
  required bool isDark,
  required String? selectedItemLabel,
  required ValueChanged<String?> onSelectLabel,
  String? tahun,
  bool forceCompleteAnimation = false,
  List<DhkpTrendSeries>? seriesList,
  Widget? footerTrailing,
}) {
  return DhkpTrendLineChart(
    monthGroups: monthGroups,
    maxMonthVal: maxMonthVal,
    isDark: isDark,
    selectedItemLabel: selectedItemLabel,
    onSelectLabel: onSelectLabel,
    tahun: tahun,
    forceCompleteAnimation: forceCompleteAnimation,
    seriesList: seriesList,
    footerTrailing: footerTrailing,
  );
}
