import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'currency_format.dart';
import 'feature_tour/feature_tour.dart';
import 'kolektif_import_screen.dart';
import 'kolektif_nop_berkas.dart';
import 'monitoring/staff_export_coordinator.dart';
import 'staff_portal/kolektif_action_helper.dart';
import 'staff_portal/kolektif_group_dialogs.dart';
import 'staff_portal/kolektif_member_dhkp_sync_service.dart';
import 'staff_portal_client.dart';
import 'ui/app_design_system.dart';
import 'user_friendly_error.dart';

/// Layar "Kelola Anggota" satu grup kolektif — replika modal "Tambah NOP Pada
/// Group" di halaman asli, dengan tiga aksinya:
///
///  * **Tambah NOP** (`cariNOP()`) — memasukkan satu atau beberapa NOP.
///  * **Unggah Berkas** — daftar NOP dari CSV/Excel/teks, diuraikan di sisi
///    aplikasi lalu dikirim satu per satu lewat `cariNOP()` yang sama. Halaman
///    aslinya punya unggah CSV sendiri, tapi jalur itu tidak dipakai: lihat
///    [StaffPortalClient.addKolektifMembersFromList] untuk alasannya.
///  * **Hapus Data Terpilih** (`#btn-delete-all`) — mengeluarkan NOP dari grup.
///
/// Yang SENGAJA tidak dibawa ke sini:
///
///  * **Generate VA** — membuat nomor virtual account asli.
///  * Penambahan **MASSAL** (di halaman asli, mengosongkan kolom NOP lalu
///    menekan "Cari & Tambah ke Draft" akan memasukkan SELURUH NOP yang belum
///    bayar di satu kelurahan sekaligus). Aplikasi ini selalu mengirim NOP
///    yang tertulis, jadi jalur itu tertutup — termasuk lewat unggah berkas,
///    yang tidak pernah mengirim NOP kosong.
///
/// Berbeda dari buat/hapus grup, dua aksi di layar ini **bisa dibatalkan**
/// selama grup masih Draft: NOP yang salah tambah tinggal dihapus lagi, dan
/// tidak ada kode bayar yang terbit. Karena itu alurnya tidak dibuat
/// dua-langkah seperti di sana, cukup satu konfirmasi.
class KelolaAnggotaScreen extends StatefulWidget {
  static const String syncedGroupsPrefKey =
      KolektifMemberDhkpSyncService.syncedGroupsPrefKey;

  @visibleForTesting
  static void resetSyncedGroupsForTesting() {
    // ignore: invalid_use_of_visible_for_testing_member
    KolektifMemberDhkpSyncService.resetForTesting();
  }

  final StaffPortalClient client;
  final KolektifGroup group;

  const KelolaAnggotaScreen({
    super.key,
    required this.client,
    required this.group,
  });

  @override
  State<KelolaAnggotaScreen> createState() => _KelolaAnggotaScreenState();
}

class _KelolaAnggotaScreenState extends State<KelolaAnggotaScreen> {
  static const _pageSize = 10;
  static const String _tourId = 'kelola_anggota_screen';

  final GlobalKey _groupHeaderKey = GlobalKey(
    debugLabel: 'kelola_anggota_header',
  );
  final GlobalKey _addNopFormKey = GlobalKey(
    debugLabel: 'kelola_anggota_add_form',
  );
  final GlobalKey _memberToolbarKey = GlobalKey(
    debugLabel: 'kelola_anggota_toolbar',
  );
  final GlobalKey _memberListAreaKey = GlobalKey(
    debugLabel: 'kelola_anggota_list',
  );

  final _nop = TextEditingController();
  final _tahunPajak = TextEditingController(text: '${DateTime.now().year}');
  final _scroll = ScrollController();
  final _dhkpSyncService = KolektifMemberDhkpSyncService();
  String _buku = '1';

