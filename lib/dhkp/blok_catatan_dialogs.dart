import 'dart:io';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../blok_batch_check_tracker.dart';
import '../blok_record.dart';
import '../blok_report_exporter.dart';
import '../calculator/pbb_calculator_models.dart';
import '../currency_format.dart';
import '../dkhp_package_helper.dart';
import '../dusun_data.dart';
import '../user_friendly_error.dart';
import 'blok_catatan_models.dart';
import 'blok_catatan_widgets.dart';
import 'dhkp_nop_kalkulator_dialog.dart';
import 'dhkp_tool_dialog_shell.dart';

const String semuaBlokCekMassalValue = '__ALL_BLOKS__';

// ============================================================================
// FACADE TOP-LEVEL DIALOG FUNCTIONS (PUBLIC API)
// ============================================================================

Future<String?> showEditCatatanDialog(BuildContext context, BlokRecord record) {
  return showDialog<String>(
    context: context,
    builder: (_) => _EditCatatanDialog(record: record),
  );
}

/// Menampilkan dialog konfirmasi untuk menandai objek sebagai Bermasalah
/// atau menghapus tanda Bermasalah yang sudah ada.
/// Mengembalikan `true` jika dikonfirmasi menjadi Bermasalah,
/// `false` jika dikonfirmasi hapus tanda Bermasalah, atau `null` jika dibatalkan.
Future<bool?> showKonfirmasiBermasalahDialog(
  BuildContext context,
  BlokRecord record,
) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _KonfirmasiBermasalahDialog(record: record),
  );
}

Future<void> showRincianObjekDialog(
  BuildContext context, {
  required BlokRecord record,
  required VoidCallback onCekStatusBayar,
  required VoidCallback onCekTagihan,
  required Future<void> Function() onEditRincian,
  Future<BlokRecord?> Function(BlokRecord currentRecord)? onToggleBermasalah,
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _RincianObjekDialog(
      record: record,
      onCekStatusBayar: onCekStatusBayar,
      onCekTagihan: onCekTagihan,
      onEditRincian: onEditRincian,
      onToggleBermasalah: onToggleBermasalah,
      onOpenKalkulator:
          (targetRecord, {int initialTab = 0, bool withTagihan = true}) {
            if (!context.mounted) return;
            showNopKalkulatorDialog(
              context,
              record: targetRecord,
              initialTab: initialTab,
              onCekTagihan: withTagihan ? onCekTagihan : null,
            );
          },
    ),
  );
}

Future<EditRincianResult?> showEditRincianDialog(
  BuildContext context,
  BlokRecord record,
) {
  return showDialog<EditRincianResult>(
    context: context,
    builder: (_) => _EditRincianDialog(record: record),
  );
}

Future<List<BlokRecord>?> showPilihBlokCekMassalDialog(
  BuildContext context, {
  required List<String> availableBloks,
  required Map<String, List<BlokRecord>> recordsByBlok,
  required int? selectedWilayah,
  bool? allowAllBlocks,
  ValueNotifier<bool>? downloadSttsOption,
  ValueNotifier<String?>? selectedScopeTitleOut,
}) {
  return showDialog<List<BlokRecord>>(
    context: context,
    builder: (_) => _PilihBlokCekMassalDialog(
      availableBloks: availableBloks,
      recordsByBlok: recordsByBlok,
      selectedWilayah: selectedWilayah,
      allowAllBlocks: allowAllBlocks,
      downloadSttsOption: downloadSttsOption,
      selectedScopeTitleOut: selectedScopeTitleOut,
    ),
  );
}

Future<bool> showBuatLaporanDatDialog(
  BuildContext context,
  int totalCount,
) async {
  final konfirmasi = await showDialog<bool>(
    context: context,
    builder: (_) => _BuatLaporanDatDialog(totalCount: totalCount),
  );
  return konfirmasi == true;
}

Future<String?> showUploadDataSourceDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Unggah Data DHKP / Laporan (.dat)'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, 'file'),
          child: const ListTile(
            leading: Icon(Icons.folder_open_outlined, color: Colors.teal),
            title: Text('Pilih Berkas dari Perangkat'),
            subtitle: Text(
              'Buka berkas DHKP, Excel, atau Laporan (.dat) dari penyimpanan perangkat',
            ),
          ),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, 'google_drive'),
          child: const ListTile(
            leading: FaIcon(FontAwesomeIcons.googleDrive, color: Colors.blue),
            title: Text('Ambil dari Google Drive'),
            subtitle: Text(
              'Pilih berkas dari akun Google Drive atau buka melalui tautan',
            ),
          ),
        ),
      ],
    ),
  );
}

Future<OpsiEksporResult?> showPilihOpsiEksporDialog(
  BuildContext context, {
  required List<String> bloks,
  required String? selectedBlok,
  required String title,
  required String actionButtonLabel,
  required IconData actionIcon,
  bool fixedPdf = false,
  bool initialSertakanNihil = true,
}) {
  return showDialog<OpsiEksporResult>(
    context: context,
    builder: (_) => _PilihOpsiEksporDialog(
      bloks: bloks,
      selectedBlok: selectedBlok,
      title: title,
      actionButtonLabel: actionButtonLabel,
      actionIcon: actionIcon,
      fixedPdf: fixedPdf,
      initialSertakanNihil: initialSertakanNihil,
    ),
  );
}

Future<void> showWhatsAppPhotoPreviewDialog(
  BuildContext context, {
  required BlokRecord record,
  required File? initialPhotoFile,
  required Future<void> Function() onDeletePhoto,
  required Future<File?> Function() onPickAndSavePhoto,
}) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _WhatsAppPhotoPreviewDialog(
      record: record,
      initialPhotoFile: initialPhotoFile,
      onDeletePhoto: onDeletePhoto,
      onPickAndSavePhoto: onPickAndSavePhoto,
    ),
  );
}

