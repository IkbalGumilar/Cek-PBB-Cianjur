import 'package:material_ui/material_ui.dart';

import '../dhkp_map_controller.dart';
import '../map_models.dart';
import '../map_spatial_layers.dart';

/// Panel bottom sheet interaktif untuk memilih peta dasar ([LiveMapProvider])
/// dan mengaktifkan/menonaktifkan lapisan overlay spasial secara polimorfik.
class MapLayerControlSheet extends StatelessWidget {
  final DhkpMapController controller;

  const MapLayerControlSheet({super.key, required this.controller});

  /// Menampilkan modal bottom sheet pengaturan lapisan peta.
  /// Panel tidak menutup otomatis ketika opsi dipilih agar pengguna dapat
  /// mengombinasikan lapisan sebelum menutup panel secara manual.
  static Future<void> show(
    BuildContext context, {
    required DhkpMapController controller,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MapLayerControlSheet(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final listenable = Listenable.merge([controller, controller.layerRegistry]);

    return ListenableBuilder(
      listenable: listenable,
      builder: (ctx, _) {
        final theme = Theme.of(ctx);
        final isDarkSheet = theme.brightness == Brightness.dark;
        final bgCard = isDarkSheet ? const Color(0xFF1E293B) : Colors.white;
        final txtPrimary = isDarkSheet
            ? Colors.white
            : const Color(0xFF1E293B);
        final txtSecondary = isDarkSheet ? Colors.white70 : Colors.blueGrey;

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.82,
          ),
          decoration: BoxDecoration(
            color: bgCard,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 10,
                offset: Offset(0, -2),
              ),
            ],
          ),
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 12,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SheetHandleBar(isDarkSheet: isDarkSheet),
                _SheetHeader(
                  txtPrimary: txtPrimary,
                  txtSecondary: txtSecondary,
                  onClose: () => Navigator.of(ctx).pop(),
                ),
                const Divider(height: 1),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: [
                      _SectionTitle(
                        title: 'PILIHAN PETA DASAR',
                        color: txtSecondary,
                      ),
                      ...LiveMapProvider.values.map(
                        (provider) => _BasemapOptionTile(
                          provider: provider,
                          isSelected: provider == controller.activeProvider,
                          txtPrimary: txtPrimary,
                          txtSecondary: txtSecondary,
                          onTap: () => controller.setProvider(provider),
                        ),
                      ),
                      if (controller.isBobojongWilayah) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          child: Divider(height: 1),
                        ),
                        _SectionTitle(
                          title: 'GARIS BATAS & FITUR WILAYAH',
                          color: txtSecondary,
                        ),
                        ...controller.layerRegistry.layers.map(
                          (layer) => _SpatialLayerOptionTile(
                            layer: layer,
                            txtPrimary: txtPrimary,
                            txtSecondary: txtSecondary,
                            onTap: () =>
                                controller.layerRegistry.toggleLayer(layer.id),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                  child: SizedBox(
                    width: double.infinity,
                    height: 40,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text(
                        'Tutup Panel Peta',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2C3E50),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SheetHandleBar extends StatelessWidget {
  final bool isDarkSheet;

  const _SheetHandleBar({required this.isDarkSheet});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 38,
        height: 4,
        margin: const EdgeInsets.only(top: 10, bottom: 4),
        decoration: BoxDecoration(
          color: isDarkSheet
              ? Colors.white24
              : Colors.grey.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _SheetHeader extends StatelessWidget {
  final Color txtPrimary;
  final Color txtSecondary;
  final VoidCallback onClose;

  const _SheetHeader({
    required this.txtPrimary,
    required this.txtSecondary,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 10, 8),
      child: Row(
        children: [
          const Icon(Icons.layers_rounded, color: Color(0xFF3498DB), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Pengaturan Lapisan Peta',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: txtPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE67E22).withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: const Color(0xFFE67E22),
                          width: 0.8,
                        ),
                      ),
                      child: const Text(
                        'EKSPERIMENTAL',
                        style: TextStyle(
                          color: Color(0xFFE67E22),
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  'Pilih tampilan peta sesuai kebutuhan, lalu tutup jika selesai',
                  style: TextStyle(fontSize: 11, color: txtSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Tutup',
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final Color color;

  const _SectionTitle({required this.title, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: color,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _BasemapOptionTile extends StatelessWidget {
  final LiveMapProvider provider;
  final bool isSelected;
  final Color txtPrimary;
  final Color txtSecondary;
  final VoidCallback onTap;

  const _BasemapOptionTile({
    required this.provider,
    required this.isSelected,
    required this.txtPrimary,
    required this.txtSecondary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(
              provider.icon,
              size: 20,
              color: isSelected ? const Color(0xFF2E86DE) : txtSecondary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                provider.label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? const Color(0xFF2E86DE) : txtPrimary,
                ),
              ),
            ),
            Icon(
              isSelected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 19,
              color: isSelected
                  ? const Color(0xFF2E86DE)
                  : Colors.grey.shade400,
            ),
          ],
        ),
      ),
    );
  }
}

class _SpatialLayerOptionTile extends StatelessWidget {
  final MapOverlayLayer layer;
  final Color txtPrimary;
  final Color txtSecondary;
  final VoidCallback onTap;

  const _SpatialLayerOptionTile({
    required this.layer,
    required this.txtPrimary,
    required this.txtSecondary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isVisible = layer.isVisible;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(
              isVisible
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: 20,
              color: isVisible ? layer.accentColor : Colors.grey,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    layer.title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: txtPrimary,
                    ),
                  ),
                  Text(
                    layer.subtitle,
                    style: TextStyle(fontSize: 11, color: txtSecondary),
                  ),
                ],
              ),
            ),
            if (layer.isLoading)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
      ),
    );
  }
}
