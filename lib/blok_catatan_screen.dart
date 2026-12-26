import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'app_security_service.dart';
import 'batch_check_manager.dart';
import 'batch_check_screen.dart';
import 'batch_notification_service.dart';
import 'blok_data_store.dart';
import 'blok_record.dart';
import 'blok_report_exporter.dart';
import 'blok_report_pdf.dart';
import 'calculator/pbb_calculator_models.dart';
import 'check_mode.dart';
import 'dhkp/blok_catatan_controller.dart';
import 'dhkp/blok_catatan_dialogs.dart';
import 'dhkp/blok_catatan_models.dart';
import 'dhkp/blok_catatan_widgets.dart';
import 'dhkp/dhkp_nop_kalkulator_dialog.dart';
import 'dhkp/dhkp_target_pacing_dialog.dart';
import 'dhkp_grafik_view.dart';
import 'dkhp_package_helper.dart';
import 'document_preview_screen.dart';
import 'download_helper.dart';
import 'dusun_data.dart';
import 'feature_tour/feature_tour.dart';
import 'file_importer.dart';
import 'google_drive_picker_dialog.dart';
import 'image_crop_helper.dart';
import 'incoming_file_service.dart';
import 'kolase_foto_screen.dart';
import 'map/dhkp_map_screen.dart';
import 'monitoring/staff_dhkp_sync_dialog.dart';
import 'monitoring/staff_dhkp_sync_service.dart';
import 'nop_helper.dart';
import 'result_screen.dart';
import 'tax_record.dart';
import 'ui/app_design_system.dart';
import 'unity_lerp_widgets.dart';
import 'user_friendly_error.dart';

export 'dhkp/blok_catatan_models.dart';

class BlokCatatanScreen extends StatefulWidget {
  static const String routeName = 'BlokCatatanScreen';
  static bool isCurrentlyOpen = false;
  static VoidCallback? _activeRefreshCallback;

  /// Menyegarkan layar DHKP aktif bila sedang terbuka (mis. setelah sinkronisasi
  /// atau cek massal di latar belakang selesai).
  static void refreshIfOpen() {
    _activeRefreshCallback?.call();
  }

  /// Jika diisi (mis. dari ketukan notifikasi Cek Massal selesai), layar DHKP
  /// akan otomatis membuka rincian hasil [ResultScreen] tepat satu kali.
  final List<TaxRecord>? initialBatchResultRecords;

  /// Jika diisi (mis. dari ketukan notifikasi Sinkronisasi selesai), layar DHKP
  /// akan otomatis menampilkan dialog laporan rincian sinkronisasi tepat satu kali.
  final StaffDhkpSyncOutcome? initialSyncReportOutcome;

  const BlokCatatanScreen({
    super.key,
    this.initialBatchResultRecords,
    this.initialSyncReportOutcome,
  });

  @override
  State<BlokCatatanScreen> createState() => _BlokCatatanScreenState();
}

class _BlokCatatanScreenState extends State<BlokCatatanScreen> {
  final _controller = BlokCatatanController();
  final _searchController = TextEditingController();
  final _verticalScrollController = ScrollController();
  final _horizontalScrollController = ScrollController();

  bool _isPrinting = false;
  bool _initialOverlayHandled = false;

  final _toggleGrafikButtonKey = GlobalKey(debugLabel: 'tour_dhkp_grafik_btn');
  final _targetPacingTourKey = GlobalKey(debugLabel: 'tour_dhkp_target_pacing');
  final _moreMenuButtonKey = GlobalKey(debugLabel: 'tour_dhkp_more_btn');
  final _filterBlokTahunKey = GlobalKey(debugLabel: 'tour_dhkp_filter_bar');
  final _searchFilterSortKey = GlobalKey(debugLabel: 'tour_dhkp_search_bar');
  final _tableAreaKey = GlobalKey(debugLabel: 'tour_dhkp_table_area');
  final _summaryFooterKey = GlobalKey(debugLabel: 'tour_dhkp_summary_footer');

  VoidCallback? _showGrafikTour;
  Future<void> Function()? _printGrafikCallback;

  @override
  void initState() {
    super.initState();
    BlokCatatanScreen.isCurrentlyOpen = true;
    BlokCatatanScreen._activeRefreshCallback = _refreshFromExternalUpdate;
    BatchCheckManager.instance.onDataUpdated = BlokCatatanScreen.refreshIfOpen;
    _controller.addListener(_syncScreenSecurity);
    _load();
  }

  @override
  void dispose() {
    BlokCatatanScreen.isCurrentlyOpen = false;
    if (BlokCatatanScreen._activeRefreshCallback ==
        _refreshFromExternalUpdate) {
      BlokCatatanScreen._activeRefreshCallback = null;
    }
    if (BatchCheckManager.instance.onDataUpdated ==
        BlokCatatanScreen.refreshIfOpen) {
      BatchCheckManager.instance.onDataUpdated = null;
    }
    FeatureTourController.dismissActiveTour();
    AppSecurityService.instance.setScreenSecure(false);
    _controller.removeListener(_syncScreenSecurity);
    _controller.dispose();
    _searchController.dispose();
    _verticalScrollController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  void _syncScreenSecurity() {
    AppSecurityService.instance.setScreenSecure(_controller.shouldSecureScreen);
  }

  void _refreshFromExternalUpdate() {
    if (!mounted) return;
    unawaited(_load());
  }

  void _showSnackBar(
    String message, {
    Color? backgroundColor,
    SnackBarBehavior? behavior,
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        behavior: behavior,
      ),
    );
  }

  void _onHelpPressed() {
    if (_controller.tampilkanGrafik) {
      _showGrafikTour?.call();
    } else {
      showTableTour();
    }
  }

  void showTableTour() {
    if (!mounted || _controller.loading) return;
    FeatureTourController.showTour(
      context: context,
      tourId: 'dhkp_table_view',
      steps: _buildTableTourSteps(),
    );
  }

  List<FeatureTourStep> _buildTableTourSteps() {
    final moreMenuExportLine = Platform.isAndroid
        ? '• Peta Objek Pajak, Cetak PDF, Bagikan/Unduh Excel & CSV, Kolase STTS, dan Kalkulator AJB.'
        : '• Peta Objek Pajak, Cetak PDF, Unduh Excel & CSV, Kolase STTS, dan Kalkulator AJB.';
    final photoColumnLine = isMobilePlatform
        ? '• Kolom Gambar: Memotret atau mengunggah foto STTS.'
        : '• Kolom Gambar: Mengunggah foto STTS dari perangkat.';

    return [
      FeatureTourStep(
        targetKey: _toggleGrafikButtonKey,
        title: 'Beralih ke Visual Grafik DHKP',
        description: 'Buka tampilan grafik DHKP berisi Indikator Capaian, ringkasan grafik tren, perbandingan Dusun/Blok, dan lintas tahun.',
        actionHint: 'Tekan ikon ini kembali untuk beralih ke tabel Data DHKP.',
        icon: Icons.bar_chart_rounded,
      ),
      FeatureTourStep(
        targetKey: _targetPacingTourKey,
        title: 'Target & Laju Penagihan',
        description: 'Pantau target capaian harian/mingguan dan laju penagihan sesuai tanggal jatuh tempo wilayah Anda.',
        icon: Icons.speed_rounded,
      ),
      FeatureTourStep(
        targetKey: _moreMenuButtonKey,
        title: 'Menu Aksi DHKP & Kalkulator',
        description:
            '• Unggah DHKP (.dkhp) atau Laporan (.dat) dari perangkat/Google Drive.\n'
            '• Cek Status Bayar Massal di latar belakang.\n'
            '$moreMenuExportLine',
        icon: Icons.more_vert_rounded,
      ),
      FeatureTourStep(
        targetKey: _filterBlokTahunKey,
        title: 'Filter Dusun, Blok & Tahun Pajak',
        description: 'Pilih Dusun, nomor Blok atau "Semua Blok", serta Tahun Pajak. Filter ini juga berlaku di mode Grafik.',
        icon: Icons.filter_alt_outlined,
      ),
      FeatureTourStep(
        targetKey: _searchFilterSortKey,
        title: 'Cari, Filter Kategori & Urutkan',
        description: 'Cari nama WP, NOP, atau alamat objek; saring kategori bayar, Target Pemda, sembunyikan Rp 0, dan atur urutan data.',
        icon: Icons.manage_search_rounded,
      ),
      FeatureTourStep(
        targetKey: _tableAreaKey,
        title: 'Tabel Wajib Pajak & Aksi Baris',
        description:
            '$photoColumnLine\n'
            '• Kolom Aksi: Lihat rincian, cetak bukti lunas, hitung denda/cicilan, atau cek status.\n'
            '• Kolom Catatan: Simpan keterangan lapangan & tabungan warga.',
        actionHint: 'Geser tabel ke kiri/kanan untuk melihat seluruh kolom.',
        icon: Icons.table_rows_outlined,
      ),
      FeatureTourStep(
        targetKey: _summaryFooterKey,
        title: 'Ringkasan Capaian & Target Pemda',
        description: 'Rekap otomatis jumlah & rupiah Sudah Bayar, Belum Bayar, capaian realisasi, serta Target Pemda (>= Rp 2 Juta).',
        actionHint: 'Ketuk bagian atas kartu untuk melipat atau membukanya.',
        icon: Icons.summarize_outlined,
      ),
    ];
  }

