import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../blok_backup_scheduler.dart';
import '../blok_data_store.dart';
import '../blok_record.dart';
import '../download_helper.dart';
import '../dusun_data.dart';
import '../nop_helper.dart';
import '../services/location_service.dart';
import 'kml_parser.dart';
import 'map_models.dart';
import 'map_pin_store.dart';
import 'map_spatial_layers.dart';

/// Hasil operasi impor berkas KML menggunakan hirarki *sealed class*.
sealed class KmlImportOutcome {
  const KmlImportOutcome();
}

final class KmlImportCancelled extends KmlImportOutcome {
  const KmlImportCancelled();
}

final class KmlImportEmpty extends KmlImportOutcome {
  const KmlImportEmpty();
}

final class KmlImportSuccess extends KmlImportOutcome {
  final int importedCount;
  final int totalActiveDots;
  final MapCoordinate firstCoordinate;

  const KmlImportSuccess({
    required this.importedCount,
    required this.totalActiveDots,
    required this.firstCoordinate,
  });
}

final class KmlImportFailure extends KmlImportOutcome {
  final Object error;

  const KmlImportFailure(this.error);
}

/// Hasil operasi ekspor berkas KML menggunakan hirarki *sealed class*.
sealed class KmlExportOutcome {
  const KmlExportOutcome();
}

final class KmlExportNoDots extends KmlExportOutcome {
  const KmlExportNoDots();
}

final class KmlExportCancelled extends KmlExportOutcome {
  const KmlExportCancelled();
}

final class KmlExportSuccess extends KmlExportOutcome {
  final String savedPath;
  final int dotCount;

  const KmlExportSuccess({required this.savedPath, required this.dotCount});
}

final class KmlExportFailure extends KmlExportOutcome {
  final Object error;

  const KmlExportFailure(this.error);
}

/// Ringkasan hasil penyimpanan pin NOP pada suatu koordinat.
class PinAssignmentResult {
  final int savedCount;
  final int movedCount;
  final MapCoordinate coordinate;

  const PinAssignmentResult({
    required this.savedCount,
    required this.movedCount,
    required this.coordinate,
  });
}

/// Pengontrol state terenkapsulasi untuk layar Peta Objek Pajak DHKP.
///
/// Mengelola data pin & DHKP, filter wilayah/blok/status, perhitungan ringkasan
/// status, daftar opsi dusun terpadu, impor/ekspor KML, serta penandaan GPS.
class DhkpMapController extends ChangeNotifier {
  // Titik pusat koordinat Kabupaten Cianjur (Alun-Alun / Pusat Pemda Cianjur)
  static const LatLng _cianjurCenter = LatLng(-6.8219, 107.1398);

  final List<BlokRecord>? initialRecords;
  final int? initialDusun;
  final String? initialBlok;
  final List<MapTaxDot>? initialDots;
  final List<MapDusunZone>? initialZones;
  final MapSpatialLayerRegistry layerRegistry;

  List<MapTaxDot> _allDots;
  List<MapDusunZone> _zones;
  List<BlokRecord> _uniqueDhkpRecords = const [];
  List<MapPinEntry> _savedPins = const [];

  int? _selectedDusun;
  String? _selectedBlok;
  MapDotStatus? _filterStatus;
  MapTaxDot? _selectedDot;

  bool _isPinPlacementMode = false;
  bool _isFetchingGps = false;
  FieldLocationResult? _currentGpsLocation;
  LatLng? _draftPinLatLng;

  LiveMapProvider _activeProvider = LiveMapProvider.googleHybrid;
  bool _isSearching = false;
  bool _disposed = false;

  DhkpMapController({
    required this.layerRegistry,
    this.initialRecords,
    this.initialDusun,
    this.initialBlok,
    this.initialDots,
    this.initialZones,
  }) : _selectedDusun = initialDusun,
       _selectedBlok = initialBlok,
       _allDots = initialDots != null ? List.of(initialDots) : [],
       _zones = initialZones != null ? List.of(initialZones) : [];

  // --- Akses baca terenkapsulasi ---

  List<MapTaxDot> get allDots => List.unmodifiable(_allDots);
  List<MapDusunZone> get zones => List.unmodifiable(_zones);
  List<BlokRecord> get uniqueDhkpRecords =>
      List.unmodifiable(_uniqueDhkpRecords);
  List<MapPinEntry> get savedPins => List.unmodifiable(_savedPins);

  int? get selectedDusun => _selectedDusun;
  String? get selectedBlok => _selectedBlok;
  MapDotStatus? get filterStatus => _filterStatus;
  MapTaxDot? get selectedDot => _selectedDot;

