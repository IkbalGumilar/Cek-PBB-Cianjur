import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../cianjur_wilayah_data.dart';
import '../dkhp_package_helper.dart';
import '../dusun_data.dart';
import '../user_friendly_error.dart';
import 'staff_dhkp_generate_service.dart';

/// Kumpulan controller input untuk satu kartu pembagian Dusun pada form Generate DHKP.
class DusunFormEntry {
  final TextEditingController nameController;
  final TextEditingController latController;
  final TextEditingController lngController;
  final TextEditingController bloksController;

  DusunFormEntry({
    required String name,
    String lat = '',
    String lng = '',
    String bloks = '',
  }) : nameController = TextEditingController(text: name),
       latController = TextEditingController(text: lat),
       lngController = TextEditingController(text: lng),
       bloksController = TextEditingController(text: bloks);

  /// Mengonversi isi form dusun ini menjadi objek domain [Dusun].
  Dusun toDusun(int index) {
    final name = nameController.text.trim();
    final lat = double.tryParse(latController.text.trim());
    final lng = double.tryParse(lngController.text.trim());

    final bloksTokens =
        bloksController.text
            .split(RegExp(r'[,;]'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .map((s) {
              final num = int.tryParse(s);
              return num != null
                  ? num.toString().padLeft(3, '0')
                  : s.padLeft(3, '0');
            })
            .toSet()
            .toList()
          ..sort();

    return Dusun(
      number: index + 1,
      name: name.isNotEmpty ? name : 'Dusun ${index + 1}',
      bloks: bloksTokens,
      focusLat: lat,
      focusLng: lng,
    );
  }

  void dispose() {
    nameController.dispose();
    latController.dispose();
    lngController.dispose();
    bloksController.dispose();
  }
}

/// Dialog progres saat penyusunan / pemecahan paket DHKP sedang berlangsung.
class GenerateProgressDialog extends StatelessWidget {
  final StaffDhkpGenerateProgress? progress;
  final VoidCallback onCancel;

  const GenerateProgressDialog({
    super.key,
    required this.progress,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final p = progress;
    final ratio = p?.ratio ?? 0.0;
    final status =
        p?.currentStatus ?? 'Menghubungkan ke Portal Petugas Bapenda...';

    return AlertDialog(
      title: const Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          SizedBox(width: 12),
          Expanded(child: Text('Menyusun DHKP Master...')),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(value: ratio > 0 ? ratio : null),
          const SizedBox(height: 12),
          Text(status, style: const TextStyle(fontSize: 13)),
          if (p != null) ...[
            const SizedBox(height: 8),
            Text(
              'Tercatat: ${p.belumBayarCount} Belum Bayar • ${p.sudahBayarCount} Sudah Bayar',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: onCancel,
          child: const Text('Batalkan', style: TextStyle(color: Colors.red)),
        ),
      ],
    );
  }
}

/// Header standar untuk dialog Generate Paket DHKP Baru.
class GenerateDialogHeader extends StatelessWidget {
  final VoidCallback onClose;

  const GenerateDialogHeader({super.key, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              color: theme.colorScheme.primary,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Generate Paket DHKP Baru',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Unduh SPPT dari Portal Petugas & buat berkas .dkhp tanpa menghapus data lokal.',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          IconButton(icon: const Icon(Icons.close), onPressed: onClose),
        ],
      ),
    );
  }
}

/// Bagian input Tahun Pajak, Kecamatan, Desa/Kelurahan, dan koordinat Kantor Desa.
class GenerateWilayahFormSection extends StatelessWidget {
  final TextEditingController tahunAwalController;
  final TextEditingController tahunAkhirController;
  final TextEditingController kecamatanController;
  final TextEditingController desaController;
  final TextEditingController kantorLatController;
  final TextEditingController kantorLngController;
  final String resolvedCodeSummary;
  final VoidCallback onSelectCurrentYear;
  final VoidCallback onSelectFullRange;
  final VoidCallback onWilayahTextChanged;
  final VoidCallback onOpenCatalogPicker;