/// Memeriksa rencana pemasangan paket `.dkhp`/`.dat` dan HANYA meminta
/// konfirmasi pengguna apabila data untuk tahun pajak yang sama SUDAH terisi
/// (sehingga akan ditimpa).
///
/// - Jika database masih kosong ATAU tahun di berkas `.dkhp` belum ada di
///   database (mis. data lokal 2026 dan berkas baru 2027), langsung mengembalikan
///   `true` TANPA menampilkan dialog konfirmasi.
/// - Jika tahun yang sama sudah terisi (mis. lokal 2026 dan berkas 2026),
///   menampilkan dialog konfirmasi bahwa data tahun tersebut akan ditimpa.
Future<bool> confirmDhkpInstallPlanIfNeeded(
  BuildContext context,
  DhkpInstallPlan plan, {
  String? fileName,
}) async {
  if (!plan.willOverwriteSameYear) {
    return true;
  }

  final yearsLabel = plan.sortedOverlappingYears.join(', ');
  final otherYears =
      plan.existingYears.difference(plan.overlappingYears).toList()..sort();
  final safeNote = otherYears.isNotEmpty
      ? '\n• Data tahun lain (${otherYears.join(", ")}) tetap aman dan tidak dihapus.'
      : '';
  final fileHeader = (fileName != null && fileName.trim().isNotEmpty)
      ? 'Berkas: $fileName\n\n'
      : '';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(
        Icons.warning_amber_rounded,
        color: Colors.orange,
        size: 40,
      ),
      title: Text('Konfirmasi Timpa Data Tahun $yearsLabel'),
      content: Text(
        '${fileHeader}Data DHKP untuk Tahun $yearsLabel sudah terisi di aplikasi '
        '(${plan.existingOverlappingCount} objek pajak).\n\n'
        'Memasang berkas ini (${plan.incomingRecordCount} objek pajak) akan '
        'MENIMPA data Tahun $yearsLabel yang ada saat ini.$safeNote\n'
        '• Catatan/foto petugas pada NOP yang sama tetap dipertahankan dan '
        'cadangan (backup) otomatis dibuat sebelum menimpa.\n\n'
        'Lanjutkan menimpa data Tahun $yearsLabel?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.orange.shade800,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text('Ya, Timpa Tahun $yearsLabel'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Pesan status standar setelah pemasangan paket `.dkhp`/`.dat` selesai.
String buildDhkpInstallSuccessMessage({
  required DhkpInstallPlan plan,
  required int recordCount,
  required bool isDat,
  String? sourceLabel,
}) {
  final suffix = (sourceLabel != null && sourceLabel.isNotEmpty)
      ? ' ($sourceLabel)'
      : '';
  if (isDat) {
    return 'Laporan .dat berhasil dipasang$suffix: $recordCount data & foto diperbarui.';
  }
  final yearsLabel = plan.sortedIncomingYears.join(', ');
  if (plan.willOverwriteSameYear) {
    return 'Data DHKP Tahun $yearsLabel berhasil ditimpa$suffix: $recordCount data dimuat.';
  }
  if (plan.isYearUpdateOnly) {
    return 'Data DHKP berhasil diperbarui ke Tahun $yearsLabel$suffix: $recordCount data ditambahkan (data tahun lama tetap tersimpan).';
  }
  return 'Paket DHKP${yearsLabel.isNotEmpty ? " Tahun $yearsLabel" : ""} berhasil dipasang$suffix: $recordCount data & dokumentasi dimuat.';
}

// ============================================================================
// DIALOG TERENKAPSULASI: CATATAN PETUGAS
// ============================================================================

class _EditCatatanDialog extends StatefulWidget {
  final BlokRecord record;

  const _EditCatatanDialog({required this.record});

  @override
  State<_EditCatatanDialog> createState() => _EditCatatanDialogState();
}

class _EditCatatanDialogState extends State<_EditCatatanDialog> {
  late final PbbTabunganModel _tabungan;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final cleanText = PbbTabunganHelper.cleanCatatan(widget.record.catatan);
    _tabungan = PbbTabunganHelper.extractTabungan(
      widget.record.catatan,
      defaultTarget: widget.record.jumlahPbbValue > 0
          ? widget.record.jumlahPbbValue
          : 50000,
    );
    _controller = TextEditingController(text: cleanText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.edit_note, color: Colors.blue),
          SizedBox(width: 8),
          Text('Catatan Petugas', style: TextStyle(fontSize: 18)),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DhkpRecordDialogHeader(record: widget.record),
          if (_tabungan.saldo > 0) ...[
            const SizedBox(height: 10),
            DhkpDialogInfoBanner.tinted(
              color: Colors.pink,
              icon: Icons.savings_rounded,
              message:
                  'Tersimpan celengan warga: ${formatRupiah(_tabungan.saldo)} (Aman & terlindungi)',
              fontSize: 11,
              fontWeight: FontWeight.bold,
              textColor: Colors.pink.shade800,
              borderRadius: 6,
              iconSpacing: 6,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            maxLines: 4,
            minLines: 3,
            decoration: const InputDecoration(
              labelText: 'Catatan Petugas (Anomali / Info Khusus)',
              hintText: 'Misal: Bangunan sudah dibongkar, NOP ganda, pemilik pindah ke luar kota, tanah sengketa...',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          onPressed: () {
            final encoded = PbbTabunganHelper.encodeCatatanWithTabungan(
              _controller.text.trim(),
              _tabungan,
            );
            Navigator.pop(context, encoded);
          },
          icon: const Icon(Icons.save),
          label: const Text('Simpan'),
        ),
      ],
    );
  }
}

// ============================================================================
// DIALOG TERENKAPSULASI: KONFIRMASI BERMASALAH
// ============================================================================

class _KonfirmasiBermasalahDialog extends StatelessWidget {
  final BlokRecord record;

  const _KonfirmasiBermasalahDialog({required this.record});

  @override
  Widget build(BuildContext context) {
    final isUnmarking = record.isBermasalah;
    final cleanText = PbbTabunganHelper.cleanCatatan(record.catatan);
    final restoreStatusLabel = record.hasValidTanggalBayar
        ? 'Sudah Bayar'
        : 'Belum Bayar';

    return AlertDialog(
      title: Row(
        children: [
          Icon(
            isUnmarking ? Icons.restore_rounded : Icons.report_problem_rounded,
            color: isUnmarking ? Colors.orange.shade800 : Colors.red,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isUnmarking
                  ? 'Hapus Tanda Bermasalah?'
                  : 'Tandai Sebagai Bermasalah?',
              style: const TextStyle(fontSize: 18),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DhkpRecordDialogHeader(record: record),
            const SizedBox(height: 12),
            Text(
              isUnmarking
                  ? 'Apakah Anda yakin ingin menghapus tanda merah Bermasalah pada objek pajak ini dan mengembalikan statusnya ke $restoreStatusLabel?'
                  : 'Apakah Anda yakin ingin memberikan tanda merah kategori Bermasalah pada objek pajak ini?',
              style: const TextStyle(fontSize: 13.5),
            ),
            const SizedBox(height: 12),
            DhkpDialogInfoBanner.tinted(
              color: isUnmarking ? Colors.amber : Colors.red,
              backgroundAlpha: 0.1,
              borderColor: isUnmarking
                  ? Colors.amber.shade600
                  : Colors.red.shade300,
              iconColor: isUnmarking
                  ? Colors.amber.shade900
                  : Colors.red.shade700,
              icon: Icons.info_outline_rounded,
              message: cleanText.isNotEmpty ? 'Catatan petugas: "$cleanText"' : 'Alasan bermasalah dapat Anda isi pada kolom Catatan yang tersedia di tabel DHKP.',
              fontSize: 11.5,
              crossAxisAlignment: CrossAxisAlignment.start,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: isUnmarking
                ? Colors.orange.shade800
                : Colors.red.shade700,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(context, !isUnmarking),
          icon: Icon(
            isUnmarking ? Icons.restore_rounded : Icons.report_problem_rounded,
            size: 18,
          ),
          label: Text(
            isUnmarking ? 'Ya, Hapus Tanda' : 'Ya, Tandai Bermasalah',
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// DIALOG TERENKAPSULASI: RINCIAN OBJEK PAJAK
// ============================================================================

class _RincianObjekDialog extends StatefulWidget {
  final BlokRecord record;
  final VoidCallback onCekStatusBayar;
  final VoidCallback onCekTagihan;
  final Future<void> Function() onEditRincian;
  final Future<BlokRecord?> Function(BlokRecord currentRecord)?
  onToggleBermasalah;
  final void Function(
    BlokRecord targetRecord, {
    int initialTab,
    bool withTagihan,
  })
  onOpenKalkulator;

  const _RincianObjekDialog({
    required this.record,
    required this.onCekStatusBayar,
    required this.onCekTagihan,
    required this.onEditRincian,
    required this.onOpenKalkulator,
    this.onToggleBermasalah,
  });

  @override
  State<_RincianObjekDialog> createState() => _RincianObjekDialogState();
}

class _RincianObjekDialogState extends State<_RincianObjekDialog> {
  Future<void> _handleToggleBermasalah() async {
    final handler = widget.onToggleBermasalah;
    if (handler == null) return;
    final updated = await handler(widget.record);
    if (updated != null && mounted) {
      Navigator.pop(context);
    }
  }

  String _orDash(String value) => value.isNotEmpty ? value : '-';

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cleanCatatan = PbbTabunganHelper.cleanCatatan(record.catatan);
    final tabungan = PbbTabunganHelper.extractTabungan(
      record.catatan,
      defaultTarget: record.jumlahPbbValue > 0 ? record.jumlahPbbValue : 50000,
    );
    final hasTabungan = tabungan.saldo > 0;
    final isLunasTabungan = tabungan.isLunas;

    return DhkpToolDialogScaffold(
      maxWidth: 580,
      maxHeight: 680,
      icon: Icons.receipt_long,
      title: 'INFORMASI DATA PEMBAYARAN',
      titleFontSize: 16,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDetailColumns(record, isDark: isDark),
            const Divider(height: 24),
            if (record.isTargetPemda)
              DhkpDialogInfoBanner.tinted(
                color: Colors.red,
                borderColor: Colors.red,
                iconColor: Colors.red,
                textColor: Colors.red,
                icon: Icons.flag,
                message: 'TARGET KHUSUS PEMDA (Prioritas Penagihan)',
                fontWeight: FontWeight.bold,
                borderRadius: 6,
                iconSpacing: 6,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                margin: const EdgeInsets.only(bottom: 12),
              ),
            if (record.isBermasalah)
              DhkpDialogInfoBanner.tinted(
                color: Colors.red,
                borderColor: Colors.red,
                iconColor: Colors.red,
                textColor: Colors.red,
                icon: Icons.report_problem_rounded,
                message: 'OBJEK PAJAK BERMASALAH (Ditandai Petugas)',
                fontWeight: FontWeight.bold,
                borderRadius: 6,
                iconSpacing: 6,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                margin: const EdgeInsets.only(bottom: 10),
              ),
            if (cleanCatatan.isNotEmpty || record.isBermasalah)
              DhkpDialogInfoBanner.tinted(
                color: Colors.amber,
                borderColor: Colors.amber.shade700,
                iconColor: Colors.amber.shade900,
                icon: Icons.info_outline,
                message: cleanCatatan.isNotEmpty ? 'Catatan: $cleanCatatan' : 'Catatan: - (Alasan bermasalah belum diisi pada kolom catatan)',
                borderRadius: 6,
                iconSpacing: 6,
                margin: const EdgeInsets.only(bottom: 10),
                crossAxisAlignment: CrossAxisAlignment.start,
              ),
            if (hasTabungan && !record.isBermasalah)
              DhkpDialogInfoBanner.tinted(
                color: isLunasTabungan ? Colors.green : Colors.pink,
                borderColor: isLunasTabungan
                    ? Colors.green.shade600
                    : Colors.pink.shade300,
                icon: isLunasTabungan
                    ? Icons.check_circle_rounded
                    : Icons.savings_rounded,
                iconSize: 18,
                message:
                    'Celengan Warga: ${formatRupiah(tabungan.saldo)} / ${formatRupiah(tabungan.target)} (${tabungan.persentase.toStringAsFixed(1)}%) ${isLunasTabungan ? "- LUNAS!" : ""}',
                fontWeight: FontWeight.bold,
                borderRadius: 6,
                margin: const EdgeInsets.only(bottom: 10),
                trailing: const Icon(Icons.chevron_right, size: 16),
                onTap: () {
                  Navigator.pop(context);
                  widget.onOpenKalkulator(
                    record,
                    initialTab: 1,
                    withTagihan: true,
                  );
                },
              ),
            if (!record.isBermasalah) ...[
              const SizedBox(height: 6),
              DhkpDialogInfoBanner(
                icon: Icons.calculate_outlined,
                iconSize: 22,
                iconSpacing: 10,
                iconColor: Colors.orange,
                backgroundColor: isDark
                    ? const Color(0xFF2E2215)
                    : const Color(0xFFFFF3E0),
                borderColor: Colors.orange.shade400,
                title: 'Kalkulator Denda, Cicilan & AJB',
                titleFontSize: 12,
                titleColor: isDark
                    ? Colors.orange.shade200
                    : Colors.orange.shade900,
                message: 'Hitung denda keterlambatan, simulasi setoran cicilan warga, atau estimasi biaya pajak AJB untuk NOP ini.',
                fontSize: 10.5,
                textColor: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                trailing: const Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: Colors.orange,
                ),
                onTap: () {
                  Navigator.pop(context);
                  widget.onOpenKalkulator(record, withTagihan: true);
                },
              ),
            ],
          ],
        ),
      ),
      footer: _buildActionFooter(record),
    );
  }

  Widget _buildDetailColumns(BlokRecord record, {required bool isDark}) {
    final leftFields = [
      _RincianField(
        label: 'Nomor Objek Pajak (NOP)',
        value: record.formattedNop,
        isBold: true,
      ),
      _RincianField(label: 'Luas Bumi', value: _orDash(record.luasBumi)),
      _RincianField(
        label: 'Luas Bangunan',
        value: _orDash(record.luasBangunan),
      ),
      _RincianField(label: 'Kecamatan Objek Pajak', value: record.kecamatan),
      _RincianField(
        label: 'Alamat Objek Pajak',
        value: _orDash(record.alamatObjek),
      ),
      _RincianField(
        label: 'Nama Wajib Pajak',
        value: record.namaWajibPajak,
        isBold: true,
        textColor: isDark ? Colors.lightBlueAccent : Colors.blue.shade900,
      ),
      _RincianField(
        label: 'Alamat Wajib Pajak',
        value: _orDash(record.alamatWp),
      ),
    ];

    final rightFields = [
      _RincianField(
        label: 'Tahun Ketetapan',
        value: record.tahunBayar,
        isBold: true,
      ),
      _RincianField(label: 'NJOP Bumi', value: _orDash(record.njopBumi)),
      _RincianField(
        label: 'NJOP Bangunan',
        value: _orDash(record.njopBangunan),
      ),
      _RincianField(label: 'Kelurahan Objek Pajak', value: record.kelurahan),
      _RincianField(label: 'RT Objek Pajak', value: _orDash(record.rtObjek)),
      _RincianField(
        label: 'Pokok / Ketetapan PBB',
        value: record.formattedJumlahPbb,
        isBold: true,
      ),
      _RincianField(
        label: 'Status Bayar',
        value: record.statusBayar,
        textColor: record.isPaid
            ? Colors.green
            : (record.isBermasalah
                  ? Colors.red.shade700
                  : Colors.orange.shade800),
      ),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _buildFieldColumn(leftFields)),
        const SizedBox(width: 16),
        Expanded(child: _buildFieldColumn(rightFields)),
      ],
    );
  }

  Widget _buildFieldColumn(List<_RincianField> fields) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < fields.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          fields[i],
        ],
      ],
    );
  }

  Widget _buildActionFooter(BlokRecord record) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          if (!record.isTargetPemda && widget.onToggleBermasalah != null)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red.shade700,
                side: BorderSide(color: Colors.red.shade400),
                backgroundColor: record.isBermasalah
                    ? Colors.red.withValues(alpha: 0.1)
                    : null,
              ),
              icon: Icon(
                record.isBermasalah
                    ? Icons.restore_rounded
                    : Icons.report_problem_rounded,
                size: 16,
                color: Colors.red.shade700,
              ),
              label: Text(
                record.isBermasalah
                    ? 'Hapus Tanda Bermasalah'
                    : 'Tandai Bermasalah',
              ),
              onPressed: _handleToggleBermasalah,
            ),
          OutlinedButton.icon(
            icon: const Icon(
              Icons.calculate_outlined,
              size: 16,
              color: Colors.orange,
            ),
            label: const Text('Kalkulator & Denda'),
            onPressed: () {
              Navigator.pop(context);
              widget.onOpenKalkulator(record, withTagihan: false);
            },
          ),
          if (!record.isPaid)
            OutlinedButton.icon(
              icon: const Icon(
                Icons.fact_check_outlined,
                size: 16,
                color: Colors.teal,
              ),
              label: const Text('Cek Status Bayar'),
              onPressed: () {
                Navigator.pop(context);
                widget.onCekStatusBayar();
              },
            ),
          OutlinedButton.icon(
            icon: const Icon(Icons.search, size: 16),
            label: const Text('Cek Tagihan'),
            onPressed: () {
              Navigator.pop(context);
              widget.onCekTagihan();
            },
          ),
          FilledButton.icon(
            icon: const Icon(Icons.edit, size: 16),
            label: const Text('Edit / Sesuaikan Pemilik'),
            onPressed: () async {
              Navigator.pop(context);
              await widget.onEditRincian();
            },
          ),
        ],
      ),
    );
  }
}

