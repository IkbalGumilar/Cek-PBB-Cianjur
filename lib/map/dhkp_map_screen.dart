import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../blok_record.dart';
import '../nop_helper.dart';
import '../user_friendly_error.dart';
import 'dhkp_map_controller.dart';
import 'map_camera_animator.dart';
import 'map_models.dart';
import 'map_nop_picker_dialog.dart';
import 'map_spatial_layers.dart';
import 'widgets/map_detail_card.dart';
import 'widgets/map_hud_overlays.dart';
import 'widgets/map_layer_control_sheet.dart';

export 'map_models.dart' show LiveMapProvider, NeighborDesaInfo;

/// Layar Navigasi Peta Objek Pajak Langsung (Peta Objek Pajak DHKP).
class DhkpMapScreen extends StatefulWidget {
  final List<BlokRecord>? initialRecords;
  final int? initialDusun;
  final String? initialBlok;
  final List<MapTaxDot>? initialDots;
  final List<MapDusunZone>? initialZones;

  /// Override khusus pengujian untuk mensimulasikan tombol GPS lapangan (seluler).
  @visibleForTesting
  static bool? debugShowGpsButtonOverride;

  static bool get _showGpsFieldButton =>
      debugShowGpsButtonOverride ?? isMobilePlatform;

  const DhkpMapScreen({
    super.key,
    this.initialRecords,
    this.initialDusun,
    this.initialBlok,
    this.initialDots,
    this.initialZones,
  });

  @override
  State<DhkpMapScreen> createState() => _DhkpMapScreenState();
}

