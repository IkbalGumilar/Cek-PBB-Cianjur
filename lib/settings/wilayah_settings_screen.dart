import 'package:material_ui/material_ui.dart';

import '../nop_helper.dart';
import '../user_friendly_error.dart';
import '../wilayah/wilayah_selection_controller.dart';
import '../wilayah/wilayah_selector_form.dart';

/// Halaman Pengaturan Wilayah Kerja & Profil Desa.
/// Memungkinkan petugas mengubah Kecamatan dan Desa penugasan tanpa mereset
/// data aplikasi ataupun memicu alur setup wizard baru.
class WilayahSettingsScreen extends StatefulWidget {
  const WilayahSettingsScreen({super.key});

  @override
  State<WilayahSettingsScreen> createState() => _WilayahSettingsScreenState();
}

class _WilayahSettingsScreenState extends State<WilayahSettingsScreen> {
  late final WilayahSelectionController _controller;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = WilayahSelectionController(initializeFromActive: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _saveWilayah() async {
    if (!_controller.isValid) return;
    setState(() => _saving = true);
    try {
      final saved = await _controller.persistSelection();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Wilayah kerja berhasil diubah ke Kec. ${saved.kecName} - Desa ${saved.desaName}',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
      if (Navigator.canPop(context)) {
        Navigator.pop(context);
      } else {
        setState(() => _saving = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gagal menyimpan perubahan wilayah: ${friendlyErrorMessage(e)}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Wilayah Kerja & Profil Desa')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Card 1: Status Wilayah Aktif Saat Ini
            ValueListenableBuilder<int>(
              valueListenable: activeWilayahRevision,
              builder: (context, _, _) => Card(
                elevation: 0,
                color: scheme.primaryContainer.withValues(alpha: 0.35),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: scheme.primary.withValues(alpha: 0.3),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.domain_rounded,
                          color: scheme.primary,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Wilayah Aktif Saat Ini',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Kec. $activeKecamatanName • Desa $activeDesaName',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Kode Awalan NOP: $activeNopPrefix (Format: 32.05.$activeKecamatanCode.$activeKelurahanCode)',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Card 2: Form Ubah Wilayah
            Card(
              elevation: 0,
              color: scheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ubah Wilayah Penugasan',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Pilih Kecamatan dan Desa/Kelurahan penugasan Anda. Pengaturan ini akan memperbarui kode awalan NOP untuk pencarian online di menu Cek Tagihan & Status Bayar.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    WilayahSelectorForm(
                      controller: _controller,
                      keyPrefix: 'settings_',
                      kecamatanLabel: 'Kecamatan *',
                      desaLabel: 'Desa / Kelurahan *',
                      desaPrefixIcon: Icons.location_city_rounded,
                      customOptionLabel: 'Masukkan Kode / Nama Lainnya...',
                      desaItemLabelBuilder: (desa) =>
                          '${desa.name} (Kode: ${desa.code})',
                      replaceDropdownWhenManual: true,
                      richPrefixPreview: false,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Card 3: Informasi Data Aman (Bukan Reset)
            Card(
              elevation: 0,
              color: Colors.blue.withValues(alpha: 0.08),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.blue.withValues(alpha: 0.2)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      color: Colors.blue.shade700,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Mengubah wilayah kerja di sini hanya memperbarui identitas kecamatan dan desa untuk pencarian online. Data DHKP, catatan warga, dan setoran yang sudah tersimpan tidak akan hilang atau tereset.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            ListenableBuilder(
              listenable: _controller,
              builder: (context, _) {
                return SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    key: const ValueKey('btn_simpan_wilayah_settings'),
                    onPressed: (_saving || !_controller.isValid)
                        ? null
                        : _saveWilayah,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle_outline),
                    label: Text(
                      _saving ? 'Menyimpan...' : 'Simpan Perubahan Wilayah',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
