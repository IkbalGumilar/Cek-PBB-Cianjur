import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/location_service.dart';
import '../map_models.dart';

/// Panel navigasi atas pada peta: banner peta kosong atau pemilih Dusun & Blok.
class MapNavigationHeaderPanel extends StatelessWidget {
  final bool isDark;
  final bool isEmptyMap;
  final String activeDesaName;
  final String activeZoneTitle;
  final int? selectedDusun;
  final String? selectedBlok;
  final List<MapDusunOption> dusunOptions;
  final List<String> availableBloks;
  final VoidCallback onUploadKml;
  final VoidCallback onSelectAllDusuns;
  final ValueChanged<int> onSelectDusun;
  final ValueChanged<String?> onSelectBlok;

  const MapNavigationHeaderPanel({
    super.key,
    required this.isDark,
    required this.isEmptyMap,
    required this.activeDesaName,
    required this.activeZoneTitle,
    required this.selectedDusun,
    required this.selectedBlok,
    required this.dusunOptions,
    required this.availableBloks,
    required this.onUploadKml,
    required this.onSelectAllDusuns,
    required this.onSelectDusun,
    required this.onSelectBlok,
  });

  @override
  Widget build(BuildContext context) {
    if (isEmptyMap) {
      return _EmptyCoordinatesBanner(
        isDark: isDark,
        activeDesaName: activeDesaName,
        onUploadKml: onUploadKml,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xE61A2232)
                : Colors.white.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0xFFF1C40F).withValues(alpha: 0.4),
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Text(
                '🗺️ $activeZoneTitle:',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  color: Color(0xFFF1C40F),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _DusunChoiceChip(
                        label: 'Semua',
                        selected: selectedDusun == null,
                        onSelected: onSelectAllDusuns,
                      ),
                      ...dusunOptions.map(
                        (option) => _DusunChoiceChip(
                          label: option.label,
                          selected: selectedDusun == option.number,
                          onSelected: () => onSelectDusun(option.number),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                label: const Text('Semua Blok'),
                selected: selectedBlok == null,
                onSelected: (_) => onSelectBlok(null),
              ),
              const SizedBox(width: 6),
              ...availableBloks.map(
                (blok) => Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: Text('Blok $blok'),
                    selected: selectedBlok == blok,
                    onSelected: (selected) =>
                        onSelectBlok(selected ? blok : null),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyCoordinatesBanner extends StatelessWidget {
  final bool isDark;
  final String activeDesaName;
  final VoidCallback onUploadKml;

  const _EmptyCoordinatesBanner({
    required this.isDark,
    required this.activeDesaName,
    required this.onUploadKml,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xE61A2232)
            : Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFF1C40F).withValues(alpha: 0.35),
        ),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.map_outlined, color: Color(0xFFF1C40F), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Peta Belum Memuat Koordinat ($activeDesaName)',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 1),
                const Text(
                  'Belum ada koordinat objek pajak atau batas wilayah yang dimuat. Unggah berkas peta (.kml) atau pasang pin langsung di peta.',
                  style: TextStyle(fontSize: 10.5, color: Colors.grey),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonalIcon(
            onPressed: onUploadKml,
            icon: const Icon(Icons.file_upload_outlined, size: 16),
            label: const Text('Unggah Peta', style: TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

class _DusunChoiceChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onSelected;

  const _DusunChoiceChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (val) {
          if (val) onSelected();
        },
        selectedColor: const Color(0xFFF1C40F),
        labelStyle: TextStyle(
          fontSize: 11,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          color: selected ? Colors.black : null,
        ),
      ),
    );
  }
}

/// Banner status untuk Mode Pasang Pin atau koordinat GPS aktif.
class MapActiveModeBanner extends StatelessWidget {
  final bool isDark;
  final bool isPinPlacementMode;
  final FieldLocationResult? currentGpsLocation;
  final VoidCallback onCancelPinMode;
  final VoidCallback onTagAtGpsLocation;
  final VoidCallback onDismissGps;

  const MapActiveModeBanner({
    super.key,
    required this.isDark,
    required this.isPinPlacementMode,
    required this.currentGpsLocation,
    required this.onCancelPinMode,
    required this.onTagAtGpsLocation,
    required this.onDismissGps,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isPinPlacementMode
            ? const Color(0xEE0F766E)
            : (isDark
                  ? const Color(0xEE1E293B)
                  : Colors.white.withValues(alpha: 0.96)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPinPlacementMode
              ? const Color(0xFF5EEAD4)
              : Colors.blue.withValues(alpha: 0.45),
        ),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
      ),
      child: Row(
        children: [
          Icon(
            isPinPlacementMode
                ? Icons.touch_app_rounded
                : Icons.my_location_rounded,
            size: 18,
            color: isPinPlacementMode ? Colors.white : Colors.blue.shade600,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isPinPlacementMode
                  ? 'Mode Pasang Pin: ketuk peta untuk menandai WP/NOP'
                  : 'GPS: ${currentGpsLocation?.sourceDescription ?? ''}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isPinPlacementMode
                    ? Colors.white
                    : (isDark ? Colors.white : Colors.black87),
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 6),
          if (isPinPlacementMode)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: onCancelPinMode,
              child: const Text('Batal'),
            )
          else if (currentGpsLocation != null) ...[
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: onTagAtGpsLocation,
              child: const Text('Tandai NOP', style: TextStyle(fontSize: 11)),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded, size: 16),
              tooltip: 'Tutup Penanda GPS',
              onPressed: onDismissGps,
            ),
          ],
        ],
      ),
    );
  }
}