class _RincianField extends StatelessWidget {
  final String label;
  final String value;
  final bool isBold;
  final Color? textColor;

  const _RincianField({
    required this.label,
    required this.value,
    this.isBold = false,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: Colors.grey,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
            color: textColor,
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// DIALOG TERENKAPSULASI: EDIT NAMA & ALAMAT OBJEK PAJAK
// ============================================================================

class _EditRincianDialog extends StatefulWidget {
  final BlokRecord record;

  const _EditRincianDialog({required this.record});

  @override
  State<_EditRincianDialog> createState() => _EditRincianDialogState();
}

class _EditRincianDialogState extends State<_EditRincianDialog> {
  late final TextEditingController _namaController;
  late final TextEditingController _alamatObjekController;
  late final TextEditingController _alamatWpController;

  @override
  void initState() {
    super.initState();
    _namaController = TextEditingController(text: widget.record.namaWajibPajak);
    _alamatObjekController = TextEditingController(
      text: widget.record.alamatObjek,
    );
    _alamatWpController = TextEditingController(text: widget.record.alamatWp);
  }

  @override
  void dispose() {
    _namaController.dispose();
    _alamatObjekController.dispose();
    _alamatWpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.edit, color: Colors.blue),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Edit Nama & Alamat',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DhkpRecordDialogHeader(
              record: widget.record,
              showNamaWp: false,
              includeBlokWilayah: false,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _namaController,
              decoration: const InputDecoration(
                labelText: 'Nama Wajib Pajak / Pemilik Sekarang',
                helperText: 'Sesuaikan nama dengan pemilik fisik saat ini',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _alamatObjekController,
              decoration: const InputDecoration(
                labelText: 'Alamat Objek Pajak (OP)',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.place_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _alamatWpController,
              decoration: const InputDecoration(
                labelText: 'Alamat Wajib Pajak (WP)',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.home_outlined),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.save),
          label: const Text('Simpan Perubahan'),
          onPressed: () {
            final nama = _namaController.text.trim();
            Navigator.pop(
              context,
              EditRincianResult(
                namaWajibPajak: nama.isEmpty
                    ? widget.record.namaWajibPajak
                    : nama,
                alamatObjek: _alamatObjekController.text.trim(),
                alamatWp: _alamatWpController.text.trim(),
              ),
            );
          },
        ),
      ],
    );
  }
}