  bool get isPinPlacementMode => _isPinPlacementMode;
  bool get isFetchingGps => _isFetchingGps;
  FieldLocationResult? get currentGpsLocation => _currentGpsLocation;
  LatLng? get draftPinLatLng => _draftPinLatLng;

  LiveMapProvider get activeProvider => _activeProvider;
  bool get isSearching => _isSearching;

  bool get isBobojongWilayah =>
      activeNopPrefix == defaultNopPrefix ||
      (activeKecamatanCode == '200' && activeKelurahanCode == '004');

  bool get isEmptyMap => _allDots.isEmpty && _zones.isEmpty;

  bool get hasAnyPinsOrDots => _savedPins.isNotEmpty || _allDots.isNotEmpty;

  bool get canFitDesaBounds =>
      layerRegistry.hasDesaBoundaryData || _allDots.isNotEmpty;

  /// Jarak bawah dinamis untuk elemen HUD saat kartu rincian titik sedang terbuka.
  double? get selectedDotClearance => _selectedDot != null
      ? (_selectedDot!.spptList.length > 1 ? 310.0 : 250.0)
      : null;

  /// Titik pusat dinamis wilayah kerja yang aktif:
  /// 1. Koordinat kantor desa dari manifest DHKP
  /// 2. Centroid kecamatan aktif dari katalog 32 kecamatan Cianjur
  /// 3. Pusat Kabupaten Cianjur
  LatLng get activeWilayahCenter {
    final kantor = effectiveKantorDesa;
    if (kantor != null) return kantor;
    final kecCentroid = kecamatanCentroids[activeKecamatanCode];
    if (kecCentroid != null) {
      return LatLng(kecCentroid.lat, kecCentroid.lng);
    }
    return _cianjurCenter;
  }

  /// Titik Kantor Desa dinamis dari manifest DHKP bila dikonfigurasi.
  LatLng? get effectiveKantorDesa {
    final dLat = DusunData.instance.kantorDesaLat;
    final dLng = DusunData.instance.kantorDesaLng;
    if (dLat != null && dLng != null) {
      return LatLng(dLat, dLng);
    }
    return null;
  }

  /// Titik fokus dusun dinamis dari manifest DHKP bila tersedia.
  LatLng? getDusunFocus(int dusunNumber) {
    for (final d in DusunData.instance.allDusuns) {
      if (d.number == dusunNumber && d.focusLat != null && d.focusLng != null) {
        return LatLng(d.focusLat!, d.focusLng!);
      }
    }
    return null;
  }

  MapDusunZone? get currentZone {
    if (_selectedDusun == null) return null;
    for (final z in _zones) {
      if (z.dusunNumber == _selectedDusun) return z;
    }
    return null;
  }

  List<MapTaxDot> get visibleDots {
    if (_selectedDusun == null) return _allDots;
    return _allDots.where((d) => d.dusunNumber == _selectedDusun).toList();
  }

  List<MapTaxDot> get filteredDots {
    return visibleDots.where((dot) {
      if (_selectedBlok != null && dot.blok != _selectedBlok) return false;
      if (_filterStatus != null && dot.status != _filterStatus) return false;
      return true;
    }).toList();
  }

  List<String> get currentZoneBloks {
    final zone = currentZone;
    if (zone != null && zone.bloks.isNotEmpty) {
      return zone.bloks;
    }
    return visibleDots.map((d) => d.blok).toSet().toList()..sort();
  }

  /// Statistik jumlah titik per status pada dusun/wilayah aktif.
  MapStatusCounts get statusCounts => MapStatusCounts.fromDots(visibleDots);

  /// Daftar opsi dusun terpadu (prioritas: manifest [DusunData] -> zona KML -> nomor dusun pada titik).
  List<MapDusunOption> resolveDusunOptions() {
    final currentDusuns = DusunData.instance.currentDusuns;
    if (currentDusuns.isNotEmpty) {
      return currentDusuns.map((d) {
        final rawAlias =
            d.alias ??
            (d.name.startsWith('Dusun ') ? d.name.substring(6) : d.name);
        return MapDusunOption(
          number: d.number,
          label: _formatDusunLabel(d.number, rawAlias),
        );
      }).toList();
    }

    if (_zones.isNotEmpty) {
      return _zones.map((z) {
        final rawAlias = z.name.startsWith('Dusun ')
            ? z.name.substring(6)
            : z.name;
        return MapDusunOption(
          number: z.dusunNumber,
          label: _formatDusunLabel(z.dusunNumber, rawAlias),
        );
      }).toList();
    }

    final dotDusunNums =
        _allDots
            .map((d) => d.dusunNumber)
            .where((n) => n > 0)
            .toSet()
            .toList()
          ..sort();
    return dotDusunNums
        .map((n) => MapDusunOption(number: n, label: 'Dusun $n'))
        .toList();
  }

