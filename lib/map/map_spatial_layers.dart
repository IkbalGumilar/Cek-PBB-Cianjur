import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'map_models.dart';

/// Kontrak polimorfik untuk satu lapisan overlay spasial pada peta.
abstract interface class MapOverlayLayer {
  String get id;
  String get title;
  String get subtitle;
  Color get accentColor;
  int get renderOrder;
  bool get isVisible;
  bool get isLoading;
  bool get isLoaded;
  bool get loadEagerly;

  void setVisible(bool visible);
  Future<void> ensureLoaded();
  void clearCache();
  List<Widget> buildMapLayers();
}

/// Kelas dasar tertutup (*sealed*) untuk lapisan spasial berbasis berkas GeoJSON
/// dengan pemuatan malas (*lazy*) dan decoding JSON pada isolate terpisah.
sealed class GeoJsonOverlayLayer implements MapOverlayLayer {
  @override
  final String id;

  @override
  final String title;

  @protected
  final String defaultSubtitle;

  @override
  final Color accentColor;

  final String assetPath;

  @override
  final int renderOrder;

  @override
  final bool loadEagerly;

  bool _isVisible;
  bool _isLoading = false;
  bool _isLoaded = false;
  Future<void>? _inFlightLoad;

  GeoJsonOverlayLayer({
    required this.id,
    required this.title,
    required this.defaultSubtitle,
    required this.accentColor,
    required this.assetPath,
    required this.renderOrder,
    bool initialVisible = false,
    this.loadEagerly = false,
  }) : _isVisible = initialVisible;

  @override
  bool get isVisible => _isVisible;

  @override
  bool get isLoading => _isLoading;

  @override
  bool get isLoaded => _isLoaded;

  @override
  String get subtitle => defaultSubtitle;

  @override
  void setVisible(bool visible) {
    _isVisible = visible;
  }

  /// Apakah lingkungan saat ini aman untuk menjalankan `Isolate.run`
  /// (dinonaktifkan pada `TestWidgetsFlutterBinding` agar pengujian tetap cepat & stabil).
  static bool get canUseIsolate {
    try {
      final bindingName = WidgetsBinding.instance.runtimeType.toString();
      return !bindingName.contains('Test');
    } catch (_) {
      return true;
    }
  }

  /// Mendekode teks GeoJSON menjadi peta objek secara asinkron di isolate terpisah.
  static Future<Map<String, dynamic>> decodeGeoJsonMap(String jsonStr) async {
    if (canUseIsolate) {
      return Isolate.run(() => json.decode(jsonStr) as Map<String, dynamic>);
    }
    return json.decode(jsonStr) as Map<String, dynamic>;
  }

  /// Mengekstrak daftar pasangan `[lng, lat]` GeoJSON menjadi daftar [LatLng].
  @protected
  static List<LatLng> extractLatLngList(dynamic rawCoords) {
    if (rawCoords is! List) return const [];
    final pts = <LatLng>[];
    for (final pt in rawCoords) {
      if (pt is List && pt.length >= 2) {
        final lng = (pt[0] as num).toDouble();
        final lat = (pt[1] as num).toDouble();
        pts.add(LatLng(lat, lng));
      }
    }
    return pts;
  }

  @override
  Future<void> ensureLoaded() async {
    if (_isLoaded) return;
    final inFlight = _inFlightLoad;
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final future = _loadFromAsset();
    _inFlightLoad = future;
    await future;
  }

  Future<void> _loadFromAsset() async {
    _isLoading = true;
    try {
      final jsonStr = await rootBundle.loadString(assetPath);
      final data = await decodeGeoJsonMap(jsonStr);
      final features = data['features'] as List<dynamic>? ?? const [];
      parseFeatures(features);
      _isLoaded = true;
    } catch (e) {
      debugPrint('Info: Gagal membaca berkas spasial ($id): $e');
    } finally {
      _isLoading = false;
      _inFlightLoad = null;
    }
  }

  /// Hook Template Method bagi subclass untuk memparsing fitur GeoJSON.
  @protected
  void parseFeatures(List<dynamic> features);

  /// Hook Template Method bagi subclass untuk membersihkan cache geometri.
  @protected
  void resetGeometry();

  @override
  void clearCache() {
    _isLoaded = false;
    _isLoading = false;
    _inFlightLoad = null;
    resetGeometry();
  }
}

/// Ekstraktor metadata opsional untuk fitur poligon desa tetangga.
typedef NeighborPolygonExtractor =
    NeighborDesaInfo? Function(
      Map<String, dynamic> properties,
      List<LatLng> ring,
    );

/// Lapisan overlay poligon berbasis GeoJSON (bangunan OSM & masking desa tetangga).
final class GeoJsonPolygonLayer extends GeoJsonOverlayLayer {
  final Color fillColor;
  final Color borderColor;
  final double borderStrokeWidth;
  final int minVertexCount;
  final String Function(int count)? loadedSubtitleBuilder;
  final NeighborPolygonExtractor? neighborExtractor;