  bool _loading = false;
  bool _aksiBerjalan = false;
  bool _finalkanPerluVerifikasi = false;
  KolektifMemberListResult? _result;
  final _terpilih = <String>{};
  int _tampil = _pageSize;

  /// Grup yang sudah difinalkan / dibayar / kedaluwarsa tidak bisa diubah
  /// anggotanya — halaman aslinya menyembunyikan seluruh form-nya untuk
  /// status selain Draft, jadi di sini pun begitu.
  bool get _bisaDiubah => widget.group.isDraft;

  void _setAksiBerjalan(bool value) => setState(() => _aksiBerjalan = value);

  @override
  void initState() {
    super.initState();
    _muat();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      FeatureTourController.showTourIfNeeded(
        context: context,
        tourId: _tourId,
        steps: _buildTourSteps(),
      );
    });
  }

  void showTour() {
    if (!mounted) return;
    FeatureTourController.showTour(
      context: context,
      tourId: _tourId,
      steps: _buildTourSteps(),
    );
  }

  List<FeatureTourStep> _buildTourSteps() {
    return [
      FeatureTourStep(
        targetKey: _groupHeaderKey,
        title: 'Informasi Grup Rombongan Bayar',
        description:
            'Menampilkan nama grup, desa/kelurahan, dan status grup saat ini. Selama masih berstatus Draft, Anda bebas menambah atau mengeluarkan NOP warga.',
        icon: Icons.groups_outlined,
      ),
      if (_bisaDiubah)
        FeatureTourStep(
          targetKey: _addNopFormKey,
          title: 'Tambah NOP Warga ke Rombongan',
          description:
              'Ketik NOP lengkap (18 angka) atau cukup singkatan Blok+Nomor (contoh: 17154 untuk Blok 017 No 0154). Anda juga bisa mengunggah daftar NOP sekaligus dari file Excel/CSV.',
          icon: Icons.playlist_add_rounded,
          actionHint:
              'Pisahkan dengan tanda koma (,) jika ingin memasukkan beberapa NOP sekaligus',
        ),
      FeatureTourStep(
        targetKey: _memberToolbarKey,
        title: Platform.isAndroid
            ? 'Unduh, Bagikan, Cetak & Muat Ulang'
            : 'Unduh, Cetak & Muat Ulang',
        description: Platform.isAndroid
            ? 'Gunakan deretan ikon ini untuk mengunduh daftar anggota grup ke PDF/Excel, membagikan ke WhatsApp, mencetak daftar anggota, atau memuat ulang data terbaru.'
            : 'Gunakan deretan ikon ini untuk mengunduh daftar anggota grup ke PDF/Excel, mencetak daftar anggota, atau memuat ulang data terbaru.',
        icon: Icons.print_outlined,
      ),
      FeatureTourStep(
        targetKey: _memberListAreaKey,
        title: 'Daftar Anggota & Tombol Finalkan',
        description:
            'Menampilkan rincian setiap warga beserta tagihan pokok, denda, dan total keseluruhan di bagian paling bawah. Jika daftar anggota sudah lengkap dan siap dibayar, ketuk tombol Finalkan di kartu Total bawah.',
        icon: Icons.fact_check_outlined,
        actionHint:
            'Centang kotak di samping NOP jika ingin mengeluarkan warga dari grup',
      ),
    ];
  }

  @override
  void dispose() {
    _nop.dispose();
    _tahunPajak.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Buka seluruh daftar sekaligus lalu lompat ke paling bawah — dipakai untuk
  /// melihat total tanpa harus menekan "Muat 10 Data Lagi" berkali-kali.
  /// Lompatannya ditunda sampai bingkai berikutnya karena baris yang baru
  /// dibuka belum punya tinggi sebelum sempat digambar, jadi
  /// `maxScrollExtent`-nya belum mencerminkan daftar yang utuh.
  void _bukaSemuaLaluKeBawah(int jumlah) {
    setState(() => _tampil = jumlah);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
      );
    });
  }

  /// Daftar anggota dalam bentuk tabel generik, supaya bisa memakai
  /// pengekspor yang sudah dipakai tab-tab Monitoring Wilayah — termasuk baris
  /// "Total Keseluruhan" di kaki, jadi angka totalnya ikut terbawa ke berkas
  /// PDF/Excel/CSV, bukan cuma tampil di layar.
  MonitoringTableResult _sebagaiTabel(KolektifMemberListResult hasil) {
    return MonitoringTableResult(
      headers: const [
        'NOP',
        'Tahun Pajak',
        'Jatuh Tempo',
        'Nama WP',
        'Kecamatan',
        'Kelurahan',
        'Pokok',
        'Denda',
        'Total',
      ],
      rows: [
        for (final m in hasil.members)
          [
            m.nop,
            m.tahunPajak,
            m.jatuhTempo,
            m.namaWp,
            m.kecamatan,
            m.kelurahan,
            m.pokok,
            m.denda,
            m.total,
          ],
        [
          '',
          '',
          '',
          '',
          '',
          'Total Keseluruhan',
          formatRibuan(hasil.totalPokok),
          formatRibuan(hasil.totalDenda),
          formatRibuan(hasil.totalBayar),
        ],
      ],
    );
  }

  String get _judulBerkas => 'Anggota ${widget.group.namaGroup}';

  Future<void> _unduh(KolektifMemberListResult hasil) =>
      StaffExportCoordinator.downloadTable(
        context,
        table: _sebagaiTabel(hasil),
        title: _judulBerkas,
        prefix: 'anggota',
        onBusyChanged: _setAksiBerjalan,
      );

  Future<void> _bagikan(KolektifMemberListResult hasil) =>
      StaffExportCoordinator.shareTable(
        context,
        table: _sebagaiTabel(hasil),
        title: _judulBerkas,
        prefix: 'anggota',
        onBusyChanged: _setAksiBerjalan,
      );

  Future<void> _cetak(KolektifMemberListResult hasil) =>
      StaffExportCoordinator.printTablePdf(
        context,
        table: _sebagaiTabel(hasil),
        title: _judulBerkas,
        onBusyChanged: _setAksiBerjalan,
      );

  Future<void> _muat() async {
    setState(() {
      _loading = true;
      _result = null;
      _terpilih.clear();
      _tampil = _pageSize;
    });
    try {
      final result = await widget.client.fetchKolektifMembers(
        groupId: widget.group.id,
        status: widget.group.statusCode,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _tampil = _pageSize;
      });
      final syncedCount = await _dhkpSyncService.syncPaidGroupMembersOnce(
        group: widget.group,
        result: result,
      );
      if (mounted && syncedCount > 0) {
        KolektifActionHelper.showSnack(
          context,
          '$syncedCount data anggota otomatis disinkronkan menjadi Sudah Bayar di DHKP.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _result = KolektifMemberListResult(
          errorMessage: friendlyErrorMessage(
            e,
            fallback: 'Gagal memuat daftar anggota. Silakan coba lagi.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Periksa tahun pajak; kembalikan pesan kesalahan kalau tidak wajar.
  /// Dipakai jalur ketik manual maupun jalur unggah berkas, karena keduanya
  /// mengirim tahun pajak yang sama ke server.
  String? _masalahTahun(String tahun) {
    if (tahun.length != 4) return 'Tahun pajak harus 4 angka.';
    final angka = int.tryParse(tahun);
    if (angka == null) return 'Tahun pajak harus berupa angka.';
    if (angka > DateTime.now().year) {
      return 'Tahun pajak tidak boleh lebih dari ${DateTime.now().year}.';
    }
    return null;
  }

  Future<void> _tambahNop() async {
    final nop = _nop.text.trim();
    final tahun = _tahunPajak.text.trim();
    if (nop.isEmpty) {
      KolektifActionHelper.showInfoDialog(
        context,
        title: 'NOP belum diisi',
        message:
            'Isi dulu NOP yang mau dimasukkan. Pakai koma (,) sebagai pemisah kalau lebih dari satu.',
      );
      return;
    }
    final terurai = uraikanNopKolektif(
      nop,
      kelurahanCode: widget.group.kelurahanCode,
    );
    if (terurai.error != null) {
      KolektifActionHelper.showInfoDialog(
        context,
        title: 'NOP belum bisa dibaca',
        message: terurai.error!,
      );
      return;
    }
    final masalahTahun = _masalahTahun(tahun);
    if (masalahTahun != null) {
      KolektifActionHelper.showInfoDialog(
        context,
        title: 'Tahun pajak tidak wajar',
        message: masalahTahun,
      );
      return;
    }

    final daftar = terurai.nop;
    // NOP hasil uraian ditampilkan lengkap 18 angka, bukan apa yang diketik —
    // supaya kalau singkatannya melebar jadi NOP milik orang lain, kelihatan
    // sebelum terkirim.
    final hasil = await KolektifActionHelper.confirmAndExecute(
      context,
      confirmTitle: 'Tambahkan ke grup?',
      confirmMessage:
          '${daftar.length} NOP akan dimasukkan ke grup "${widget.group.namaGroup}" '
          'untuk tahun pajak $tahun, ${BukuOption.labelFor(_buku)}.\n\n'
          '${daftar.join('\n')}',
      actionLabel: 'Tambahkan',
      onBusyChanged: _setAksiBerjalan,
      action: () => widget.client.addKolektifMember(
        groupId: widget.group.id,
        nop: daftar.join(','),
        tahunPajak: tahun,
        buku: _buku,
        kelurahanCode: widget.group.kelurahanCode,
      ),
      failureTitle: 'NOP tidak jadi ditambahkan',
      networkUncertainMessage:
          'Koneksi terputus saat menunggu jawaban server, jadi hasilnya belum pasti. '
          'Periksa dulu daftar anggota di bawah sebelum mencoba lagi.',
      onSuccess: _nop.clear,
      successSnackMessage: (res) => res.message ?? 'NOP berhasil ditambahkan.',
    );
    if (hasil != null && mounted) await _muat();
  }

  /// Ambil berkas daftar NOP lalu buka layar pratinjaunya.
  ///
  /// Tahun pajak & buku diperiksa DI SINI, sebelum berkasnya dipilih, karena
  /// keduanya ikut terkirim untuk setiap NOP di berkas — salah tahun berarti
  /// salah tagihan untuk seluruh isi berkas sekaligus.
  Future<void> _unggahBerkas() async {
    final tahun = _tahunPajak.text.trim();
    final masalahTahun = _masalahTahun(tahun);
    if (masalahTahun != null) {
      KolektifActionHelper.showInfoDialog(
        context,
        title: 'Tahun pajak tidak wajar',
        message:
            '$masalahTahun\n\nBetulkan dulu sebelum memilih berkas — '
            'tahun ini dipakai untuk seluruh NOP di dalam berkas.',
      );
      return;
    }

    final List<PlatformFile> berkas;
    try {
      berkas = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv', 'xlsx', 'xls', 'txt'],
      );
    } on Exception catch (e) {
      if (!mounted) return;
      KolektifActionHelper.showInfoDialog(
        context,
        title: 'Gagal membuka berkas',
        message: friendlyErrorMessage(
          e,
          fallback: 'Pemilih berkas tidak bisa dibuka. Silakan coba lagi.',
        ),
      );
      return;
    }
    if (berkas.isEmpty || !mounted) return;

    setState(() => _aksiBerjalan = true);
    final Uint8List bytes;
    try {
      bytes = await berkas.first.readAsBytes();
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _aksiBerjalan = false);
      KolektifActionHelper.showInfoDialog(
        context,
        title: 'Gagal membaca berkas',
        message: friendlyErrorMessage(
          e,
          fallback: 'Isi "${berkas.first.name}" tidak dapat dibaca.',
        ),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _aksiBerjalan = false);

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KolektifImportScreen(
          client: widget.client,
          group: widget.group,
          tahunPajak: tahun,
          buku: _buku,
          namaBuku: BukuOption.labelFor(_buku),
          namaBerkas: berkas.first.name,
          bytes: bytes,
          sudahAda: {
            for (final m in _result?.members ?? const <KolektifMember>[])
              if (m.tahunPajak == tahun) m.nop,
          },
        ),
      ),
    );
    // Selalu muat ulang setelah kembali — bahkan kalau pengirimannya dibatalkan
    // di tengah jalan, sebagian NOP bisa saja sudah masuk.
    if (mounted) await _muat();
  }

  Future<void> _hapusTerpilih() async {
    final members = (_result?.members ?? [])
        .where((m) => _terpilih.contains(m.kunci))
        .toList();
    if (members.isEmpty) {
      KolektifActionHelper.showInfoDialog(
        context,
        title: 'Belum ada yang dipilih',
        message: 'Silakan pilih data terlebih dahulu.',
      );
      return;
    }

    final hasil = await KolektifActionHelper.confirmAndExecute(
      context,
      confirmTitle: 'Hapus ${members.length} data terpilih?',
      confirmMessage:
          'NOP berikut akan dikeluarkan dari grup "${widget.group.namaGroup}". '
          'Selama grup masih Draft, NOP ini bisa dimasukkan lagi nanti.\n\n'
          '${members.map((m) => '${m.nop} (${m.tahunPajak})').join('\n')}',
      actionLabel: 'Hapus',
      actionColor: Theme.of(context).colorScheme.error,
      onBusyChanged: _setAksiBerjalan,
      action: () => widget.client.deleteKolektifMembers(members: members),
      failureTitle: 'Data tidak jadi dihapus',
      networkUncertainMessage:
          'Koneksi terputus saat menunggu jawaban server, jadi hasilnya belum pasti. '
          'Periksa dulu daftar anggota di bawah sebelum mencoba lagi.',
      successSnackMessage: (_) =>
          '${members.length} data dikeluarkan dari grup.',
    );
    if (hasil != null && mounted) await _muat();
  }

  Future<void> _finalkan() async {
    final hasil = await KolektifActionHelper.confirmAndExecute(
      context,
      confirmTitle: 'Finalkan grup ini?',
      confirmMessage:
          'Grup "${widget.group.namaGroup}" akan dikunci dan server akan '
          'menerbitkan kode bayar. Aksi ini tidak dapat dibatalkan.',
      actionLabel: 'Finalkan',
      actionColor: Theme.of(context).colorScheme.primary,
      onBusyChanged: _setAksiBerjalan,
      action: () => widget.client.finalkanKolektifGroup(
        groupId: widget.group.id,
      ),
      failureTitle: 'Grup tidak jadi difinalkan',
      networkUncertainMessage:
          'Koneksi terputus saat menunggu jawaban server, jadi hasilnya '
          'belum pasti. Periksa status grup sebelum mencoba lagi.',
      markUnrecognizedOnError: true,
    );
    if (hasil == null || !mounted) return;
    if (!hasil.responsDikenali) {
      setState(() => _finalkanPerluVerifikasi = true);
    }
    if (hasil.success) {
      Navigator.pop(context, true);
    }
  }

  Widget _barisTotal(String label, int nilai, {bool tebal = false}) {
    final gaya = tebal
        ? const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: gaya),
          Text(formatRupiah(nilai), style: gaya),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final members = _result?.members ?? const <KolektifMember>[];
    final tampil = members.take(_tampil).toList();
    final sibuk = _loading || _aksiBerjalan;

    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: theme.colorScheme.onPrimary,
        title: const Text('Kelola Anggota'),
        actions: [
          FeatureTourHelpButton(
            onPressed: showTour,
            color: theme.colorScheme.onPrimary,
            tooltip: 'Panduan Kelola Anggota',
          ),
        ],
      ),
      floatingActionButton: members.length > _pageSize
          ? FloatingActionButton.extended(
              onPressed: sibuk
                  ? null
                  : () => _bukaSemuaLaluKeBawah(members.length),
              icon: const Icon(Icons.vertical_align_bottom),
              label: const Text('Ke Bawah'),
              tooltip:
                  'Buka semua anggota lalu lompat ke total di paling bawah',
            )
          : null,
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.all(16),
          child: ResponsivePageContainer(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  key: _groupHeaderKey,
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  color: theme.colorScheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.5,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.groups_2_outlined,
                            color: theme.colorScheme.onPrimaryContainer,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.group.namaGroup,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                rapikanNamaWilayah(widget.group.kelurahan),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        AppStatusBadge(
                          label: widget.group.status.isEmpty
                              ? widget.group.statusLabel
                              : widget.group.status,
                          tone: KolektifResultView.toneForGroup(widget.group),
                          compact: true,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (!_bisaDiubah)
                  const AppAlertBanner(
                    message:
                        'Grup ini sudah dikunci (bukan Draft lagi), sehingga daftar anggotanya hanya bisa dilihat.',
                    tone: AppBadgeTone.info,
                  )
                else
                  Card(
                    key: _addNopFormKey,
                    margin: EdgeInsets.zero,
                    elevation: 0,
                    color: theme.colorScheme.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.5,
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _nop,
                            keyboardType: TextInputType.number,
                            maxLines: 2,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9,]'),
                              ),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'NOP Warga',
                              helperText:
                                  'Ketik NOP lengkap 18 angka, atau singkatan Blok+Nomor 5–7 angka '
                                  '(contoh 17154 → Blok 017 Nomor 0154). Pisahkan dengan koma kalau lebih dari satu.',
                              helperMaxLines: 3,
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _tahunPajak,
                                  keyboardType: TextInputType.number,
                                  maxLength: 4,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: 'Tahun Pajak',
                                    border: OutlineInputBorder(),
                                    counterText: '',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  initialValue: _buku,
                                  decoration: const InputDecoration(
                                    labelText: 'Buku',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: [
                                    for (final b in BukuOption.kolektifOptions)
                                      DropdownMenuItem(
                                        value: b.code,
                                        child: Text(b.label),
                                      ),
                                  ],
                                  onChanged: (v) =>
                                      setState(() => _buku = v ?? '1'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: sibuk ? null : _tambahNop,
                            icon: const Icon(Icons.playlist_add),
                            label: const Text('Cari & Tambah ke Grup'),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: sibuk ? null : _unggahBerkas,
                            icon: const Icon(Icons.upload_file),
                            label: const Text('Masukkan dari File (Excel/CSV)'),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Isi file akan diperiksa dan ditampilkan sebagai NOP 18 angka terlebih dahulu sebelum ditambahkan. '
                            'Tahun pajak & buku di atas berlaku untuk seluruh NOP di dalam file.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                Row(
                  key: _memberToolbarKey,
                  children: [
                    Expanded(
                      child: Text(
                        members.isEmpty
                            ? 'Anggota'
                            : 'Anggota (${members.length})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (members.isNotEmpty) ...[
                      IconButton(
                        onPressed: sibuk ? null : () => _unduh(_result!),
                        icon: const Icon(Icons.download_outlined),
                        tooltip: 'Unduh (PDF/Excel/CSV)',
                      ),
                      if (Platform.isAndroid)
                        IconButton(
                          onPressed: sibuk ? null : () => _bagikan(_result!),
                          icon: const Icon(Icons.share_outlined),
                          tooltip: 'Bagikan (PDF/Excel/CSV)',
                        ),
                      IconButton(
                        onPressed: sibuk ? null : () => _cetak(_result!),
                        icon: const Icon(Icons.print_outlined),
                        tooltip: 'Cetak',
                      ),
                    ],
                    IconButton(
                      onPressed: sibuk ? null : _muat,
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Muat ulang',
                    ),
                  ],
                ),
                if (_bisaDiubah && members.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        TextButton(
                          onPressed: sibuk
                              ? null
                              : () => setState(() {
                                  if (_terpilih.length == members.length) {
                                    _terpilih.clear();
                                  } else {
                                    _terpilih
                                      ..clear()
                                      ..addAll(members.map((m) => m.kunci));
                                  }
                                }),
                          child: Text(
                            _terpilih.length == members.length
                                ? 'Batal Pilih Semua'
                                : 'Pilih Semua Data',
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: sibuk || _terpilih.isEmpty
                              ? null
                              : _hapusTerpilih,
                          icon: const Icon(Icons.delete_outline),
                          style: TextButton.styleFrom(
                            foregroundColor: theme.colorScheme.error,
                          ),
                          label: Text('Keluarkan (${_terpilih.length})'),
                        ),
                      ],
                    ),
                  ),
                Column(
                  key: _memberListAreaKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_result?.errorMessage != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: AppAlertBanner(
                          message: _result!.errorMessage!,
                          tone: AppBadgeTone.info,
                        ),
                      )
                    else if (tampil.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: AppEmptyStateCard(
                          icon: Icons.person_add_alt_1_outlined,
                          title: 'Belum Ada Anggota di Grup Ini',
                          subtitle:
                              'Ketik NOP warga di formulir atas atau unggah dari berkas Excel/CSV untuk mulai menambahkan anggota.',
                        ),
                      )
                    else ...[
                      for (final m in tampil)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: _bisaDiubah
                                ? Checkbox(
                                    value: _terpilih.contains(m.kunci),
                                    onChanged: sibuk
                                        ? null
                                        : (v) => setState(() {
                                            if (v == true) {
                                              _terpilih.add(m.kunci);
                                            } else {
                                              _terpilih.remove(m.kunci);
                                            }
                                          }),
                                  )
                                : null,
                            title: Text(
                              m.nop,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${m.namaWp}\nTahun ${m.tahunPajak} · Jatuh tempo ${m.jatuhTempo}\n'
                              'Pokok ${m.pokok} · Denda ${m.denda} · Total ${m.total}',
                            ),
                            isThreeLine: true,
                          ),
                        ),
                      if (_tampil < members.length) ...[
                        OutlinedButton(
                          onPressed: () => setState(() => _tampil += _pageSize),
                          child: Text(
                            'Muat $_pageSize Data Lagi (${members.length - _tampil} tersisa)',
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: () =>
                              _bukaSemuaLaluKeBawah(members.length),
                          icon: const Icon(Icons.vertical_align_bottom),
                          label: Text(
                            'Buka Semua (${members.length}) & Lihat Total',
                          ),
                        ),
                      ],
                      if (members.isNotEmpty)
                        Card(
                          margin: const EdgeInsets.only(top: 8, bottom: 72),
                          color: theme.colorScheme.secondaryContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Total Keseluruhan (${members.length} NOP)',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                _barisTotal('Pokok', _result!.totalPokok),
                                _barisTotal('Denda', _result!.totalDenda),
                                const Divider(),
                                _barisTotal(
                                  'Total Bayar',
                                  _result!.totalBayar,
                                  tebal: true,
                                ),
                                if (_bisaDiubah) ...[
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    width: double.infinity,
                                    child: FilledButton.icon(
                                      onPressed:
                                          sibuk || _finalkanPerluVerifikasi
                                          ? null
                                          : _finalkan,
                                      icon: const Icon(Icons.lock_outline),
                                      label: const Text(
                                        'Finalkan & Kunci Grup',
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
                if (_aksiBerjalan)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
