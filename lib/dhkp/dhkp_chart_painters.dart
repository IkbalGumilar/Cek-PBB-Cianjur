import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../tagihan_result.dart' show formatRupiah;
import '../unity_lerp_widgets.dart' show unityLerp;
import 'dhkp_grafik_analytics.dart';

/// Kelas dasar abstrak untuk seluruh [CustomPainter] grafik DHKP.
/// Menyediakan utilitas bersama bertanda `@protected` untuk grid sumbu Y,
/// kurva kubik monotonik beranimasi, garis putus-putus, dan cangkang kartu tooltip.
abstract class BaseDhkpChartPainter extends CustomPainter {
  final bool isDark;

  const BaseDhkpChartPainter({required this.isDark});

  /// Menggambar garis grid horizontal dan label skala sumbu Y di sebelah kiri area grafik.
  @protected
  void drawHorizontalYGrid({
    required Canvas canvas,
    required double left,
    required double right,
    required double top,
    required double chartHeight,
    required int divisions,
    required double maxValue,
    required String Function(int stepIndex, double value) labelBuilder,
    double labelPadding = 6.0,
    double labelFontSize = 8.5,
    FontWeight labelFontWeight = FontWeight.w500,
    bool tabularFigures = false,
    bool drawLabels = true,
    Color? baselineColor,
  }) {
    if (chartHeight <= 0 || divisions <= 0) return;

    final gridPaint = Paint()
      ..color = isDark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.06)
      ..strokeWidth = 0.8;

    final resolvedBaselineColor =
        baselineColor ?? (isDark ? Colors.white24 : Colors.black26);
    final baselinePaint = Paint()
      ..color = resolvedBaselineColor
      ..strokeWidth = 1.0;

    final labelStyle = TextStyle(
      fontSize: labelFontSize,
      fontWeight: labelFontWeight,
      fontFeatures: tabularFigures ? const [FontFeature.tabularFigures()] : null,
      color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
    );

    final maxLabelWidth = math.max(0.0, left - labelPadding);

    for (int k = 0; k <= divisions; k++) {
      final ratio = k / divisions;
      final y = top + chartHeight * (1.0 - ratio);

      canvas.drawLine(
        Offset(left, y),
        Offset(right, y),
        k == 0 ? baselinePaint : gridPaint,
      );

      if (drawLabels && maxLabelWidth > 0) {
        final val = maxValue * ratio;
        final label = labelBuilder(k, val);
        final tp = TextPainter(
          text: TextSpan(text: label, style: labelStyle),
          textAlign: TextAlign.right,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: maxLabelWidth);
        tp.paint(
          canvas,
          Offset(left - labelPadding - tp.width, y - tp.height / 2),
        );
      }
    }
  }

  /// Menggambar kurva kubik monotonik beserta isian area gradien, efek kilau opsional,
  /// dan pemotongan progres animasi `[0..1]`, lalu mengembalikan posisi ujung garis aktif.
  @protected
  Offset? drawMonotoneAnimatedCurve({
    required Canvas canvas,
    required List<Offset> points,
    required double progress,
    required Paint strokePaint,
    Path? prebuiltLinePath,
    Path? prebuiltAreaPath,
    double? minY,
    double? maxY,
    double? baselineY,
    Paint? areaPaint,
    Paint? glowPaint,
    bool isDashed = false,
    double? clipLeft,
    double? clipBottom,
    double completeThreshold = 0.9999,
  }) {
    if (points.length < 2) return points.isEmpty ? null : points.first;
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0.001) return null;

    final linePath =
        prebuiltLinePath ??
        buildMonotoneCubicPath(
          points,
          minY: minY ?? 0.0,
          maxY: maxY ?? baselineY ?? 0.0,
        );
    final areaPath = areaPaint != null
        ? (prebuiltAreaPath ??
              buildAreaPath(linePath, points, baselineY ?? maxY ?? 0.0))
        : null;

    if (p >= completeThreshold) {
      if (areaPaint != null && areaPath != null) {
        canvas.drawPath(areaPath, areaPaint);
      }
      if (glowPaint != null) {
        canvas.drawPath(linePath, glowPaint);
      }
      final finalStroke = isDashed ? extractDashedPath(linePath) : linePath;
      canvas.drawPath(finalStroke, strokePaint);
      return points.last;
    }

    final sliced = slicePathToProgress(linePath, p);
    final tipPos = sliced.tip;
    if (areaPaint != null && areaPath != null && tipPos != null) {
      canvas.save();
      canvas.clipRect(
        Rect.fromLTRB(
          clipLeft ?? 0.0,
          0.0,
          tipPos.dx + 0.5,
          clipBottom ?? baselineY ?? (maxY ?? 0.0),
        ),
      );
      canvas.drawPath(areaPath, areaPaint);
      canvas.restore();
    }
    if (glowPaint != null) {
      canvas.drawPath(sliced.path, glowPaint);
    }
    final finalStroke = isDashed ? extractDashedPath(sliced.path) : sliced.path;
    canvas.drawPath(finalStroke, strokePaint);
    return tipPos;
  }

  /// Menggambar cangkang kartu tooltip gelap mengambang beserta bayangan dan tepian aksen.
  @protected
  void drawTooltipShell({
    required Canvas canvas,
    required Rect rect,
    required Color accentColor,
    required double opacity,
    double borderRadius = 10.0,
    double shadowAlpha = 0.22,
    double shadowBlur = 6.0,
    double borderAlpha = 0.55,
  }) {
    paintTooltipShell(
      canvas: canvas,
      rect: rect,
      accentColor: accentColor,
      opacity: opacity,
      borderRadius: borderRadius,
      shadowAlpha: shadowAlpha,
      shadowBlur: shadowBlur,
      borderAlpha: borderAlpha,
    );
  }

  /// Utilitas statis cangkang tooltip agar dapat digunakan oleh [BaseDhkpChartPainter]
  /// maupun [BaseTrendTooltipRenderer] dari satu sumber kebenaran.
  static void paintTooltipShell({
    required Canvas canvas,
    required Rect rect,
    required Color accentColor,
    required double opacity,
    double borderRadius = 10.0,
    double shadowAlpha = 0.22,
    double shadowBlur = 6.0,
    double borderAlpha = 0.55,
  }) {
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(borderRadius));
    canvas.drawRRect(
      rrect.shift(const Offset(0, 3)),
      Paint()
        ..color = Colors.black.withValues(alpha: shadowAlpha * opacity)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadowBlur),
    );
    canvas.drawRRect(
      rrect,
      Paint()..color = const Color(0xFF141824).withValues(alpha: 0.95 * opacity),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = accentColor.withValues(alpha: borderAlpha * opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  /// Kurva Fritsch-Carlson Monotone Cubic Hermite agar naik-turun mulus tanpa overshoot di baseline 0.
  static Path buildMonotoneCubicPath(
    List<Offset> points, {
    required double minY,
    required double maxY,
  }) {
    final path = Path();
    if (points.isEmpty) return path;
    path.moveTo(points.first.dx, points.first.dy);
    if (points.length == 1) return path;
    if (points.length == 2) {
      path.lineTo(points[1].dx, points[1].dy);
      return path;
    }

    final n = points.length;
    final dx = List<double>.filled(n - 1, 0.0);
    final slopes = List<double>.filled(n - 1, 0.0);
    for (int i = 0; i < n - 1; i++) {
      final deltaX = points[i + 1].dx - points[i].dx;
      dx[i] = deltaX;
      slopes[i] = deltaX.abs() > 1e-6
          ? (points[i + 1].dy - points[i].dy) / deltaX
          : 0.0;
    }

    final tangents = List<double>.filled(n, 0.0);
    tangents[0] = slopes[0];
    tangents[n - 1] = slopes[n - 2];
    for (int i = 1; i < n - 1; i++) {
      final prev = slopes[i - 1];
      final next = slopes[i];
      if (prev == 0.0 || next == 0.0 || (prev > 0) != (next > 0)) {
        tangents[i] = 0.0;
      } else {
        tangents[i] = (prev + next) * 0.5;
      }
    }

    for (int i = 0; i < n - 1; i++) {
      final s = slopes[i];
      if (s.abs() < 1e-9) {
        tangents[i] = 0.0;
        tangents[i + 1] = 0.0;
      } else {
        final a = tangents[i] / s;
        final b = tangents[i + 1] / s;
        final sq = a * a + b * b;
        if (sq > 9.0) {
          final scale = 3.0 / math.sqrt(sq);
          tangents[i] = scale * a * s;
          tangents[i + 1] = scale * b * s;
        }
      }
    }

    for (int i = 0; i < n - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final h = dx[i];
      final cp1x = p0.dx + h / 3.0;
      final cp1y = (p0.dy + tangents[i] * h / 3.0).clamp(minY, maxY);
      final cp2x = p1.dx - h / 3.0;
      final cp2y = (p1.dy - tangents[i + 1] * h / 3.0).clamp(minY, maxY);
      path.cubicTo(cp1x, cp1y, cp2x, cp2y, p1.dx, p1.dy);
    }
    return path;
  }

  /// Menutup [linePath] ke [baselineY] menjadi path poligon area untuk isian gradien.
  static Path buildAreaPath(
    Path linePath,
    List<Offset> points,
    double baselineY,
  ) {
    return Path()
      ..addPath(linePath, Offset.zero)
      ..lineTo(points.last.dx, baselineY)
      ..lineTo(points.first.dx, baselineY)
      ..close();
  }

  /// Memotong path kurva sesuai progress animasi `[0..1]` dan mengembalikan posisi ujung penarikan garis.
  static ({Path path, Offset? tip}) slicePathToProgress(
    Path fullPath,
    double progress,
  ) {
    final metrics = fullPath.computeMetrics().toList();
    final totalLen = metrics.fold<double>(0.0, (sum, m) => sum + m.length);
    if (totalLen <= 0) return (path: Path(), tip: null);
    var remaining = totalLen * progress;
    final drawnPath = Path();
    Offset? tip;
    for (final metric in metrics) {
      if (remaining <= 0) break;
      if (remaining >= metric.length) {
        drawnPath.addPath(metric.extractPath(0.0, metric.length), Offset.zero);
        tip = metric.getTangentForOffset(metric.length)?.position ?? tip;
        remaining -= metric.length;
      } else {
        drawnPath.addPath(metric.extractPath(0.0, remaining), Offset.zero);
        tip = metric.getTangentForOffset(remaining)?.position ?? tip;
        remaining = 0.0;
      }
    }
    return (path: drawnPath, tip: tip);
  }

  /// Mengubah path kurva solid menjadi segmen putus-putus untuk seri pembanding historis.
  static Path extractDashedPath(
    Path source, {
    double dashLength = 6.0,
    double gapLength = 4.5,
  }) {
    final dashed = Path();
    for (final metric in source.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final segEnd = math.min(dist + dashLength, metric.length);
        dashed.addPath(metric.extractPath(dist, segEnd), Offset.zero);
        dist += dashLength + gapLength;
      }
    }
    return dashed;
  }

  /// Menggambar garis lurus putus-putus dari [start] menuju [end].
  static void drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint, {
    double dashLength = 5.0,
    double gapLength = 4.0,
  }) {
    final delta = end - start;
    final totalLen = delta.distance;
    if (totalLen <= 0) return;
    final dir = delta / totalLen;
    var dist = 0.0;
    while (dist < totalLen) {
      final segEnd = math.min(dist + dashLength, totalLen);
      canvas.drawLine(start + dir * dist, start + dir * segEnd, paint);
      dist += dashLength + gapLength;
    }
  }

  @protected
  static bool doubleListEquals(List<double> a, List<double> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > 1e-6) return false;
    }
    return true;
  }

  @protected
  static bool intListEquals(List<int> a, List<int> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @protected
  static bool stringSetEquals(Set<String>? a, Set<String>? b) {
    if (identical(a, b)) return true;
    final emptyA = a == null || a.isEmpty;
    final emptyB = b == null || b.isEmpty;
    if (emptyA && emptyB) return true;
    if (a == null || b == null) return false;
    if (a.length != b.length) return false;
    return a.containsAll(b);
  }
}