  const GenerateWilayahFormSection({
    super.key,
    required this.tahunAwalController,
    required this.tahunAkhirController,
    required this.kecamatanController,
    required this.desaController,
    required this.kantorLatController,
    required this.kantorLngController,
    required this.resolvedCodeSummary,
    required this.onSelectCurrentYear,
    required this.onSelectFullRange,
    required this.onWilayahTextChanged,
    required this.onOpenCatalogPicker,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentYear = DateTime.now().year;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: tahunAwalController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Tahun Awal',
                            border: OutlineInputBorder(),
                            isDense: true,
                            hintText: '2015',
                          ),
                          validator: (v) =>
                              v == null || v.trim().isEmpty ? 'Wajib' : null,
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          's/d',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextFormField(
                          controller: tahunAkhirController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Tahun Akhir',
                            border: OutlineInputBorder(),
                            isDense: true,
                            hintText: '2026',
                          ),
                          validator: (v) =>
                              v == null || v.trim().isEmpty ? 'Wajib' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      InkWell(
                        onTap: onSelectCurrentYear,
                        child: Chip(
                          label: Text(
                            'Tahun Ini ($currentYear)',
                            style: const TextStyle(fontSize: 10),
                          ),
                          padding: EdgeInsets.zero,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      InkWell(
                        onTap: onSelectFullRange,
                        child: Chip(
                          label: Text(
                            '2015 - $currentYear',
                            style: const TextStyle(fontSize: 10),
                          ),
                          padding: EdgeInsets.zero,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: TextFormField(
                controller: kecamatanController,
                onChanged: (_) => onWilayahTextChanged(),
                decoration: const InputDecoration(
                  labelText: 'Kecamatan',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Wajib diisi' : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: desaController,
                onChanged: (_) => onWilayahTextChanged(),
                decoration: const InputDecoration(
                  labelText: 'Desa / Kelurahan',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Wajib diisi' : null,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: onOpenCatalogPicker,
              icon: const Icon(Icons.location_searching_rounded, size: 16),
              label: const Text('Pilih Wilayah'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          resolvedCodeSummary,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: kantorLatController,
                decoration: const InputDecoration(
                  labelText: 'Latitude Kantor Desa',
                  border: OutlineInputBorder(),
                  isDense: true,
                  hintText: '-6.763587',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: kantorLngController,
                decoration: const InputDecoration(
                  labelText: 'Longitude Kantor Desa',
                  border: OutlineInputBorder(),
                  isDense: true,
                  hintText: '107.238769',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Kartu input satu Dusun (nama, titik fokus peta opsional, dan daftar blok).
class GenerateDusunCard extends StatelessWidget {
  final int index;
  final DusunFormEntry entry;
  final bool canRemove;
  final VoidCallback onRemove;

  const GenerateDusunCard({
    super.key,
    required this.index,
    required this.entry,
    required this.canRemove,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Dusun #${index + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (canRemove)
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.red,
                      size: 20,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    tooltip: 'Hapus Dusun',
                    onPressed: onRemove,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: entry.nameController,
              decoration: InputDecoration(
                labelText: 'Nama Dusun',
                border: const OutlineInputBorder(),
                isDense: true,
                hintText: 'Dusun ${index + 1}',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: entry.latController,
                    decoration: const InputDecoration(
                      labelText: 'Lintang (Opsional)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: entry.lngController,
                    decoration: const InputDecoration(
                      labelText: 'Bujur (Opsional)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: entry.bloksController,
              decoration: const InputDecoration(
                labelText: 'Daftar Blok (pisahkan koma)',
                border: OutlineInputBorder(),
                isDense: true,
                hintText: '1, 2, 3, 4, 11, 12, ...',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Banner informasi ringkas berbingkai warna pada dialog Generate DHKP.
class GenerateInfoBanner extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color backgroundColor;
  final Color borderColor;
  final String message;
  final Color? textColor;
  final CrossAxisAlignment crossAxisAlignment;

  const GenerateInfoBanner({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.backgroundColor,
    required this.borderColor,
    required this.message,
    this.textColor,
    this.crossAxisAlignment = CrossAxisAlignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: crossAxisAlignment,
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: textColor),
            ),
          ),
        ],
      ),
    );
  }
}

/// Panel opsi cakupan blok, split per kedusunan, kata sandi enkripsi, dan banner informasi.
class GenerateOptionsAndSecuritySection extends StatelessWidget {
  final int dusunCount;
  final bool filterByDusunBlocks;
  final bool exportSplitByDusun;
  final bool includeMasterInSplit;
  final bool obscurePassword;
  final GlobalKey passwordFieldKey;
  final FocusNode passwordFocusNode;
  final TextEditingController passwordController;
  final ValueChanged<bool> onFilterByDusunBlocksChanged;
  final ValueChanged<bool> onExportSplitByDusunChanged;
  final ValueChanged<bool> onIncludeMasterInSplitChanged;
  final VoidCallback onToggleObscurePassword;
  final VoidCallback onSplitExistingLocalDhkp;

  const GenerateOptionsAndSecuritySection({
    super.key,
    required this.dusunCount,
    required this.filterByDusunBlocks,
    required this.exportSplitByDusun,
    required this.includeMasterInSplit,
    required this.obscurePassword,
    required this.passwordFieldKey,
    required this.passwordFocusNode,
    required this.passwordController,
    required this.onFilterByDusunBlocksChanged,
    required this.onExportSplitByDusunChanged,
    required this.onIncludeMasterInSplitChanged,
    required this.onToggleObscurePassword,
    required this.onSplitExistingLocalDhkp,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // OPSI FILTER CAKUPAN BLOK BERDASARKAN DUSUN
        Material(
          color: isDark ? Colors.grey.shade900 : Colors.grey.shade100,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Hanya ambil blok yang terdaftar pada form dusun di atas',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              subtitle: Text(
                'Jika dicentang dan Anda hanya mengisi Dusun 1, maka hanya data blok Dusun 1 yang disimpan. '
                'Bila tidak dicentang, seluruh blok se-desa akan diambil.',
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
              ),
              value: filterByDusunBlocks,
              onChanged: (val) {
                if (val != null) onFilterByDusunBlocksChanged(val);
              },
            ),
          ),
        ),
        const SizedBox(height: 12),

        // OPSI SPLIT (PECAH) PAKET .DKHP TERENKRIPSI PER KEDUSUNAN
        Material(
          color: Colors.teal.withValues(alpha: 0.08),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: Colors.teal.withValues(alpha: 0.35)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.call_split_rounded,
                      color: Colors.teal.shade600,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Split (Pecah) & Enkripsi File .dkhp per Kedusunan ($dusunCount Dusun)',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    'Otomatis pecah menjadi $dusunCount berkas .dkhp Kedusunan saat selesai Generate',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                  subtitle: const Text(
                    'Setiap berkas .dkhp terenkripsi dan terkunci khusus untuk daftar blok dusun masing-masing.',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: exportSplitByDusun,
                  onChanged: (val) {
                    if (val != null) onExportSplitByDusunChanged(val);
                  },
                ),
                if (exportSplitByDusun)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Sertakan 1 berkas Master Desa utuh (DHKP_MASTER_...dkhp)',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: includeMasterInSplit,
                    onChanged: (val) {
                      if (val != null) onIncludeMasterInSplitChanged(val);
                    },
                  ),
                const SizedBox(height: 6),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: passwordController,
                  builder: (context, val, _) {
                    final trimmedLen = val.text.trim().length;
                    final isReady = trimmedLen >= DhkpCrypto.minPasswordLength;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          key: passwordFieldKey,
                          controller: passwordController,
                          focusNode: passwordFocusNode,
                          obscureText: obscurePassword,
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          validator: DhkpCrypto.validateOptionalPassword,
                          decoration: InputDecoration(
                            labelText:
                                'Kata Sandi Enkripsi .dkhp (Opsional, min. ${DhkpCrypto.minPasswordLength} karakter)',
                            hintText:
                                'Minimal ${DhkpCrypto.minPasswordLength} karakter, atau kosongkan',
                            helperText:
                                'Jika diisi, wajib minimal ${DhkpCrypto.minPasswordLength} karakter. Kosongkan untuk memakai Kunci Pemulihan aktif.',
                            helperMaxLines: 2,
                            errorMaxLines: 2,
                            border: const OutlineInputBorder(),
                            isDense: true,
                            prefixIcon: const Icon(
                              Icons.lock_outline_rounded,
                              size: 18,
                            ),
                            suffixIcon: IconButton(
                              icon: Icon(
                                obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 18,
                              ),
                              onPressed: onToggleObscurePassword,
                            ),
                          ),
                        ),
                        if (isReady) ...[
                          const SizedBox(height: 4),
                          Text(
                            '✓ Kata sandi memenuhi syarat ($trimmedLen karakter).',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.teal,
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: onSplitExistingLocalDhkp,
                  icon: const Icon(Icons.content_cut_rounded, size: 17),
                  label: Text(
                    'Pecah (Split) Data DHKP Aktif Sekarang ke $dusunCount File Dusun (.dkhp)',
                    style: const TextStyle(fontSize: 12),
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(38),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        GenerateInfoBanner(
          icon: Icons.stars_rounded,
          iconColor: Colors.amber.shade800,
          backgroundColor: Colors.amber.withValues(alpha: 0.1),
          borderColor: Colors.amber.shade700.withValues(alpha: 0.4),
          message:
              'Khusus Buku 1, 2, 3 (PBB Pedesaan s/d Rp 2.000.000): data diunduh bertahap agar stabil dan tidak terputus. Target Pemda (>= Rp 2.000.000) dipisahkan otomatis.',
        ),
        const SizedBox(height: 10),

        GenerateInfoBanner(
          icon: Icons.shield_outlined,
          iconColor: Colors.teal.shade700,
          backgroundColor: Colors.teal.withValues(alpha: 0.08),
          borderColor: Colors.teal.withValues(alpha: 0.3),
          textColor: Colors.teal.shade800,
          crossAxisAlignment: CrossAxisAlignment.start,
          message:
              'Mode Aman: Data DHKP lokal tidak dihapus/ditimpa saat proses generate. '
              'Pemasangan dilakukan setelah berkas .dkhp selesai dibuat (tahun baru memperbarui tanpa menimpa tahun lama; tahun sama meminta konfirmasi timpa).',
        ),
      ],
    );
  }
}

/// Dialog pemilih katalog Kecamatan & Desa resmi Kabupaten Cianjur.
Future<(KecamatanOption, DesaOption)?> showCianjurWilayahCatalogPicker(
  BuildContext context, {
  required String initialKecCode,
  required String initialKecName,
  required String initialKelCode,
}) {
  var selectedKec =
      findKecamatanByCode(initialKecCode) ??
      findKecamatanByName(initialKecName) ??
      cianjurWilayahCatalog.first;
  var selectedDesa =
      findDesaByCode(selectedKec.code, initialKelCode) ??
      (selectedKec.desaList.isNotEmpty
          ? selectedKec.desaList.first
          : const DesaOption(code: '001', name: 'DESA'));

  return showDialog<(KecamatanOption, DesaOption)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: const Text('Pilih Wilayah Kabupaten Cianjur'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<KecamatanOption>(
                initialValue: selectedKec,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Kecamatan (32 Kecamatan)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  for (final k in cianjurWilayahCatalog)
                    DropdownMenuItem(
                      value: k,
                      child: Text('${k.name} (3205${k.code})'),
                    ),
                ],
                onChanged: (val) {
                  if (val == null) return;
                  setDialogState(() {
                    selectedKec = val;
                    selectedDesa = val.desaList.first;
                  });
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<DesaOption>(
                initialValue: selectedDesa,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Desa / Kelurahan',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  for (final d in selectedKec.desaList)
                    DropdownMenuItem(
                      value: d,
                      child: Text(
                        '${d.name} (3205${selectedKec.code}${d.code})',
                      ),
                    ),
                ],
                onChanged: (val) {
                  if (val == null) return;
                  setDialogState(() => selectedDesa = val);
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, (selectedKec, selectedDesa)),
            child: const Text('Gunakan Wilayah Ini'),
          ),
        ],
      ),
    ),
  );
}

/// Dialog konfirmasi sebelum memulai pengunduhan & pembuatan paket DHKP.
Future<bool?> showGenerateConfirmDialog(
  BuildContext context, {
  required String labelTahun,
  required String desaName,
  required String kecName,
  required String cakupanKet,
  required String splitKet,
  required String kunciKet,
}) {
  return showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.inventory_2_outlined, color: Colors.teal),
          SizedBox(width: 8),
          Expanded(child: Text('Konfirmasi Generate Paket DHKP')),
        ],
      ),
      content: Text(
        'Unduh SPPT Tahun $labelTahun untuk Desa $desaName, Kec. $kecName.\n\n'
        '• Cakupan: $cakupanKet\n'
        '• Keluaran: $splitKet\n'
        '• Keamanan: $kunciKet\n\n'
        'Data DHKP lokal Anda saat ini tidak akan diubah sampai Anda memilih memasang berkas hasilnya.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.teal.shade700),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Ya, Mulai Generate'),
        ),
      ],
    ),
  );
}

/// Dialog hasil pemecahan (split) paket DHKP lokal per kedusunan.
Future<void> showGenerateSplitResultDialog(
  BuildContext context, {
  required SplitDkhpExportResult split,
  required String desaName,
  required VoidCallback onCopyToDirectory,
}) {
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(
        Icons.enhanced_encryption_rounded,
        color: Colors.teal,
        size: 44,
      ),
      title: Text(
        'Split ${split.dusunEntries.length} Dusun Selesai (Terenkripsi)',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Wilayah: Desa $desaName • Paket Terenkripsi',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Folder: ${friendlyFileName(split.outputDirectory.path)}',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
              const Divider(),
              if (split.masterEntry != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '📦 [MASTER DESA] ${split.masterEntry!.file.uri.pathSegments.last}\n'
                    '   └─ ${split.masterEntry!.recordCount} SPPT (${split.masterEntry!.blokList.length} blok)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              for (final d in split.dusunEntries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '🔐 [Dusun #${d.dusunNumber} - ${d.label}] ${d.file.uri.pathSegments.last}\n'
                    '   └─ ${d.recordCount} SPPT • Blok: ${d.blokList.isEmpty ? "-" : d.blokList.join(", ")}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              if (split.unassignedRecordCount > 0) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '⚠️ Terdapat ${split.unassignedRecordCount} SPPT pada blok (${split.unassignedBloks.join(", ")}) yang belum dimasukkan ke dusun mana pun.',
                    style: const TextStyle(fontSize: 11, color: Colors.orange),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton.icon(
          onPressed: onCopyToDirectory,
          icon: const Icon(Icons.folder_copy_outlined, size: 18),
          label: const Text('Salin ke Folder Lain...'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Selesai'),
        ),
      ],
    ),
  );
}

/// Dialog ringkasan keberhasilan Generate Paket DHKP beserta opsi salin & pasang.
Future<void> showGenerateOutcomeSuccessDialog(
  BuildContext hostContext, {
  required StaffDhkpGenerateOutcome outcome,
  required VoidCallback onCopyFiles,
  required Future<void> Function(File masterFile) onInstallMasterFile,
}) {
  final split = outcome.splitExportResult;
  final masterFile = outcome.generatedMasterFile;

  return showDialog<void>(
    context: hostContext,
    builder: (c) => AlertDialog(
      icon: const Icon(
        Icons.check_circle_rounded,
        color: Colors.green,
        size: 48,
      ),
      title: const Text('Paket DHKP Berhasil Digenerate!'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tahun Pajak: ${outcome.tahun}'),
              Text(
                'Wilayah: Desa ${outcome.desaName}, Kec. ${outcome.kecamatanName} (3205${outcome.kecamatanCode}${outcome.kelurahanCode})',
              ),
              const Divider(),
              Text('• Total SPPT Terbit: ${outcome.totalRecords} objek pajak'),
              Text('• Sudah Dibayar: ${outcome.sudahBayarCount} NOP'),
              Text('• Belum Bayar: ${outcome.belumBayarCount} NOP'),
              Text(
                '• Target Pemda (>= 2 Juta): ${outcome.targetPemdaCount} NOP',
              ),
              Text('• Terdeteksi: ${outcome.totalBloks} Blok aktif'),
              if (split != null) ...[
                const Divider(),
                Text(
                  '🔐 Paket .dkhp Terenkripsi (${split.dusunEntries.length} Dusun${split.masterEntry != null ? " + 1 Master" : ""}):',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Folder: ${friendlyFileName(split.outputDirectory.path)}',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
                const SizedBox(height: 6),
                if (split.masterEntry != null)
                  Text(
                    '• [MASTER] ${split.masterEntry!.file.uri.pathSegments.last} (${split.masterEntry!.recordCount} NOP)',
                    style: const TextStyle(fontSize: 12),
                  ),
                for (final d in split.dusunEntries)
                  Text(
                    '• [Dusun #${d.dusunNumber} - ${d.label}] ${d.file.uri.pathSegments.last} (${d.recordCount} NOP)',
                    style: const TextStyle(fontSize: 12),
                  ),
              ] else if (masterFile != null) ...[
                const Divider(),
                const Text(
                  '🔐 Berkas Master .dkhp Terenkripsi:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  '• ${masterFile.uri.pathSegments.last}',
                  style: const TextStyle(fontSize: 12),
                ),
                Text(
                  'Folder: ${friendlyFileName(masterFile.parent.path)}',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Data lokal aplikasi belum berubah. Ketuk "Pasang File DHKP" di bawah untuk memasangnya sekarang '
                '(jika tahun pajak masih kosong langsung terisi/diperbarui; jika tahun sama sudah terisi akan meminta konfirmasi timpa).',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (split != null || masterFile != null)
          OutlinedButton.icon(
            onPressed: onCopyFiles,
            icon: const Icon(Icons.folder_copy_outlined, size: 18),
            label: const Text('Simpan ke Folder Lain...'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Tutup Saja'),
        ),
        if (masterFile != null)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.teal.shade700,
            ),
            onPressed: () async {
              Navigator.pop(c);
              await onInstallMasterFile(masterFile);
            },
            icon: const Icon(Icons.download_done_rounded, size: 18),
            label: const Text('Pasang File DHKP'),
          ),
      ],
    ),
  );
}

/// Dialog kesalahan saat proses Generate DHKP gagal.
Future<void> showGenerateErrorDialog(BuildContext context, String? message) {
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(
        Icons.error_outline_rounded,
        color: Colors.red,
        size: 48,
      ),
      title: const Text('Gagal Generate DHKP'),
      content: Text(message ?? 'Terjadi kesalahan tidak dikenal.'),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Tutup'),
        ),
      ],
    ),
  );
}
