import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// ScrollPhysics khusus dokumen PDF desktop:
/// Menahan scroll dokumen saat tombol Ctrl / Command ditekan agar gestur scroll
/// mouse dialihkan sepenuhnya untuk pembesaran/pengecilan (zoom in/out).
class DesktopPdfScrollPhysics extends ClampingScrollPhysics {
  const DesktopPdfScrollPhysics({super.parent});

  @override
  DesktopPdfScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return DesktopPdfScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) {
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return false;
    }
    return super.shouldAcceptUserOffset(position);
  }
}

/// Pengontrol zoom & transformasi kanvas PDF:
/// - Mengelola [TransformationController] & animasi transisi [Matrix4].
/// - Mendukung Ctrl/Cmd + Scroll di desktop, zoom terpusat ke titik sentuh/klik,
///   dan double-tap zoom in/reset.
/// - Mempublikasikan status [isZoomedNotifier] dan [currentZoomScaleNotifier].
class PdfZoomController {
  static const double minScale = 0.8;
  static const double maxScale = 6.0;

  final TransformationController transformationController =
      TransformationController();
  final ValueNotifier<bool> isZoomedNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<double> currentZoomScaleNotifier = ValueNotifier<double>(
    1.0,
  );

  final Size Function() viewportSizeProvider;
  late final AnimationController _zoomAnimController;
  Animation<Matrix4>? _zoomAnimation;
  Offset? _doubleTapLocalPosition;
  bool _disposed = false;

  PdfZoomController({
    required TickerProvider vsync,
    required this.viewportSizeProvider,
  }) {
    _zoomAnimController = AnimationController(
      vsync: vsync,
      duration: const Duration(milliseconds: 220),
    )..addListener(_onAnimationTick);
    transformationController.addListener(_onTransformationChanged);
  }

  void _onAnimationTick() {
    if (_zoomAnimation != null) {
      transformationController.value = _zoomAnimation!.value;
    }
  }

  void _onTransformationChanged() {
    final currentScale = transformationController.value.getMaxScaleOnAxis();
    final isZoomed = (currentScale - 1.0).abs() > 0.05;
    if (isZoomedNotifier.value != isZoomed) {
      isZoomedNotifier.value = isZoomed;
    }
    if ((currentZoomScaleNotifier.value - currentScale).abs() > 0.02) {
      currentZoomScaleNotifier.value = currentScale;
    }
  }

  void _animateMatrixTo(Matrix4 target) {
    _zoomAnimation =
        Matrix4Tween(
          begin: transformationController.value,
          end: target,
        ).animate(
          CurvedAnimation(
            parent: _zoomAnimController,
            curve: Curves.easeOutCubic,
          ),
        );
    _zoomAnimController.forward(from: 0);
  }

  /// Merekam posisi lokal sentuhan/klik untuk animasi double-tap zoom.
  void recordDoubleTapPosition(Offset localPosition) {
    _doubleTapLocalPosition = localPosition;
  }

  /// Menangani sinyal scroll mouse dengan tombol Ctrl/Command untuk zoom.
  void handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final isCtrl =
          HardwareKeyboard.instance.isControlPressed ||
          HardwareKeyboard.instance.isMetaPressed;
      if (isCtrl) {
        _handleCtrlZoom(event);
      }
    }
  }

  void _handleCtrlZoom(PointerScrollEvent event) {
    final double zoomDelta = -event.scrollDelta.dy;
    if (zoomDelta == 0.0) return;

    final double scaleMultiplier = math.exp(zoomDelta / 300.0);
    final Matrix4 currentMatrix = transformationController.value;
    final double currentScale = currentMatrix.getMaxScaleOnAxis();

    final double targetScale = (currentScale * scaleMultiplier).clamp(
      minScale,
      maxScale,
    );
    if ((targetScale - currentScale).abs() < 1e-4) return;

    if (targetScale <= 1.05 && currentScale > 1.05) {
      resetZoom();
      return;
    }

    zoomAroundPoint(targetScale, event.localPosition, animate: false);
  }

  /// Mengubah skala kanvas menuju [targetScale] sembari mempertahankan
  /// [focalPoint] tetap di bawah kursor/jari.
  void zoomAroundPoint(
    double targetScale,
    Offset focalPoint, {
    bool animate = true,
  }) {
    if (targetScale <= 1.03) {
      resetZoom(animate: animate);
      return;
    }
    final Matrix4 currentMatrix = transformationController.value;
    final double currentScale = currentMatrix.getMaxScaleOnAxis();
    if ((targetScale - currentScale).abs() < 1e-4) return;

    final double factor = targetScale / currentScale;
    final Offset scenePointBefore = transformationController.toScene(
      focalPoint,
    );

    final Matrix4 scaledMatrix = currentMatrix.clone()
      ..scaleByDouble(factor, factor, 1.0, 1.0);

    final Matrix4 invScaled = Matrix4.inverted(scaledMatrix);
    final Offset scenePointAfter = MatrixUtils.transformPoint(
      invScaled,
      focalPoint,
    );
    final Offset translationDelta = scenePointAfter - scenePointBefore;

    final Matrix4 finalMatrix = scaledMatrix
      ..translateByDouble(translationDelta.dx, translationDelta.dy, 0.0, 1.0);

    if (animate && !_disposed) {
      _animateMatrixTo(finalMatrix);
    } else {
      transformationController.value = finalMatrix;
    }
  }

  /// Memperbesar tampilan sebesar 25% berpusat di tengah viewport.
  void zoomIn() {
    final currentScale = transformationController.value.getMaxScaleOnAxis();
    final targetScale = (currentScale * 1.25).clamp(minScale, maxScale);
    final size = viewportSizeProvider();
    zoomAroundPoint(
      targetScale,
      Offset(size.width / 2, size.height / 2),
      animate: true,
    );
  }

  /// Memperkecil tampilan sebesar 25% berpusat di tengah viewport.
  void zoomOut() {
    final currentScale = transformationController.value.getMaxScaleOnAxis();
    final targetScale = (currentScale / 1.25).clamp(minScale, maxScale);
    final size = viewportSizeProvider();
    zoomAroundPoint(
      targetScale,
      Offset(size.width / 2, size.height / 2),
      animate: true,
    );
  }

  /// Mengembalikan pembesaran ke skala 100% (identitas).
  void resetZoom({bool animate = true}) {
    if (animate && !_disposed) {
      _animateMatrixTo(Matrix4.identity());
    } else {
      transformationController.value = Matrix4.identity();
    }
    isZoomedNotifier.value = false;
    currentZoomScaleNotifier.value = 1.0;
  }

  /// Toggle double-tap: kembali ke 100% jika sedang diperbesar, atau perbesar
  /// 2.25x pada titik ketukan.
  void handleDoubleTap() {
    final currentScale = transformationController.value.getMaxScaleOnAxis();
    if (currentScale > 1.15) {
      resetZoom(animate: true);
    } else {
      final size = viewportSizeProvider();
      final focal =
          _doubleTapLocalPosition ?? Offset(size.width / 2, size.height / 2);
      zoomAroundPoint(2.25, focal, animate: true);
    }
  }

  void dispose() {
    _disposed = true;
    transformationController.removeListener(_onTransformationChanged);
    _zoomAnimController.removeListener(_onAnimationTick);
    _zoomAnimController.dispose();
    isZoomedNotifier.dispose();
    currentZoomScaleNotifier.dispose();
    transformationController.dispose();
  }
}