  List<Polygon> _polygons = const [];
  List<NeighborDesaInfo> _neighborDesas = const [];

  GeoJsonPolygonLayer({
    required super.id,
    required super.title,
    required super.defaultSubtitle,
    required super.accentColor,
    required super.assetPath,
    required super.renderOrder,
    super.initialVisible,
    super.loadEagerly,
    required this.fillColor,
    required this.borderColor,
    required this.borderStrokeWidth,
    this.minVertexCount = 3,
    this.loadedSubtitleBuilder,
    this.neighborExtractor,
  });

  List<Polygon> get polygons => List.unmodifiable(_polygons);
  List<NeighborDesaInfo> get neighborDesas => List.unmodifiable(_neighborDesas);

  @override
  String get subtitle {
    if (_polygons.isNotEmpty && loadedSubtitleBuilder != null) {
      return loadedSubtitleBuilder!(_polygons.length);
    }
    return super.subtitle;
  }

  @override
  void parseFeatures(List<dynamic> features) {
    final parsedPolygons = <Polygon>[];
    final parsedNeighbors = <NeighborDesaInfo>[];

    for (final rawFeature in features) {
      if (rawFeature is! Map<String, dynamic>) continue;
      final props = rawFeature['properties'] as Map<String, dynamic>? ?? {};
      final geom = rawFeature['geometry'] as Map<String, dynamic>? ?? {};
      final coordsList = geom['coordinates'] as List? ?? const [];
      if (coordsList.isEmpty) continue;

      final pts = GeoJsonOverlayLayer.extractLatLngList(coordsList.first);
      if (pts.length < minVertexCount) continue;

      if (neighborExtractor != null) {
        final info = neighborExtractor!(props, pts);
        if (info == null) continue;
        parsedNeighbors.add(info);
      }

      parsedPolygons.add(
        Polygon(
          points: pts,
          color: fillColor,
          borderColor: borderColor,
          borderStrokeWidth: borderStrokeWidth,
        ),
      );
    }

    _polygons = parsedPolygons;
    _neighborDesas = parsedNeighbors;
  }

  @override
  void resetGeometry() {
    _polygons = const [];
    _neighborDesas = const [];
  }

  @override
  List<Widget> buildMapLayers() {
    if (!isVisible || _polygons.isEmpty) return const [];
    return [
      PolygonLayer(polygonCulling: true, polygons: _polygons),
      if (_neighborDesas.isNotEmpty)
        MarkerLayer(
          markers: _neighborDesas.map(_buildNeighborLabelMarker).toList(),
        ),
    ];
  }