// ============================================================================
// DIALOG TERENKAPSULASI: PILIH BLOK CEK MASSAL + RINGKASAN CAKUPAN
// ============================================================================

/// Ringkasan statistik satu cakupan cek massal ("Seluruh Blok" maupun 1 blok).
class _BlokCheckScopeSummary {
  final List<BlokRecord> allRecords;
  final int paidCount;
  final int unpaidCount;
  final int checkedTodayCount;
  final List<BlokRecord> remainingToCheck;

  const _BlokCheckScopeSummary._({
    required this.allRecords,
    required this.paidCount,
    required this.unpaidCount,
    required this.checkedTodayCount,
    required this.remainingToCheck,
  });

  factory _BlokCheckScopeSummary.fromRecords(List<BlokRecord> records) {
    var paid = 0;
    var unpaid = 0;
    var checkedToday = 0;
    final remaining = <BlokRecord>[];

    for (final r in records) {
      if (r.isPaid) {
        paid++;
      } else {
        unpaid++;
        if (BlokBatchCheckTracker.instance.isCheckedToday(r.nop)) {
          checkedToday++;
        } else {
          remaining.add(r);
        }
      }
    }

    return _BlokCheckScopeSummary._(
      allRecords: records,
      paidCount: paid,
      unpaidCount: unpaid,
      checkedTodayCount: checkedToday,
      remainingToCheck: remaining,
    );
  }