  static String _formatDusunLabel(int number, String? aliasName) {
    final clean = aliasName?.trim() ?? '';
    if (clean.isNotEmpty && clean != '$number') {
      return 'Dusun $number ($clean)';
    }
    return 'Dusun $number';
  }

  // --- Pemuatan data awal ---

  /// Memuat aset spasial bawaan & pin tersimpan. Mengembalikan `true` jika
  /// terdapat titik objek pajak untuk penyesuaian kamera awal.
  Future<bool> loadInitialData() async {
    _allDots = initialDots != null ? List.of(initialDots!) : [];
    _zones = initialZones != null ? List.of(initialZones!) : [];
    _selectedDusun = initialDusun;
    _selectedBlok = initialBlok;
    _selectedDot = null;
    layerRegistry.resetLoadedData();
    _notifySafely();

    // Jika diuji dengan initialRecords kosong tanpa dots, biarkan peta bersih
    if (initialRecords != null &&
        initialRecords!.isEmpty &&
        initialDots == null) {
      return false;
    }

    await Future.wait([
      if (isBobojongWilayah) layerRegistry.loadEagerLayers(),
      _loadSavedPinsAndDhkp(),
    ]);

    return _allDots.isNotEmpty;
  }

  Future<void> _loadSavedPinsAndDhkp() async {
    final rawRecords = initialRecords ?? await BlokDataStore.instance.loadAll();
    final uniqueRecords = MapPinStore.buildLatestRecordByNop(
      rawRecords,
    ).values.toList()..sort((a, b) => a.nop.compareTo(b.nop));

    final pins = await MapPinStore.instance.loadAll();
    if (_disposed) return;

    _uniqueDhkpRecords = uniqueRecords;
    _savedPins = pins;
    if (initialDots == null && pins.isNotEmpty) {
      _allDots = MapPinStore.buildGroupedDots(
        pins: pins,
        dhkpRecords: uniqueRecords,
      );
    }
    _notifySafely();
  }

  Future<void> ensureUniqueDhkpLoaded() async {
    if (_uniqueDhkpRecords.isNotEmpty) return;
    final raw = initialRecords ?? await BlokDataStore.instance.loadAll();
    if (_disposed) return;
    _uniqueDhkpRecords = MapPinStore.buildLatestRecordByNop(
      raw,
    ).values.toList()..sort((a, b) => a.nop.compareTo(b.nop));
    _notifySafely();
  }

  // --- Mutasi state filter, pencarian, dan interaksi ---

  void setProvider(LiveMapProvider provider) {
    if (_activeProvider == provider) return;
    _activeProvider = provider;
    _notifySafely();
  }

  void setSearching(bool searching) {
    if (_isSearching == searching) return;
    _isSearching = searching;
    _notifySafely();
  }

  void selectAllDusuns() {
    _selectedDusun = null;
    _selectedBlok = null;
    _selectedDot = null;
    _notifySafely();
  }

  void selectDusun(int dusunNumber) {
    _selectedDusun = dusunNumber;
    _selectedBlok = null;
    _selectedDot = null;
    _notifySafely();
  }

  void selectBlok(String? blok) {
    _selectedBlok = blok;
    _selectedDot = null;
    _notifySafely();
  }

  void toggleStatusFilter(MapDotStatus status) {
    _filterStatus = _filterStatus == status ? null : status;
    _notifySafely();
  }

  void selectDot(MapTaxDot? dot) {
    _selectedDot = dot;
    _notifySafely();
  }

  void togglePinPlacementMode([bool? enabled]) {
    final next = enabled ?? !_isPinPlacementMode;
    _isPinPlacementMode = next;
    if (next) {
      _selectedDot = null;
    }
    _notifySafely();
  }

  void setDraftPin(LatLng? point) {
    _draftPinLatLng = point;
    _notifySafely();
  }

  void clearGpsLocation() {
    _currentGpsLocation = null;
    _notifySafely();
  }

