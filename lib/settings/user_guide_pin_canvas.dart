import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'user_guide_data.dart';

/// Lencana bulat bernomor untuk menandai titik panduan secara konsisten pada
/// kartu ringkasan bab, daftar rincian elemen, dan bilah keterangan layar penuh.
class GuidePinBadge extends StatelessWidget {
  final int number;
  final Color color;
  final double size;
  final double fontSize;
  final bool highlighted;

  const GuidePinBadge({
    super.key,
    required this.number,
    required this.color,
    this.size = 28,
    this.fontSize = 13,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: highlighted
            ? [BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 6)]
            : null,
      ),
      child: Text(
        '$number',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: fontSize,
        ),
      ),
    );
  }
}

/// Widget mandiri tangkapan layar panduan visual interaktif dengan pin nomor
/// dan panah vektor beranimasi denyut (*pulse*).
///
/// Mengelola [AnimationController] internalnya sendiri sehingga layar detail
/// maupun dialog layar penuh tidak perlu menduplikasi ticker/animasi.
class InteractiveGuideScreenshot extends StatefulWidget {
  final String imageAsset;
  final List<GuidePin> pins;
  final int selectedPinIndex;
  final bool showPins;
  final ValueChanged<int> onPinTapped;

  const InteractiveGuideScreenshot({
    super.key,
    required this.imageAsset,
    required this.pins,
    required this.selectedPinIndex,
    required this.showPins,
    required this.onPinTapped,
  });

  @override
  State<InteractiveGuideScreenshot> createState() =>
      _InteractiveGuideScreenshotState();
}

class _InteractiveGuideScreenshotState extends State<InteractiveGuideScreenshot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final scaleX = w / UserGuideRepository.referenceCanvasSize.width;
        final scaleY = h / UserGuideRepository.referenceCanvasSize.height;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            if (!widget.showPins || widget.pins.isEmpty) return;
            final localPos = details.localPosition;
            int? bestIdx;
            double bestDist = 36.0; // Radius sentuh dalam piksel logis

            for (var i = 0; i < widget.pins.length; i++) {
              final p = widget.pins[i];
              final dotPx = Offset(p.dotPos.dx * scaleX, p.dotPos.dy * scaleY);
              final targetPx = Offset(
                p.targetPos.dx * scaleX,
                p.targetPos.dy * scaleY,
              );
              final dDot = (localPos - dotPx).distance;
              final dTarget = (localPos - targetPx).distance;
              final minD = math.min(dDot, dTarget);
              if (minD < bestDist) {
                bestDist = minD;
                bestIdx = i;
              }
            }
            if (bestIdx != null) {
              widget.onPinTapped(bestIdx);
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(widget.imageAsset, fit: BoxFit.fill),
              if (widget.showPins)
                AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _GuidePinOverlayPainter(
                        pins: widget.pins,
                        selectedPinIndex: widget.selectedPinIndex,
                        pulseValue: _pulseController.value,
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

class _GuidePinOverlayPainter extends CustomPainter {
  final List<GuidePin> pins;
  final int selectedPinIndex;
  final double pulseValue;

  const _GuidePinOverlayPainter({
    required this.pins,
    required this.selectedPinIndex,
    required this.pulseValue,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / UserGuideRepository.referenceCanvasSize.width;
    final scaleY = size.height / UserGuideRepository.referenceCanvasSize.height;

    // Gambar pin tidak terpilih terlebih dahulu, lalu pin terpilih di lapisan atas
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < pins.length; i++) {
        final isSelected = i == selectedPinIndex;
        if ((pass == 0 && isSelected) || (pass == 1 && !isSelected)) {
          continue;
        }
        _drawPin(
          canvas,
          pins[i],
          scaleX: scaleX,
          scaleY: scaleY,
          isSelected: isSelected,
        );
      }
    }
  }

  void _drawPin(
    Canvas canvas,
    GuidePin pin, {
    required double scaleX,
    required double scaleY,
    required bool isSelected,
  }) {
    final dot = Offset(pin.dotPos.dx * scaleX, pin.dotPos.dy * scaleY);
    final target = Offset(pin.targetPos.dx * scaleX, pin.targetPos.dy * scaleY);
    final baseRadius = (26.0 * scaleX).clamp(8.5, 16.0);
    final r = isSelected ? baseRadius * 1.15 : baseRadius;

    final vec = target - dot;
    final dist = vec.distance;

    // 1. Gambar batang & mata panah
    if (dist > r + 2) {
      final unit = vec / dist;
      final start = dot + unit * (r + 1.5);

      final haloPaint = Paint()
        ..color = Colors.white.withValues(alpha: isSelected ? 0.98 : 0.88)
        ..strokeWidth = isSelected ? 3.8 : 2.8
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawLine(start, target, haloPaint);

      final shaftPaint = Paint()
        ..color = pin.color
        ..strokeWidth = isSelected ? 2.3 : 1.7
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawLine(start, target, shaftPaint);

      final headLen = isSelected ? 7.5 : 6.0;
      final headAngle = 28 * math.pi / 180;
      final angle = math.atan2(vec.dy, vec.dx);

      final p1 = Offset(
        target.dx - headLen * math.cos(angle - headAngle),
        target.dy - headLen * math.sin(angle - headAngle),
      );
      final p2 = Offset(
        target.dx - headLen * math.cos(angle + headAngle),
        target.dy - headLen * math.sin(angle + headAngle),
      );

      final headPath = Path()
        ..moveTo(target.dx, target.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close();

      canvas.drawPath(
        headPath,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
      canvas.drawPath(
        headPath,
        Paint()
          ..color = pin.color
          ..style = PaintingStyle.fill,
      );
    }

    // 2. Cincin denyut jika terpilih
    if (isSelected) {
      final pulseRadius = r + 3.0 + (pulseValue * 5.5);
      final pulsePaint = Paint()
        ..color = pin.color.withValues(alpha: (1.0 - pulseValue) * 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5;
      canvas.drawCircle(dot, pulseRadius, pulsePaint);

      canvas.drawCircle(
        target,
        3.0 + pulseValue * 3.0,
        Paint()
          ..color = pin.color.withValues(alpha: (1.0 - pulseValue) * 0.5)
          ..style = PaintingStyle.fill,
      );
    }

    // 3. Bayangan + Cincin Putih + Lingkaran Berwarna
    canvas.drawCircle(
      dot + const Offset(0.8, 1.5),
      r + 1.0,
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );
    canvas.drawCircle(
      dot,
      r + (isSelected ? 2.0 : 1.4),
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(dot, r, Paint()..color = pin.color);

    // 4. Label Nomor
    final tp = TextPainter(
      text: TextSpan(
        text: '${pin.number}',
        style: TextStyle(
          color: Colors.white,
          fontSize: r * 1.12,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, dot - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _GuidePinOverlayPainter oldDelegate) {
    return oldDelegate.selectedPinIndex != selectedPinIndex ||
        oldDelegate.pulseValue != pulseValue ||
        oldDelegate.pins != pins;
  }
}