  int get totalCount => allRecords.length;
  int get remainingCount => remainingToCheck.length;
  bool get isAllPaid => totalCount > 0 && unpaidCount == 0;
  bool get isFullyCheckedToday => unpaidCount > 0 && remainingCount == 0;
  bool get isPartialChecked => checkedTodayCount > 0 && remainingCount > 0;

  String get dropdownStatusText => isFullyCheckedToday
      ? '• Sudah dicek'
      : (unpaidCount == 0 ? '• Semua lunas' : '• $unpaidCount belum bayar');

  Color get dropdownStatusColor => isFullyCheckedToday
      ? Colors.grey
      : (unpaidCount == 0 ? Colors.green : Colors.orange);

  List<BlokRecord> targetRecords({required bool downloadStts}) =>
      downloadStts ? allRecords : remainingToCheck;

  bool canStart({required bool downloadStts}) =>
      totalCount > 0 &&
      (downloadStts ||
          (!isFullyCheckedToday && !isAllPaid && remainingCount > 0));

  String actionLabel({required bool downloadStts}) {
    if (totalCount == 0) return 'Data Blok Kosong';
    if (downloadStts) return 'Mulai Cek & Unduh STTS ($totalCount NOP)';
    if (isFullyCheckedToday) return 'Sudah Dicek (Coba Lagi Besok)';
    if (isAllPaid) return 'Semua Lunas';
    if (isPartialChecked) return 'Lanjutkan Cek Sisa ($remainingCount NOP)';
    return 'Mulai Cek ($remainingCount NOP)';
  }
}

class _PilihBlokCekMassalDialog extends StatefulWidget {
  final List<String> availableBloks;
  final Map<String, List<BlokRecord>> recordsByBlok;
  final int? selectedWilayah;
  final bool? allowAllBlocks;
  final ValueNotifier<bool>? downloadSttsOption;
  final ValueNotifier<String?>? selectedScopeTitleOut;

  const _PilihBlokCekMassalDialog({
    required this.availableBloks,
    required this.recordsByBlok,
    required this.selectedWilayah,
    this.allowAllBlocks,
    this.downloadSttsOption,
    this.selectedScopeTitleOut,
  });

  @override
  State<_PilihBlokCekMassalDialog> createState() =>
      _PilihBlokCekMassalDialogState();
}

class _PilihBlokCekMassalDialogState extends State<_PilihBlokCekMassalDialog> {
  String? _currentBlok;
  late final bool _isKedusunanScope;
  late final String _dusunLabel;
  late final bool _canCheckAllBlocks;
  late final _BlokCheckScopeSummary _allScopeSummary;
  late final Map<String, _BlokCheckScopeSummary> _blokSummaries;

  @override
  void initState() {
    super.initState();
    _isKedusunanScope =
        widget.allowAllBlocks ??
        (DusunData.instance.isDusunLocked || widget.selectedWilayah != null);
    final effectiveDusunNumber = DusunData.instance.isDusunLocked
        ? DusunData.instance.lockedDusunNumber
        : widget.selectedWilayah;
    _dusunLabel = effectiveDusunNumber != null
        ? 'Dusun $effectiveDusunNumber'
        : 'Kedusunan';
    _canCheckAllBlocks = _isKedusunanScope && widget.availableBloks.length > 1;

    final allScopeRecords = <BlokRecord>[
      for (final b in widget.availableBloks) ...?widget.recordsByBlok[b],
    ];
    _allScopeSummary = _BlokCheckScopeSummary.fromRecords(allScopeRecords);
    _blokSummaries = {
      for (final b in widget.availableBloks)
        b: _BlokCheckScopeSummary.fromRecords(
          widget.recordsByBlok[b] ?? const [],
        ),
    };
  }

  _BlokCheckScopeSummary? get _selectedSummary {
    final blok = _currentBlok;
    if (blok == null) return null;
    if (blok == semuaBlokCekMassalValue) return _allScopeSummary;
    return _blokSummaries[blok] ?? _BlokCheckScopeSummary.fromRecords(const []);
  }

  String _formatScopeHeading(String blok) {
    if (blok == semuaBlokCekMassalValue) {
      return 'Seluruh Blok ($_dusunLabel • ${widget.availableBloks.length} Blok)';
    }
    return 'Blok ${int.tryParse(blok) ?? blok}';
  }