/// Kontrak polimorfik untuk perender tooltip mengambang pada grafik tren.
abstract interface class ITrendTooltipRenderer {
  void render(Canvas canvas);
}

/// Value object batas viewport penempatan tooltip di dalam kanvas grafik.
class TrendTooltipBounds {
  final double minX;
  final double maxX;
  final double minY;
  final double maxY;

  const TrendTooltipBounds({
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
  });

  double get width => math.max(0.0, maxX - minX);
}

/// Kelas dasar abstrak (Template Method) untuk merender tooltip mengambang grafik tren.
/// Menyatukan layout judul, penguncian koordinat, dan penggambaran cangkang kartu gelap.
abstract class BaseTrendTooltipRenderer implements ITrendTooltipRenderer {
  final String title;
  final Color accentColor;
  final double opacity;
  final TrendTooltipBounds bounds;

  const BaseTrendTooltipRenderer({
    required this.title,
    required this.accentColor,
    required this.opacity,
    required this.bounds,
  });

  @protected
  double get horizontalPadding => 10.0;

  @protected
  double get verticalPadding => 6.0;

  @protected
  FontWeight get titleFontWeight => FontWeight.w600;

  @protected
  double get shadowAlpha => 0.22;

  @protected
  double get shadowBlur => 6.0;

  @protected
  double get borderAlpha => 0.55;

