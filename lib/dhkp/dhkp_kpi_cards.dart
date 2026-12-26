import 'package:material_ui/material_ui.dart';

import '../tagihan_result.dart' show formatRupiah;
import '../ui/app_design_system.dart';
import '../unity_lerp_widgets.dart' show UnityAnimationCurve, unityLerp;
import 'dhkp_chart_painters.dart';
import 'dhkp_grafik_analytics.dart';

const Duration kDhkpGaugeSweepDuration = Duration(milliseconds: 1500);
const Duration kDhkpSparklineAnimDuration = Duration(milliseconds: 1600);
const Duration kDhkpKpiTransitionDuration = Duration(milliseconds: 1500);
const Duration kDhkpTrendDrawDuration = Duration(milliseconds: 1600);
const Curve kDhkpSilkySmoothCurve = UnityAnimationCurve();

/// Base state abstrak untuk kartu dan grafik DHKP yang selalu memulai animasi dari 0
/// dengan durasi terukur ([animationDuration]), kurva smooth-step, dukungan reduced-motion,
/// serta deteksi perubahan data otomatis lewat [computeDataSignature].
abstract class DhkpZeroOriginAnimState<T extends StatefulWidget>
    extends State<T>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  CurvedAnimation? _curved;
  bool _initialized = false;
  String? _lastSignature;

  @protected
  Duration get animationDuration;

  @protected
  String computeDataSignature();

  @protected
  bool get forceComplete => false;

  (AnimationController, CurvedAnimation) _ensureInitialized() {
    var ctrl = _controller;
    var anim = _curved;
    if (ctrl == null || anim == null) {
      _lastSignature ??= computeDataSignature();
      ctrl ??= AnimationController(vsync: this, duration: animationDuration);
      anim ??= CurvedAnimation(parent: ctrl, curve: kDhkpSilkySmoothCurve);
      _controller = ctrl;
      _curved = anim;
    }
    return (ctrl, anim);
  }

  @protected
  AnimationController get controller => _ensureInitialized().$1;

  @protected
  Animation<double> get curved => _ensureInitialized().$2;

  /// Mengembalikan progres animasi `[0..1]` yang menghormati [forceComplete] dan Reduced Motion.
  @protected
  double resolveAnimationProgress(BuildContext context) {
    if (forceComplete || AppMotion.isReducedMotion(context)) return 1.0;
    return curved.value.clamp(0.0, 1.0);
  }

  @override
  void initState() {
    super.initState();
    _ensureInitialized();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final (ctrl, _) = _ensureInitialized();
    final reducedMotion = AppMotion.isReducedMotion(context);
    ctrl.duration = reducedMotion ? Duration.zero : animationDuration;
    if (!_initialized) {
      _initialized = true;
      if (reducedMotion || forceComplete) {
        ctrl.value = 1.0;
      } else {
        ctrl.forward(from: 0.0);
      }
    } else if ((reducedMotion || forceComplete) && ctrl.value < 1.0) {
      ctrl.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    final (ctrl, _) = _ensureInitialized();
    final newSig = computeDataSignature();
    final dataChanged = _lastSignature != null && newSig != _lastSignature;
    _lastSignature = newSig;
    if (forceComplete) {
      ctrl.value = 1.0;
      return;
    }
    if (dataChanged) {
      if (AppMotion.isReducedMotion(context)) {
        ctrl.value = 1.0;
      } else {
        ctrl.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _curved?.dispose();
    _curved = null;
    _controller?.dispose();
    _controller = null;
    super.dispose();
  }
}

Widget buildDhkpStatRow(List<DhkpStatItem> items, bool isDark) {
  return LayoutBuilder(
    builder: (context, constraints) => _buildResponsiveKpiCards(
      context,
      items,
      isDark,
      maxWidth: constraints.maxWidth,
    ),
  );
}

/// Gabungan Kartu Semi-Circular Gauge Realisasi + 3 Kartu KPI Mini Sparkline
/// dengan tata letak adaptif untuk Desktop (>= 820dp), Tablet, dan Mobile (360dp).
Widget buildDhkpKpiWithGaugeOverview({
  required List<DhkpStatItem> items,
  required DhkpGaugeSummary gauge,
  required bool isDark,
}) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      if (width >= 820) {
        final gaugeW = width >= 1040 ? 286.0 : 256.0;
        const gap = 10.0;
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: gaugeW,
                child: DhkpSemiCircularGaugeCard(
                  summary: gauge,
                  isDark: isDark,
                  compactHorizontal: false,
                ),
              ),
              const SizedBox(width: gap),
              Expanded(
                child: _buildResponsiveKpiCards(
                  context,
                  items,
                  isDark,
                  maxWidth: width - gaugeW - gap,
                  wrapInIntrinsicHeight: false,
                ),
              ),
            ],
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DhkpSemiCircularGaugeCard(
            summary: gauge,
            isDark: isDark,
            compactHorizontal: true,
          ),
          const SizedBox(height: 8),
          _buildResponsiveKpiCards(
            context,
            items,
            isDark,
            maxWidth: width,
          ),
        ],
      );
    },
  );
}