  DropdownMenuItem<String> _buildScopeDropdownItem({
    required String value,
    required String label,
    required _BlokCheckScopeSummary summary,
    Widget? leadingIcon,
  }) {
    return DropdownMenuItem<String>(
      value: value,
      child: Row(
        children: [
          if (leadingIcon != null) ...[leadingIcon, const SizedBox(width: 6)],
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
          SizedBox(width: leadingIcon != null ? 6 : 8),
          Expanded(
            child: Text(
              summary.dropdownStatusText,
              style: TextStyle(
                fontSize: 12,
                color: summary.dropdownStatusColor,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScopeStatusBanner(
    ColorScheme scheme,
    _BlokCheckScopeSummary summary, {
    required bool isAllBlocksSelected,
    required bool isDownloadStts,
  }) {
    if (summary.isAllPaid) {
      return DhkpDialogInfoBanner.tinted(
        color: isDownloadStts ? Colors.teal : Colors.green,
        backgroundAlpha: 0.1,
        borderColor: (isDownloadStts ? Colors.teal : Colors.green).withValues(
          alpha: 0.3,
        ),
        iconColor: isDownloadStts ? Colors.teal : Colors.green,
        textColor: isDownloadStts ? Colors.teal.shade900 : Colors.green,
        icon: isDownloadStts
            ? Icons.download_done_rounded
            : Icons.check_circle_outline,
        iconSize: 20,
        message: isDownloadStts
            ? 'Semua Lunas: Seluruh NOP pada cakupan ini sudah berstatus Sudah Bayar. Pengecekan akan berjalan untuk mengunduh seluruh berkas STTS (${summary.totalCount} NOP).'
            : 'Semua Lunas: Seluruh NOP pada cakupan ini sudah berstatus Sudah Bayar. Tidak ada tunggakan yang perlu dicek.',
      );
    }
    if (isDownloadStts) {
      return DhkpDialogInfoBanner.tinted(
        color: Colors.teal,
        backgroundAlpha: 0.1,
        borderColor: Colors.teal.withValues(alpha: 0.3),
        iconColor: Colors.teal,
        icon: Icons.receipt_long,
        iconSize: 20,
        message:
            'Mode Unduh STTS Aktif: Seluruh ${summary.totalCount} NOP (termasuk yang sudah bayar) akan diperiksa untuk mengunduh berkas STTS ke folder pilihan Anda.',
      );
    }
    if (summary.isFullyCheckedToday) {
      return DhkpDialogInfoBanner.tinted(
        color: Colors.amber,
        borderColor: Colors.amber.withValues(alpha: 0.4),
        iconColor: Colors.amber.shade800,
        icon: Icons.info_outline,
        iconSize: 20,
        fontWeight: FontWeight.w600,
        message: isAllBlocksSelected
            ? 'Seluruh blok pada $_dusunLabel sudah dicek hari ini, coba lagi besok'
            : 'Blok ini sudah dicek, coba lagi besok',
      );
    }
    if (summary.isPartialChecked) {
      return DhkpDialogInfoBanner.tinted(
        color: Colors.blue,
        backgroundAlpha: 0.1,
        borderColor: Colors.blue.withValues(alpha: 0.3),
        iconColor: Colors.blue,
        icon: Icons.pending_actions,
        iconSize: 20,
        message:
            '${summary.checkedTodayCount} NOP sudah diperiksa hari ini. '
            'Tersisa ${summary.remainingCount} NOP Belum Bayar yang belum selesai dicek.',
      );
    }
    return DhkpDialogInfoBanner(
      icon: Icons.info_outline,
      iconSize: 18,
      iconColor: scheme.primary,
      backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      textColor: scheme.onSurfaceVariant,
      message:
          'Ditemukan ${summary.remainingCount} NOP Belum Bayar yang siap diperiksa. '
          'NOP yang sudah bayar tidak akan dicek lagi.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = _selectedSummary;
    final isAllBlocksSelected = _currentBlok == semuaBlokCekMassalValue;
    final isDownloadStts = widget.downloadSttsOption?.value == true;

    final wilayahBannerText = DusunData.instance.isDusunLocked
        ? 'Wilayah Terkunci: $_dusunLabel (${widget.availableBloks.length} Blok)'
        : (widget.selectedWilayah != null
              ? 'Wilayah: $_dusunLabel (${widget.availableBloks.length} Blok)'
              : 'Wilayah: Tingkat Desa / Semua Wilayah (${widget.availableBloks.length} Blok)');

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.fact_check_outlined, color: Colors.teal),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Pilih Blok untuk Cek Status',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DhkpDialogInfoBanner(
                icon: Icons.location_on_outlined,
                iconColor: scheme.primary,
                iconSpacing: 6,
                backgroundColor: scheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                textColor: scheme.onSurface,
                fontSize: theme.textTheme.bodySmall?.fontSize ?? 12,
                fontWeight: FontWeight.w600,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                message: wilayahBannerText,
              ),
              const SizedBox(height: 14),
              Text(
                'Mau cek blok yang mana?',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: _currentBlok,
                isExpanded: true,
                hint: const Text(
                  '-- Pilih Nomor Blok --',
                  style: TextStyle(fontSize: 14),
                ),
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  prefixIcon: const Icon(Icons.grid_view_rounded, size: 20),
                ),
                items: [
                  if (_canCheckAllBlocks)
                    _buildScopeDropdownItem(
                      value: semuaBlokCekMassalValue,
                      label:
                          'Seluruh Blok (${widget.availableBloks.length} Blok)',
                      summary: _allScopeSummary,
                      leadingIcon: Icon(
                        Icons.layers_rounded,
                        size: 16,
                        color: scheme.primary,
                      ),
                    ),
                  for (final b in widget.availableBloks)
                    _buildScopeDropdownItem(
                      value: b,
                      label: 'Blok ${int.tryParse(b) ?? b}',
                      summary: _blokSummaries[b]!,
                    ),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _currentBlok = val);
                  }
                },
              ),
              if (!_isKedusunanScope) ...[
                const SizedBox(height: 8),
                DhkpDialogInfoBanner(
                  icon: Icons.info_outline_rounded,
                  iconColor: scheme.onSurfaceVariant,
                  backgroundColor: scheme.surfaceContainerHighest.withValues(
                    alpha: 0.45,
                  ),
                  borderColor: scheme.outlineVariant.withValues(alpha: 0.5),
                  textColor: scheme.onSurfaceVariant,
                  fontSize: 11.5,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  message: 'Opsi cek Seluruh Blok hanya aktif untuk wilayah Kedusunan (dinonaktifkan untuk tingkat Desa ke atas).',
                ),
              ],
              const SizedBox(height: 14),
              if (summary == null)
                DhkpDialogInfoBanner.tinted(
                  color: Colors.amber,
                  borderColor: Colors.amber.withValues(alpha: 0.5),
                  borderWidth: 1.2,
                  borderRadius: 10,
                  padding: const EdgeInsets.all(14),
                  icon: Icons.warning_amber_rounded,
                  iconColor: Colors.amber.shade800,
                  iconSize: 24,
                  iconSpacing: 10,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  title: 'Blok Belum Dipilih',
                  message: _canCheckAllBlocks
                      ? 'Silakan pilih "Seluruh Blok" atau salah satu nomor blok pada menu di atas terlebih dahulu.'
                      : 'Silakan pilih salah satu nomor blok pada menu di atas terlebih dahulu untuk melihat data dan memeriksa status bayar.',
                )
              else
                Card(
                  elevation: 0,
                  color: scheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          isAllBlocksSelected
                              ? _formatScopeHeading(semuaBlokCekMassalValue)
                              : 'Data Objek Pajak ${_formatScopeHeading(_currentBlok!)}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _StatCountColumn(
                              label: 'Total NOP',
                              value: '${summary.totalCount}',
                              color: scheme.onSurface,
                            ),
                            _StatCountColumn(
                              label: 'Sudah Bayar',
                              value: '${summary.paidCount}',
                              color: Colors.green,
                            ),
                            _StatCountColumn(
                              label: 'Belum Bayar',
                              value: '${summary.unpaidCount}',
                              color: Colors.orange,
                            ),
                          ],
                        ),
                        const Divider(height: 18),
                        _buildScopeStatusBanner(
                          scheme,
                          summary,
                          isAllBlocksSelected: isAllBlocksSelected,
                          isDownloadStts: isDownloadStts,
                        ),
                      ],
                    ),
                  ),
                ),
              if (widget.downloadSttsOption != null) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  value: widget.downloadSttsOption!.value,
                  onChanged: (v) =>
                      setState(() => widget.downloadSttsOption!.value = v),
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Unduh STTS untuk yang sudah bayar',
                    style: TextStyle(fontSize: 13),
                  ),
                  subtitle: const Text(
                    'Jika aktif, berkas STTS seluruh NOP yang sudah lunas ikut diunduh ke folder khusus.',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: Text(
            summary == null
                ? 'Pilih Blok Terlebih Dahulu'
                : summary.actionLabel(downloadStts: isDownloadStts),
          ),
          onPressed:
              (summary == null ||
                  !summary.canStart(downloadStts: isDownloadStts))
              ? null
              : () {
                  widget.selectedScopeTitleOut?.value = _formatScopeHeading(
                    _currentBlok!,
                  );
                  Navigator.pop(
                    context,
                    summary.targetRecords(downloadStts: isDownloadStts),
                  );
                },
        ),
      ],
    );
  }
}

