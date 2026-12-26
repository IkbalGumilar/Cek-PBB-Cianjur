import 'package:material_ui/material_ui.dart';

import '../cianjur_wilayah_data.dart';
import 'wilayah_selection_controller.dart';

/// Formulir pemilihan Kecamatan & Desa/Kelurahan bersama untuk Kabupaten Cianjur.
///
/// Mendukung `keyPrefix` agar widget test pada [StartupSetupScreen]
/// (`dropdown_kecamatan`, `dropdown_desa_*`) maupun [WilayahSettingsScreen]
/// (`settings_dropdown_kecamatan`, `settings_dropdown_desa_*`) tetap akurat.
class WilayahSelectorForm extends StatelessWidget {
  final WilayahSelectionController controller;
  final String keyPrefix;
  final String kecamatanLabel;
  final String desaLabel;
  final String customOptionLabel;
  final IconData desaPrefixIcon;
  final String Function(DesaOption desa)? desaItemLabelBuilder;

  /// Jika `true`, input manual menggantikan dropdown desa (dipakai di layar Pengaturan).
  /// Jika `false`, dropdown tetap tampil bersama kolom manual di bawahnya (dipakai di Wizard).
  final bool replaceDropdownWhenManual;

  /// Jika `true`, menampilkan kartu pratinjau NOP lengkap dengan subjudul wilayah.
  /// Jika `false`, menampilkan lencana ringkas satu baris.
  final bool richPrefixPreview;

  const WilayahSelectorForm({
    super.key,
    required this.controller,
    this.keyPrefix = '',
    this.kecamatanLabel = 'Kecamatan (Kabupaten Cianjur) *',
    this.desaLabel = 'Desa / Kelurahan Kerja *',
    this.customOptionLabel = 'Lainnya / Masukkan Kode Manual',
    this.desaPrefixIcon = Icons.location_on_outlined,
    this.desaItemLabelBuilder,
    this.replaceDropdownWhenManual = false,
    this.richPrefixPreview = true,
  });

  String _formatDesaLabel(DesaOption desa) =>
      desaItemLabelBuilder?.call(desa) ?? 'Desa ${desa.name} (${desa.code})';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final selectedKecCode = controller.selectedKecCode;
        final currentKec = controller.selectedKecamatan;
        final desaList = controller.availableDesaList;
        final showDesaDropdown = replaceDropdownWhenManual
            ? (currentKec != null &&
                  desaList.isNotEmpty &&
                  !controller.isManualDesa)
            : true;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Dropdown Kecamatan (32 Kecamatan)
            DropdownButtonFormField<String>(
              key: ValueKey('${keyPrefix}dropdown_kecamatan'),
              isExpanded: true,
              initialValue: selectedKecCode,
              hint: const Text('Pilih Kecamatan...'),
              decoration: InputDecoration(
                labelText: kecamatanLabel,
                prefixIcon: const Icon(Icons.apartment_rounded),
                border: const OutlineInputBorder(),
              ),
              items: cianjurWilayahCatalog.map((k) {
                return DropdownMenuItem<String>(
                  value: k.code,
                  child: Text(
                    'Kec. ${k.name} (${k.code})',
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) {
                  controller.selectKecamatan(val);
                }
              },
            ),
            SizedBox(height: replaceDropdownWhenManual ? 14 : 16),

            // Dropdown Desa / Kelurahan atau Input Manual
            if (showDesaDropdown) ...[
              if (selectedKecCode == null)
                DropdownButtonFormField<String>(
                  key: ValueKey('${keyPrefix}dropdown_desa_placeholder'),
                  isExpanded: true,
                  hint: const Text('Pilih Kecamatan terlebih dahulu'),
                  decoration: InputDecoration(
                    labelText: desaLabel,
                    prefixIcon: Icon(desaPrefixIcon),
                    border: const OutlineInputBorder(),
                  ),
                  items: const [],
                  onChanged: null,
                )
              else
                DropdownButtonFormField<String>(
                  key: ValueKey('${keyPrefix}dropdown_desa_$selectedKecCode'),
                  isExpanded: true,
                  initialValue: controller.selectedDesaCode,
                  hint: const Text('Pilih Desa / Kelurahan...'),
                  decoration: InputDecoration(
                    labelText: desaLabel,
                    prefixIcon: Icon(desaPrefixIcon),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    ...desaList.map((d) {
                      return DropdownMenuItem<String>(
                        value: d.code,
                        child: Text(
                          _formatDesaLabel(d),
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }),
                    DropdownMenuItem<String>(
                      value: WilayahSelectionController.customDesaValue,
                      child: Text(
                        customOptionLabel,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      controller.selectDesa(val);
                    }
                  },
                ),
              if (!replaceDropdownWhenManual && controller.isManualDesa) ...[
                const SizedBox(height: 16),
                _buildStackedManualFields(),
              ],
            ] else ...[
              _buildInlineManualFields(hasCatalogDesa: desaList.isNotEmpty),
            ],

            const SizedBox(height: 16),
            richPrefixPreview
                ? _buildRichPrefixPreview(context)
                : _buildCompactPrefixPreview(context),
          ],
        );
      },
    );
  }

  Widget _buildStackedManualFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: controller.desaNameController,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Nama Desa / Kelurahan Manual',
            hintText: 'Contoh: BOBOJONG',
            prefixIcon: Icon(Icons.edit_note_rounded),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: controller.kelCodeController,
          keyboardType: TextInputType.number,
          maxLength: 3,
          decoration: const InputDecoration(
            labelText: 'Kode Desa (3 Digit)',
            hintText: 'Contoh: 004',
            prefixIcon: Icon(Icons.tag_rounded),
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  Widget _buildInlineManualFields({required bool hasCatalogDesa}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextFormField(
                controller: controller.desaNameController,
                decoration: const InputDecoration(
                  labelText: 'Nama Desa / Kelurahan',
                  prefixIcon: Icon(Icons.badge_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextFormField(
                controller: controller.kelCodeController,
                keyboardType: TextInputType.number,
                maxLength: 3,
                decoration: const InputDecoration(
                  labelText: 'Kode (3 Digit)',
                  border: OutlineInputBorder(),
                  counterText: '',
                ),
              ),
            ),
          ],
        ),
        if (hasCatalogDesa) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Kembali ke Daftar Desa'),
              onPressed: controller.exitManualDesaMode,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRichPrefixPreview(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasWilayah = controller.hasPrefixPreview;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colorScheme.primary.withValues(alpha: hasWilayah ? 0.35 : 0.15),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      hasWilayah
                          ? Icons.check_circle_rounded
                          : Icons.pin_outlined,
                      size: 16,
                      color: hasWilayah
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    const Flexible(
                      child: Text(
                        'Kode Awalan NOP 10 Digit',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  controller.previewSubtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (hasWilayah) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                controller.calculatedNopPrefix,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCompactPrefixPreview(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Icon(Icons.pin_outlined, size: 18, color: scheme.primary),
          const SizedBox(width: 8),
          Text(
            'Kode Awalan NOP 10 Digit:',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          Text(
            controller.calculatedNopPrefix,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: scheme.primary,
              letterSpacing: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