/// Deretan tombol cepat kanan peta (GPS, Pasang Pin, Fokus Batas, Kantor Desa, Zoom).
class MapQuickActionsColumn extends StatelessWidget {
  final bool isDark;
  final bool showGpsFieldButton;
  final bool hasGpsLocation;
  final bool isFetchingGps;
  final bool isPinPlacementMode;
  final bool canFitDesaBounds;
  final bool hasKantorDesa;
  final VoidCallback onActivateGps;
  final VoidCallback onTogglePinMode;
  final VoidCallback onFitDesaBounds;
  final VoidCallback onFocusKantorDesa;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;

  const MapQuickActionsColumn({
    super.key,
    required this.isDark,
    required this.showGpsFieldButton,
    required this.hasGpsLocation,
    required this.isFetchingGps,
    required this.isPinPlacementMode,
    required this.canFitDesaBounds,
    required this.hasKantorDesa,
    required this.onActivateGps,
    required this.onTogglePinMode,
    required this.onFitDesaBounds,
    required this.onFocusKantorDesa,
    required this.onZoomIn,
    required this.onZoomOut,
  });

  Color get _surfaceColor => isDark
      ? const Color(0xEE1A2234)
      : Colors.white.withValues(alpha: 0.94);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (showGpsFieldButton) ...[
          FloatingActionButton.small(
            key: const ValueKey('btn_gps_field_location'),
            heroTag: 'btn_gps_field_location',
            backgroundColor: hasGpsLocation
                ? Colors.blue.shade700
                : _surfaceColor,
            tooltip: 'Gunakan Koordinat GPS Sekarang',
            onPressed: isFetchingGps ? null : onActivateGps,
            child: isFetchingGps
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    Icons.my_location_rounded,
                    color: hasGpsLocation ? Colors.white : Colors.blue.shade600,
                  ),
          ),
          const SizedBox(height: 8),
        ],
        FloatingActionButton.small(
          key: const ValueKey('btn_toggle_pin_mode'),
          heroTag: 'btn_toggle_pin_mode',
          backgroundColor: isPinPlacementMode
              ? const Color(0xFF0F766E)
              : _surfaceColor,
          tooltip: isPinPlacementMode
              ? 'Batalkan Mode Pasang Pin'
              : 'Pasang Pin Manual (Ketuk / Tahan Peta)',
          onPressed: onTogglePinMode,
          child: Icon(
            isPinPlacementMode
                ? Icons.close_rounded
                : Icons.add_location_alt_rounded,
            color: isPinPlacementMode ? Colors.white : const Color(0xFF0F766E),
          ),
        ),
        const SizedBox(height: 8),
        if (canFitDesaBounds) ...[
          FloatingActionButton.small(
            key: const ValueKey('btn_fit_desa_boundary'),
            heroTag: 'btn_fit_desa_boundary',
            backgroundColor: _surfaceColor,
            tooltip: 'Fokus ke Seluruh Batas Wilayah',
            onPressed: onFitDesaBounds,
            child: const Icon(
              Icons.crop_free_rounded,
              color: Color(0xFFE74C3C),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (hasKantorDesa) ...[
          FloatingActionButton.small(
            key: const ValueKey('btn_fokus_kantor_desa'),
            heroTag: 'btn_fokus_kantor_desa',
            backgroundColor: _surfaceColor,
            tooltip: 'Fokuskan ke Kantor Desa',
            onPressed: onFocusKantorDesa,
            child: const Icon(
              Icons.account_balance_rounded,
              color: Color(0xFFF1C40F),
            ),
          ),
          const SizedBox(height: 8),
        ],
        FloatingActionButton.small(
          heroTag: 'btn_zoom_in',
          backgroundColor: _surfaceColor,
          tooltip: 'Perbesar Peta (+)',
          onPressed: onZoomIn,
          child: const Icon(Icons.add_rounded),
        ),
        const SizedBox(height: 8),
        FloatingActionButton.small(
          heroTag: 'btn_zoom_out',
          backgroundColor: _surfaceColor,
          tooltip: 'Perkecil Peta (-)',
          onPressed: onZoomOut,
          child: const Icon(Icons.remove_rounded),
        ),
      ],
    );
  }
}