class _StatCountColumn extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatCountColumn({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
      ],
    );
  }
}

// ============================================================================
// DIALOG TERENKAPSULASI: BUAT LAPORAN .DAT
// ============================================================================

class _BuatLaporanDatDialog extends StatelessWidget {
  final int totalCount;

  const _BuatLaporanDatDialog({required this.totalCount});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.download_rounded, color: Colors.teal),
          SizedBox(width: 8),
          Text('Buat Laporan (.dat)'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Laporan ini akan mengemas seluruh data DHKP ($totalCount objek PBB) tanpa dibatasi dusun atau blok.',
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 14),
          DhkpDialogInfoBanner.tinted(
            color: Colors.teal,
            backgroundColor: Colors.teal.shade50,
            borderColor: Colors.teal.shade200,
            iconColor: Colors.teal.shade800,
            icon: Icons.info_outline,
            iconSize: 18,
            textHeight: 1.3,
            crossAxisAlignment: CrossAxisAlignment.start,
            message: 'Berkas .dat memuat rincian objek, status pembayaran, catatan, dan foto dokumentasi objek.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        ElevatedButton.icon(
          icon: const Icon(Icons.download_rounded, size: 18),
          label: const Text('Unduh Berkas Laporan'),
          onPressed: () => Navigator.pop(context, true),
        ),
      ],
    );
  }
}

// ============================================================================
// DIALOG TERENKAPSULASI: PILIH OPSI EKSPOR / CETAK
// ============================================================================

class _PilihOpsiEksporDialog extends StatefulWidget {
  final List<String> bloks;
  final String? selectedBlok;
  final String title;
  final String actionButtonLabel;
  final IconData actionIcon;
  final bool fixedPdf;
  final bool initialSertakanNihil;

  const _PilihOpsiEksporDialog({
    required this.bloks,
    required this.selectedBlok,
    required this.title,
    required this.actionButtonLabel,
    required this.actionIcon,
    required this.fixedPdf,
    required this.initialSertakanNihil,
  });

  @override
  State<_PilihOpsiEksporDialog> createState() => _PilihOpsiEksporDialogState();
}

class _PilihOpsiEksporDialogState extends State<_PilihOpsiEksporDialog> {
  late String _currentBlok;
  BlokExportFormat _currentFormat = BlokExportFormat.pdf;
  late bool _sertakanNihil;