Widget _buildResponsiveKpiCards(
  BuildContext context,
  List<DhkpStatItem> items,
  bool isDark, {
  required double maxWidth,
  bool wrapInIntrinsicHeight = true,
}) {
  final isVeryNarrow = maxWidth < 500 && items.length == 3;
  if (isVeryNarrow) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _buildKpiStatCard(items[0], isDark)),
              const SizedBox(width: 8),
              Expanded(child: _buildKpiStatCard(items[1], isDark)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _buildKpiStatCard(items[2], isDark, horizontalWideLayout: true),
      ],
    );
  }

  final row = Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (int i = 0; i < items.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(child: _buildKpiStatCard(items[i], isDark)),
      ],
    ],
  );
  return wrapInIntrinsicHeight ? IntrinsicHeight(child: row) : row;
}

Widget _buildDeltaTrendPill(
  BuildContext context, {
  required String? deltaText,
  required bool isFavorable,
  required bool isDark,
  double fontSize = 9,
}) {
  if (deltaText == null || deltaText.isEmpty) {
    return const SizedBox.shrink();
  }
  final palette = AppSemanticColors.of(
    context,
    isFavorable ? AppBadgeTone.paid : AppBadgeTone.unpaid,
  );
  final isNegativeTxt = deltaText.startsWith('-');
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: palette.background.withValues(alpha: isDark ? 0.65 : 0.90),
      borderRadius: BorderRadius.circular(AppRadius.pill),
      border: Border.all(color: palette.border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isNegativeTxt ? Icons.south_east_rounded : Icons.north_east_rounded,
          size: fontSize + 1,
          color: palette.foreground,
        ),
        const SizedBox(width: 2),
        Flexible(
          child: Text(
            deltaText,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: palette.foreground,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}

Widget _buildSmoothValueText({
  required String keyId,
  required String text,
  required TextStyle style,
  required Duration duration,
}) {
  return AnimatedSwitcher(
    duration: duration,
    switchInCurve: kDhkpSilkySmoothCurve,
    switchOutCurve: AppMotion.exitCurve,
    layoutBuilder: (currentChild, previousChildren) => Stack(
      alignment: Alignment.centerLeft,
      children: [...previousChildren, ?currentChild],
    ),
    transitionBuilder: (child, anim) {
      final slide = Tween<Offset>(
        begin: const Offset(0, 0.14),
        end: Offset.zero,
      ).animate(anim);
      return FadeTransition(
        opacity: anim,
        child: SlideTransition(position: slide, child: child),
      );
    },
    child: Align(
      key: ValueKey(keyId),
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );
}

Widget _buildKpiStatCard(
  DhkpStatItem item,
  bool isDark, {
  bool horizontalWideLayout = false,
}) {
  return _AnimatedKpiStatCard(
    item: item,
    isDark: isDark,
    horizontalWideLayout: horizontalWideLayout,
  );
}

class _AnimatedKpiStatCard extends StatefulWidget {
  final DhkpStatItem item;
  final bool isDark;
  final bool horizontalWideLayout;

  const _AnimatedKpiStatCard({
    required this.item,
    required this.isDark,
    this.horizontalWideLayout = false,
  });

  @override
  State<_AnimatedKpiStatCard> createState() => _AnimatedKpiStatCardState();
}

class _AnimatedKpiStatCardState
    extends DhkpZeroOriginAnimState<_AnimatedKpiStatCard> {
  @override
  Duration get animationDuration => kDhkpKpiTransitionDuration;

  @override
  String computeDataSignature() {
    final item = widget.item;
    final sparkSig = item.sparklinePoints?.join(',') ?? '';
    return '${item.label}|${item.value}|${item.numericValue ?? ""}|$sparkSig';
  }

  Widget _buildHeader(Color accent, double gap) {
    return Row(
      children: [
        Icon(widget.item.icon, size: 14, color: accent),
        SizedBox(width: gap),
        Expanded(
          child: Text(
            widget.item.label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildSubLabel() {
    return Text(
      widget.item.sub,
      style: TextStyle(
        fontSize: 9.5,
        color: widget.isDark ? Colors.grey.shade400 : Colors.grey.shade700,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final isDark = widget.isDark;
    final colorDuration = AppMotion.resolve(context, AppMotion.complex);
    final colorScheme = Theme.of(context).colorScheme;
    final isAmoled = isDark && colorScheme.surface == Colors.black;

    final accent = isDark ? item.color.shade300 : item.color.shade700;
    final valueColor = isDark ? Colors.white : item.color.shade900;
    final cardBg = isAmoled
        ? item.color.withValues(alpha: 0.14)
        : item.color.withValues(alpha: isDark ? 0.16 : 0.075);
    final borderColor = item.color.withValues(alpha: isDark ? 0.34 : 0.24);
    final hasSpark =
        item.sparklinePoints != null && item.sparklinePoints!.length >= 2;
    final sparkSig = computeDataSignature();

    Widget buildDeltaBadge() => _buildDeltaTrendPill(
      context,
      deltaText: item.deltaText,
      isFavorable: item.deltaIsFavorable ?? true,
      isDark: isDark,
      fontSize: 9,
    );

    Widget buildSpark({required double height}) {
      if (!hasSpark) return const SizedBox.shrink();
      return _AnimatedMiniSparkline(
        points: item.sparklinePoints!,
        animationSignature: sparkSig,
        color: accent,
        height: height,
        isDark: isDark,
      );
    }

    Widget buildAnimatedValue({required double fontSize}) {
      final textStyle = TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.bold,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: valueColor,
      );
      final numVal = item.numericValue;
      final builder = item.animatedValueBuilder;
      if (numVal == null || builder == null) {
        return _buildSmoothValueText(
          keyId:
              '${widget.horizontalWideLayout ? "wide:" : ""}${item.label}:${item.value}',
          text: item.value,
          duration: colorDuration,
          style: textStyle,
        );
      }
      return AnimatedBuilder(
        animation: curved,
        builder: (context, _) {
          final t = resolveAnimationProgress(context);
          final lerped = unityLerp(0.0, numVal, t);
          final display = t >= 0.9999 ? item.value : builder(lerped);
          return Align(
            alignment: Alignment.centerLeft,
            child: Text(
              display,
              style: textStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          );
        },
      );
    }

    return AnimatedContainer(
      duration: colorDuration,
      curve: kDhkpSilkySmoothCurve,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor),
      ),
      child: widget.horizontalWideLayout
          ? Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildHeader(accent, 5),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Flexible(child: buildAnimatedValue(fontSize: 15)),
                          if (item.deltaText != null) ...[
                            const SizedBox(width: 6),
                            Flexible(child: buildDeltaBadge()),
                          ],
                        ],
                      ),
                      _buildSubLabel(),
                    ],
                  ),
                ),
                if (hasSpark) ...[
                  const SizedBox(width: 10),
                  SizedBox(width: 92, child: buildSpark(height: 34)),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildHeader(accent, 4),
                    const SizedBox(height: 4),
                    buildAnimatedValue(fontSize: 14.5),
                    if (item.deltaText != null) ...[
                      const SizedBox(height: 4),
                      buildDeltaBadge(),
                    ],
                    const SizedBox(height: 2),
                    _buildSubLabel(),
                  ],
                ),
                if (hasSpark)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: buildSpark(height: 24),
                  ),
              ],
            ),
    );
  }
}