/// Bilah HUD penghitung & filter cepat status pembayaran titik objek pajak.
class MapStatusSummaryHud extends StatelessWidget {
  final bool isDark;
  final MapStatusCounts counts;
  final MapDotStatus? activeFilter;
  final ValueChanged<MapDotStatus> onToggleFilter;

  const MapStatusSummaryHud({
    super.key,
    required this.isDark,
    required this.counts,
    required this.activeFilter,
    required this.onToggleFilter,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xDD0D131D)
            : Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.blueGrey.withValues(alpha: 0.3)),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'TOTAL: ${counts.total}',
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: Colors.blueGrey,
            ),
          ),
          for (final status in MapDotStatus.values) ...[
            const SizedBox(width: 8),
            _StatusFilterPill(
              status: status,
              count: counts.countFor(status),
              isSelected: activeFilter == status,
              onTap: () => onToggleFilter(status),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusFilterPill extends StatelessWidget {
  final MapDotStatus status;
  final int count;
  final bool isSelected;
  final VoidCallback onTap;

  const _StatusFilterPill({
    required this.status,
    required this.count,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: isSelected
              ? status.color.withValues(alpha: 0.25)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: isSelected
              ? Border.all(color: status.color, width: 1.2)
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(radius: 4, backgroundColor: status.color),
            const SizedBox(width: 4),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: status.color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Lapisan Marker & Beacon Kanvas Peta (Pemilik Terpisah, Kantor Desa, Titik WP)
// =============================================================================

/// Merakit garis trajektori dan penanda rumah pemilik ketika alamat WP terpisah dari objek pajak.
List<Widget> buildMapOwnerBeaconLayers(MapTaxDot dot) {
  final ownerCoord = dot.ownerCoordinate;
  if (ownerCoord == null) return const [];
  final ownerLatLng = ownerCoord.toLatLng();

  return [
    PolylineLayer(
      polylines: [
        Polyline(
          points: [dot.coordinate.toLatLng(), ownerLatLng],
          color: const Color(0xFFF59E0B),
          strokeWidth: 3.0,
        ),
      ],
    ),
    MarkerLayer(
      markers: [
        Marker(
          point: ownerLatLng,
          width: 140,
          height: 50,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xE6000000),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFF59E0B), width: 1),
                ),
                child: Text(
                  '🏠 ${dot.namaWajibPajak}',
                  style: const TextStyle(
                    color: Color(0xFFF59E0B),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(
                Icons.location_on_rounded,
                color: Color(0xFFF59E0B),
                size: 22,
              ),
            ],
          ),
        ),
      ],
    ),
  ];
}

/// Lapisan penanda Kantor Desa dengan efek radar denyut (*pulse wave*).
class MapKantorDesaMarkerLayer extends StatelessWidget {
  final LatLng position;
  final String activeDesaName;
  final Animation<double> pulseAnimation;
  final VoidCallback onTap;

  const MapKantorDesaMarkerLayer({
    super.key,
    required this.position,
    required this.activeDesaName,
    required this.pulseAnimation,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return MarkerLayer(
      markers: [
        Marker(
          point: position,
          width: 170,
          height: 95,
          child: GestureDetector(
            onTap: onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xE61E293B),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: const Color(0xFFF1C40F),
                      width: 1.2,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black45,
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Text(
                    '🏛️ Kantor Desa $activeDesaName',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: pulseAnimation,
                    builder: (_, _) {
                      final pulse = pulseAnimation.value;
                      return SizedBox(
                        width: 44,
                        height: 44,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 22 + (pulse * 20),
                              height: 22 + (pulse * 20),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(
                                  0xFFF1C40F,
                                ).withValues(alpha: 0.35 * (1.0 - pulse)),
                                border: Border.all(
                                  color: const Color(
                                    0xFFF1C40F,
                                  ).withValues(alpha: 0.70 * (1.0 - pulse)),
                                  width: 1.5,
                                ),
                              ),
                            ),
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF2C3E50),
                                border: Border.all(
                                  color: const Color(0xFFF1C40F),
                                  width: 2.0,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black45,
                                    blurRadius: 4,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.account_balance_rounded,
                                  color: Color(0xFFF1C40F),
                                  size: 15,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Lapisan marker interaktif untuk seluruh titik objek pajak, penanda GPS, dan pin draf.
class MapInteractiveMarkersLayer extends StatelessWidget {
  final List<MapTaxDot> dots;
  final MapTaxDot? selectedDot;
  final FieldLocationResult? gpsLocation;
  final LatLng? draftPinLatLng;
  final Animation<double> pulseAnimation;
  final ValueChanged<MapTaxDot> onTapDot;
  final ValueChanged<LatLng> onTapGpsMarker;

  const MapInteractiveMarkersLayer({
    super.key,
    required this.dots,
    required this.selectedDot,
    required this.gpsLocation,
    required this.draftPinLatLng,
    required this.pulseAnimation,
    required this.onTapDot,
    required this.onTapGpsMarker,
  });

  @override
  Widget build(BuildContext context) {
    return MarkerLayer(
      markers: [
        ...dots.map(
          (dot) => _buildTaxDotMarker(
            dot: dot,
            isSelected: selectedDot?.id == dot.id,
          ),
        ),
        if (gpsLocation != null)
          Marker(
            point: LatLng(gpsLocation!.latitude, gpsLocation!.longitude),
            width: 40,
            height: 40,
            child: GestureDetector(
              onTap: () => onTapGpsMarker(
                LatLng(gpsLocation!.latitude, gpsLocation!.longitude),
              ),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.blue.withValues(alpha: 0.2),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF2563EB),
                    border: Border.all(color: Colors.white, width: 2.5),
                    boxShadow: const [
                      BoxShadow(color: Colors.black38, blurRadius: 4),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (draftPinLatLng != null)
          Marker(
            point: draftPinLatLng!,
            width: 42,
            height: 42,
            child: const Icon(
              Icons.location_pin,
              color: Color(0xFFF39C12),
              size: 38,
            ),
          ),
      ],
    );
  }

  Marker _buildTaxDotMarker({
    required MapTaxDot dot,
    required bool isSelected,
  }) {
    final dotColor = dot.status.color;
    final size = isSelected ? 34.0 : 26.0;
    final nopCount = dot.spptList.length;

    Widget buildDotBody(double pulse) {
      return Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dotColor,
          border: Border.all(
            color: isSelected ? const Color(0xFFF1C40F) : Colors.white,
            width: isSelected ? 2.5 : 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? const Color(0xFFF1C40F).withValues(alpha: 0.6 + pulse * 0.3)
                  : dotColor.withValues(alpha: 0.5),
              blurRadius: isSelected ? 12 : 5,
              spreadRadius: isSelected ? 3 : 1,
            ),
          ],
        ),
        alignment: Alignment.center,
        child: dot.status == MapDotStatus.fasum
            ? const Icon(
                Icons.account_balance_rounded,
                size: 12,
                color: Colors.white,
              )
            : Text(
                dot.nomorUrut.length >= 2
                    ? dot.nomorUrut.substring(dot.nomorUrut.length - 2)
                    : dot.nomorUrut,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                ),
              ),
      );
    }

    return Marker(
      point: dot.coordinate.toLatLng(),
      width: size,
      height: size,
      child: GestureDetector(
        key: ValueKey('map_dot_${dot.id}'),
        onTap: () => onTapDot(dot),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            isSelected
                ? RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: pulseAnimation,
                      builder: (_, _) => buildDotBody(pulseAnimation.value),
                    ),
                  )
                : buildDotBody(0.0),
            if (nopCount > 1)
              Positioned(
                right: -6,
                top: -6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F766E),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white, width: 1),
                  ),
                  child: Text(
                    '$nopCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