  @protected
  TextPainter buildTitlePainter() {
    return TextPainter(
      text: TextSpan(
        text: title,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: titleFontWeight,
          color: const Color(0xFF94A3B8).withValues(alpha: opacity),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  /// Menghitung ukuran kartu setelah melakukan layout teks internal.
  @protected
  Size layoutContent(TextPainter titlePainter);

  /// Menghitung koordinat kiri-atas kartu yang telah dikunci ke dalam [bounds].
  @protected
  Offset computeOrigin(Size cardSize);

  /// Menggambar seluruh konten di dalam [cardRect].
  @protected
  void paintContent(Canvas canvas, Rect cardRect, TextPainter titlePainter);

  @override
  void render(Canvas canvas) {
    final titlePainter = buildTitlePainter();
    final cardSize = layoutContent(titlePainter);
    final origin = computeOrigin(cardSize);
    final rect = Rect.fromLTWH(
      origin.dx,
      origin.dy,
      cardSize.width,
      cardSize.height,
    );
    BaseDhkpChartPainter.paintTooltipShell(
      canvas: canvas,
      rect: rect,
      accentColor: accentColor,
      opacity: opacity,
      shadowAlpha: shadowAlpha,
      shadowBlur: shadowBlur,
      borderAlpha: borderAlpha,
    );
    paintContent(canvas, rect, titlePainter);
  }
}

/// Perender tooltip untuk grafik tren 1 seri (judul bulan, nominal utama, rincian objek).
class SingleSeriesTooltipRenderer extends BaseTrendTooltipRenderer {
  final Offset anchor;
  final String nominalText;
  final String detailText;

  TextPainter? _valPainter;
  TextPainter? _subPainter;

  SingleSeriesTooltipRenderer({
    required this.anchor,
    required super.title,
    required this.nominalText,
    required this.detailText,
    required super.accentColor,
    required super.opacity,
    required super.bounds,
  });

  @override
  Size layoutContent(TextPainter titlePainter) {
    final valPainter = TextPainter(
      text: TextSpan(
        text: nominalText,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: Colors.white.withValues(alpha: opacity),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final subPainter = TextPainter(
      text: TextSpan(
        text: detailText,
        style: TextStyle(
          fontSize: 9.0,
          fontWeight: FontWeight.w500,
          color: accentColor.withValues(alpha: 0.9 * opacity),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    _valPainter = valPainter;
    _subPainter = subPainter;

    final contentW = math.max(
      titlePainter.width,
      math.max(valPainter.width, subPainter.width),
    );
    final pillW = contentW + horizontalPadding * 2;
    final pillH =
        titlePainter.height +
        valPainter.height +
        subPainter.height +
        verticalPadding * 2 +
        2;
    return Size(pillW, pillH);
  }

  @override
  Offset computeOrigin(Size cardSize) {
    final maxLeft = math.max(bounds.minX, bounds.maxX - cardSize.width);
    final pillX = (anchor.dx - cardSize.width / 2).clamp(bounds.minX, maxLeft);

    var pillY = anchor.dy - cardSize.height - 12.0;
    if (pillY < bounds.minY) {
      pillY = math.min(bounds.maxY - cardSize.height, anchor.dy + 12.0);
    }
    pillY = math.max(bounds.minY, pillY);
    return Offset(pillX, pillY);
  }

  @override
  void paintContent(Canvas canvas, Rect cardRect, TextPainter titlePainter) {
    final valPainter = _valPainter!;
    final subPainter = _subPainter!;
    var dy = cardRect.top + verticalPadding;
    final dx = cardRect.left + horizontalPadding;
    titlePainter.paint(canvas, Offset(dx, dy));
    dy += titlePainter.height + 1;
    valPainter.paint(canvas, Offset(dx, dy));
    dy += valPainter.height + 1;
    subPainter.paint(canvas, Offset(dx, dy));
  }
}

/// Perender tooltip komparatif multi-seri (maks. 5 baris terurut + indikator garis).
class MultiSeriesTooltipRenderer extends BaseTrendTooltipRenderer {
  static const int _maxRows = 5;
  static const double _swatchW = 14.0;
  static const double _gapAfterSwatch = 6.0;
  static const double _gapLabelToVal = 12.0;

  final double guideX;
  final double anchorY;
  final List<DhkpTrendSeries> rows;
  final int monthIndex;
  final String? focusedSeriesId;
  final double chartMidX;

  List<({DhkpTrendSeries series, TextPainter label, TextPainter value})>
  _rowPainters = const [];
  TextPainter? _extraPainter;

  MultiSeriesTooltipRenderer({
    required this.guideX,
    required this.anchorY,
    required super.title,
    required this.rows,
    required this.monthIndex,
    required this.focusedSeriesId,
    required super.accentColor,
    required super.opacity,
    required super.bounds,
    required this.chartMidX,
  });

  @override
  double get verticalPadding => 7.0;

  @override
  FontWeight get titleFontWeight => FontWeight.w700;

  @override
  double get shadowAlpha => 0.25;

  @override
  double get shadowBlur => 7.0;

  @override
  double get borderAlpha => 0.45;

  @override
  Size layoutContent(TextPainter titlePainter) {
    final visibleRows = rows.take(_maxRows).toList();
    final extraCount = rows.length - visibleRows.length;

    final builtRows =
        <({DhkpTrendSeries series, TextPainter label, TextPainter value})>[];
    var maxLabelW = 0.0;
    var maxValW = 0.0;

    for (final s in visibleRows) {
      final nom = monthIndex < s.monthlyNominal.length
          ? s.monthlyNominal[monthIndex]
          : 0;
      final isFocused = focusedSeriesId == s.id;
      final lp = TextPainter(
        text: TextSpan(
          text: s.label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: isFocused ? FontWeight.bold : FontWeight.w600,
            color: (isFocused ? Colors.white : const Color(0xFFE2E8F0))
                .withValues(alpha: opacity),
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 105);

      final vp = TextPainter(
        text: TextSpan(
          text: nom > 0 ? formatShortRupiah(nom) : 'Rp 0',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: isFocused ? FontWeight.bold : FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: Colors.white.withValues(alpha: opacity),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      maxLabelW = math.max(maxLabelW, lp.width);
      maxValW = math.max(maxValW, vp.width);
      builtRows.add((series: s, label: lp, value: vp));
    }

    TextPainter? extraPainter;
    if (extraCount > 0) {
      extraPainter = TextPainter(
        text: TextSpan(
          text: '+$extraCount lainnya (ketuk legend untuk fokus)',
          style: TextStyle(
            fontSize: 8.5,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF94A3B8).withValues(alpha: opacity),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    }

    _rowPainters = builtRows;
    _extraPainter = extraPainter;

    final rowsWidth =
        _swatchW + _gapAfterSwatch + maxLabelW + _gapLabelToVal + maxValW;
    final contentW = math.max(
      titlePainter.width,
      math.max(rowsWidth, extraPainter?.width ?? 0.0),
    );
    final availW = math.max(120.0, bounds.width);
    final pillW = math.min(availW, contentW + horizontalPadding * 2);

    var rowsH = 0.0;
    for (final r in builtRows) {
      rowsH += math.max(r.label.height, r.value.height) + 3.0;
    }
    final pillH =
        titlePainter.height +
        4.0 +
        rowsH +
        (extraPainter != null ? extraPainter.height + 2.0 : 0.0) +
        verticalPadding * 2;
    return Size(pillW, pillH);
  }

  @override
  Offset computeOrigin(Size cardSize) {
    final maxLeft = math.max(bounds.minX, bounds.maxX - cardSize.width);
    final preferredX = guideX > chartMidX
        ? guideX - cardSize.width - 12.0
        : guideX + 12.0;
    final pillX = preferredX.clamp(bounds.minX, maxLeft);

    var pillY = anchorY - cardSize.height / 2;
    if (pillY < bounds.minY) pillY = bounds.minY;
    if (pillY + cardSize.height > bounds.maxY) {
      pillY = math.max(bounds.minY, bounds.maxY - cardSize.height);
    }
    return Offset(pillX, pillY);
  }

  @override
  void paintContent(Canvas canvas, Rect cardRect, TextPainter titlePainter) {
    final dx = cardRect.left + horizontalPadding;
    var dy = cardRect.top + verticalPadding;
    titlePainter.paint(canvas, Offset(dx, dy));
    dy += titlePainter.height + 4.0;

    for (final r in _rowPainters) {
      final rowH = math.max(r.label.height, r.value.height);
      final midY = dy + rowH / 2;
      final swPaint = Paint()
        ..color = r.series.color.withValues(alpha: opacity)
        ..strokeWidth = r.series.isDashed ? 2.0 : 2.6
        ..strokeCap = StrokeCap.round;
      if (r.series.isDashed) {
        BaseDhkpChartPainter.drawDashedLine(
          canvas,
          Offset(dx, midY),
          Offset(dx + _swatchW, midY),
          swPaint,
          dashLength: 4.0,
          gapLength: 2.5,
        );
      } else {
        canvas.drawLine(Offset(dx, midY), Offset(dx + _swatchW, midY), swPaint);
      }
      r.label.paint(canvas, Offset(dx + _swatchW + _gapAfterSwatch, dy));
      r.value.paint(
        canvas,
        Offset(cardRect.right - horizontalPadding - r.value.width, dy),
      );
      dy += rowH + 3.0;
    }

    final extra = _extraPainter;
    if (extra != null) {
      extra.paint(canvas, Offset(dx, dy + 1.0));
    }
  }
}

/// Painter mini sparkline untuk kartu KPI DHKP yang menggunakan kurva monotonik bersama.
class DhkpMiniSparklinePainter extends BaseDhkpChartPainter {
  final List<double> points;
  final Color color;
  final double progress;

  const DhkpMiniSparklinePainter({
    required this.points,
    required this.color,
    required this.progress,
    required super.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    if (points.length < 2 || size.width <= 8 || size.height <= 6 || p <= 0.001) {
      return;
    }

    var minVal = points.first;
    var maxVal = points.first;
    for (final v in points) {
      if (v < minVal) minVal = v;
      if (v > maxVal) maxVal = v;
    }

    final span = (maxVal - minVal).abs();
    const hPad = 3.5;
    const topPad = 4.0;
    const bottomPad = 3.0;
    final usableW = size.width - hPad * 2;
    final usableH = size.height - topPad - bottomPad;
    if (usableW <= 0 || usableH <= 0) return;

    final offsets = <Offset>[];
    for (int i = 0; i < points.length; i++) {
      final tX = i / (points.length - 1);
      final tY = span > 1e-6 ? ((points[i] - minVal) / span) : 0.5;
      final x = hPad + usableW * tX;
      final y = topPad + usableH * (1.0 - tY);
      offsets.add(Offset(x, y));
    }

    final areaAlphaScale = unityLerp(0.0, 1.0, p);
    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: (isDark ? 0.28 : 0.20) * areaAlphaScale),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 1.9
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final tip =
        drawMonotoneAnimatedCurve(
          canvas: canvas,
          points: offsets,
          progress: p,
          strokePaint: linePaint,
          minY: topPad,
          maxY: size.height - bottomPad,
          baselineY: size.height,
          areaPaint: areaPaint,
          clipLeft: 0.0,
          clipBottom: size.height,
          completeThreshold: 0.999,
        ) ??
        offsets.first;

    final dotAlpha = unityLerp(0.0, 1.0, (p * 3.0).clamp(0.0, 1.0));
    canvas.drawCircle(
      tip,
      4.2,
      Paint()
        ..color = color.withValues(alpha: (isDark ? 0.30 : 0.22) * dotAlpha),
    );
    canvas.drawCircle(
      tip,
      2.2,
      Paint()..color = color.withValues(alpha: dotAlpha),
    );
  }

  @override
  bool shouldRepaint(covariant DhkpMiniSparklinePainter oldDelegate) {
    return !BaseDhkpChartPainter.doubleListEquals(oldDelegate.points, points) ||
        oldDelegate.color != color ||
        oldDelegate.progress != progress ||
        oldDelegate.isDark != isDark;
  }
}

/// Painter busur setengah lingkaran (semi-circular gauge) capaian realisasi DHKP.
class DhkpSemiCircularGaugePainter extends BaseDhkpChartPainter {
  final double displayPct;
  final Color accentColor;

  const DhkpSemiCircularGaugePainter({
    required this.displayPct,
    required this.accentColor,
    required super.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.77);
    final radius = math.min(size.width * 0.43, size.height * 0.65) - 4;
    if (radius <= 12) return;

    const startAngle = math.pi * 0.92;
    const totalSweep = math.pi * 1.16;
    final ratio = (displayPct / 100.0).clamp(0.0, 1.0);
    final activeSweep = totalSweep * ratio;
    final strokeW = radius >= 54 ? 9.5 : 7.5;
    final arcRect = Rect.fromCircle(center: center, radius: radius);

    // Segmented inner ticks ala performance dashboard gauge
    const tickCount = 24;
    final innerR = radius - strokeW * 0.78;
    final outerTickR = innerR - 4.5;
    for (int i = 0; i <= tickCount; i++) {
      final t = i / tickCount;
      final angle = startAngle + totalSweep * t;
      final isMajor = i % 4 == 0;
      final len = isMajor ? 5.0 : 3.0;
      final cosA = math.cos(angle);
      final sinA = math.sin(angle);
      final fillDelta = ((ratio - t) / (1.0 / tickCount)).clamp(0.0, 1.0);
      final baseTickAlpha = isDark ? 0.14 : 0.12;
      final activeTickAlpha = isDark ? 0.78 : 0.68;
      final tickColor = Color.lerp(
        (isDark ? Colors.white : Colors.black).withValues(alpha: baseTickAlpha),
        accentColor.withValues(alpha: activeTickAlpha),
        fillDelta,
      )!;
      final tickPaint = Paint()
        ..color = tickColor
        ..strokeWidth = isMajor ? 1.5 : 1.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(
          center.dx + (outerTickR + len) * cosA,
          center.dy + (outerTickR + len) * sinA,
        ),
        Offset(center.dx + outerTickR * cosA, center.dy + outerTickR * sinA),
        tickPaint,
      );
    }

    // Track arc
    final trackPaint = Paint()
      ..color = isDark
          ? Colors.white.withValues(alpha: 0.10)
          : Colors.black.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, startAngle, totalSweep, false, trackPaint);

    // Active progress arc + subtle halo + terminal knob
    if (activeSweep > 0.008) {
      final glowPaint = Paint()
        ..color = accentColor.withValues(alpha: isDark ? 0.22 : 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW + 4.5
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(arcRect, startAngle, activeSweep, false, glowPaint);

      final hsl = HSLColor.fromColor(accentColor);
      final startShade = hsl
          .withLightness((hsl.lightness + 0.08).clamp(0.25, 0.80))
          .toColor();
      final activePaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [startShade, accentColor],
        ).createShader(arcRect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(arcRect, startAngle, activeSweep, false, activePaint);
    }

    final tipAngle = startAngle + activeSweep;
    final tipPos = Offset(
      center.dx + radius * math.cos(tipAngle),
      center.dy + radius * math.sin(tipAngle),
    );
    final knobR = strokeW * 0.56;
    canvas.drawCircle(tipPos, knobR + 1.5, Paint()..color = accentColor);
    canvas.drawCircle(
      tipPos,
      knobR * 0.65,
      Paint()..color = isDark ? const Color(0xFF0E1117) : Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant DhkpSemiCircularGaugePainter oldDelegate) {
    return (oldDelegate.displayPct - displayPct).abs() > 1e-4 ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.isDark != isDark;
  }
}

/// Painter untuk menggambar garis grid horizontal dan label skala sumbu Y (ala Word / Excel).
class ColumnChartGridPainter extends BaseDhkpChartPainter {
  final double maxVal;
  final double topOffset;
  final double bottomOffset;
  final double leftMargin;
  final double rightMargin;
  final String Function(double)? yAxisFormatter;

  ColumnChartGridPainter({
    required this.maxVal,
    required super.isDark,
    required this.topOffset,
    required this.bottomOffset,
    required this.leftMargin,
    required this.rightMargin,
    this.yAxisFormatter,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final chartHeight = size.height - topOffset - bottomOffset;
    if (chartHeight <= 0) return;

    drawHorizontalYGrid(
      canvas: canvas,
      left: leftMargin,
      right: size.width - rightMargin,
      top: topOffset,
      chartHeight: chartHeight,
      divisions: 4,
      maxValue: maxVal,
      drawLabels: leftMargin >= 28.0,
      labelPadding: 6.0,
      labelFontSize: 8.5,
      labelFontWeight: FontWeight.w500,
      baselineColor: isDark ? Colors.white24 : Colors.black26,
      labelBuilder: (k, val) {
        if (yAxisFormatter != null) return yAxisFormatter!(val);
        if (maxVal <= 100.0) return '${val.round()}%';
        if (k == 0) return '0';
        return formatShortRupiah(val.round());
      },
    );
  }

  @override
  bool shouldRepaint(covariant ColumnChartGridPainter oldDelegate) {
    return oldDelegate.maxVal != maxVal ||
        oldDelegate.isDark != isDark ||
        oldDelegate.topOffset != topOffset ||
        oldDelegate.bottomOffset != bottomOffset ||
        oldDelegate.leftMargin != leftMargin ||
        oldDelegate.rightMargin != rightMargin;
  }
}

/// Painter untuk menggambar label sumbu X yang presisi 100% simetris di garis tengah batang.
class SlantedLabelPainter extends BaseDhkpChartPainter {
  final String label;
  final bool rotate;
  final bool isSelected;
  final Color color1;
  final double fontSize;

  SlantedLabelPainter({
    required this.label,
    required this.rotate,
    required this.isSelected,
    required super.isDark,
    required this.color1,
    required this.fontSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2.0;
    final textSpan = TextSpan(
      text: label,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
        color: isSelected
            ? color1
            : (isDark ? Colors.grey.shade300 : Colors.grey.shade700),
      ),
    );

    final tp = TextPainter(
      text: textSpan,
      textAlign: TextAlign.right,
      textDirection: TextDirection.ltr,
    )..layout();

    if (rotate) {
      canvas.save();
      // Posisikan origin tepat di sumbu tengah batang vertikal, 6px di bawah garis dasar
      canvas.translate(centerX - 1.0, 6.0);
      canvas.rotate(-math.pi / 4); // Rotasi -45 derajat ala Word / Excel
      // Gambar teks agar ujung kanan (huruf/angka terakhir) berakhir tepat di tengah batang
      tp.paint(canvas, Offset(-tp.width, -tp.height / 2));
      canvas.restore();
    } else {
      // Tepat di tengah batang secara horizontal
      tp.paint(canvas, Offset(centerX - tp.width / 2.0, 5.0));
    }
  }

  @override
  bool shouldRepaint(covariant SlantedLabelPainter oldDelegate) {
    return oldDelegate.label != label ||
        oldDelegate.rotate != rotate ||
        oldDelegate.isSelected != isSelected ||
        oldDelegate.isDark != isDark ||
        oldDelegate.color1 != color1 ||
        oldDelegate.fontSize != fontSize;
  }
}

/// Painter donat / lingkaran kontribusi DHKP.
class ContributionPiePainter extends BaseDhkpChartPainter {
  final List<DhkpPieSliceInfo> slices;
  final String? selectedLabel;
  final double progress;

  ContributionPiePainter({
    required this.slices,
    this.selectedLabel,
    required this.progress,
    required super.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (slices.isEmpty) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 4;
    const baseStrokeWidth = 22.0;

    final bgPaint = Paint()
      ..color = isDark ? Colors.grey.shade800 : Colors.grey.shade200
      ..style = PaintingStyle.stroke
      ..strokeWidth = baseStrokeWidth;
    canvas.drawCircle(center, radius - baseStrokeWidth / 2, bgPaint);

    double startAngle = -math.pi / 2;
    for (final slice in slices) {
      final isSelected = selectedLabel != null && selectedLabel == slice.label;
      final strokeW = isSelected ? baseStrokeWidth + 5.0 : baseStrokeWidth;
      final sweepAngle = 2 * math.pi * slice.ratio * progress;

      final paint = Paint()
        ..color = selectedLabel == null || isSelected
            ? slice.color
            : slice.color.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.butt;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius - baseStrokeWidth / 2),
        startAngle,
        sweepAngle,
        false,
        paint,
      );
      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant ContributionPiePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.slices != slices ||
        oldDelegate.selectedLabel != selectedLabel ||
        oldDelegate.isDark != isDark;
  }
}

/// Value object metrik tata letak kanvas untuk [ComboBarLineTrendPainter].
class _TrendChartLayout {
  final double canvasWidth;
  final double leftMargin;
  final double rightMargin;
  final double topMargin;
  final double bottomMargin;
  final double chartWidth;
  final double chartHeight;
  final int slotCount;
  final int effectiveMax;

  const _TrendChartLayout({
    required this.canvasWidth,
    required this.leftMargin,
    required this.rightMargin,
    required this.topMargin,
    required this.bottomMargin,
    required this.chartWidth,
    required this.chartHeight,
    required this.slotCount,
    required this.effectiveMax,
  });

  double get baselineY => topMargin + chartHeight;
  double get plotRight => canvasWidth - rightMargin;
  double get slotWidth => chartWidth / slotCount;
  double get chartMidX => leftMargin + chartWidth * 0.52;

  double slotCenterX(int index) => slotCount == 1
      ? leftMargin + chartWidth / 2
      : leftMargin + (index + 0.5) * slotWidth;

  TrendTooltipBounds get tooltipBounds => TrendTooltipBounds(
    minX: leftMargin,
    maxX: plotRight,
    minY: 4.0,
    maxY: baselineY - 4.0,
  );
}

/// Value object geometri terkomputasi untuk satu seri pada grafik garis tren.
class _TrendSeriesGeometry {
  final DhkpTrendSeries series;
  final List<Offset> points;
  final Path linePath;
  final Path areaPath;
  final bool isFocused;
  final bool isDimmed;
  final bool showArea;
  final double strokeWidth;
  final double strokeAlpha;
  final int priority;

  const _TrendSeriesGeometry({
    required this.series,
    required this.points,
    required this.linePath,
    required this.areaPath,
    required this.isFocused,
    required this.isDimmed,
    required this.showArea,
    required this.strokeWidth,
    required this.strokeAlpha,
    required this.priority,
  });

  int nominalAt(int index) =>
      index < series.monthlyNominal.length ? series.monthlyNominal[index] : 0;

  int countAt(int index) =>
      index < series.monthlyCounts.length ? series.monthlyCounts[index] : 0;
}

/// Painter grafik garis tren bulanan halus (kurva monotone area gaya dashboard saham)
/// yang mendukung mode garis tunggal maupun multi-seri perbandingan (termasuk garis putus-putus).
class ComboBarLineTrendPainter extends BaseDhkpChartPainter {
  static const double _leftMargin = 54.0;
  static const double _rightMargin = 16.0;
  static const double _topMargin = 24.0;
  static const double _bottomMargin = 28.0;

  final List<int> data;
  final List<int> counts;
  final List<String> monthNames;
  final int maxVal;
  final double progress;
  final Color barColor1;
  final Color barColor2;
  final Color lineColor;
  final int? selectedIndex;
  final int? hoveredIndex;
  final double? hoverY;
  final double? selectedY;
  final String? tahunLabel;
  final List<DhkpTrendSeries>? seriesList;
  final String? focusedSeriesId;
  final Set<String>? hiddenSeriesIds;

  ComboBarLineTrendPainter({
    required this.data,
    required this.counts,
    required this.monthNames,
    required this.maxVal,
    required this.progress,
    this.barColor1 = const Color(0xFF8B5CF6),
    this.barColor2 = const Color(0xFF7C3AED),
    required this.lineColor,
    required super.isDark,
    this.selectedIndex,
    this.hoveredIndex,
    this.hoverY,
    this.selectedY,
    this.tahunLabel,
    this.seriesList,
    this.focusedSeriesId,
    this.hiddenSeriesIds,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final hasCustomSeries = seriesList != null && seriesList!.isNotEmpty;
    final rawSeries = _resolveRawSeries(hasCustomSeries);
    if (rawSeries.isEmpty) return;

    final slotCount = monthNames.isNotEmpty
        ? monthNames.length
        : rawSeries.first.monthlyNominal.length;
    if (slotCount == 0) return;

    final chartWidth = math.max(0.0, size.width - _leftMargin - _rightMargin);
    final chartHeight = math.max(0.0, size.height - _topMargin - _bottomMargin);
    if (chartWidth <= 0 || chartHeight <= 0) return;

    final hidden = hiddenSeriesIds ?? const <String>{};
    final visibleSeries = rawSeries
        .where((s) => !hidden.contains(s.id))
        .toList();
    final effectiveMax = _resolveEffectiveMax(
      visibleSeries,
      slotCount,
      hasCustomSeries: hasCustomSeries,
    );

    final layout = _TrendChartLayout(
      canvasWidth: size.width,
      leftMargin: _leftMargin,
      rightMargin: _rightMargin,
      topMargin: _topMargin,
      bottomMargin: _bottomMargin,
      chartWidth: chartWidth,
      chartHeight: chartHeight,
      slotCount: slotCount,
      effectiveMax: effectiveMax,
    );
    final p = progress.clamp(0.0, 1.0);

    // 1. Garis Grid Horizontal & Label Sumbu Y (0 sampai Max)
    drawHorizontalYGrid(
      canvas: canvas,
      left: layout.leftMargin,
      right: layout.plotRight,
      top: layout.topMargin,
      chartHeight: layout.chartHeight,
      divisions: 3,
      maxValue: layout.effectiveMax.toDouble(),
      labelPadding: 8.0,
      labelFontSize: 9.5,
      labelFontWeight: FontWeight.w600,
      tabularFigures: true,
      baselineColor: isDark ? Colors.white24 : Colors.black12,
      labelBuilder: (k, val) => k == 0 ? '0' : formatShortRupiah(val.round()),
    );

    // 2. Bangun geometri kurva setiap seri yang terlihat & urutkan berdasarkan prioritas z-order
    final hasFocus =
        focusedSeriesId != null &&
        visibleSeries.any((s) => s.id == focusedSeriesId);
    final rendered = _buildSeriesGeometries(
      visibleSeries,
      layout,
      hasFocus: hasFocus,
    );
    final drawOrder = [...rendered]
      ..sort((a, b) => a.priority.compareTo(b.priority));

    // 3. Garis Referensi Rata-rata Bulanan (khusus mode 1 garis agar tidak penuh)
    if (visibleSeries.length == 1 && slotCount > 1 && p > 0.05) {
      _paintMonthlyAverageReference(canvas, layout, visibleSeries.first, p);
    }

    // 4. Animasi Penarikan Garis Halus dari Jan ke Des
    final primaryTipDx = _paintAnimatedSeriesCurves(
      canvas,
      layout,
      drawOrder,
      visibleSeries.length,
      p,
    );

    final activeIdx = hoveredIndex ?? selectedIndex;
    final activeAccent = hasFocus
        ? visibleSeries.firstWhere((s) => s.id == focusedSeriesId).color
        : (visibleSeries.isNotEmpty ? visibleSeries.first.color : lineColor);

    // 5. Label Sumbu X (Bulan: Jan, Feb, ..., Des)
    _paintMonthAxisLabels(
      canvas,
      layout,
      activeIdx,
      activeAccent,
      p,
      primaryTipDx,
    );

    // 6. Penanda Titik, Crosshair Vertikal + Garis Lurus Horizontal & Tooltip saat Hover / Dipilih
    if (activeIdx != null &&
        activeIdx >= 0 &&
        activeIdx < slotCount &&
        visibleSeries.isNotEmpty &&
        p > 0.02) {
      _paintActiveFocusOverlay(
        canvas: canvas,
        layout: layout,
        visibleSeries: visibleSeries,
        rendered: rendered,
        drawOrder: drawOrder,
        activeIdx: activeIdx,
        progress: p,
        primaryTipDx: primaryTipDx,
        hasFocus: hasFocus,
      );
    }
  }

  List<DhkpTrendSeries> _resolveRawSeries(bool hasCustomSeries) {
    if (hasCustomSeries) return seriesList!;
    if (data.isEmpty) return const <DhkpTrendSeries>[];
    return [
      DhkpTrendSeries(
        id: 'primary',
        label: (tahunLabel != null && tahunLabel!.isNotEmpty)
            ? 'Tahun $tahunLabel'
            : 'Penerimaan',
        monthlyNominal: data,
        monthlyCounts: counts,
        totalNominal: data.fold<int>(0, (s, v) => s + v),
        totalCount: counts.fold<int>(0, (s, v) => s + v),
        color: lineColor,
        isPrimary: true,
        isDashed: false,
      ),
    ];
  }

  int _resolveEffectiveMax(
    List<DhkpTrendSeries> visibleSeries,
    int slotCount, {
    required bool hasCustomSeries,
  }) {
    var effectiveMax = maxVal > 0 ? maxVal : 1;
    if (!hasCustomSeries) return effectiveMax;

    var peak = 0;
    for (final s in visibleSeries) {
      for (int i = 0; i < slotCount && i < s.monthlyNominal.length; i++) {
        if (s.monthlyNominal[i] > peak) peak = s.monthlyNominal[i];
      }
    }
    return peak > 0 ? peak : effectiveMax;
  }

  List<_TrendSeriesGeometry> _buildSeriesGeometries(
    List<DhkpTrendSeries> visibleSeries,
    _TrendChartLayout layout, {
    required bool hasFocus,
  }) {
    final isDenseMode = !hasFocus && visibleSeries.length > 6;
    final topSeriesIds = <String>{};
    if (isDenseMode) {
      final ranked = [...visibleSeries]
        ..sort((a, b) => b.totalNominal.compareTo(a.totalNominal));
      for (final s in ranked.take(5)) {
        topSeriesIds.add(s.id);
      }
    }

    final isSingle = visibleSeries.length == 1;
    final result = <_TrendSeriesGeometry>[];

    for (final s in visibleSeries) {
      final pts = <Offset>[];
      for (int i = 0; i < layout.slotCount; i++) {
        final cx = layout.slotCenterX(i);
        final val = i < s.monthlyNominal.length ? s.monthlyNominal[i] : 0;
        final ratio = (val / layout.effectiveMax).clamp(0.0, 1.0);
        final y = layout.baselineY - (ratio * layout.chartHeight);
        pts.add(Offset(cx, y));
      }

      final linePath = BaseDhkpChartPainter.buildMonotoneCubicPath(
        pts,
        minY: layout.topMargin,
        maxY: layout.baselineY,
      );
      final areaPath = BaseDhkpChartPainter.buildAreaPath(
        linePath,
        pts,
        layout.baselineY,
      );

      final isFocused = hasFocus && s.id == focusedSeriesId;
      final isDimmed = hasFocus && !isFocused;
      final isSecondaryDense = isDenseMode && !topSeriesIds.contains(s.id);

      final showArea = isSingle || isFocused || (s.isPrimary && !hasFocus);
      final strokeWidth = isFocused
          ? 3.1
          : isDimmed
          ? 1.4
          : isSecondaryDense
          ? 1.65
          : (s.isPrimary ? 2.75 : (s.isDashed ? 2.1 : 2.35));
      final strokeAlpha = isFocused
          ? 1.0
          : isDimmed
          ? 0.16
          : isSecondaryDense
          ? 0.44
          : (s.isDashed ? 0.86 : 0.96);
      final priority = isFocused
          ? 4
          : (s.isPrimary ? 3 : (isSecondaryDense ? 0 : (isDimmed ? 0 : 2)));

      result.add(
        _TrendSeriesGeometry(
          series: s,
          points: pts,
          linePath: linePath,
          areaPath: areaPath,
          isFocused: isFocused,
          isDimmed: isDimmed,
          showArea: showArea,
          strokeWidth: strokeWidth,
          strokeAlpha: strokeAlpha,
          priority: priority,
        ),
      );
    }
    return result;
  }

  void _paintMonthlyAverageReference(
    Canvas canvas,
    _TrendChartLayout layout,
    DhkpTrendSeries series,
    double progress,
  ) {
    if (series.totalNominal <= 0) return;
    final avgVal = series.totalNominal / layout.slotCount;
    final avgRatio = (avgVal / layout.effectiveMax).clamp(0.0, 1.0);
    final avgY = layout.baselineY - (avgRatio * layout.chartHeight);
    final avgPaint = Paint()
      ..color = series.color.withValues(alpha: (isDark ? 0.34 : 0.26) * progress)
      ..strokeWidth = 1.0;
    BaseDhkpChartPainter.drawDashedLine(
      canvas,
      Offset(layout.leftMargin, avgY),
      Offset(layout.plotRight, avgY),
      avgPaint,
      dashLength: 4.5,
      gapLength: 4.0,
    );
  }

  double? _paintAnimatedSeriesCurves(
    Canvas canvas,
    _TrendChartLayout layout,
    List<_TrendSeriesGeometry> drawOrder,
    int visibleCount,
    double progress,
  ) {
    if (progress <= 0.001 || drawOrder.isEmpty) return null;

    if (layout.slotCount == 1) {
      for (final item in drawOrder) {
        canvas.drawCircle(
          item.points.first,
          item.isFocused ? 5.0 : 4.0,
          Paint()
            ..color = item.series.color.withValues(
              alpha: item.strokeAlpha * progress,
            ),
        );
      }
      return layout.slotCenterX(0);
    }

    double? primaryTipDx;
    final areaOpacity = Curves.easeOut.transform(
      (progress * 1.15).clamp(0.0, 1.0),
    );
    final leadSeriesId = drawOrder.last.series.id;

    for (final item in drawOrder) {
      final s = item.series;
      final c = s.color;
      final strokePaint = _buildSeriesStrokePaint(item, layout);
      final areaPaint = item.showArea
          ? _buildSeriesAreaPaint(
              item,
              layout,
              visibleCount: visibleCount,
              areaOpacity: areaOpacity,
            )
          : null;
      final glowPaint = _buildSeriesGlowPaint(item, visibleCount: visibleCount);

      final tipPos = drawMonotoneAnimatedCurve(
        canvas: canvas,
        points: item.points,
        progress: progress,
        strokePaint: strokePaint,
        prebuiltLinePath: item.linePath,
        prebuiltAreaPath: item.areaPath,
        baselineY: layout.baselineY,
        areaPaint: areaPaint,
        glowPaint: glowPaint,
        isDashed: s.isDashed,
        clipLeft: item.points.first.dx - 1.0,
        clipBottom: layout.baselineY + 2.0,
        completeThreshold: 0.9999,
      );

      if (s.id == leadSeriesId && tipPos != null) {
        primaryTipDx = tipPos.dx;
        if (progress < 0.9999) {
          _paintLeadingTipGlow(canvas, tipPos, c, progress);
        }
      }
    }
    return primaryTipDx;
  }

  Paint _buildSeriesStrokePaint(
    _TrendSeriesGeometry item,
    _TrendChartLayout layout,
  ) {
    final s = item.series;
    final c = s.color;
    final lighter = Color.lerp(c, Colors.white, isDark ? 0.18 : 0.12)!;
    final useGradient =
        !s.isDashed &&
        !item.isDimmed &&
        item.points.last.dx > item.points.first.dx;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = item.strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (useGradient) {
      paint.shader =
          LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              lighter.withValues(alpha: item.strokeAlpha),
              c.withValues(alpha: item.strokeAlpha),
            ],
          ).createShader(
            Rect.fromLTRB(
              item.points.first.dx,
              layout.topMargin,
              item.points.last.dx,
              layout.baselineY,
            ),
          );
    } else {
      paint.color = c.withValues(alpha: item.strokeAlpha);
    }
    return paint;
  }

  Paint _buildSeriesAreaPaint(
    _TrendSeriesGeometry item,
    _TrendChartLayout layout, {
    required int visibleCount,
    required double areaOpacity,
  }) {
    final c = item.series.color;
    final isStrongArea = visibleCount == 1 || item.isFocused;
    final topA = isStrongArea
        ? (isDark ? 0.30 : 0.22)
        : (isDark ? 0.14 : 0.10);
    final midA = isStrongArea
        ? (isDark ? 0.09 : 0.06)
        : (isDark ? 0.04 : 0.03);
    return Paint()
      ..shader =
          LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              c.withValues(alpha: topA * areaOpacity),
              c.withValues(alpha: midA * areaOpacity),
              c.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.58, 1.0],
          ).createShader(
            Rect.fromLTRB(
              layout.leftMargin,
              layout.topMargin,
              layout.plotRight,
              layout.baselineY,
            ),
          )
      ..style = PaintingStyle.fill;
  }

  Paint? _buildSeriesGlowPaint(
    _TrendSeriesGeometry item, {
    required int visibleCount,
  }) {
    final showGlow =
        !item.isDimmed &&
        !item.series.isDashed &&
        (visibleCount == 1 || item.isFocused || item.series.isPrimary);
    if (!showGlow) return null;
    return Paint()
      ..color = item.series.color.withValues(alpha: isDark ? 0.22 : 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = item.strokeWidth + 3.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.2);
  }

  void _paintLeadingTipGlow(
    Canvas canvas,
    Offset tipPos,
    Color color,
    double progress,
  ) {
    final tipFade = progress < 0.90
        ? 1.0
        : ((0.99 - progress) / 0.09).clamp(0.0, 1.0);
    if (tipFade <= 0.02) return;
    canvas.drawCircle(
      tipPos,
      8.0,
      Paint()..color = color.withValues(alpha: 0.25 * tipFade),
    );
    canvas.drawCircle(
      tipPos,
      3.2,
      Paint()..color = color.withValues(alpha: tipFade),
    );
    canvas.drawCircle(
      tipPos,
      1.5,
      Paint()..color = Colors.white.withValues(alpha: tipFade),
    );
  }

  void _paintMonthAxisLabels(
    Canvas canvas,
    _TrendChartLayout layout,
    int? activeIdx,
    Color activeAccent,
    double progress,
    double? primaryTipDx,
  ) {
    for (int i = 0; i < layout.slotCount; i++) {
      final monthText = i < monthNames.length ? monthNames[i] : '${i + 1}';
      final cx = layout.slotCenterX(i);
      final isActive =
          activeIdx == i &&
          (progress >= 0.98 ||
              (primaryTipDx != null &&
                  primaryTipDx >= cx - layout.slotWidth * 0.25));
      final mPainter = TextPainter(
        text: TextSpan(
          text: monthText,
          style: TextStyle(
            fontSize: 10.0,
            fontWeight: isActive ? FontWeight.bold : FontWeight.w600,
            color: isActive
                ? activeAccent
                : (isDark ? Colors.grey.shade400 : Colors.grey.shade600),
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      mPainter.paint(
        canvas,
        Offset(cx - mPainter.width / 2, layout.baselineY + 7),
      );
    }
  }

  void _paintActiveFocusOverlay({
    required Canvas canvas,
    required _TrendChartLayout layout,
    required List<DhkpTrendSeries> visibleSeries,
    required List<_TrendSeriesGeometry> rendered,
    required List<_TrendSeriesGeometry> drawOrder,
    required int activeIdx,
    required double progress,
    required double? primaryTipDx,
    required bool hasFocus,
  }) {
    final guideX = layout.slotCenterX(activeIdx);
    final focusOpacity = progress >= 0.99
        ? 1.0
        : (((primaryTipDx ?? guideX) - (guideX - layout.slotWidth * 0.35)) /
                  (layout.slotWidth * 0.7))
              .clamp(0.0, 1.0);
    if (focusOpacity <= 0.05) return;

    final pointerY = (hoveredIndex != null && hoveredIndex == activeIdx)
        ? hoverY
        : (selectedIndex == activeIdx ? selectedY : null);

    final targetItem = _resolveTargetSeries(
      rendered: rendered,
      drawOrder: drawOrder,
      visibleCount: visibleSeries.length,
      hasFocus: hasFocus,
      activeIdx: activeIdx,
      pointerY: pointerY,
    );

    final guideColor = targetItem.series.color;
    final guideY = targetItem.points[activeIdx].dy.clamp(
      layout.topMargin,
      layout.baselineY,
    );

    _paintCrosshairAndYBadge(
      canvas: canvas,
      layout: layout,
      guideX: guideX,
      guideY: guideY,
      guideColor: guideColor,
      targetVal: targetItem.nominalAt(activeIdx),
      focusOpacity: focusOpacity,
    );

    final monthLabel = activeIdx < monthNames.length
        ? monthNames[activeIdx]
        : 'Bln ${activeIdx + 1}';

    final ITrendTooltipRenderer tooltipRenderer;
    if (visibleSeries.length == 1) {
      final onlyItem = rendered.first;
      final only = onlyItem.series;
      final selP = onlyItem.points[activeIdx];
      _paintDataPointMarker(
        canvas: canvas,
        point: selP,
        color: only.color,
        outerRadius: 9.5,
        innerRadius: 5.0,
        coreRadius: 2.2,
        outerAlpha: 0.24,
        opacity: focusOpacity,
      );

      final val = onlyItem.nominalAt(activeIdx);
      final count = onlyItem.countAt(activeIdx);
      final title = (tahunLabel != null && tahunLabel!.isNotEmpty)
          ? '$monthLabel $tahunLabel'
          : '$monthLabel • ${only.label}';
      final pct = only.totalNominal > 0
          ? (val / only.totalNominal * 100.0)
          : 0.0;

      tooltipRenderer = SingleSeriesTooltipRenderer(
        anchor: selP,
        title: title,
        nominalText: val > 0 ? formatRupiah(val) : 'Rp 0',
        detailText: count > 0
            ? '$count objek • ${pct.toStringAsFixed(1)}%'
            : 'Belum ada pembayaran',
        accentColor: only.color,
        opacity: focusOpacity,
        bounds: layout.tooltipBounds,
      );
    } else {
      final activeSeriesHighlightId = hasFocus
          ? focusedSeriesId
          : (pointerY != null ? targetItem.series.id : null);

      for (final item in drawOrder) {
        if (item.isDimmed) continue;
        final isTarget = item.series.id == targetItem.series.id;
        _paintDataPointMarker(
          canvas: canvas,
          point: item.points[activeIdx],
          color: item.series.color,
          outerRadius: (item.isFocused || isTarget) ? 9.0 : 6.0,
          innerRadius: (item.isFocused || isTarget) ? 4.8 : 3.4,
          coreRadius: 1.8,
          outerAlpha: isTarget ? 0.28 : 0.20,
          opacity: focusOpacity,
        );
      }

      final sortedRows = _sortTooltipRows(
        visibleSeries,
        activeIdx: activeIdx,
        highlightSeriesId: activeSeriesHighlightId,
      );
      final isYearComparison = visibleSeries.any((s) => s.isDashed);
      final tooltipTitle =
          !isYearComparison && tahunLabel != null && tahunLabel!.isNotEmpty
          ? '$monthLabel $tahunLabel'
          : monthLabel;

      tooltipRenderer = MultiSeriesTooltipRenderer(
        guideX: guideX,
        anchorY: guideY,
        title: tooltipTitle,
        rows: sortedRows,
        monthIndex: activeIdx,
        focusedSeriesId: activeSeriesHighlightId,
        accentColor: guideColor,
        opacity: focusOpacity,
        bounds: layout.tooltipBounds,
        chartMidX: layout.chartMidX,
      );
    }

    tooltipRenderer.render(canvas);
  }

  _TrendSeriesGeometry _resolveTargetSeries({
    required List<_TrendSeriesGeometry> rendered,
    required List<_TrendSeriesGeometry> drawOrder,
    required int visibleCount,
    required bool hasFocus,
    required int activeIdx,
    required double? pointerY,
  }) {
    if (visibleCount == 1) return rendered.first;
    if (hasFocus) return rendered.firstWhere((e) => e.isFocused);
    if (pointerY == null) return drawOrder.last;

    var best = drawOrder.last;
    var bestDist = double.infinity;
    for (final item in rendered) {
      final d = (item.points[activeIdx].dy - pointerY).abs();
      if (d < bestDist - 0.5 ||
          ((d - bestDist).abs() <= 0.5 && item.priority > best.priority)) {
        bestDist = d;
        best = item;
      }
    }
    return best;
  }

  void _paintCrosshairAndYBadge({
    required Canvas canvas,
    required _TrendChartLayout layout,
    required double guideX,
    required double guideY,
    required Color guideColor,
    required int targetVal,
    required double focusOpacity,
  }) {
    // Garis bantu vertikal pada sumbu X bulan aktif
    BaseDhkpChartPainter.drawDashedLine(
      canvas,
      Offset(guideX, layout.topMargin),
      Offset(guideX, layout.baselineY),
      Paint()
        ..color = guideColor.withValues(alpha: 0.42 * focusOpacity)
        ..strokeWidth = 1.15,
      dashLength: 4.0,
      gapLength: 3.0,
    );

    // Garis lurus horizontal sejajar sumbu X tepat melewati titik (X, Y) yang dipilih
    canvas.drawLine(
      Offset(layout.leftMargin, guideY),
      Offset(layout.plotRight, guideY),
      Paint()
        ..color = guideColor.withValues(
          alpha: (isDark ? 0.72 : 0.60) * focusOpacity,
        )
        ..strokeWidth = 1.25,
    );

    // Label nilai Y aktif menempel di sumbu kiri sejajar garis lurus horizontal
    final yBadgeText = targetVal > 0 ? formatShortRupiah(targetVal) : '0';
    final yBadgePainter = TextPainter(
      text: TextSpan(
        text: yBadgeText,
        style: TextStyle(
          fontSize: 9.0,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: Colors.white.withValues(alpha: focusOpacity),
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: layout.leftMargin - 12);

    final yPillW = math.min(layout.leftMargin - 6, yBadgePainter.width + 8);
    final yPillH = yBadgePainter.height + 4;
    final yPillLeft = math.max(2.0, layout.leftMargin - yPillW - 3.0);
    final yPillTop = (guideY - yPillH / 2).clamp(
      layout.topMargin - 6.0,
      layout.baselineY - yPillH + 4.0,
    );
    final yPillRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(yPillLeft, yPillTop, yPillW, yPillH),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      yPillRect,
      Paint()..color = guideColor.withValues(alpha: 0.94 * focusOpacity),
    );
    yBadgePainter.paint(
      canvas,
      Offset(
        yPillLeft + (yPillW - yBadgePainter.width) / 2,
        yPillTop + (yPillH - yBadgePainter.height) / 2,
      ),
    );
  }

  void _paintDataPointMarker({
    required Canvas canvas,
    required Offset point,
    required Color color,
    required double outerRadius,
    required double innerRadius,
    required double coreRadius,
    required double outerAlpha,
    required double opacity,
  }) {
    canvas.drawCircle(
      point,
      outerRadius,
      Paint()..color = color.withValues(alpha: outerAlpha * opacity),
    );
    canvas.drawCircle(
      point,
      innerRadius,
      Paint()..color = color.withValues(alpha: opacity),
    );
    canvas.drawCircle(
      point,
      coreRadius,
      Paint()
        ..color = (isDark ? const Color(0xFF0F172A) : Colors.white).withValues(
          alpha: opacity,
        ),
    );
  }

  List<DhkpTrendSeries> _sortTooltipRows(
    List<DhkpTrendSeries> visibleSeries, {
    required int activeIdx,
    required String? highlightSeriesId,
  }) {
    return [...visibleSeries]..sort((a, b) {
      if (highlightSeriesId != null) {
        if (a.id == highlightSeriesId && b.id != highlightSeriesId) return -1;
        if (b.id == highlightSeriesId && a.id != highlightSeriesId) return 1;
      }
      final va = activeIdx < a.monthlyNominal.length
          ? a.monthlyNominal[activeIdx]
          : 0;
      final vb = activeIdx < b.monthlyNominal.length
          ? b.monthlyNominal[activeIdx]
          : 0;
      final cmp = vb.compareTo(va);
      return cmp != 0 ? cmp : b.totalNominal.compareTo(a.totalNominal);
    });
  }

  @override
  bool shouldRepaint(covariant ComboBarLineTrendPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        !BaseDhkpChartPainter.intListEquals(oldDelegate.data, data) ||
        !BaseDhkpChartPainter.intListEquals(oldDelegate.counts, counts) ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.hoveredIndex != hoveredIndex ||
        oldDelegate.hoverY != hoverY ||
        oldDelegate.selectedY != selectedY ||
        oldDelegate.maxVal != maxVal ||
        oldDelegate.isDark != isDark ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.tahunLabel != tahunLabel ||
        oldDelegate.focusedSeriesId != focusedSeriesId ||
        !BaseDhkpChartPainter.stringSetEquals(
          oldDelegate.hiddenSeriesIds,
          hiddenSeriesIds,
        ) ||
        !_trendSeriesListEquals(oldDelegate.seriesList, seriesList);
  }

  static bool _trendSeriesListEquals(
    List<DhkpTrendSeries>? a,
    List<DhkpTrendSeries>? b,
  ) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return a == b;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      final sa = a[i];
      final sb = b[i];
      if (sa.id != sb.id ||
          sa.label != sb.label ||
          sa.color != sb.color ||
          sa.isPrimary != sb.isPrimary ||
          sa.isDashed != sb.isDashed ||
          !BaseDhkpChartPainter.intListEquals(
            sa.monthlyNominal,
            sb.monthlyNominal,
          ) ||
          !BaseDhkpChartPainter.intListEquals(
            sa.monthlyCounts,
            sb.monthlyCounts,
          )) {
        return false;
      }
    }
    return true;
  }
}

/// Fallback kompatibilitas nama lama (deprecated alias).
@Deprecated(
  'Gunakan ComboBarLineTrendPainter yang merender grafik garis tren halus',
)
typedef GrassLineAreaPainter = ComboBarLineTrendPainter;