  Future<void> _load() async {
    await _controller.loadInitial();
    if (!mounted) return;

    if (!_initialOverlayHandled) {
      _initialOverlayHandled = true;
      final batchResults = widget.initialBatchResultRecords;
      final syncOutcome = widget.initialSyncReportOutcome;
      if (batchResults != null &&
          batchResults.isNotEmpty &&
          !ResultScreen.isCurrentlyOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || ResultScreen.isCurrentlyOpen) return;
          Navigator.of(context).push(
            MaterialPageRoute(
              settings: const RouteSettings(name: ResultScreen.routeName),
              builder: (_) => ResultScreen(records: batchResults),
            ),
          );
        });
        return;
      }
      if (syncOutcome != null && !isStaffDhkpSyncReportDialogOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || isStaffDhkpSyncReportDialogOpen) return;
          showStaffDhkpSyncReportDialog(context, syncOutcome);
        });
        return;
      }
    }

    if (!_controller.tampilkanGrafik) {
      FeatureTourController.startTourIfNeeded(
        context: context,
        tourId: 'dhkp_table_view',
        steps: _buildTableTourSteps(),
      );
    }
  }

  void _popWithNavigation(BlokRecord record, CheckMode targetMode) {
    Navigator.pop(
      context,
      BlokNavigationRequest(
        blok: record.blok,
        wilayah: record.wilayah,
        tahun: record.tahunBayar,
        targetMode: targetMode,
      ),
    );
  }

  Future<void> _editCatatanDialog(BlokRecord record) async {
    final newCatatan = await showEditCatatanDialog(context, record);
    if (newCatatan == null || !mounted) return;
    await _controller.upsertAndReload(
      record.copyWith(catatan: newCatatan),
      busyMessage: 'Menyimpan catatan petugas...',
      busyIcon: Icons.save_outlined,
    );
    _showSnackBar('Catatan petugas berhasil disimpan.');
  }

  Future<void> _bukaRincianDialog(BlokRecord record) async {
    await showRincianObjekDialog(
      context,
      record: record,
      onCekStatusBayar: () => _popWithNavigation(record, CheckMode.statusBayar),
      onCekTagihan: () => _popWithNavigation(record, CheckMode.tagihan),
      onEditRincian: () => _editRincianDialog(record),
      onToggleBermasalah: _tandaiBermasalahDialog,
    );
  }

  Future<BlokRecord?> _tandaiBermasalahDialog(BlokRecord record) async {
    if (record.isTargetPemda) return null;
    final confirmedBermasalah = await showKonfirmasiBermasalahDialog(
      context,
      record,
    );
    if (confirmedBermasalah == null) return null;

    final newStatus = confirmedBermasalah
        ? 'Bermasalah'
        : (record.hasValidTanggalBayar ? 'Sudah Bayar' : 'Belum Bayar');
    final updatedRecord = record.copyWith(statusBayar: newStatus);
    await _controller.upsertAndReload(updatedRecord);
    _showSnackBar(
      confirmedBermasalah
          ? 'NOP ${record.formattedNop} ditandai sebagai Bermasalah.'
          : 'Tanda Bermasalah pada NOP ${record.formattedNop} telah dihapus.',
      backgroundColor: confirmedBermasalah ? Colors.red.shade700 : null,
    );
    return updatedRecord;
  }

  Future<void> _bukaKalkulatorNop(
    BlokRecord record, {
    int initialTab = 0,
  }) async {
    await showNopKalkulatorDialog(
      context,
      record: record,
      initialTab: initialTab,
      onCekTagihan: () => _popWithNavigation(record, CheckMode.tagihan),
      onRecordUpdated: (updated) async {
        await _controller.upsertAndReload(updated);
      },
    );
  }

  Future<void> _editRincianDialog(BlokRecord record) async {
    final res = await showEditRincianDialog(context, record);
    if (res == null || !mounted) return;
    await _controller.upsertAndReload(
      record.copyWith(
        namaWajibPajak: res.namaWajibPajak,
        alamatObjek: res.alamatObjek,
        alamatWp: res.alamatWp,
      ),
      busyMessage: 'Menyimpan perubahan nama & alamat...',
      busyIcon: Icons.save_outlined,
    );
    _showSnackBar('Nama & alamat berhasil diperbarui.');
  }

  Future<void> _cekStatusBayarMassal() async {
    if (BatchCheckManager.instance.isActiveSession) {
      BatchNotificationService.instance.openActiveBatchCheck();
      return;
    }

    final availableBloks = _controller.resolveAvailableBloksForBatchCheck();
    if (availableBloks.isEmpty) {
      _showSnackBar(
        'Tidak ada data blok yang tersedia untuk wilayah ini.',
        backgroundColor: Colors.orange,
      );
      return;
    }

    final rawRecords = await BlokDataStore.instance.loadAll();
    final selectedTahun = _controller.selectedTahun;
    final allRecords = rawRecords
        .where((r) => r.tahunBayar.isEmpty || r.tahunBayar == selectedTahun)
        .toList();
    final Map<String, List<BlokRecord>> recordsByBlok = {};
    for (final r in allRecords) {
      final b = nopBlok(r.nop);
      if (b.isNotEmpty) {
        recordsByBlok.putIfAbsent(b, () => []).add(r);
      }
    }

    if (!mounted) return;

    final isKedusunanScope =
        DusunData.instance.isDusunLocked || _controller.selectedWilayah != null;
    final downloadSttsOption = ValueNotifier<bool>(false);
    final selectedScopeTitle = ValueNotifier<String?>(null);
    List<BlokRecord>? selectedRecords;
    late final bool downloadStts;
    late final String? scopeTitle;
    try {
      selectedRecords = await showPilihBlokCekMassalDialog(
        context,
        availableBloks: availableBloks,
        recordsByBlok: recordsByBlok,
        selectedWilayah: _controller.selectedWilayah,
        allowAllBlocks: isKedusunanScope,
        downloadSttsOption: downloadSttsOption,
        selectedScopeTitleOut: selectedScopeTitle,
      );
      downloadStts = downloadSttsOption.value;
      scopeTitle = selectedScopeTitle.value;
    } finally {
      downloadSttsOption.dispose();
      selectedScopeTitle.dispose();
    }

    if (selectedRecords == null || selectedRecords.isEmpty || !mounted) return;

    final selectedBloksSet = selectedRecords
        .map((r) => nopBlok(r.nop))
        .where((b) => b.isNotEmpty)
        .toSet();
    final isMultiBlok = selectedBloksSet.length > 1;

    Directory? targetSttsDir;
    String? cleanBlok;
    if (!isMultiBlok) {
      final blokStr = nopBlok(selectedRecords.first.nop);
      cleanBlok = blokStr.replaceAll(RegExp(r'[^0-9]'), '');
    }
    if (downloadStts) {
      targetSttsDir = await _prepareSttsTargetDirectory(
        isMultiBlok: isMultiBlok,
        scopeTitle: scopeTitle,
        cleanBlok: cleanBlok,
        firstRecordNop: selectedRecords.first.nop,
      );
      if (targetSttsDir == null) return;
    }

    // Status awal dikosongkan ('') agar sebelum diperiksa ke server, baris
    // menampilkan ikon "Belum Dicek" (antrean), bukan Sudah/Belum Bayar lama.
    final taxRecords = selectedRecords
        .map(
          (r) => TaxRecord(
            nop: r.nop,
            namaWajibPajak: r.namaWajibPajak,
            status: '',
            tanggalBayar: null,
            jumlahPbb: r.jumlahPbb,
          ),
        )
        .toList();

    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: BatchCheckScreen.routeName),
        builder: (_) => BatchCheckScreen(
          records: taxRecords,
          tahun: selectedTahun,
          downloadStts: downloadStts,
          sttsTargetDirectory: targetSttsDir,
          sttsBlokNumber: cleanBlok,
          scopeTitle: scopeTitle,
        ),
      ),
    );

    if (!mounted) return;
    if (BatchCheckManager.instance.isActiveSession) {
      _showSnackBar(
        'Pengecekan massal tetap berjalan di latar belakang. Ketuk gelembung atau notifikasi untuk membuka kembali.',
        backgroundColor: const Color(0xFF1565C0),
      );
      return;
    }

    await _controller.loadRecords(
      setBusy: true,
      busyMessage: 'Memperbarui status bayar dari hasil pengecekan...',
      busyIcon: Icons.fact_check_outlined,
    );
    _showSnackBar(
      'Pengecekan selesai. Data DHKP telah otomatis diperbarui.',
      backgroundColor: Colors.teal,
    );
  }

  Future<Directory?> _prepareSttsTargetDirectory({
    required bool isMultiBlok,
    required String? scopeTitle,
    required String? cleanBlok,
    required String firstRecordNop,
  }) async {
    final pickedPath = await FilePicker.getDirectoryPath(
      dialogTitle: 'Pilih Folder Penyimpanan Berkas STTS',
    );
    if (pickedPath == null) {
      _showSnackBar(
        'Pengecekan massal dibatalkan karena folder penyimpanan STTS tidak dipilih.',
      );
      return null;
    }

    final now = DateTime.now();
    const namaHariList = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    final namaHari = namaHariList[now.weekday - 1];
    final tgl = now.day.toString().padLeft(2, '0');
    final bln = now.month.toString().padLeft(2, '0');
    final thn = now.year.toString();

    final String folderLabel;
    if (isMultiBlok) {
      final safeScope = (scopeTitle ?? 'Seluruh_Blok')
          .replaceAll(RegExp(r'[^a-zA-Z0-9_\- ]+'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      folderLabel = safeScope.isNotEmpty ? safeScope : 'Seluruh Blok';
    } else {
      final blokFormatted = (cleanBlok != null && cleanBlok.isNotEmpty)
          ? cleanBlok.padLeft(3, '0')
          : nopBlok(firstRecordNop);
      folderLabel = 'Blok $blokFormatted';
    }

    final folderName = 'STTS $folderLabel - $namaHari, $tgl-$bln-$thn';
    final targetDir = Directory('$pickedPath/$folderName');
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }
    return targetDir;
  }

  Future<void> _buatLaporanDatDialog() async {
    final targetRecords = await BlokDataStore.instance.loadAll();
    if (targetRecords.isEmpty) {
      _showSnackBar(
        'Belum ada data DHKP untuk dilaporkan.',
        backgroundColor: Colors.amber,
      );
      return;
    }

    if (!mounted) return;
    final konfirmasi = await showBuatLaporanDatDialog(
      context,
      targetRecords.length,
    );
    if (!konfirmasi || !mounted) return;

    _controller.setBusy(
      true,
      message:
          'Menyusun & mengemas berkas laporan .dat (${targetRecords.length} data)...',
      icon: Icons.download_rounded,
    );

    try {
      final now = DateTime.now();
      String pad(int n) => n.toString().padLeft(2, '0');
      final dateStr =
          '${now.year}${pad(now.month)}${pad(now.day)}_${pad(now.hour)}${pad(now.minute)}${pad(now.second)}';
      final fileName = 'Laporan_PBB_SemuaData_$dateStr.dat';
      final tempPath = '${Directory.systemTemp.path}/$fileName';

      await DhkpPackageHelper.packDkhp(
        outputPath: tempPath,
        records: targetRecords,
        baseRecords: targetRecords,
        deltaOnly: false,
        includePhotos: true,
      );

      final bytes = await File(tempPath).readAsBytes();
      final location = await DownloadHelper.saveBytes(bytes, fileName);
      try {
        final tmp = File(tempPath);
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}

      if (location != null) {
        _showSnackBar(
          'Laporan .dat tersimpan: ${friendlyFileName(location)} (${targetRecords.length} objek PBB)',
          backgroundColor: Colors.teal,
        );
      }
    } catch (e) {
      _showSnackBar(
        'Gagal membuat berkas laporan: ${friendlyErrorMessage(e)}',
        backgroundColor: Colors.red,
      );
    } finally {
      _controller.setBusy(false);
    }
  }

  Future<void> _uploadDataDialog() async {
    final action = await showUploadDataSourceDialog(context);
    if (action == null || !mounted) return;

    final isGoogleDrive = action == 'google_drive';
    try {
      final String? path;
      if (isGoogleDrive) {
        path = await showGoogleDrivePickerDialog(context);
      } else {
        final files = await FilePicker.pickFiles(type: FileType.any);
        if (files.isEmpty || files.first.path == null) return;
        if (!GoogleDriveService.isSupportedDkhpFileName(files.first.name)) {
          _showSnackBar(
            'Format berkas belum didukung. Silakan pilih berkas data DHKP, Excel, atau Laporan (.dat).',
          );
          return;
        }
        path = files.first.path;
      }

      if (path == null || !mounted) return;
      await _importDkhpFromPath(
        path,
        sourceLabel: isGoogleDrive ? 'Google Drive' : 'berkas lokal',
      );
    } on DhkpBackupValidationException catch (e) {
      _showSnackBar(e.message, backgroundColor: Colors.red);
    } catch (e) {
      final isMismatch = e.toString().contains('Data tidak sesuai');
      final errorPrefix = isGoogleDrive
          ? 'Gagal membaca berkas Google Drive'
          : 'Gagal membaca berkas';
      _showSnackBar(
        isMismatch
            ? 'Data tidak sesuai'
            : '$errorPrefix: ${friendlyErrorMessage(e)}',
        backgroundColor: Colors.red,
      );
    }
  }

  Future<void> _importDkhpFromPath(
    String path, {
    required String sourceLabel,
    String? password,
  }) async {
    _controller.setBusy(
      true,
      message: 'Mengekstrak & memuat berkas DHKP ($sourceLabel)...',
      icon: Icons.upload_file_rounded,
    );
    try {
      if (DhkpPackageHelper.isDkhpArchivePath(path)) {
        final plan = await DhkpPackageHelper.inspectInstallPlan(
          path,
          password: password,
        );
        if (plan.willOverwriteSameYear) {
          _controller.setBusy(false);
          if (!mounted) return;
          final fileName = path.split(RegExp(r'[\\/]')).last;
          final ok = await confirmDhkpInstallPlanIfNeeded(
            context,
            plan,
            fileName: fileName,
          );
          if (!ok || !mounted) return;
          _controller.setBusy(
            true,
            message: 'Memasang & menimpa data DHKP ($sourceLabel)...',
            icon: Icons.upload_file_rounded,
          );
        }
        final newRecords = await DhkpPackageHelper.unpackDkhp(
          path,
          password: password,
        );
        await _load();
        final isDat = path.toLowerCase().endsWith('.dat');
        _showSnackBar(
          buildDhkpInstallSuccessMessage(
            plan: plan,
            recordCount: newRecords.length,
            isDat: isDat,
            sourceLabel: sourceLabel,
          ),
        );
        return;
      }

      final importedBlokRecords = await FileImporter.importBlokRecordsFrom(
        path,
      );
      if (importedBlokRecords.isNotEmpty) {
        await BlokDataStore.instance.upsertAll(importedBlokRecords);
        await _load();
        _showSnackBar(
          '${importedBlokRecords.length} data DHKP lengkap berhasil diimpor ($sourceLabel).',
        );
        return;
      }

      final taxRecords = await FileImporter.importFrom(path);
      if (taxRecords.isEmpty) {
        _showSnackBar('Tidak ditemukan NOP yang valid di file ini.');
        return;
      }

      final nowYear = '${DateTime.now().year}';
      final newRecords = taxRecords.map(
        (t) => BlokRecord(
          nop: t.nop,
          namaWajibPajak:
              t.namaWajibPajak ?? 'WP ${nopBlok(t.nop)}/${nopWilayah(t.nop)}',
          tahunBayar: nowYear,
          tanggalBayar: t.isPaid
              ? ((t.tanggalBayar != null && t.tanggalBayar!.trim().isNotEmpty)
                    ? t.tanggalBayar!.trim()
                    : DateTime.now().toIso8601String().substring(0, 10))
              : '',
          jumlahPbb: cleanNominalRupiah(t.jumlahPbb ?? ''),
          statusBayar: t.isPaid ? 'Sudah Bayar' : 'Belum Bayar',
        ),
      );
      await BlokDataStore.instance.upsertAll(newRecords);
      await _load();
      _showSnackBar(
        '${newRecords.length} data DHKP berhasil diunggah ($sourceLabel).',
      );
    } on DkhpPasswordException {
      _controller.setBusy(false);
      if (!mounted) return;
      final enteredPassword = await IncomingFileService.promptBackupPassword(
        context,
      );
      if (enteredPassword != null && enteredPassword.isNotEmpty && mounted) {
        await _importDkhpFromPath(
          path,
          sourceLabel: sourceLabel,
          password: enteredPassword,
        );
      }
    } on DhkpBackupValidationException catch (e) {
      _showSnackBar(e.message, backgroundColor: Colors.red);
    } catch (e) {
      final isMismatch = e.toString().contains('Data tidak sesuai');
      _showSnackBar(
        isMismatch
            ? 'Data tidak sesuai'
            : 'Gagal memuat berkas: ${friendlyErrorMessage(e)}',
        backgroundColor: Colors.red,
      );
    } finally {
      _controller.setBusy(false);
    }
  }

  Future<void> _bukaWhatsAppPreview(BlokRecord record) async {
    final photoFile = await DhkpPackageHelper.findPhotoForNop(
      record.nop,
      customFileName: record.namaFoto,
    );
    if (!mounted) return;

    await showWhatsAppPhotoPreviewDialog(
      context,
      record: record,
      initialPhotoFile: photoFile,
      onDeletePhoto: () => _hapusFoto(record),
      onPickAndSavePhoto: () => _pilihDanSimpanFoto(record),
    );
  }

  Future<Uint8List?> _pickImageBytesFromFilePicker() async {
    final res = await FilePicker.pickFiles(type: FileType.image);
    if (res.isEmpty || res.first.path == null) return null;
    return File(res.first.path!).readAsBytes();
  }

  Future<File?> _pilihDanSimpanFoto(BlokRecord record) async {
    final String? method;
    if (!isMobilePlatform) {
      method = 'file';
    } else {
      method = await showModalBottomSheet<String>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Pilih Sumber Foto',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt, color: Colors.blue),
                title: const Text('Ambil dari Kamera'),
                onTap: () => Navigator.pop(ctx, 'camera'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library, color: Colors.teal),
                title: const Text('Pilih dari Galeri'),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.folder_open, color: Colors.amber),
                title: const Text('Pilih dari Penyimpanan Perangkat'),
                onTap: () => Navigator.pop(ctx, 'file'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    }

    if (method == null) return null;

    Uint8List? imageBytes;
    try {
      if (method == 'camera' || method == 'gallery') {
        try {
          final picker = ImagePicker();
          final source = method == 'camera'
              ? ImageSource.camera
              : ImageSource.gallery;
          final picked = await picker.pickImage(
            source: source,
            maxWidth: 1920,
            maxHeight: 1920,
            imageQuality: 88,
          );
          if (picked != null) {
            imageBytes = await picked.readAsBytes();
          }
        } catch (_) {
          imageBytes = await _pickImageBytesFromFilePicker();
        }
      } else if (method == 'file') {
        imageBytes = await _pickImageBytesFromFilePicker();
      }
    } catch (e) {
      _showSnackBar('Gagal memilih gambar: ${friendlyErrorMessage(e)}');
      return null;
    }

    if (imageBytes == null) return null;

    _controller.setBusy(
      true,
      message: 'Memotong & menyimpan gambar dokumentasi...',
      icon: Icons.crop_square_rounded,
    );

    try {
      final squareBytes = ImageCropHelper.cropToSquare(imageBytes);
      final photosDir = await DhkpPackageHelper.photosDirectory();
      final cleanNop = record.nop.replaceAll(RegExp(r'[^0-9]'), '');
      final fileName = '$cleanNop.jpg';
      final targetFile = File('${photosDir.path}/$fileName');
      await targetFile.writeAsBytes(squareBytes);
      await FileImage(targetFile).evict();

      await _controller.upsertAndReload(
        record.copyWith(namaFoto: fileName),
        refreshPhotos: true,
      );
      _showSnackBar(
        'Foto berhasil disimpan.',
        behavior: SnackBarBehavior.floating,
      );
      return targetFile;
    } finally {
      _controller.setBusy(false);
    }
  }

  Future<void> _hapusFoto(BlokRecord record) async {
    _controller.setBusy(
      true,
      message: 'Menghapus gambar dokumentasi...',
      icon: Icons.delete_outline_rounded,
    );
    try {
      final photo = await DhkpPackageHelper.findPhotoForNop(
        record.nop,
        customFileName: record.namaFoto,
      );
      if (photo != null && await photo.exists()) {
        await FileImage(photo).evict();
        try {
          await photo.delete();
        } catch (_) {}
      }
      await _controller.upsertAndReload(
        record.copyWith(namaFoto: ''),
        refreshPhotos: true,
      );
      _showSnackBar('Foto telah dihapus.', behavior: SnackBarBehavior.floating);
    } finally {
      _controller.setBusy(false);
    }
  }

  Future<OpsiEksporResult?> _pilihOpsiEkspor({
    required String title,
    required String actionButtonLabel,
    required IconData actionIcon,
    bool fixedPdf = false,
  }) {
    return showPilihOpsiEksporDialog(
      context,
      bloks: _controller.bloks,
      selectedBlok: _controller.selectedBlok,
      title: title,
      actionButtonLabel: actionButtonLabel,
      actionIcon: actionIcon,
      fixedPdf: fixedPdf,
      initialSertakanNihil: !_controller.sembunyikanNihil,
    );
  }

  /// Alur tunggal ekspor laporan DHKP (Unduh / Bagikan) berbasis
  /// strategi pengiriman polimorfik [DhkpReportDeliveryStrategy].
  Future<void> _executeReportExport(DhkpReportDeliveryStrategy strategy) async {
    final opsi = await _pilihOpsiEkspor(
      title: strategy.dialogTitle,
      actionButtonLabel: strategy.actionButtonLabel,
      actionIcon: strategy.actionIcon,
    );
    if (opsi == null || !mounted) return;

    _controller.setBusy(
      true,
      message: strategy.buildBusyMessage(opsi.format),
      icon: strategy.actionIcon,
    );
    try {
      final records = await _controller.loadScopedRecordsForExport(
        blokOverride: opsi.blok,
        excludeNihilOverride: !opsi.sertakanNihil,
      );
      if (records.isEmpty) {
        _showSnackBar(strategy.emptyDataMessage);
        return;
      }

      final blokTitle = opsi.blok == semuaBlokValue
          ? 'Semua Blok'
          : 'Blok ${opsi.blok}';
      final bytes = await BlokReportExporter.build(
        opsi.format,
        records,
        tahun: _controller.selectedTahun,
        blokTitle: blokTitle,
        kategoriFilter: _controller.kategoriFilter,
        onProgress: (current, total) async {
          _controller.setBusyMessage(
            'Menyusun halaman $current dari $total...',
          );
        },
      );
      final prefix = opsi.blok == semuaBlokValue
          ? 'laporan_data_blok'
          : 'laporan_blok_${opsi.blok.toLowerCase().replaceAll(' ', '_')}';
      final fileName = BlokReportExporter.fileName(
        opsi.format,
        tahun: _controller.selectedTahun,
        prefix: prefix,
        kategoriFilter: _controller.kategoriFilter,
      );

      final deliveryMessage = await strategy.deliver(bytes, fileName);
      if (deliveryMessage != null) {
        _showSnackBar(deliveryMessage);
      }
    } catch (e) {
      _showSnackBar('${strategy.errorPrefix}: ${friendlyErrorMessage(e)}');
    } finally {
      _controller.setBusy(false);
    }
  }

  Future<void> _cetakDariMenu() async {
    if (_controller.tampilkanGrafik && _printGrafikCallback != null) {
      final pilihan = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Pilih Jenis Cetakan'),
          content: const Text(
            'Anda sedang membuka tampilan Grafik DHKP. Ingin mencetak grafik aktif atau laporan tabel DHKP?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(ctx, 'grafik'),
              icon: const Icon(Icons.bar_chart_rounded, size: 18),
              label: const Text('Cetak Grafik'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, 'laporan'),
              icon: const Icon(Icons.table_chart_outlined, size: 18),
              label: const Text('Cetak Laporan'),
            ),
          ],
        ),
      );
      if (!mounted || pilihan == null) return;
      if (pilihan == 'grafik') {
        await _printGrafikCallback?.call();
        return;
      }
    }
    await _cetakLaporan();
  }

  Future<void> _tampilkanPeringatanDataKosongCetak(String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange.shade800),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Peringatan: Data Kosong',
                style: TextStyle(fontSize: 18),
              ),
            ),
          ],
        ),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  Future<void> _cetakPdfDenganBatal({
    required Future<List<BlokRecord>> Function() loadRecords,
    required String blokTitle,
    required String emptyMessage,
    required String initialMessage,
  }) async {
    if (_isPrinting) return;
    _isPrinting = true;
    final cancelToken = BlokPrintCancelToken();
    var emptyRecords = false;
    try {
      final bytes = await runCancellableDhkpPrint<Uint8List>(
        context: context,
        cancelToken: cancelToken,
        title: 'Menyiapkan Cetakan DHKP',
        initialMessage: initialMessage,
        subtitle: 'Data DHKP berukuran besar memerlukan waktu. Tekan Batal Cetak jika ingin membatalkan proses cetak.',
        task: (reportProgress) async {
          final records = await loadRecords();
          if (cancelToken.isCancelled) {
            throw const BlokPrintCancelledException();
          }
          if (records.isEmpty) {
            emptyRecords = true;
            throw const BlokPrintCancelledException();
          }
          return BlokReportExporter.build(
            BlokExportFormat.pdf,
            records,
            tahun: _controller.selectedTahun,
            blokTitle: blokTitle,
            kategoriFilter: _controller.kategoriFilter,
            cancelToken: cancelToken,
            onProgress: (current, total) async {
              reportProgress(current, total);
            },
          );
        },
      );
      if (!mounted) return;
      if (emptyRecords) {
        await _tampilkanPeringatanDataKosongCetak(emptyMessage);
        return;
      }
      if (bytes == null || cancelToken.isCancelled) {
        _showSnackBar('Proses cetak DHKP dibatalkan.');
        return;
      }
      final fileName =
          '${buildReportJudul(blokTitle: blokTitle, kategoriFilter: _controller.kategoriFilter, tahun: _controller.selectedTahun)}.pdf';
      await DocumentPreviewScreen.printOrPreview(
        context,
        pdfBytes: bytes,
        fileName: fileName,
      );
    } catch (e) {
      _showSnackBar('Gagal menyiapkan cetakan: ${friendlyErrorMessage(e)}');
    } finally {
      _isPrinting = false;
    }
  }

  Future<void> _cetakLaporan() async {
    if (!_controller.tampilkanGrafik && _controller.records.isEmpty) {
      await _tampilkanPeringatanDataKosongCetak(
        'Tidak ada data DHKP pada filter yang dipilih untuk dicetak.',
      );
      return;
    }
    final opsi = await _pilihOpsiEkspor(
      title: 'Cetak Laporan DHKP',
      actionButtonLabel: DocumentPreviewScreen.isDesktop
          ? 'Cetak Langsung'
          : 'Buka Cetakan',
      actionIcon: Icons.print_rounded,
      fixedPdf: true,
    );
    if (opsi == null || !mounted) return;

    final blokTitle = opsi.blok == semuaBlokValue
        ? 'Semua Blok'
        : 'Blok ${opsi.blok}';
    await _cetakPdfDenganBatal(
      loadRecords: () => _controller.loadScopedRecordsForExport(
        blokOverride: opsi.blok,
        excludeNihilOverride: !opsi.sertakanNihil,
      ),
      blokTitle: blokTitle,
      emptyMessage:
          'Tidak ada data DHKP pada filter yang dipilih untuk dicetak.',
      initialMessage: 'Menyiapkan dokumen cetak PDF...',
    );
  }

  /// Pintasan Cetak Cepat (`Ctrl + P`):
  /// - Jika sedang di tab Grafik: mencetak grafik/diagram aktif.
  /// - Jika sedang di tampilan Tabel DHKP: mencetak data aktif yang sedang disaring.
  Future<void> _cetakLangsungShortcut() async {
    if (_controller.loading || _controller.busy) return;
    if (_controller.tampilkanGrafik) {
      await _printGrafikCallback?.call();
      return;
    }

    if (_controller.records.isEmpty) {
      await _tampilkanPeringatanDataKosongCetak(
        'Tidak ada data DHKP pada filter yang dipilih untuk dicetak.',
      );
      return;
    }

    final blokTitle = _controller.resolveScopeTitle();
    final targetRecords = List<BlokRecord>.from(_controller.records);
    await _cetakPdfDenganBatal(
      loadRecords: () async => targetRecords,
      blokTitle: blokTitle,
      emptyMessage:
          'Tidak ada data DHKP pada filter yang dipilih untuk dicetak.',
      initialMessage: 'Menyiapkan cetakan sesuai filter tampilan saat ini...',
    );
  }

  void _bukaKolaseFoto() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KolaseFotoScreen(
          initialBlok: _controller.selectedBlok,
          bloks: _controller.bloks,
        ),
      ),
    );
  }

  void _bukaPeta() {
    final selectedBlok = _controller.selectedBlok;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DhkpMapScreen(
          initialRecords: _controller.records,
          initialDusun: _controller.selectedWilayah,
          initialBlok: (selectedBlok != null && selectedBlok != 'Semua')
              ? selectedBlok
              : null,
        ),
      ),
    );
  }

  void _bukaTargetPacingDialog() {
    final metrics = _controller.summaryMetrics;
    showTargetPacingDialog(
      context,
      totalKetetapan: metrics.totalNominal,
      realisasi: metrics.sudahBayarNominal,
      totalNop: metrics.totalCount,
      wilayahTitle: _controller.resolveScopeTitle(
        allDesaLabel: 'Semua Wilayah (Desa)',
      ),
    );
  }

  void _handleToggleGrafikMode() {
    FeatureTourController.dismissActiveTour();
    _controller.toggleGrafikMode();
    if (!_controller.tampilkanGrafik) {
      FeatureTourController.startTourIfNeeded(
        context: context,
        tourId: 'dhkp_table_view',
        steps: _buildTableTourSteps(),
      );
    }
  }

  void _handleMoreMenuSelection(String action) {
    switch (action) {
      case 'unggah_dhkp':
        _uploadDataDialog();
      case 'buat_laporan_dat':
        _buatLaporanDatDialog();
      case 'peta_dhkp':
        _bukaPeta();
      case 'cetak':
        _cetakDariMenu();
      case 'bagikan':
        _executeReportExport(const ShareDhkpReportStrategy());
      case 'unduh':
        _executeReportExport(const DownloadDhkpReportStrategy());
      case 'kolase':
        _bukaKolaseFoto();
      case 'cek_massal':
        _cekStatusBayarMassal();
      case 'kalkulator_ajb':
        showStandaloneAjbDialog(context);
    }
  }

  PreferredSizeWidget _buildAppBar() {
    final isGrafik = _controller.tampilkanGrafik;
    return AppBar(
      titleSpacing: 4,
      title: const Text('Data DHKP'),
      actions: [
        IconButton(
          key: _toggleGrafikButtonKey,
          visualDensity: VisualDensity.compact,
          onPressed: _handleToggleGrafikMode,
          icon: Icon(
            isGrafik ? Icons.receipt_long_rounded : Icons.bar_chart_rounded,
          ),
          tooltip: isGrafik
              ? 'Beralih ke Tabel Data DHKP'
              : 'Beralih ke Visual Grafik',
        ),
        KeyedSubtree(
          key: _targetPacingTourKey,
          child: IconButton(
            key: const ValueKey('dhkp_target_pacing_btn'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.speed_rounded),
            tooltip: 'Target & Laju Penagihan',
            onPressed: _bukaTargetPacingDialog,
          ),
        ),
        FeatureTourHelpButton(onPressed: _onHelpPressed),
        PopupMenuButton<String>(
          key: _moreMenuButtonKey,
          icon: const Icon(Icons.more_vert_rounded),
          tooltip: 'Menu & Aksi Lainnya',
          onSelected: _handleMoreMenuSelection,
          itemBuilder: (_) => _buildMoreMenuItems(),
        ),
      ],
    );
  }

  PopupMenuItem<String> _buildMoreMenuItem(
    String value,
    IconData icon,
    String title,
  ) {
    return PopupMenuItem<String>(
      value: value,
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        contentPadding: EdgeInsets.zero,
        dense: true,
      ),
    );
  }

  List<PopupMenuEntry<String>> _buildMoreMenuItems() {
    return [
      _buildMoreMenuItem(
        'unggah_dhkp',
        Icons.upload_file_outlined,
        'Unggah Berkas DHKP / Laporan (.dat)',
      ),
      if (_controller.bloks.isNotEmpty) ...[
        _buildMoreMenuItem(
          'buat_laporan_dat',
          Icons.download_rounded,
          'Buat Paket Laporan (.dat)',
        ),
        const PopupMenuItem(
          value: 'peta_dhkp',
          child: ListTile(
            leading: Icon(Icons.explore_outlined),
            title: Text.rich(
              TextSpan(
                text: 'Peta Objek Pajak ',
                children: [
                  TextSpan(
                    text: '(Eksperimental)',
                    style: TextStyle(
                      fontSize: 10,
                      color: Color(0xFFE67E22),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
        const PopupMenuDivider(),
        _buildMoreMenuItem('cetak', Icons.print_outlined, 'Cetak Laporan'),
        if (Platform.isAndroid)
          _buildMoreMenuItem(
            'bagikan',
            Icons.share_outlined,
            'Bagikan Laporan',
          ),
        _buildMoreMenuItem(
          'unduh',
          Icons.download_outlined,
          'Unduh Berkas (PDF/Excel/CSV)',
        ),
        const PopupMenuDivider(),
        _buildMoreMenuItem(
          'kolase',
          Icons.auto_awesome_mosaic_outlined,
          'Kolase Gambar Dokumentasi',
        ),
        _buildMoreMenuItem(
          'cek_massal',
          Icons.fact_check_outlined,
          'Cek Status Bayar Massal',
        ),
        _buildMoreMenuItem(
          'kalkulator_ajb',
          Icons.calculate_outlined,
          'Kalkulator AJB & Simulasi NJOP',
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyP, control: true):
            _cetakLangsungShortcut,
        const SingleActivator(LogicalKeyboardKey.keyP, meta: true):
            _cetakLangsungShortcut,
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            return Scaffold(
              appBar: _buildAppBar(),
              body: SafeArea(
                child: AnimatedSwitcher(
                  duration: AppMotion.resolve(context, AppMotion.complex),
                  switchInCurve: AppMotion.enterCurve,
                  switchOutCurve: AppMotion.exitCurve,
                  child: _buildBodyContent(),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBodyContent() {
    if (_controller.isInitialLoadingView) {
      return BlokCatatanLoadingView(
        key: const ValueKey('loading-view'),
        title: _controller.loading
            ? 'Memuat Data DHKP & Status Bayar'
            : _controller.busyMessage,
      );
    }

    if (_controller.isEmptyState) {
      return Center(
        key: const ValueKey('empty-view'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: AppEmptyStateCard(
              icon: Icons.folder_open_rounded,
              title: 'Belum Ada Data DHKP',
              subtitle:
                  'Belum ada data DHKP. Tekan tombol di bawah atau menu tiga titik (⋮) di kanan atas lalu pilih Unggah Berkas DHKP '
                  'untuk memuat berkas daftar pajak.',
              actionLabel: 'Unggah Berkas DHKP',
              actionIcon: Icons.upload_file_outlined,
              onAction: _uploadDataDialog,
            ),
          ),
        ),
      );
    }

    return Padding(
      key: const ValueKey('content-view'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _BlokCatatanFilterBar(
            controller: _controller,
            searchController: _searchController,
            filterBlokTahunKey: _filterBlokTahunKey,
            searchFilterSortKey: _searchFilterSortKey,
          ),
          SmoothActivityBanner(
            isActive: _controller.busy,
            message: _controller.busyMessage,
            icon: _controller.busyIcon,
            margin: const EdgeInsets.symmetric(vertical: 6),
          ),
          if (!_controller.busy) const SizedBox(height: 8),
          Expanded(
            child: _controller.tampilkanGrafik
                ? DhkpGrafikView(
                    key: ValueKey(
                      'dhkp_grafik_${_controller.selectedBlok}_${_controller.selectedWilayah}_${_controller.selectedTahun}',
                    ),
                    records: _controller.effectiveGrafikRecords,
                    selectedBlok: _controller.selectedBlok,
                    selectedWilayah: _controller.selectedWilayah,
                    selectedTahun: _controller.selectedTahun,
                    onTahunChanged: _controller.selectTahun,
                    onRegisterShowTour: (fn) => _showGrafikTour = fn,
                    onRegisterPrintShortcut: (fn) => _printGrafikCallback = fn,
                  )
                : _BlokCatatanDataTable(
                    tableAreaKey: _tableAreaKey,
                    pageSlice: _controller.currentPageSlice,
                    verticalScrollController: _verticalScrollController,
                    horizontalScrollController: _horizontalScrollController,
                    resolvePhotoSync: _controller.findCachedPhotoSync,
                    onPhotoTap: _bukaWhatsAppPreview,
                    onRincianTap: _bukaRincianDialog,
                    onCetakBuktiTap: (r) =>
                        _popWithNavigation(r, CheckMode.statusBayar),
                    onStatusBayarTap: (r) =>
                        _popWithNavigation(r, CheckMode.statusBayar),
                    onKalkulatorTap: (r) => _bukaKalkulatorNop(r),
                    onEditCatatanTap: _editCatatanDialog,
                    onCelenganTap: (r) => _bukaKalkulatorNop(r, initialTab: 1),
                    onPageChanged: _controller.setPage,
                    onRowsPerPageChanged: _controller.setRowsPerPage,
                  ),
          ),
          if (!_controller.tampilkanGrafik)
            DhkpSummaryFooterCard(
              key: _summaryFooterKey,
              metrics: _controller.summaryMetrics,
            ),
        ],
      ),
    );
  }
}

// ============================================================================
// SUB-WIDGET TERENKAPSULASI: BAR FILTER WILAYAH, BLOK, TAHUN, CARI & URUT
// ============================================================================

class _BlokCatatanFilterBar extends StatelessWidget {
  final BlokCatatanController controller;
  final TextEditingController searchController;
  final GlobalKey filterBlokTahunKey;
  final GlobalKey searchFilterSortKey;

  const _BlokCatatanFilterBar({
    required this.controller,
    required this.searchController,
    required this.filterBlokTahunKey,
    required this.searchFilterSortKey,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (DusunData.instance.isDusunLocked) ...[
          DhkpDialogInfoBanner(
            icon: Icons.lock_outline_rounded,
            iconSize: 18,
            iconColor: isDark ? Colors.blue.shade200 : Colors.blue.shade700,
            backgroundColor: isDark
                ? Colors.blueGrey.shade900
                : Colors.blue.shade50,
            borderColor: isDark
                ? Colors.blueGrey.shade700
                : Colors.blue.shade200,
            textColor: isDark ? Colors.blue.shade200 : Colors.blue.shade800,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            message:
                'Pembatas Wilayah: Dusun ${controller.selectedWilayah} (${controller.bloks.length} blok)',
          ),
          const SizedBox(height: 8),
        ] else if (controller.isOperator || dusunList.length > 1) ...[
          DropdownButtonFormField<int?>(
            initialValue: controller.selectedWilayah,
            decoration: const InputDecoration(
              labelText: 'Wilayah (Dusun)',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem<int?>(
                value: null,
                child: Text('Semua Wilayah (Desa)'),
              ),
              for (final dusun in dusunList)
                DropdownMenuItem<int?>(
                  value: dusun.number,
                  child: Text('${dusun.label} (${dusun.bloks.length} blok)'),
                ),
            ],
            onChanged: controller.selectWilayah,
          ),
          const SizedBox(height: 8),
        ],
        Row(
          key: filterBlokTahunKey,
          children: [
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<String>(
                key: ValueKey('blok-dropdown-${controller.selectedWilayah}'),
                initialValue: controller.selectedBlok,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Blok',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem(
                    value: semuaBlokValue,
                    child: Text('Semua Blok', overflow: TextOverflow.ellipsis),
                  ),
                  for (final b in controller.bloks)
                    DropdownMenuItem(
                      value: b,
                      child: Text(
                        'Blok ${int.tryParse(b) ?? b}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: controller.selectBlok,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: controller.selectedTahun,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Tahun',
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                items: [
                  for (final y in availableDhkpYears())
                    DropdownMenuItem(value: '$y', child: Text('$y')),
                ],
                onChanged: (v) {
                  if (v != null) controller.selectTahun(v);
                },
              ),
            ),
          ],
        ),
        if (!controller.tampilkanGrafik) ...[
          const SizedBox(height: 8),
          Row(
            key: searchFilterSortKey,
            children: [
              Expanded(
                child: TextField(
                  controller: searchController,
                  decoration: InputDecoration(
                    hintText: 'Cari Nama WP, NOP, atau Alamat Objek...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: controller.searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              searchController.clear();
                              controller.setSearchQuery('');
                            },
                          )
                        : null,
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    isDense: true,
                  ),
                  onChanged: controller.setSearchQuery,
                ),
              ),
              const SizedBox(width: 8),
              _buildKategoriFilterButton(context),
              const SizedBox(width: 6),
              _buildSortButton(context),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildKategoriFilterButton(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasCustomFilter = !controller.isSemuaKategoriActive;

    return PopupMenuButton<DhkpKategoriFilter>(
      tooltip: 'Filter Kategori: ${controller.activeKategoriSummaryLabel}',
      itemBuilder: (context) => [
        PopupMenuItem<DhkpKategoriFilter>(
          enabled: false,
          padding: EdgeInsets.zero,
          child: StatefulBuilder(
            builder: (ctx, setMenuState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final k in DhkpKategoriFilter.values)
                    _buildKategoriOptionRow(ctx, k, setMenuState),
                ],
              );
            },
          ),
        ),
      ],
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: hasCustomFilter ? scheme.primaryContainer : null,
          border: Border.all(
            color: hasCustomFilter ? scheme.primary : scheme.outline,
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hasCustomFilter
                  ? Icons.filter_alt_rounded
                  : Icons.filter_list_rounded,
              size: 20,
              color: hasCustomFilter ? scheme.onPrimaryContainer : null,
            ),
            if (hasCustomFilter) ...[
              const SizedBox(width: 6),
              Text(
                controller.activeKategoriSummaryLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildKategoriOptionRow(
    BuildContext context,
    DhkpKategoriFilter kategori,
    StateSetter setMenuState,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isSemua = kategori == DhkpKategoriFilter.semua;
    final isChecked = isSemua
        ? controller.isSemuaKategoriActive
        : controller.activeKategoris.contains(kategori);
    final isOnlyThisSelected =
        !isSemua &&
        controller.activeKategoris.length == 1 &&
        controller.activeKategoris.contains(kategori);

    return InkWell(
      onTap: () {
        controller.toggleKategori(kategori);
        setMenuState(() {});
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          children: [
            Icon(
              isChecked
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 18,
              color: isChecked ? scheme.primary : theme.disabledColor,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                kategori.label,
                style: TextStyle(
                  fontSize: 13.5,
                  color: theme.textTheme.bodyMedium?.color,
                  fontWeight: isChecked ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
            if (!isSemua) ...[
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () {
                  controller.toggleKategori(kategori, onlyThis: true);
                  setMenuState(() {});
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isOnlyThisSelected
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: isOnlyThisSelected
                          ? scheme.primary
                          : scheme.outlineVariant,
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    'Hanya',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: isOnlyThisSelected
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSortButton(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isCustomSort = controller.sortBy != BlokSortBy.blokWilayah;

    return PopupMenuButton<BlokSortBy>(
      tooltip: 'Urutkan: ${controller.sortBy.label}',
      initialValue: controller.sortBy,
      onSelected: controller.selectSort,
      itemBuilder: (context) => [
        for (final s in BlokSortBy.values)
          PopupMenuItem<BlokSortBy>(
            value: s,
            child: Row(
              children: [
                Icon(
                  controller.sortBy == s
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  size: 18,
                  color: controller.sortBy == s ? scheme.primary : null,
                ),
                const SizedBox(width: 10),
                Text(
                  s.label,
                  style: TextStyle(
                    fontWeight: controller.sortBy == s
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: isCustomSort ? scheme.secondaryContainer : null,
          border: Border.all(
            color: isCustomSort ? scheme.secondary : scheme.outline,
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.sort_rounded,
              size: 20,
              color: isCustomSort ? scheme.onSecondaryContainer : null,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// SUB-WIDGET TERENKAPSULASI: TABEL DATA DHKP + PAGINASI
// ============================================================================

class _BlokCatatanDataTable extends StatelessWidget {
  final GlobalKey tableAreaKey;
  final BlokCatatanPageSlice pageSlice;
  final ScrollController verticalScrollController;
  final ScrollController horizontalScrollController;
  final File? Function(BlokRecord record) resolvePhotoSync;
  final ValueChanged<BlokRecord> onPhotoTap;
  final ValueChanged<BlokRecord> onRincianTap;
  final ValueChanged<BlokRecord> onCetakBuktiTap;
  final ValueChanged<BlokRecord> onStatusBayarTap;
  final ValueChanged<BlokRecord> onKalkulatorTap;
  final ValueChanged<BlokRecord> onEditCatatanTap;
  final ValueChanged<BlokRecord> onCelenganTap;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onRowsPerPageChanged;

  const _BlokCatatanDataTable({
    required this.tableAreaKey,
    required this.pageSlice,
    required this.verticalScrollController,
    required this.horizontalScrollController,
    required this.resolvePhotoSync,
    required this.onPhotoTap,
    required this.onRincianTap,
    required this.onCetakBuktiTap,
    required this.onStatusBayarTap,
    required this.onKalkulatorTap,
    required this.onEditCatatanTap,
    required this.onCelenganTap,
    required this.onPageChanged,
    required this.onRowsPerPageChanged,
  });

  static const List<DataColumn> _columns = [
    DataColumn(label: Text('No')),
    DataColumn(label: Text('Nama WP')),
    DataColumn(label: Text('NOP / Blok')),
    DataColumn(label: Text('Tahun Pajak')),
    DataColumn(label: Text('Pokok / Ketetapan')),
    DataColumn(label: Text('Status Bayar')),
    DataColumn(label: Text('Gambar')),
    DataColumn(label: Text('Aksi')),
    DataColumn(label: Text('Catatan')),
  ];

  @override
  Widget build(BuildContext context) {
    if (pageSlice.totalRecords == 0) {
      return const Center(child: Text('Tidak ada data untuk filter ini.'));
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      key: tableAreaKey,
      children: [
        Expanded(
          child: Scrollbar(
            controller: verticalScrollController,
            thumbVisibility: true,
            interactive: true,
            notificationPredicate: (notif) =>
                notif.metrics.axis == Axis.vertical,
            child: Scrollbar(
              controller: horizontalScrollController,
              thumbVisibility: true,
              trackVisibility: true,
              interactive: true,
              scrollbarOrientation: ScrollbarOrientation.bottom,
              notificationPredicate: (notif) =>
                  notif.metrics.axis == Axis.horizontal,
              child: SingleChildScrollView(
                controller: horizontalScrollController,
                scrollDirection: Axis.horizontal,
                physics: const AlwaysScrollableScrollPhysics(),
                child: SingleChildScrollView(
                  controller: verticalScrollController,
                  scrollDirection: Axis.vertical,
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: DataTable(
                    columnSpacing: 18,
                    horizontalMargin: 12,
                    columns: _columns,
                    rows: [
                      for (var i = 0; i < pageSlice.records.length; i++)
                        _buildDataRow(
                          rowNumber: pageSlice.startIndex + i + 1,
                          record: pageSlice.records[i],
                          isDark: isDark,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        BlokCatatanPaginationBar(
          startIndex: pageSlice.startIndex,
          endIndex: pageSlice.endIndex,
          totalRecords: pageSlice.totalRecords,
          safePage: pageSlice.safePage,
          totalPages: pageSlice.totalPages,
          rowsPerPage: pageSlice.rowsPerPage,
          onPageChanged: onPageChanged,
          onRowsPerPageChanged: onRowsPerPageChanged,
        ),
      ],
    );
  }

  DataRow _buildDataRow({
    required int rowNumber,
    required BlokRecord record,
    required bool isDark,
  }) {
    return DataRow(
      color: WidgetStateProperty.resolveWith<Color?>((_) {
        if (!record.isTargetPemda) return null;
        return isDark
            ? Colors.red.shade900.withValues(alpha: 0.38)
            : Colors.red.shade100.withValues(alpha: 0.65);
      }),
      cells: [
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$rowNumber'),
              if (record.isTargetPemda) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.shade700,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'PEMDA',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        DataCell(
          Text(
            record.namaWajibPajak,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        DataCell(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                record.nop,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              Text(
                'Blok ${record.blok} No ${record.wilayah}',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ),
        ),
        DataCell(Text(record.tahunBayar)),
        DataCell(Text(record.formattedJumlahPbb)),
        DataCell(DhkpStatusBadge(record: record)),
        DataCell(_buildPhotoCell(record)),
        DataCell(_buildActionCell(record)),
        DataCell(_buildCatatanCell(record)),
      ],
    );
  }

  Widget _buildPhotoCell(BlokRecord record) {
    final photo = resolvePhotoSync(record);
    final hasPhoto = photo != null;
    return InkWell(
      onTap: () => onPhotoTap(record),
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Tooltip(
          message: hasPhoto
              ? 'Klik untuk perbesar / ganti foto'
              : 'Klik untuk unggah foto',
          child: CircleAvatar(
            radius: 18,
            backgroundColor: hasPhoto
                ? Colors.teal.shade100
                : Colors.grey.shade200,
            backgroundImage: hasPhoto ? FileImage(photo) : null,
            child: hasPhoto
                ? null
                : Icon(
                    Icons.add_a_photo_outlined,
                    size: 16,
                    color: Colors.grey.shade600,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionCell(BlokRecord record) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: () => onRincianTap(record),
          icon: const Icon(Icons.receipt_long, color: Colors.blue),
          tooltip: 'Rincian Objek & Pembayaran',
        ),
        if (record.isPaid)
          IconButton(
            onPressed: () => onCetakBuktiTap(record),
            icon: const Icon(Icons.picture_as_pdf, color: Colors.green),
            tooltip: 'Cetak Bukti Bayar',
          )
        else
          IconButton(
            onPressed: () => onStatusBayarTap(record),
            icon: const Icon(Icons.fact_check_outlined, color: Colors.teal),
            tooltip: 'Cek Status Bayar (Update jika Lunas)',
          ),
        IconButton(
          onPressed: () => onKalkulatorTap(record),
          icon: const Icon(Icons.calculate_outlined, color: Colors.deepPurple),
          tooltip: 'Kalkulator Denda, Cicilan & AJB',
        ),
      ],
    );
  }

  Widget _buildCatatanCell(BlokRecord record) {
    final cleanCatatan = PbbTabunganHelper.cleanCatatan(record.catatan);
    final hasCatatan = cleanCatatan.isNotEmpty;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: () => onEditCatatanTap(record),
          icon: Icon(
            hasCatatan ? Icons.edit_note : Icons.description_outlined,
            color: hasCatatan ? Colors.amber.shade800 : Colors.grey.shade600,
          ),
          tooltip: hasCatatan
              ? 'Catatan: $cleanCatatan'
              : 'Tambah Catatan Petugas',
        ),
        DhkpRowCelenganButton(
          record: record,
          onPressed: () => onCelenganTap(record),
        ),
      ],
    );
  }
}