class DhkpSemiCircularGaugeCard extends StatefulWidget {
  final DhkpGaugeSummary summary;
  final bool isDark;
  final bool compactHorizontal;

  const DhkpSemiCircularGaugeCard({
    super.key,
    required this.summary,
    required this.isDark,
    this.compactHorizontal = false,
  });

  @override
  State<DhkpSemiCircularGaugeCard> createState() =>
      _DhkpSemiCircularGaugeCardState();
}

class _DhkpSemiCircularGaugeCardState
    extends DhkpZeroOriginAnimState<DhkpSemiCircularGaugeCard> {
  @override
  Duration get animationDuration => kDhkpGaugeSweepDuration;

  @override
  String computeDataSignature() {
    final s = widget.summary;
    return '${s.scopeTitle}|${s.tahun}|${s.achievedPct.toStringAsFixed(4)}|'
        '${s.paidNominal}|${s.targetNominal}|${s.paidCount}|${s.totalCount}';
  }

  Widget _buildYearBadge(Color gaugeColor, {required double verticalPad}) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6, vertical: verticalPad),
      decoration: BoxDecoration(
        color: gaugeColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        widget.summary.tahun,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.bold,
          color: gaugeColor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final summary = widget.summary;
    final isDark = widget.isDark;
    final compactHorizontal = widget.compactHorizontal;
    final colorScheme = Theme.of(context).colorScheme;
    final paidTone = AppSemanticColors.of(context, AppBadgeTone.paid);
    final warnTone = AppSemanticColors.of(context, AppBadgeTone.warning);
    final isAmoled = isDark && colorScheme.surface == Colors.black;
    final containerDuration = AppMotion.resolve(context, AppMotion.complex);

    final gaugeColor = summary.achievedPct >= 80
        ? paidTone.foreground
        : (summary.achievedPct >= 45
              ? (isDark
                    ? summary.accentColor.shade300
                    : summary.accentColor.shade600)
              : warnTone.foreground);

    final cardBg = isAmoled
        ? const Color(0xFF0E1117)
        : (isDark ? colorScheme.surfaceContainerLow : Colors.white);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.grey.shade200;

    Widget buildGaugeWidget({
      required double width,
      required double height,
      required double displayPct,
    }) {
      return SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: DhkpSemiCircularGaugePainter(
            displayPct: displayPct,
            accentColor: gaugeColor,
            isDark: isDark,
          ),
          child: Align(
            alignment: const Alignment(0, 0.34),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${displayPct.toStringAsFixed(1)}%',
                  style: TextStyle(
                    fontSize: compactHorizontal ? 16 : 20,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: isDark ? Colors.white : Colors.grey.shade900,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  'REALISASI',
                  style: TextStyle(
                    fontSize: compactHorizontal ? 7.5 : 8.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: gaugeColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget buildDeltaChip() => _buildDeltaTrendPill(
      context,
      deltaText: summary.deltaText,
      isFavorable: summary.deltaIsFavorable,
      isDark: isDark,
      fontSize: 9.5,
    );

    return AnimatedBuilder(
      animation: curved,
      builder: (context, _) {
        final t = resolveAnimationProgress(context);
        final displayPct = unityLerp(0.0, summary.achievedPct, t);
        final displayPaidNominal = unityLerp(
          0.0,
          summary.paidNominal.toDouble(),
          t,
        ).round();
        final displayTargetNominal = unityLerp(
          0.0,
          summary.targetNominal.toDouble(),
          t,
        ).round();
        final displayPaidCount = unityLerp(
          0.0,
          summary.paidCount.toDouble(),
          t,
        ).round();
        final displayTotalCount = unityLerp(
          0.0,
          summary.totalCount.toDouble(),
          t,
        ).round();

        return AnimatedContainer(
          duration: containerDuration,
          curve: kDhkpSilkySmoothCurve,
          padding: EdgeInsets.symmetric(
            horizontal: compactHorizontal ? 12 : 14,
            vertical: compactHorizontal ? 10 : 12,
          ),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: borderColor),
          ),
          child: compactHorizontal
              ? Row(
                  children: [
                    buildGaugeWidget(
                      width: 116,
                      height: 78,
                      displayPct: displayPct,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  summary.scopeTitle,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? Colors.grey.shade200
                                        : Colors.grey.shade800,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (summary.tahun.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                _buildYearBadge(gaugeColor, verticalPad: 1),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            formatRupiah(displayPaidNominal),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: isDark
                                  ? Colors.white
                                  : Colors.grey.shade900,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Target: Rp ${formatShortRupiah(displayTargetNominal)} • $displayPaidCount/$displayTotalCount objek',
                            style: TextStyle(
                              fontSize: 10,
                              color: isDark
                                  ? Colors.grey.shade400
                                  : Colors.grey.shade700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (summary.deltaText != null) ...[
                            const SizedBox(height: 5),
                            buildDeltaChip(),
                          ],
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.speed_rounded, size: 15, color: gaugeColor),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            summary.scopeTitle,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.grey.shade200
                                  : Colors.grey.shade800,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (summary.tahun.isNotEmpty)
                          _buildYearBadge(gaugeColor, verticalPad: 1.5),
                      ],
                    ),
                    const SizedBox(height: 4),
                    buildGaugeWidget(
                      width: 170,
                      height: 96,
                      displayPct: displayPct,
                    ),
                    if (summary.deltaText != null) ...[
                      const SizedBox(height: 2),
                      buildDeltaChip(),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'Masuk: Rp ${formatShortRupiah(displayPaidNominal)}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.grey.shade300
                                  : Colors.grey.shade700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$displayPaidCount/$displayTotalCount SPPT',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: isDark
                                ? Colors.grey.shade400
                                : Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _AnimatedMiniSparkline extends StatefulWidget {
  final List<double> points;
  final String animationSignature;
  final Color color;
  final double height;
  final bool isDark;

  const _AnimatedMiniSparkline({
    required this.points,
    this.animationSignature = '',
    required this.color,
    required this.height,
    required this.isDark,
  });

  @override
  State<_AnimatedMiniSparkline> createState() => _AnimatedMiniSparklineState();
}

class _AnimatedMiniSparklineState
    extends DhkpZeroOriginAnimState<_AnimatedMiniSparkline> {
  @override
  Duration get animationDuration => kDhkpSparklineAnimDuration;

  @override
  String computeDataSignature() =>
      '${widget.animationSignature}|${widget.points.join(",")}';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: curved,
      builder: (context, _) {
        final t = resolveAnimationProgress(context);
        return SizedBox(
          height: widget.height,
          width: double.infinity,
          child: CustomPaint(
            painter: DhkpMiniSparklinePainter(
              points: widget.points,
              color: widget.color,
              progress: t,
              isDark: widget.isDark,
            ),
          ),
        );
      },
    );
  }
}
