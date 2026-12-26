import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'map_models.dart';

/// Pengontrol transisi kamera peta (*fly-to* & *fit-bounds*) yang terenkapsulasi.
class MapCameraAnimator {
  static const Duration defaultDuration = Duration(milliseconds: 950);

  static const EdgeInsets defaultDesaPadding = EdgeInsets.only(
    top: 95,
    bottom: 110,
    left: 28,
    right: 62,
  );

  static const EdgeInsets defaultZonePadding = EdgeInsets.only(
    top: 95,
    bottom: 110,
    left: 32,
    right: 64,
  );

  final MapController mapController;
  final TickerProvider vsync;

  AnimationController? _activeController;
  bool _disposed = false;

  MapCameraAnimator({required this.mapController, required this.vsync});

  /// Menghentikan animasi pergerakan kamera yang sedang berjalan (jika ada).
  void cancelActiveAnimation() {
    final controller = _activeController;
    _activeController = null;
    if (controller != null) {
      controller.stop();
      controller.dispose();
    }
  }

  /// Pergerakan kamera halus (*fly-to* / gliding camera) menuju [destLocation] dan [destZoom].
  void animateTo(
    LatLng destLocation,
    double destZoom, {
    Duration duration = defaultDuration,
  }) {
    if (_disposed) return;
    cancelActiveAnimation();

    final MapCamera camera;
    try {
      camera = mapController.camera;
    } catch (_) {
      _moveImmediate(destLocation, destZoom);
      return;
    }

    final latTween = Tween<double>(
      begin: camera.center.latitude,
      end: destLocation.latitude,
    );
    final lngTween = Tween<double>(
      begin: camera.center.longitude,
      end: destLocation.longitude,
    );
    final zoomTween = Tween<double>(begin: camera.zoom, end: destZoom);
    final rotateTween = Tween<double>(begin: camera.rotation, end: 0.0);

    final controller = AnimationController(duration: duration, vsync: vsync);
    _activeController = controller;

    final animation = CurvedAnimation(
      parent: controller,
      curve: Curves.fastOutSlowIn,
    );

    controller.addListener(() {
      if (_disposed) return;
      mapController.move(
        LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
        zoomTween.evaluate(animation),
      );
      final rotation = rotateTween.evaluate(animation);
      if (rotation != 0.0) {
        mapController.rotate(rotation);
      }
    });

    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        if (_activeController == controller) {
          _activeController = null;
          controller.dispose();
        }
      }
    });

    controller.forward();
  }

  /// Memindahkan kamera dengan aman (animasi opsional, fallback langsung bila belum siap).
  void safeMove(LatLng target, double zoom, {bool animated = true}) {
    if (_disposed) return;
    try {
      if (animated) {
        animateTo(target, zoom);
      } else {
        cancelActiveAnimation();
        mapController.move(target, zoom);
      }
    } catch (_) {
      _moveImmediate(target, zoom);
    }
  }

  /// Memindahkan kamera dengan mempertahankan minimal tingkat zoom [minZoom].
  void focusWithMinimumZoom(LatLng target, {double minZoom = 16.5}) {
    double targetZoom = minZoom;
    try {
      targetZoom = math.max(mapController.camera.zoom, minZoom);
    } catch (_) {}
    safeMove(target, targetZoom);
  }

  /// Menyorot titik objek pajak tanpa mengubah tingkat zoom kamera saat ini.
  void focusDot(MapTaxDot dot) {
    double currentZoom = 16.0;
    try {
      currentZoom = mapController.camera.zoom;
    } catch (_) {}
    safeMove(dot.coordinate.toLatLng(), currentZoom);
  }

  /// Mengubah tingkat pembesaran kamera secara bertahap dengan animasi.
  void zoomBy(double delta) {
    try {
      final camera = mapController.camera;
      animateTo(camera.center, camera.zoom + delta);
    } catch (_) {}
  }

  /// Menyesuaikan bingkai kamera ke batas koordinat [bounds].
  void fitBounds(
    LatLngBounds bounds, {
    EdgeInsets padding = defaultDesaPadding,
    double maxZoom = 16.0,
  }) {
    if (_disposed) return;
    cancelActiveAnimation();
    try {
      mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: padding, maxZoom: maxZoom),
      );
    } catch (_) {}
  }

  /// Menyesuaikan bingkai kamera untuk menampilkan seluruh batas desa atau seluruh titik pajak.
  void fitDesaOverview({
    required List<LatLng> boundaryPoints,
    MapBounds? desaBounds,
    required List<MapTaxDot> dots,
  }) {
    if (boundaryPoints.isNotEmpty) {
      fitBounds(
        LatLngBounds.fromPoints(boundaryPoints),
        padding: defaultDesaPadding,
        maxZoom: 16.0,
      );
      return;
    }

    if (desaBounds != null) {
      fitBounds(
        LatLngBounds(
          LatLng(desaBounds.minLat, desaBounds.minLng),
          LatLng(desaBounds.maxLat, desaBounds.maxLng),
        ),
        padding: defaultDesaPadding,
        maxZoom: 16.0,
      );
      return;
    }

    if (dots.isEmpty) return;

    if (dots.length == 1) {
      safeMove(dots.first.coordinate.toLatLng(), 16.0, animated: false);
      return;
    }

    final b = MapBounds.fromCoordinates(
      dots.map((d) => d.coordinate).toList(),
    );
    if ((b.maxLat - b.minLat).abs() < 0.0001 &&
        (b.maxLng - b.minLng).abs() < 0.0001) {
      safeMove(b.center.toLatLng(), 16.0, animated: false);
      return;
    }

    fitBounds(
      LatLngBounds(LatLng(b.minLat, b.minLng), LatLng(b.maxLat, b.maxLng)),
      padding: defaultDesaPadding,
      maxZoom: 16.0,
    );
  }

  /// Mengarahkan kamera ke wilayah dusun terpilih (prioritas: titik fokus manifest -> poligon zona -> sebaran titik).
  void focusDusun({
    LatLng? manifestFocus,
    MapDusunZone? zone,
    required List<MapTaxDot> dusunDots,
  }) {
    if (manifestFocus != null) {
      animateTo(manifestFocus, 16.0);
      return;
    }

    if (zone != null) {
      if (zone.boundaryPolygon.isNotEmpty) {
        fitBounds(
          LatLngBounds.fromPoints(
            zone.boundaryPolygon.map((c) => c.toLatLng()).toList(),
          ),
          padding: defaultZonePadding,
          maxZoom: 16.5,
        );
      } else {
        animateTo(zone.bounds.center.toLatLng(), 15.5);
      }
      return;
    }

    if (dusunDots.isNotEmpty) {
      final b = MapBounds.fromCoordinates(
        dusunDots.map((d) => d.coordinate).toList(),
      );
      animateTo(b.center.toLatLng(), 16.0);
    }
  }

  /// Memusatkan kamera ke kumpulan titik pada blok terpilih.
  void focusBlok(List<MapTaxDot> matchingDots) {
    if (matchingDots.isEmpty) return;
    final b = MapBounds.fromCoordinates(
      matchingDots.map((d) => d.coordinate).toList(),
    );
    safeMove(b.center.toLatLng(), 16.5, animated: false);
  }

  /// Fokus langsung ke koordinat Kantor Desa dengan zoom bertahap bila sudah berada dekat.
  void focusKantorDesa(LatLng kantorPos) {
    double targetZoom = 16.8;
    try {
      final currentCenter = mapController.camera.center;
      final currentZoom = mapController.camera.zoom;
      final isAlreadyClose =
          (currentCenter.latitude - kantorPos.latitude).abs() < 0.0008 &&
          (currentCenter.longitude - kantorPos.longitude).abs() < 0.0008;
      if (isAlreadyClose && currentZoom < 18.0) {
        targetZoom = (currentZoom + 1.0).clamp(16.0, 18.5);
      }
    } catch (_) {}
    animateTo(kantorPos, targetZoom);
  }

  void _moveImmediate(LatLng target, double zoom) {
    try {
      mapController.move(target, zoom);
    } catch (_) {}
  }

  void dispose() {
    _disposed = true;
    cancelActiveAnimation();
  }
}