  @override
  void initState() {
    super.initState();
    _currentBlok =
        (widget.selectedBlok != null && widget.selectedBlok != semuaBlokValue)
        ? widget.selectedBlok!
        : semuaBlokValue;
    _sertakanNihil = widget.initialSertakanNihil;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPerBlok = _currentBlok != semuaBlokValue;

    return AlertDialog(
      title: Row(
        children: [
          Icon(widget.actionIcon, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(widget.title, overflow: TextOverflow.ellipsis)),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pilih Lingkup Blok:',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _currentBlok,
              isExpanded: true,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                prefixIcon: const Icon(Icons.grid_view_rounded, size: 20),
              ),
              items: [
                DropdownMenuItem<String>(
                  value: semuaBlokValue,
                  child: Text(
                    'Semua Blok (${widget.bloks.length} Blok)',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                for (final b in widget.bloks)
                  DropdownMenuItem<String>(
                    value: b,
                    child: Text(
                      'Blok $b (Per-Blok)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _currentBlok = val);
              },
            ),
            const SizedBox(height: 14),
            if (!widget.fixedPdf) ...[
              Text(
                'Pilih Format Berkas:',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<BlokExportFormat>(
                initialValue: _currentFormat,
                isExpanded: true,
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  prefixIcon: const Icon(Icons.description_outlined, size: 20),
                ),
                items: [
                  for (final fmt in BlokExportFormat.values)
                    DropdownMenuItem<BlokExportFormat>(
                      value: fmt,
                      child: Text(fmt.label),
                    ),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _currentFormat = val);
                },
              ),
              const SizedBox(height: 14),
            ],
            Material(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: CheckboxListTile(
                value: _sertakanNihil,
                dense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 2,
                ),
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'Sertakan SPPT Rp 0 (Nihil)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  _sertakanNihil
                      ? 'Objek pajak dengan ketetapan Rp 0 tetap dimasukkan ke cetakan/berkas.'
                      : 'Objek pajak dengan ketetapan Rp 0 dikecualikan dari cetakan/berkas.',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                onChanged: (val) {
                  if (val != null) setState(() => _sertakanNihil = val);
                },
              ),
            ),
            const SizedBox(height: 12),
            DhkpDialogInfoBanner.tinted(
              color: isPerBlok ? Colors.teal : Colors.blue,
              backgroundAlpha: 0.1,
              borderColor: (isPerBlok ? Colors.teal : Colors.blue).withValues(
                alpha: 0.3,
              ),
              iconColor: isPerBlok ? Colors.teal : Colors.blue,
              textColor: scheme.onSurface,
              icon: isPerBlok ? Icons.bolt_rounded : Icons.info_outline_rounded,
              iconSize: 18,
              fontSize: 11.5,
              crossAxisAlignment: CrossAxisAlignment.start,
              message: isPerBlok
                  ? 'Pencetakan atau ekspor per-blok memproses data blok ini saja, lebih cepat dan hemat kertas.'
                  : 'Mengekspor semua blok akan menyusun seluruh data secara bertahap dan teratur agar perangkat tidak berat.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          icon: Icon(widget.actionIcon, size: 18),
          label: Text(widget.actionButtonLabel),
          onPressed: () => Navigator.pop(
            context,
            OpsiEksporResult(
              blok: _currentBlok,
              format: _currentFormat,
              sertakanNihil: _sertakanNihil,
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// DIALOG TERENKAPSULASI: PREVIEW & MANAJEMEN FOTO DOKUMENTASI OBJEK
// ============================================================================

class _WhatsAppPhotoPreviewDialog extends StatefulWidget {
  final BlokRecord record;
  final File? initialPhotoFile;
  final Future<void> Function() onDeletePhoto;
  final Future<File?> Function() onPickAndSavePhoto;

  const _WhatsAppPhotoPreviewDialog({
    required this.record,
    required this.initialPhotoFile,
    required this.onDeletePhoto,
    required this.onPickAndSavePhoto,
  });

  @override
  State<_WhatsAppPhotoPreviewDialog> createState() =>
      _WhatsAppPhotoPreviewDialogState();
}

class _WhatsAppPhotoPreviewDialogState
    extends State<_WhatsAppPhotoPreviewDialog> {
  File? _photoFile;
  bool _isProcessing = false;
  String? _statusMessage;
  bool _isSuccess = false;

  @override
  void initState() {
    super.initState();
    _photoFile = widget.initialPhotoFile;
  }

  bool get _hasImage => _photoFile != null && _photoFile!.existsSync();

  Future<void> _handleDeletePhoto() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus Foto?'),
        content: const Text(
          'Foto untuk objek ini akan dihapus dari penyimpanan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() {
      _isProcessing = true;
      _statusMessage = null;
    });
    try {
      if (_photoFile != null) {
        await FileImage(_photoFile!).evict();
      }
      await widget.onDeletePhoto();
      final refreshed = await DhkpPackageHelper.findPhotoForNop(
        widget.record.nop,
        customFileName: '',
      );
      if (!mounted) return;
      setState(() {
        _photoFile = refreshed;
        _isProcessing = false;
        _isSuccess = true;
        _statusMessage = 'Foto berhasil dihapus.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _isSuccess = false;
        _statusMessage = 'Gagal menghapus foto: ${friendlyErrorMessage(e)}';
      });
    }
  }

  Future<void> _handlePickAndSavePhoto() async {
    setState(() {
      _isProcessing = true;
      _statusMessage = null;
    });
    try {
      final newFile = await widget.onPickAndSavePhoto();
      if (newFile != null) {
        await FileImage(newFile).evict();
        if (!mounted) return;
        setState(() {
          _photoFile = newFile;
          _isProcessing = false;
          _isSuccess = true;
          _statusMessage = 'Foto berhasil disimpan & didokumentasikan!';
        });
      } else {
        if (!mounted) return;
        setState(() => _isProcessing = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _isSuccess = false;
        _statusMessage = 'Gagal menyimpan foto: ${friendlyErrorMessage(e)}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasImage = _hasImage;

    return DhkpToolDialogScaffold(
      maxWidth: 450,
      maxHeight: 600,
      backgroundColor: Theme.of(context).cardColor,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      headerColor: isDark ? Colors.grey.shade900 : Colors.teal.shade700,
      headerForegroundColor: Colors.white,
      title: widget.record.namaWajibPajak,
      subtitle: 'NOP: ${widget.record.formattedNop}',
      titleFontSize: 16,
      titleLetterSpacing: null,
      closeTooltip: 'Tutup',
      headerBottom: _statusMessage == null
          ? null
          : AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: _isSuccess ? Colors.green.shade700 : Colors.red.shade700,
              child: Row(
                children: [
                  Icon(
                    _isSuccess
                        ? Icons.check_circle_rounded
                        : Icons.info_outline_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _statusMessage!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _statusMessage = null),
                    child: const Icon(
                      Icons.close,
                      color: Colors.white70,
                      size: 16,
                    ),
                  ),
                ],
              ),
            ),
      body: _buildPhotoViewport(hasImage),
      footer: _buildFooterActions(hasImage),
    );
  }

  Widget _buildPhotoViewport(bool hasImage) {
    return Container(
      color: Colors.black87,
      constraints: const BoxConstraints(minHeight: 250, maxHeight: 400),
      width: double.infinity,
      child: _isProcessing
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 38,
                    height: 38,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 3,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    hasImage
                        ? 'Menyimpan & memotong foto...'
                        : 'Memproses foto dokumentasi...',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Mohon tunggu sebentar...',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            )
          : hasImage
          ? InteractiveViewer(
              panEnabled: true,
              scaleEnabled: true,
              minScale: 0.8,
              maxScale: 4.0,
              child: Image.file(
                _photoFile!,
                key: ValueKey(
                  '${_photoFile!.path}_${_photoFile!.existsSync() ? _photoFile!.lastModifiedSync().millisecondsSinceEpoch : 0}',
                ),
                fit: BoxFit.contain,
                errorBuilder: (ctx, err, stack) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.broken_image_outlined,
                          size: 48,
                          color: Colors.white70,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Gagal menampilkan gambar: ${friendlyErrorMessage(err)}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.photo_camera_outlined,
                      size: 64,
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Belum Ada Gambar Dokumentasi',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isMobilePlatform
                          ? 'Klik "Unggah Foto" di bawah untuk mengambil atau memilih foto.'
                          : 'Klik "Unggah Foto" di bawah untuk memilih foto dari perangkat.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildFooterActions(bool hasImage) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (hasImage && !_isProcessing) ...[
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Hapus'),
              onPressed: _handleDeletePhoto,
            ),
            const Spacer(),
          ],
          FilledButton.icon(
            icon: _isProcessing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.add_a_photo, size: 18),
            label: Text(
              _isProcessing
                  ? 'Menyimpan...'
                  : (hasImage ? 'Ganti Foto' : 'Unggah Foto'),
            ),
            onPressed: _isProcessing ? null : _handlePickAndSavePhoto,
          ),
        ],
      ),
    );
  }
}