  static Marker _buildNeighborLabelMarker(NeighborDesaInfo info) {
    return Marker(
      point: info.center,
      width: 150,
      height: 38,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: Colors.blueGrey.withValues(alpha: 0.35),
              width: 0.8,
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Desa ${info.name}',
                style: TextStyle(
                  fontSize: 9.2,
                  fontWeight: FontWeight.bold,
                  color: Colors.blueGrey.shade800,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (info.kecamatan != null && info.kecamatan!.isNotEmpty)
                Text(
                  'Kec. ${info.kecamatan}',
                  style: TextStyle(
                    fontSize: 7.5,
                    fontWeight: FontWeight.w500,
                    color: Colors.blueGrey.shade600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lapisan overlay garis (*polyline*) berbasis GeoJSON (jalan, sungai, & batas desa).
final class GeoJsonPolylineLayer extends GeoJsonOverlayLayer {
  final Color strokeColor;
  final double strokeWidth;
  final Color borderColor;
  final double borderStrokeWidth;
  final StrokePattern? pattern;
  final bool unwrapOuterRing;
  final bool firstFeatureOnly;
  final String Function(int count)? loadedSubtitleBuilder;

  List<Polyline> _polylines = const [];
  List<LatLng> _primaryPoints = const [];
  MapBounds? _bounds;

  GeoJsonPolylineLayer({
    required super.id,
    required super.title,
    required super.defaultSubtitle,
    required super.accentColor,
    required super.assetPath,
    required super.renderOrder,
    super.initialVisible,
    super.loadEagerly,
    required this.strokeColor,
    required this.strokeWidth,
    this.borderColor = Colors.transparent,
    this.borderStrokeWidth = 0.0,
    this.pattern,
    this.unwrapOuterRing = false,
    this.firstFeatureOnly = false,
    this.loadedSubtitleBuilder,
  });

  List<Polyline> get polylines => List.unmodifiable(_polylines);
  List<LatLng> get primaryPoints => List.unmodifiable(_primaryPoints);
  MapBounds? get bounds => _bounds;

  @override
  String get subtitle {
    if (_polylines.isNotEmpty && loadedSubtitleBuilder != null) {
      return loadedSubtitleBuilder!(_polylines.length);
    }
    return super.subtitle;
  }

  @override
  void parseFeatures(List<dynamic> features) {
    final parsedLines = <Polyline>[];
    List<LatLng> primaryPts = const [];
    double minLat = 90;
    double maxLat = -90;
    double minLng = 180;
    double maxLng = -180;
    bool hasAnyPoint = false;

    final iterable = firstFeatureOnly && features.isNotEmpty
        ? [features.first]
        : features;

    for (final rawFeature in iterable) {
      if (rawFeature is! Map<String, dynamic>) continue;
      final geom = rawFeature['geometry'] as Map<String, dynamic>? ?? {};
      final rawCoords = geom['coordinates'] as List? ?? const [];
      final ringOrLine = unwrapOuterRing ? rawCoords.firstOrNull : rawCoords;
      final pts = GeoJsonOverlayLayer.extractLatLngList(ringOrLine);
      if (pts.length < 2) continue;

      if (primaryPts.isEmpty) {
        primaryPts = pts;
      }
      for (final p in pts) {
        hasAnyPoint = true;
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLng) minLng = p.longitude;
        if (p.longitude > maxLng) maxLng = p.longitude;
      }

      parsedLines.add(
        Polyline(
          points: pts,
          color: strokeColor,
          strokeWidth: strokeWidth,
          borderColor: borderColor,
          borderStrokeWidth: borderStrokeWidth,
          pattern: pattern ?? const StrokePattern.solid(),
        ),
      );
    }

    _polylines = parsedLines;
    _primaryPoints = primaryPts;
    _bounds = hasAnyPoint
        ? MapBounds(
            minLat: minLat,
            maxLat: maxLat,
            minLng: minLng,
            maxLng: maxLng,
          )
        : null;
  }

  @override
  void resetGeometry() {
    _polylines = const [];
    _primaryPoints = const [];
    _bounds = null;
  }

  @override
  List<Widget> buildMapLayers() {
    if (!isVisible || _polylines.isEmpty) return const [];
    return [PolylineLayer(polylines: _polylines)];
  }
}

/// Registri terpusat untuk mengelola siklus hidup, toggle visibilitas, dan
/// komposisi render seluruh lapisan spasial peta secara polimorfik.
class MapSpatialLayerRegistry extends ChangeNotifier {
  static const String desaBoundaryLayerId = 'desa_boundary';
  static const String neighborMaskLayerId = 'neighbor_mask';
  static const String osmBuildingsLayerId = 'osm_buildings';
  static const String osmRoadsLayerId = 'osm_roads';
  static const String osmWaterwaysLayerId = 'osm_waterways';

  final List<MapOverlayLayer> _layers;
  bool _disposed = false;

  MapSpatialLayerRegistry(List<MapOverlayLayer> layers)
    : _layers = List<MapOverlayLayer>.unmodifiable(layers);

  /// Konstruksi standar 5 lapisan spasial wilayah Desa Bobojong (BIG & OSM).
  factory MapSpatialLayerRegistry.bobojongDefaults() {
    return MapSpatialLayerRegistry([
      GeoJsonPolylineLayer(
        id: desaBoundaryLayerId,
        title: 'Batas Desa Bobojong (BIG)',
        defaultSubtitle: 'Garis merah putus-putus batas resmi desa',
        accentColor: const Color(0xFFE74C3C),
        assetPath: 'assets/data/bobojong_batas_big.geojson',
        renderOrder: 50,
        initialVisible: true,
        loadEagerly: true,
        strokeColor: const Color(0xFFE74C3C),
        strokeWidth: 2.8,
        borderColor: Colors.white,
        borderStrokeWidth: 1.2,
        pattern: StrokePattern.dashed(segments: const [10, 5]),
        unwrapOuterRing: true,
        firstFeatureOnly: true,
      ),
      GeoJsonPolygonLayer(
        id: neighborMaskLayerId,
        title: 'Sembunyikan Wilayah Sekitar',
        defaultSubtitle: 'Redupkan desa tetangga agar wilayah desa lebih jelas',
        accentColor: const Color(0xFF3498DB),
        assetPath: 'assets/data/kecamatan_mande_desa_big.geojson',
        renderOrder: 10,
        initialVisible: true,
        loadEagerly: true,
        fillColor: Colors.white.withValues(alpha: 0.65),
        borderColor: Colors.blueGrey.withValues(alpha: 0.45),
        borderStrokeWidth: 1.2,
        minVertexCount: 1,
        neighborExtractor: _extractNeighborDesa,
      ),
      GeoJsonPolygonLayer(
        id: osmBuildingsLayerId,
        title: 'Bangunan & Rumah Warga',
        defaultSubtitle: '5.313 bidang bangunan Desa Bobojong',
        accentColor: const Color(0xFFE67E22),
        assetPath: 'assets/data/bobojong_buildings_osm.geojson',
        renderOrder: 20,
        initialVisible: false,
        loadEagerly: false,
        fillColor: const Color(0xFFE67E22).withValues(alpha: 0.35),
        borderColor: const Color(0xFFD35400).withValues(alpha: 0.85),
        borderStrokeWidth: 1.0,
        loadedSubtitleBuilder: (count) =>
            '$count bidang bangunan Desa Bobojong',
      ),
      GeoJsonPolylineLayer(
        id: osmRoadsLayerId,
        title: 'Jalan & Gang Desa',
        defaultSubtitle: '161 ruas jalan & gang lingkungan',
        accentColor: const Color(0xFFF39C12),
        assetPath: 'assets/data/bobojong_roads_osm.geojson',
        renderOrder: 40,
        initialVisible: false,
        loadEagerly: false,
        strokeColor: const Color(0xFFF39C12),
        strokeWidth: 2.2,
        loadedSubtitleBuilder: (count) =>
            '$count ruas jalan & gang lingkungan',
      ),
      GeoJsonPolylineLayer(
        id: osmWaterwaysLayerId,
        title: 'Sungai & Perairan',
        defaultSubtitle: 'Sungai Cibalagung, Citarum & Waduk Cirata',
        accentColor: const Color(0xFF2980B9),
        assetPath: 'assets/data/bobojong_waterways_osm.geojson',
        renderOrder: 30,
        initialVisible: false,
        loadEagerly: false,
        strokeColor: const Color(0xFF2980B9),
        strokeWidth: 2.4,
      ),
    ]);
  }

  static NeighborDesaInfo? _extractNeighborDesa(
    Map<String, dynamic> props,
    List<LatLng> ring,
  ) {
    final name = props['NAMOBJ'] as String? ?? '';
    if (name.isEmpty || name.toLowerCase() == 'bobojong') return null;
    final kecamatan = props['WADMKC'] as String? ?? 'Mande';

    double sumLat = 0;
    double sumLng = 0;
    for (final pt in ring) {
      sumLat += pt.latitude;
      sumLng += pt.longitude;
    }

    return NeighborDesaInfo(
      name: name,
      kecamatan: kecamatan,
      polygon: ring,
      center: LatLng(sumLat / ring.length, sumLng / ring.length),
    );
  }

  /// Daftar lapisan dalam urutan tampilan panel kontrol.
  List<MapOverlayLayer> get layers => _layers;

  MapOverlayLayer? byId(String id) {
    for (final layer in _layers) {
      if (layer.id == id) return layer;
    }
    return null;
  }

  GeoJsonPolylineLayer? get _boundaryLayer {
    final layer = byId(desaBoundaryLayerId);
    return layer is GeoJsonPolylineLayer ? layer : null;
  }

  List<LatLng> get desaBoundaryPoints =>
      _boundaryLayer?.primaryPoints ?? const [];

  MapBounds? get desaBounds => _boundaryLayer?.bounds;

  bool get hasDesaBoundaryData =>
      desaBoundaryPoints.isNotEmpty || desaBounds != null;

  /// Memuat secara paralel semua lapisan yang dikonfigurasi untuk dimuat sejak awal.
  Future<void> loadEagerLayers() async {
    final eagerTargets = _layers.where((l) => l.loadEagerly && l.isVisible);
    await Future.wait(eagerTargets.map((l) => l.ensureLoaded()));
    _notifySafely();
  }

  /// Mengubah status visibilitas lapisan dan memicu pemuatan GeoJSON secara malas jika belum dimuat.
  Future<void> toggleLayer(String id) async {
    final layer = byId(id);
    if (layer == null) return;

    final nextVisible = !layer.isVisible;
    layer.setVisible(nextVisible);
    _notifySafely();

    if (nextVisible && !layer.isLoaded) {
      await layer.ensureLoaded();
      _notifySafely();
    }
  }

  /// Membersihkan seluruh cache geometri lapisan (misal saat wilayah dimuat ulang).
  void resetLoadedData() {
    for (final layer in _layers) {
      layer.clearCache();
    }
    _notifySafely();
  }

  /// Merakit seluruh widget lapisan aktif secara polimorfik berdasarkan urutan z-index (`renderOrder`).
  List<Widget> buildActiveMapLayers() {
    final ordered = _layers.where((l) => l.isVisible).toList()
      ..sort((a, b) => a.renderOrder.compareTo(b.renderOrder));

    final widgets = <Widget>[];
    for (final layer in ordered) {
      widgets.addAll(layer.buildMapLayers());
    }
    return widgets;
  }

  void _notifySafely() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