  /// Mencari titik pertama pada dusun aktif yang cocok dengan nama WP atau NOP.
  MapTaxDot? findDotByQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return null;
    for (final dot in visibleDots) {
      if (dot.namaWajibPajak.toLowerCase().contains(q) ||
          dot.nop.toLowerCase().contains(q)) {
        return dot;
      }
      final matchesNested = dot.spptList.any(
        (r) =>
            r.nop.toLowerCase().contains(q) ||
            r.namaWajibPajak.toLowerCase().contains(q),
      );
      if (matchesNested) return dot;
    }
    return null;
  }

  // --- Pengelolaan pin, GPS, dan berkas KML ---

  /// Memetakan NOP yang sudah tertanda di [coordinate] maupun di lokasi lain
  /// sebagai masukan dialog pemilih NOP.
  ({
    Set<String> existingNopsAtCoordinate,
    Map<String, MapCoordinate> existingPinCoordByNop,
  })
  inspectPinsAroundCoordinate(MapCoordinate coordinate) {
    final targetKey = MapPinEntry.coordinateKey(
      coordinate.latitude,
      coordinate.longitude,
    );
    final existingAtCoord = <String>{};
    final coordByNop = <String, MapCoordinate>{};
    for (final pin in _savedPins) {
      final coord = MapCoordinate(pin.latitude, pin.longitude);
      coordByNop[pin.nop] = coord;
      if (MapPinEntry.coordinateKey(pin.latitude, pin.longitude) == targetKey) {
        existingAtCoord.add(pin.nop);
      }
    }
    return (
      existingNopsAtCoordinate: existingAtCoord,
      existingPinCoordByNop: coordByNop,
    );
  }

  /// Menyematkan satu atau lebih [selectedRecords] pada [coordinate] dan
  /// memperbarui seluruh titik yang dikelompokkan.
  Future<PinAssignmentResult> assignNopsAtCoordinate({
    required MapCoordinate coordinate,
    required List<BlokRecord> selectedRecords,
    required Map<String, MapCoordinate> existingPinCoordByNop,
    String source = 'manual',
  }) async {
    final targetKey = MapPinEntry.coordinateKey(
      coordinate.latitude,
      coordinate.longitude,
    );
    final movedCount = selectedRecords.where((rec) {
      final norm = MapPinEntry.normalizePinNop(rec.nop);
      final prev = existingPinCoordByNop[norm];
      return prev != null &&
          MapPinEntry.coordinateKey(prev.latitude, prev.longitude) != targetKey;
    }).length;

    final updatedPins = await MapPinStore.instance.assignNopsAtCoordinate(
      coordinate: coordinate,
      selectedRecords: selectedRecords,
      source: source,
    );

    _isPinPlacementMode = false;
    _applyUpdatedPins(updatedPins, selectCoordinateKey: targetKey);

    return PinAssignmentResult(
      savedCount: selectedRecords.length,
      movedCount: movedCount,
      coordinate: coordinate,
    );
  }

  /// Melepas satu NOP dari titik multi-NOP/tunggal tanpa menghapus NOP lain di titik tersebut.
  Future<void> removeSingleNopFromDot(MapTaxDot dot, BlokRecord entry) async {
    await ensureUniqueDhkpLoaded();
    final coordKey = MapPinEntry.coordinateKey(
      dot.coordinate.latitude,
      dot.coordinate.longitude,
    );
    final updatedPins = await MapPinStore.instance.removeNop(entry.nop);
    _applyUpdatedPins(updatedPins, selectCoordinateKey: coordKey);
  }

  /// Menghapus seluruh pin pada koordinat [dot].
  Future<void> removeWholeDot(MapTaxDot dot) async {
    await ensureUniqueDhkpLoaded();
    final updatedPins = await MapPinStore.instance.removeByCoordinate(
      dot.coordinate,
    );
    _applyUpdatedPins(updatedPins, clearSelection: true);
  }

  /// Mengosongkan seluruh pin tersimpan pada peta.
  Future<void> clearAllSavedPins() async {
    await MapPinStore.instance.clearAll();
    BlokBackupScheduler.instance.markDirty();
    _savedPins = const [];
    _allDots = [];
    _selectedDot = null;
    _draftPinLatLng = null;
    _notifySafely();
  }

  void _applyUpdatedPins(
    List<MapPinEntry> updatedPins, {
    String? selectCoordinateKey,
    bool clearSelection = false,
  }) {
    BlokBackupScheduler.instance.markDirty();
    final groupedDots = MapPinStore.buildGroupedDots(
      pins: updatedPins,
      dhkpRecords: _uniqueDhkpRecords,
    );

    MapTaxDot? nextSelected;
    if (!clearSelection) {
      final targetSelectKey =
          selectCoordinateKey ??
          (_selectedDot != null
              ? MapPinEntry.coordinateKey(
                  _selectedDot!.coordinate.latitude,
                  _selectedDot!.coordinate.longitude,
                )
              : null);
      if (targetSelectKey != null) {
        for (final dot in groupedDots) {
          final k = MapPinEntry.coordinateKey(
            dot.coordinate.latitude,
            dot.coordinate.longitude,
          );
          if (k == targetSelectKey) {
            nextSelected = dot;
            break;
          }
        }
      }
    }

    _savedPins = updatedPins;
    _allDots = groupedDots;
    _selectedDot = nextSelected;
    _draftPinLatLng = null;
    _notifySafely();
  }

  /// Membaca koordinat GPS lapangan terkini melalui [LocationService].
  Future<FieldLocationResult?> fetchGpsLocation() async {
    if (_isFetchingGps) return null;
    _isFetchingGps = true;
    _notifySafely();

    final result = await LocationService.instance.getCurrentFieldLocation();
    if (_disposed) return null;

    _isFetchingGps = false;
    if (result != null) {
      _currentGpsLocation = result;
    }
    _notifySafely();
    return result;
  }

  /// Membuka pemilih berkas `.kml`/`.xml`, memparsing, dan menggabungkan titiknya ke peta.
  Future<KmlImportOutcome> importKmlFile() async {
    try {
      final currentRecords =
          initialRecords ?? await BlokDataStore.instance.loadAll();
      final uniqueRecords = MapPinStore.buildLatestRecordByNop(
        currentRecords,
      ).values.toList()..sort((a, b) => a.nop.compareTo(b.nop));

      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['kml', 'xml'],
      );
      if (files.isEmpty || files.first.path == null) {
        return const KmlImportCancelled();
      }

      final file = File(files.first.path!);
      final text = await file.readAsString();
      final parseResult = GeoJsonOverlayLayer.canUseIsolate
          ? await Isolate.run(
              () => KmlParser.parse(text, dhkpRecords: uniqueRecords),
            )
          : KmlParser.parse(text, dhkpRecords: uniqueRecords);

      if (parseResult.dots.isEmpty) {
        return const KmlImportEmpty();
      }

      final entries = MapPinStore.entriesFromDots(
        parseResult.dots,
        source: 'kml',
      );
      var updatedPins = _savedPins;
      if (entries.isNotEmpty) {
        await MapPinStore.instance.mergeImportedPins(
          entries,
          onlyIfNewer: false,
        );
        updatedPins = await MapPinStore.instance.loadAll();
        BlokBackupScheduler.instance.markDirty();
      }

      final groupedDots = updatedPins.isNotEmpty
          ? MapPinStore.buildGroupedDots(
              pins: updatedPins,
              dhkpRecords: uniqueRecords,
            )
          : parseResult.dots;

      _uniqueDhkpRecords = uniqueRecords;
      _savedPins = updatedPins;
      _allDots = groupedDots;
      if (parseResult.dusunZones.isNotEmpty) {
        _zones = parseResult.dusunZones;
      }
      _selectedDot = null;
      _notifySafely();

      return KmlImportSuccess(
        importedCount: parseResult.dots.length,
        totalActiveDots: _allDots.length,
        firstCoordinate: parseResult.dots.first.coordinate,
      );
    } catch (e) {
      return KmlImportFailure(e);
    }
  }

  /// Mengekspor seluruh titik peta aktif ke berkas `.kml`.
  Future<KmlExportOutcome> exportKmlFile() async {
    if (_allDots.isEmpty) {
      return const KmlExportNoDots();
    }

    try {
      final desaLabel = activeDesaName.isNotEmpty ? activeDesaName : 'Wilayah';
      final kmlContent = KmlParser.exportToKml(
        villageName: desaLabel,
        dots: _allDots,
        zones: _zones,
      );
      final bytes = Uint8List.fromList(utf8.encode(kmlContent));
      final now = DateTime.now();
      final dateTag =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      final desaSlug = desaLabel
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final fileName =
          'peta_pbb_${desaSlug.isEmpty ? 'desa' : desaSlug}_$dateTag.kml';

      final savedPath = await DownloadHelper.saveBytes(
        bytes,
        fileName,
        dialogTitle: 'Simpan Koordinat Peta (.kml)',
      );
      if (savedPath == null) {
        return const KmlExportCancelled();
      }
      return KmlExportSuccess(savedPath: savedPath, dotCount: _allDots.length);
    } catch (e) {
      return KmlExportFailure(e);
    }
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