class _DhkpMapScreenState extends State<DhkpMapScreen>
    with TickerProviderStateMixin {
  late final MapController _mapController;
  late final AnimationController _pulseController;
  late final MapSpatialLayerRegistry _layerRegistry;
  late final DhkpMapController _controller;
  late final MapCameraAnimator _cameraAnimator;
  late final Listenable _combinedListenable;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _layerRegistry = MapSpatialLayerRegistry.bobojongDefaults();
    _controller = DhkpMapController(
      layerRegistry: _layerRegistry,
      initialRecords: widget.initialRecords,
      initialDusun: widget.initialDusun,
      initialBlok: widget.initialBlok,
      initialDots: widget.initialDots,
      initialZones: widget.initialZones,
    );
    _cameraAnimator = MapCameraAnimator(
      mapController: _mapController,
      vsync: this,
    );
    _combinedListenable = Listenable.merge([_controller, _layerRegistry]);

    _loadData();
  }

  @override
  void dispose() {
    _cameraAnimator.dispose();
    _controller.dispose();
    _layerRegistry.dispose();
    _pulseController.dispose();
    _mapController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // --- Koordinasi Data, KML, Pin, dan GPS ---

  Future<void> _loadData() async {
    final hasDots = await _controller.loadInitialData();
    if (hasDots && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitDesaBounds();
      });
    }
  }

  Future<void> _pickKmlFile() async {
    final outcome = await _controller.importKmlFile();
    if (!mounted) return;

    switch (outcome) {
      case KmlImportCancelled():
        return;
      case KmlImportEmpty():
        _showSnackBar(
          'Berkas peta (.kml) tidak memuat koordinat objek pajak yang valid.',
          backgroundColor: Colors.orange,
        );
      case KmlImportSuccess(
        :final importedCount,
        :final totalActiveDots,
        :final firstCoordinate,
      ):
        _cameraAnimator.safeMove(
          firstCoordinate.toLatLng(),
          16.0,
          animated: false,
        );
        _showSnackBar(
          'Berhasil memuat berkas peta: $importedCount titik digabungkan (total $totalActiveDots titik aktif).',
          backgroundColor: Colors.green.shade700,
        );
      case KmlImportFailure(:final error):
        _showSnackBar(
          friendlyErrorMessage(
            error,
            fallback: 'Gagal memuat berkas peta (.kml).',
          ),
        );
    }
  }

  Future<void> _exportKmlFile() async {
    final outcome = await _controller.exportKmlFile();
    if (!mounted) return;

    switch (outcome) {
      case KmlExportNoDots():
        _showSnackBar(
          'Belum ada titik objek pajak untuk disimpan ke berkas peta (.kml).',
          backgroundColor: Colors.orange,
        );
      case KmlExportCancelled():
        return;
      case KmlExportSuccess(:final savedPath, :final dotCount):
        _showSnackBar(
          'Berkas peta ${friendlyFileName(savedPath)} berhasil disimpan ($dotCount titik).',
          backgroundColor: Colors.green.shade700,
        );
      case KmlExportFailure(:final error):
        _showSnackBar(
          friendlyErrorMessage(
            error,
            fallback: 'Gagal menyimpan berkas peta (.kml).',
          ),
        );
    }
  }

  Future<void> _activateGpsLocation() async {
    if (_controller.isFetchingGps) return;
    final result = await _controller.fetchGpsLocation();
    if (!mounted) return;

    if (result == null) {
      _showSnackBar(
        'Lokasi GPS belum tersedia. Aktifkan GPS dan izin lokasi perangkat, lalu coba lagi.',
        backgroundColor: Colors.orange,
      );
      return;
    }

    _cameraAnimator.focusWithMinimumZoom(
      LatLng(result.latitude, result.longitude),
      minZoom: result.isFallbackIp ? 14.5 : 17.5,
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.isFallbackIp
              ? 'Posisi perkiraan (${result.sourceDescription}). Gunakan Pin Manual di peta agar presisi.'
              : 'Lokasi GPS terkunci (${result.sourceDescription}). Tekan "Tandai NOP" untuk menyematkan pin.',
        ),
        backgroundColor: result.isFallbackIp
            ? Colors.orange.shade800
            : Colors.blue.shade700,
        action: SnackBarAction(
          label: 'Tandai NOP',
          textColor: Colors.white,
          onPressed: () {
            _pinAtCoordinate(
              LatLng(result.latitude, result.longitude),
              source: 'gps',
            );
          },
        ),
      ),
    );
  }

  Future<void> _pinAtCoordinate(
    LatLng point, {
    String source = 'manual',
  }) async {
    await _controller.ensureUniqueDhkpLoaded();
    if (!mounted) return;

    final targetCoord = MapCoordinate(point.latitude, point.longitude);
    final pinInspection = _controller.inspectPinsAroundCoordinate(targetCoord);
    _controller.setDraftPin(point);

    final selectedRecords = await showMapNopPickerDialog(
      context,
      coordinate: targetCoord,
      uniqueDhkpRecords: _controller.uniqueDhkpRecords,
      existingNopsAtCoordinate: pinInspection.existingNopsAtCoordinate,
      existingPinCoordByNop: pinInspection.existingPinCoordByNop,
      sourceLabel: source == 'gps' ? 'GPS Lapangan' : 'Pin Manual',
    );

    if (!mounted) return;
    if (selectedRecords == null || selectedRecords.isEmpty) {
      _controller.setDraftPin(null);
      return;
    }

    final result = await _controller.assignNopsAtCoordinate(
      coordinate: targetCoord,
      selectedRecords: selectedRecords,
      existingPinCoordByNop: pinInspection.existingPinCoordByNop,
      source: source,
    );
    if (!mounted) return;

    HapticFeedback.mediumImpact();
    _cameraAnimator.focusWithMinimumZoom(result.coordinate.toLatLng());

    final infoSuffix = result.movedCount > 0
        ? ' (${result.movedCount} NOP dipindah/digabungkan ke koordinat ini)'
        : '';
    _showSnackBar(
      'Tersimpan ${result.savedCount} NOP pada titik ini$infoSuffix.',
      backgroundColor: Colors.green.shade700,
    );
  }

  Future<void> _removeSingleNopFromDot(MapTaxDot dot, BlokRecord entry) async {
    final confirmed = await _confirmDestructiveAction(
      title: 'Hapus NOP dari Titik Ini?',
      content:
          'NOP ${entry.nop} (${entry.namaWajibPajak}) akan dihapus dari titik peta ini.\n\n'
          '${dot.spptList.length > 1 ? 'NOP lainnya pada koordinat yang sama tetap dipertahankan. ' : ''}'
          'Data tagihan DHKP tidak akan terhapus.',
      confirmLabel: 'Hapus NOP',
    );
    if (!confirmed || !mounted) return;

    await _controller.removeSingleNopFromDot(dot, entry);
    if (!mounted) return;
    _showSnackBar('NOP ${entry.nop} dilepas dari koordinat peta.');
  }

  Future<void> _removeWholeDot(MapTaxDot dot) async {
    final count = dot.spptList.length;
    final confirmed = await _confirmDestructiveAction(
      title: 'Hapus Titik Koordinat?',
      content:
          'Seluruh $count NOP pada titik ini akan dihapus penandaannya dari peta. Data tagihan DHKP tetap aman.',
      confirmLabel: 'Hapus Titik',
    );
    if (!confirmed || !mounted) return;

    await _controller.removeWholeDot(dot);
    if (!mounted) return;
    _showSnackBar('Titik koordinat berhasil dihapus.');
  }

  Future<void> _clearAllSavedPins() async {
    if (!_controller.hasAnyPinsOrDots) return;
    final confirmed = await _confirmDestructiveAction(
      title: 'Kosongkan Semua Pin Peta?',
      content:
          'Seluruh ${_controller.savedPins.length} penandaan NOP di peta akan dihapus. Data DHKP utama tetap aman.',
      confirmLabel: 'Kosongkan',
    );
    if (!confirmed || !mounted) return;

    await _controller.clearAllSavedPins();
    if (!mounted) return;
    _showSnackBar('Semua penandaan koordinat di peta telah dihapus.');
  }

  Future<bool> _confirmDestructiveAction({
    required String title,
    required String content,
    required String confirmLabel,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  // --- Navigasi Kamera & Seleksi ---

  void _selectAllDusuns() {
    _controller.selectAllDusuns();
    _fitDesaBounds();
  }

  void _selectDusun(int dusunNumber) {
    _controller.selectDusun(dusunNumber);
    _cameraAnimator.focusDusun(
      manifestFocus: _controller.getDusunFocus(dusunNumber),
      zone: _controller.currentZone,
      dusunDots: _controller.visibleDots,
    );
  }

  void _selectBlok(String? blok) {
    _controller.selectBlok(blok);
    if (blok != null) {
      final matching = _controller.visibleDots
          .where((d) => d.blok == blok)
          .toList();
      _cameraAnimator.focusBlok(matching);
    }
  }

  void _selectDot(MapTaxDot dot) {
    _controller.selectDot(dot);
    _cameraAnimator.focusDot(dot);
  }

  void _sorotRumahPemilik(MapTaxDot dot) {
    final ownerCoord = dot.ownerCoordinate;
    if (ownerCoord == null) return;
    _cameraAnimator.animateTo(ownerCoord.toLatLng(), 17.0);
    _showSnackBar(
      '🎯 Menyorot rumah pemilik: ${dot.namaWajibPajak} (${dot.alamatWp})',
      backgroundColor: const Color(0xFFD97706),
      duration: const Duration(seconds: 3),
    );
  }

  void _fitDesaBounds() {
    _cameraAnimator.fitDesaOverview(
      boundaryPoints: _layerRegistry.desaBoundaryPoints,
      desaBounds: _layerRegistry.desaBounds,
      dots: _controller.allDots,
    );
  }

  void _focusKantorDesa() {
    final kantorPos = _controller.effectiveKantorDesa;
    if (kantorPos == null) return;
    HapticFeedback.lightImpact();
    _cameraAnimator.focusKantorDesa(kantorPos);

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.account_balance_rounded,
              color: Color(0xFFF1C40F),
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Menuju lokasi Kantor Desa $activeDesaName...',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        duration: const Duration(milliseconds: 1600),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor: const Color(0xFF1E293B),
      ),
    );
  }

  void _showSnackBar(
    String message, {
    Color? backgroundColor,
    Duration duration = const Duration(seconds: 4),
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        duration: duration,
      ),
    );
  }

  // --- Komposisi UI Utama ---

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final desaName = activeDesaName.isNotEmpty ? activeDesaName : 'BOBOJONG';
    final kecName = activeKecamatanName.isNotEmpty
        ? activeKecamatanName
        : 'MANDE';

    return ListenableBuilder(
      listenable: _combinedListenable,
      builder: (context, _) {
        final isEmptyMap = _controller.isEmptyMap;
        final filteredDots = _controller.filteredDots;
        final selectedDot = _controller.selectedDot;
        final gpsLocation = _controller.currentGpsLocation;
        final bottomClearance = _controller.selectedDotClearance;

        return Scaffold(
          backgroundColor: isDark
              ? const Color(0xFF0F141C)
              : const Color(0xFFE2E8F0),
          appBar: _buildAppBar(
            isDark: isDark,
            isEmptyMap: isEmptyMap,
            desaName: desaName,
            kecName: kecName,
          ),
          body: Stack(
            children: [
              // 1. Peta Live Interaktif (FlutterMap Full Screen)
              Positioned.fill(
                child: RepaintBoundary(
                  child: FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _controller.activeWilayahCenter,
                      initialZoom: 13.0,
                      minZoom: 11.0,
                      maxZoom: 19.0,
                      onTap: (_, point) {
                        if (_controller.isPinPlacementMode) {
                          _pinAtCoordinate(point, source: 'manual');
                          return;
                        }
                        if (_controller.selectedDot != null) {
                          _controller.selectDot(null);
                        }
                      },
                      onLongPress: (_, point) {
                        _pinAtCoordinate(point, source: 'manual');
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: _controller.activeProvider.urlTemplate,
                        userAgentPackageName: 'id.cianjur.pbb',
                        maxZoom: 19,
                      ),
                      ..._layerRegistry.buildActiveMapLayers(),
                      if (selectedDot != null &&
                          selectedDot.hasSeparateOwnerLocation)
                        ...buildMapOwnerBeaconLayers(selectedDot),
                      if (_controller.effectiveKantorDesa != null)
                        MapKantorDesaMarkerLayer(
                          position: _controller.effectiveKantorDesa!,
                          activeDesaName: activeDesaName,
                          pulseAnimation: _pulseController,
                          onTap: _focusKantorDesa,
                        ),
                      MapInteractiveMarkersLayer(
                        dots: filteredDots,
                        selectedDot: selectedDot,
                        gpsLocation: gpsLocation,
                        draftPinLatLng: _controller.draftPinLatLng,
                        pulseAnimation: _pulseController,
                        onTapDot: (dot) {
                          if (_controller.isPinPlacementMode) {
                            _pinAtCoordinate(
                              dot.coordinate.toLatLng(),
                              source: 'manual',
                            );
                            return;
                          }
                          _selectDot(dot);
                        },
                        onTapGpsMarker: (pos) =>
                            _pinAtCoordinate(pos, source: 'gps'),
                      ),
                    ],
                  ),
                ),
              ),

              // 2. Panel Navigasi Dusun & Blok atau Prompt Peta Kosong
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: MapNavigationHeaderPanel(
                  isDark: isDark,
                  isEmptyMap: isEmptyMap,
                  activeDesaName: activeDesaName,
                  activeZoneTitle:
                      _controller.currentZone?.name.toUpperCase() ??
                      'SEMUA WILAYAH',
                  selectedDusun: _controller.selectedDusun,
                  selectedBlok: _controller.selectedBlok,
                  dusunOptions: _controller.resolveDusunOptions(),
                  availableBloks: _controller.currentZoneBloks,
                  onUploadKml: _pickKmlFile,
                  onSelectAllDusuns: _selectAllDusuns,
                  onSelectDusun: _selectDusun,
                  onSelectBlok: _selectBlok,
                ),
              ),

              // 3. Banner Mode Pasang Pin atau GPS Aktif
              if (_controller.isPinPlacementMode || gpsLocation != null)
                Positioned(
                  left: 14,
                  right: 76,
                  bottom:
                      bottomClearance ??
                      (_controller.allDots.isNotEmpty ? 54 : 16),
                  child: MapActiveModeBanner(
                    isDark: isDark,
                    isPinPlacementMode: _controller.isPinPlacementMode,
                    currentGpsLocation: gpsLocation,
                    onCancelPinMode: () =>
                        _controller.togglePinPlacementMode(false),
                    onTagAtGpsLocation: () {
                      if (gpsLocation == null) return;
                      _pinAtCoordinate(
                        LatLng(gpsLocation.latitude, gpsLocation.longitude),
                        source: 'gps',
                      );
                    },
                    onDismissGps: _controller.clearGpsLocation,
                  ),
                ),

              // 4. Tombol Cepat Kanan (GPS, Pasang Pin, Batas Wilayah, Kantor Desa, Zoom)
              Positioned(
                right: 14,
                bottom: bottomClearance ?? 70,
                child: MapQuickActionsColumn(
                  isDark: isDark,
                  showGpsFieldButton: DhkpMapScreen._showGpsFieldButton,
                  hasGpsLocation: gpsLocation != null,
                  isFetchingGps: _controller.isFetchingGps,
                  isPinPlacementMode: _controller.isPinPlacementMode,
                  canFitDesaBounds: _controller.canFitDesaBounds,
                  hasKantorDesa: _controller.effectiveKantorDesa != null,
                  onActivateGps: _activateGpsLocation,
                  onTogglePinMode: _controller.togglePinPlacementMode,
                  onFitDesaBounds: _fitDesaBounds,
                  onFocusKantorDesa: _focusKantorDesa,
                  onZoomIn: () => _cameraAnimator.zoomBy(1),
                  onZoomOut: () => _cameraAnimator.zoomBy(-1),
                ),
              ),

              // 5. HUD Indikator & Filter Status Pembayaran
              if (_controller.allDots.isNotEmpty)
                Positioned(
                  left: 14,
                  bottom: bottomClearance ?? 16,
                  child: MapStatusSummaryHud(
                    isDark: isDark,
                    counts: _controller.statusCounts,
                    activeFilter: _controller.filterStatus,
                    onToggleFilter: _controller.toggleStatusFilter,
                  ),
                ),

              // 6. Kartu Rincian Objek Pajak
              if (selectedDot != null)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 14,
                  child: MapTaxDotDetailCard(
                    dot: selectedDot,
                    activeDesaName: activeDesaName,
                    isDark: isDark,
                    onClose: () => _controller.selectDot(null),
                    onHighlightOwner: () => _sorotRumahPemilik(selectedDot),
                    onAddNop: () => _pinAtCoordinate(
                      selectedDot.coordinate.toLatLng(),
                      source: 'manual',
                    ),
                    onRemoveSingleNop: (rec) =>
                        _removeSingleNopFromDot(selectedDot, rec),
                    onRemoveWholeDot: () => _removeWholeDot(selectedDot),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar({
    required bool isDark,
    required bool isEmptyMap,
    required String desaName,
    required String kecName,
  }) {
    final selectedDusun = _controller.selectedDusun;
    final titleText = !isEmptyMap && selectedDusun != null
        ? 'Peta Objek Pajak: Dusun $selectedDusun'
        : (isEmptyMap ? 'Peta Wilayah' : 'Peta Objek Pajak');
    final subtitleText = isEmptyMap
        ? '${_controller.activeProvider.shortLabel} (Belum ada koordinat objek)'
        : 'Desa $desaName, Kec. $kecName - ${_controller.currentZone?.name ?? (selectedDusun != null ? "Dusun $selectedDusun" : "Semua Wilayah")} (${_controller.activeProvider.shortLabel})';

    return AppBar(
      title: _controller.isSearching
          ? TextField(
              controller: _searchController,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Cari NOP atau Nama Wajib Pajak...',
                hintStyle: TextStyle(color: Colors.white70),
                border: InputBorder.none,
              ),
              onChanged: (query) {
                final match = _controller.findDotByQuery(query);
                if (match != null) {
                  _selectDot(match);
                }
              },
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.satellite_alt_rounded,
                      size: 18,
                      color: Color(0xFFF1C40F),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      titleText,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE67E22).withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: const Color(0xFFE67E22),
                          width: 0.8,
                        ),
                      ),
                      child: const Text(
                        'EKSPERIMENTAL',
                        style: TextStyle(
                          color: Color(0xFFF39C12),
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  subtitleText,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
              ],
            ),
      actions: [
        IconButton(
          key: const ValueKey('btn_switch_layer_map'),
          icon: const Icon(Icons.layers_rounded),
          tooltip: 'Pengaturan Lapisan Peta',
          onPressed: () =>
              MapLayerControlSheet.show(context, controller: _controller),
        ),
        IconButton(
          icon: Icon(_controller.isSearching ? Icons.close : Icons.search),
          tooltip: _controller.isSearching
              ? 'Tutup Pencarian'
              : 'Cari Wajib Pajak',
          onPressed: () {
            final nextSearching = !_controller.isSearching;
            if (!nextSearching) {
              _searchController.clear();
            }
            _controller.setSearching(nextSearching);
          },
        ),
        PopupMenuButton<String>(
          key: const ValueKey('btn_kml_menu'),
          icon: const Icon(Icons.import_export_rounded),
          tooltip: 'Impor / Simpan Berkas Peta (.kml)',
          onSelected: (value) {
            switch (value) {
              case 'upload_kml':
                _pickKmlFile();
              case 'export_kml':
                _exportKmlFile();
              case 'clear_pins':
                _clearAllSavedPins();
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'upload_kml',
              child: Row(
                children: [
                  Icon(Icons.file_upload_outlined, size: 18),
                  SizedBox(width: 10),
                  Text('Unggah Berkas Peta (.kml)'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'export_kml',
              child: Row(
                children: [
                  Icon(Icons.file_download_outlined, size: 18),
                  SizedBox(width: 10),
                  Text('Simpan Pin ke Berkas Peta (.kml)'),
                ],
              ),
            ),
            if (_controller.hasAnyPinsOrDots)
              const PopupMenuItem(
                value: 'clear_pins',
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_sweep_outlined,
                      size: 18,
                      color: Colors.red,
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Hapus Semua Pin Peta',
                      style: TextStyle(color: Colors.red),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
