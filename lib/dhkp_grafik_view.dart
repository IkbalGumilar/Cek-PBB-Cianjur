import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'blok_record.dart';
import 'dhkp/blok_catatan_widgets.dart'
    show
        BlokPrintCancelToken,
        BlokPrintCancelledException,
        runCancellableDhkpPrint;
import 'dhkp/dhkp_chart_widgets.dart';
import 'dhkp/dhkp_file_delivery.dart';
import 'dhkp/dhkp_grafik_analytics.dart';
import 'dhkp/dhkp_grafik_controller.dart';
import 'dhkp/dhkp_grafik_exporter.dart';
import 'dhkp/dhkp_grafik_tab_spec.dart';
import 'dhkp/dhkp_rincian_bulanan_dialog.dart';
import 'dhkp_widget_sync_service.dart';
import 'dusun_data.dart';
import 'feature_tour/feature_tour.dart';
import 'nop_helper.dart' show nopKelurahan;
import 'tagihan_result.dart' show formatRupiah;
import 'ui/app_design_system.dart';
import 'unity_lerp_widgets.dart' show UnityAnimationCurve;
import 'user_friendly_error.dart';

export 'dhkp/dhkp_grafik_analytics.dart';

class DhkpGrafikView extends StatefulWidget {
  final List<BlokRecord> records;
  final String? selectedBlok;
  final int? selectedWilayah;
  final String? selectedTahun;
  final ValueChanged<String>? onTahunChanged;
  final ValueChanged<VoidCallback>? onRegisterShowTour;
  final ValueChanged<Future<void> Function()>? onRegisterPrintShortcut;

  const DhkpGrafikView({
    super.key,
    required this.records,
    this.selectedBlok,
    this.selectedWilayah,
    this.selectedTahun,
    this.onTahunChanged,
    this.onRegisterShowTour,
    this.onRegisterPrintShortcut,
  });

  @override
  State<DhkpGrafikView> createState() => _DhkpGrafikViewState();
}

class _DhkpGrafikViewState extends State<DhkpGrafikView>
    with SingleTickerProviderStateMixin {
  static const _downloadStrategy = DownloadDeliveryStrategy();
  static const _shareStrategy = ShareOrRevealDeliveryStrategy();
  static const _printStrategy = PrintPreviewDeliveryStrategy();

  final DhkpGrafikScopeController _scopeController =
      DhkpGrafikScopeController();

  // Default: Data = Jumlah Persentase, Diagram = Batang, Desa = Semua Dusun
  DhkpGrafikTab _activeTab = DhkpGrafikTab.persentase;
  ChartStyle _selectedStyle = ChartStyle.batang;
  GrafikSortMode _sortMode = GrafikSortMode.wilayah;

  /// Mode diagram batang: true = Pas Layar (dirapatkan muat semua blok), false = Bisa Digeser
  bool _fitColumnBars = true;

  /// Item wilayah/bulan yang sedang diklik/disorot untuk melihat detail lengkap
  String? _selectedItemLabel;

  /// Menyimpan daftar ID kartu yang sedang dilipat.
  final Set<String> _collapsedSections = {};

  /// GlobalKey per bagian grafik untuk tangkapan gambar (PNG) & dokumen (PDF)
  final Map<String, GlobalKey> _boundaryKeys = {};

  final _topTabsKey = GlobalKey(debugLabel: 'tour_grafik_top_tabs');
  final _scopeBarKey = GlobalKey(debugLabel: 'tour_grafik_scope_bar');
  final _statCardsKey = GlobalKey(debugLabel: 'tour_grafik_stat_cards');
  final _controlToolbarKey = GlobalKey(debugLabel: 'tour_grafik_toolbar');
  final _chartContentKey = GlobalKey(debugLabel: 'tour_grafik_content');

  late AnimationController _animController;
  late Animation<double> _animation;
  bool _didInitialAnimate = false;
  bool _isCapturingExport = false;

  /// Warna aksen monokromatik utama yang mengikuti warna tema pilihan pengguna.
  MaterialColor get _themeAccent =>
      buildThemeMaterialColor(Theme.of(context).colorScheme.primary);

  MaterialColor get _themeSecondaryAccent =>
      buildThemeMaterialColor(Theme.of(context).colorScheme.secondary);

  MaterialColor get _themeTertiaryAccent =>
      buildThemeMaterialColor(Theme.of(context).colorScheme.tertiary);

  List<Color> get _themeSlicePalette =>
      buildThemeSlicePalette(Theme.of(context).colorScheme);

  bool get _isSpecificBlokFiltered =>
      DhkpGrafikScopeController.isSpecificBlok(widget.selectedBlok);

  @override
  void initState() {
    super.initState();
    _scopeController.initialize(
      records: widget.records,
      widgetSelectedTahun: widget.selectedTahun,
      selectedWilayah: widget.selectedWilayah,
    );
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _animation = CurvedAnimation(
      parent: _animController,
      curve: const UnityAnimationCurve(),
    );
    if (_isSpecificBlokFiltered) {
      _selectedItemLabel = DhkpGrafikScopeController.formatBlokLabel(
        widget.selectedBlok!,
      );
    }
    widget.onRegisterShowTour?.call(showTour);
    widget.onRegisterPrintShortcut?.call(printCurrentSelection);
    _loadSavedPreferences();
    DhkpWidgetSyncService.syncFromRecords(widget.records);
    FeatureTourController.startTourIfNeeded(
      context: context,
      tourId: 'dhkp_grafik_view',
      steps: _buildTourSteps(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion = AppMotion.isReducedMotion(context);
    _animController.duration = reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 1500);
    if (!_didInitialAnimate) {
      _didInitialAnimate = true;
      _replayAnimation();
    } else if (reducedMotion && _animController.value < 1.0) {
      _animController.value = 1.0;
    }
  }

  void _replayAnimation() {
    if (!mounted) return;
    if (AppMotion.isReducedMotion(context)) {
      _animController.duration = Duration.zero;
      _animController.value = 1.0;
    } else {
      _animController.duration = const Duration(milliseconds: 1500);
      _animController.forward(from: 0.0);
    }
  }

  void showTour() {
    if (!mounted) return;
    FeatureTourController.showTour(
      context: context,
      tourId: 'dhkp_grafik_view',
      steps: _buildTourSteps(),
    );
  }

  List<FeatureTourStep> _buildTourSteps() {
    final exportButtons = Platform.isAndroid
        ? 'Unduh PNG atau PDF, Bagikan, dan Cetak'
        : 'Unduh PNG atau PDF dan Cetak';
    return [
      FeatureTourStep(
        targetKey: _topTabsKey,
        title: '5 Kategori Laporan Grafik',
        description:
            'Pilih sudut pandang grafik: Persentase lunas, Pendapatan, Sudah/Belum Bayar, atau Tren Pembayaran bulanan.',
        actionHint: 'Ketuk salah satu kategori di atas untuk mengganti grafik.',
        icon: Icons.analytics_outlined,
      ),
      FeatureTourStep(
        targetKey: _scopeBarKey,
        title: 'Cakupan Wilayah Cepat',
        description:
            'Ganti cakupan sesuai wilayah aktif (Se-Desa, Dusun, atau Semua Blok). Bilah otomatis disembunyikan saat memilih 1 Blok.',
        actionHint: 'Ketuk batang dusun/blok pada grafik untuk melihat detail.',
        icon: Icons.place_outlined,
      ),
      FeatureTourStep(
        targetKey: _statCardsKey,
        title: 'Indikator Capaian & 3 Kartu Tren',
        description:
            'Menampilkan Indikator Capaian pelunasan beserta 3 kartu ringkasan berisi grafik tren, perbandingan tahun lalu, jumlah SPPT, dan nilai rupiah.',
        icon: Icons.assessment_outlined,
      ),
      FeatureTourStep(
        targetKey: _controlToolbarKey,
        title: 'Bentuk Diagram, Urutan & Lipat Kartu',
        description:
            'Atur bentuk diagram (Batang Tegak, Mendatar, Lingkaran), mode Pas Layar/Geser, urutan wilayah, serta lipat/buka kartu.',
        actionHint: 'Pilihan tampilan tersimpan otomatis.',
        icon: Icons.tune_rounded,
      ),
      FeatureTourStep(
        targetKey: _chartContentKey,
        title: 'Grafik Interaktif & Ekspor PNG/PDF',
        description:
            '• Ketuk batang atau titik bulan untuk melihat rincian wajib pajak.\n'
            '• Pada tab Tren Pembayaran, tekan "Bandingkan" untuk membandingkan 2 tahun sekaligus.\n'
            '• Di pojok kanan atas kartu tersedia tombol $exportButtons.',
        actionHint: 'Geser ke bawah untuk melihat tabel perbandingan lengkap.',
        icon: Icons.bar_chart_rounded,
      ),
    ];
  }

  Future<void> _loadSavedPreferences() async {
    final prefs = await DhkpGrafikPreferencesStore.instance.load();
    if (prefs == null || !mounted) return;
    setState(() {
      if (prefs.activeTab != null) _activeTab = prefs.activeTab!;
      if (prefs.selectedStyle != null) _selectedStyle = prefs.selectedStyle!;
      if (prefs.sortMode != null) _sortMode = prefs.sortMode!;
      if (widget.selectedWilayah == null &&
          !DusunData.instance.isDusunLocked &&
          prefs.seDesaMode != null) {
        _scopeController.seDesaMode = prefs.seDesaMode!;
      }
      if (prefs.collapsedSections != null) {
        _collapsedSections
          ..clear()
          ..addAll(prefs.collapsedSections!);
      }
      if (prefs.fitColumnBars != null) _fitColumnBars = prefs.fitColumnBars!;
    });
    _replayAnimation();
  }

  Future<void> _savePreferences() => DhkpGrafikPreferencesStore.instance.save(
    activeTab: _activeTab,
    selectedStyle: _selectedStyle,
    sortMode: _sortMode,
    seDesaMode: _scopeController.seDesaMode,
    collapsedSections: _collapsedSections,
    fitColumnBars: _fitColumnBars,
  );

  GlobalKey _getBoundaryKey(String sectionKey) {
    final fullKey = '${_activeTab.name}_$sectionKey';
    return _boundaryKeys.putIfAbsent(fullKey, () => GlobalKey());
  }

  @override
  void didUpdateWidget(DhkpGrafikView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final update = _scopeController.syncOnWidgetUpdate(
      oldRecords: oldWidget.records,
      newRecords: widget.records,
      oldSelectedTahun: oldWidget.selectedTahun,
      newSelectedTahun: widget.selectedTahun,
      oldSelectedBlok: oldWidget.selectedBlok,
      newSelectedBlok: widget.selectedBlok,
      oldSelectedWilayah: oldWidget.selectedWilayah,
      newSelectedWilayah: widget.selectedWilayah,
    );
    if (update.updateSelectedLabel) {
      _selectedItemLabel = update.newSelectedLabel;
    }
    if (oldWidget.records.length != widget.records.length) {
      DhkpWidgetSyncService.syncFromRecords(widget.records);
    }
    if (update.shouldAnimate) {
      _replayAnimation();
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  DhkpResolvedScope _resolveScope() => _scopeController.resolveScope(
    records: widget.records,
    selectedWilayah: widget.selectedWilayah,
    widgetSelectedTahun: widget.selectedTahun,
  );

  List<DhkpGroupInfo> _groupData(
    DhkpResolvedScope scope,
    List<BlokRecord> records, {
    double Function(DhkpGroupInfo)? sortValueFn,
    bool applySort = true,
  }) => _scopeController.groupData(
    scope: scope,
    records: records,
    selectedWilayah: widget.selectedWilayah,
    activeTab: _activeTab,
    sortMode: _sortMode,
    sortValueFn: sortValueFn,
    applySort: applySort,
  );

  List<DhkpGroupInfo> _resolveGroupsForSpec(
    DhkpGrafikTabSpec tabSpec,
    DhkpResolvedScope scope,
  ) {
    if (tabSpec.isMonthlySeriesTab) {
      return DhkpGrafikAnalytics.buildMonthGroups(
        scope.murniRecords,
        tahun: _scopeController.selectedTahun,
      );
    }
    return _groupData(
      scope,
      scope.murniRecords,
      sortValueFn: tabSpec.sortValueFor,
    );
  }

  void _switchTab(DhkpGrafikTab tab) {
    if (_activeTab == tab) return;
    setState(() {
      _activeTab = tab;
      _selectedItemLabel = null;
    });
    _savePreferences();
    _replayAnimation();
  }

  void _switchStyle(ChartStyle style) {
    setState(() {
      _selectedStyle = style;
      if (style == ChartStyle.batang) _collapsedSections.remove('batang');
      if (style == ChartStyle.bar) _collapsedSections.remove('bar');
      if (style == ChartStyle.pie) _collapsedSections.remove('pie');
    });
    _savePreferences();
    _replayAnimation();
  }

  void _toggleSection(String sectionKey) {
    setState(() {
      if (_collapsedSections.contains(sectionKey)) {
        _collapsedSections.remove(sectionKey);
      } else {
        _collapsedSections.add(sectionKey);
      }
    });
    _savePreferences();
  }

  bool get _allCollapsed => _collapsedSections.containsAll([
    'kurva',
    'batang',
    'bar',
    'pie',
    'tabel',
  ]);

  void _toggleExpandCollapseAll() {
    setState(() {
      if (_allCollapsed) {
        _collapsedSections.clear();
      } else {
        _collapsedSections.addAll(['kurva', 'batang', 'bar', 'pie', 'tabel']);
      }
    });
    _savePreferences();
  }

  void _onSelectLabel(String? label) {
    setState(() {
      _selectedItemLabel = label;
    });
  }

  // =========================================================================
  // EKSPOR GRAFIK: UNDUH, BAGIKAN (GAMBAR & PDF SAJA), DAN CETAK
  // =========================================================================
  Future<Uint8List?> _captureSectionPng(String sectionKey) async {
    if (_collapsedSections.contains(sectionKey)) {
      setState(() {
        _collapsedSections.remove(sectionKey);
      });
      await Future.delayed(const Duration(milliseconds: 320));
    }
    var restoreCaptureFlag = false;
    if (!_isCapturingExport) {
      setState(() => _isCapturingExport = true);
      restoreCaptureFlag = true;
    }
    try {
      if (_animController.value < 1.0) {
        _animController.value = 1.0;
      }
      await Future.delayed(const Duration(milliseconds: 50));
      await WidgetsBinding.instance.endOfFrame;

      final key = _getBoundaryKey(sectionKey);
      final ctx = key.currentContext;
      if (ctx == null || !ctx.mounted) return null;
      final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;

      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } finally {
      if (restoreCaptureFlag && mounted) {
        setState(() => _isCapturingExport = false);
      }
    }
  }

  Future<Uint8List> _generateSectionPdf({
    required String sectionKey,
    required String title,
    required String subtitle,
    required List<DhkpGroupInfo> groups,
  }) async {
    final scope = _resolveScope();
    final pngBytes = await _captureSectionPng(sectionKey);
    return DhkpGrafikExporter.generateSectionPdf(
      pngBytes: pngBytes,
      title: title,
      subtitle: subtitle,
      groups: groups,
      activeTab: _activeTab,
      groupByDusun:
          scope.hasMultiDusun &&
          _scopeController.drillDownDusun == null &&
          !_scopeController.seDesaMode,
      drillDownDusun: _scopeController.drillDownDusun,
    );
  }

  Future<void> _deliverSection({
    required DhkpFileDeliveryStrategy strategy,
    required String dialogTitle,
    required String dialogSubtitle,
    required String errorPrefix,
    required String sectionKey,
    required String title,
    required String subtitle,
    required List<DhkpGroupInfo> groups,
  }) async {
    final format = await DhkpGrafikExporter.showFormatChoiceDialog(
      context,
      dialogTitle: dialogTitle,
      dialogSubtitle: dialogSubtitle,
    );
    if (format == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final DhkpFileDeliveryRequest request;
      if (format == 'png') {
        final bytes = await _captureSectionPng(sectionKey);
        if (bytes == null) throw Exception('Gagal menangkap tampilan grafik.');
        request = DhkpFileDeliveryRequest(
          bytes: bytes,
          fileName: DhkpGrafikExporter.buildSafeFileName(title, 'png'),
          mimeType: 'image/png',
          savedMessagePrefix: 'Gambar grafik disimpan',
        );
      } else {
        final pdfBytes = await _generateSectionPdf(
          sectionKey: sectionKey,
          title: title,
          subtitle: subtitle,
          groups: groups,
        );
        request = DhkpFileDeliveryRequest(
          bytes: pdfBytes,
          fileName: DhkpGrafikExporter.buildSafeFileName(title, 'pdf'),
          mimeType: 'application/pdf',
          savedMessagePrefix: 'Dokumen PDF grafik disimpan',
        );
      }
      if (!mounted) return;
      await strategy.deliver(context, request);
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('$errorPrefix: ${friendlyErrorMessage(e)}')),
        );
      }
    }
  }

  Future<void> _handleDownloadSection({
    required String sectionKey,
    required String title,
    required String subtitle,
    required List<DhkpGroupInfo> groups,
  }) => _deliverSection(
    strategy: _downloadStrategy,
    dialogTitle: 'Unduh Data Grafik',
    dialogSubtitle: title,
    errorPrefix: 'Gagal mengunduh grafik',
    sectionKey: sectionKey,
    title: title,
    subtitle: subtitle,
    groups: groups,
  );

  Future<void> _handleShareSection({
    required String sectionKey,
    required String title,
    required String subtitle,
    required List<DhkpGroupInfo> groups,
  }) => _deliverSection(
    strategy: _shareStrategy,
    dialogTitle: 'Bagikan Grafik',
    dialogSubtitle: 'Pilih bentuk berkas yang ingin dibagikan',
    errorPrefix: 'Gagal membagikan grafik',
    sectionKey: sectionKey,
    title: title,
    subtitle: subtitle,
    groups: groups,
  );

  void _applyCompareYear(String? year, {required DhkpResolvedScope scope}) {
    final result = _scopeController.applyCompareYear(
      year,
      scope: scope,
      isSpecificBlokFiltered: _isSpecificBlokFiltered,
    );
    switch (result) {
      case DhkpCompareYearResult.noChange:
        return;
      case DhkpCompareYearResult.insufficientYears:
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Data perbandingan tahun belum tersedia di database. Membutuhkan minimal 2 tahun data.',
              ),
              duration: Duration(seconds: 2),
            ),
          );
        return;
      case DhkpCompareYearResult.applied:
        setState(() {
          _selectedItemLabel = null;
        });
        _savePreferences();
    }
  }

  Future<Set<String>?> _showChecklistCompareDialog({
    required String title,
    required String description,
    required int maxItems,
    required List<({String id, String label, int nominal})> items,
    required Set<String> currentSelected,
  }) async {
    if (items.isEmpty) return null;
    final initial = currentSelected
        .where((id) => items.any((item) => item.id == id))
        .toSet();
    if (initial.isEmpty) {
      final byTop = [...items]..sort((a, b) => b.nominal.compareTo(a.nominal));
      initial.addAll(byTop.take(maxItems).map((e) => e.id));
    }

    return showDialog<Set<String>>(
      context: context,
      builder: (dlgCtx) {
        final temp = Set<String>.from(initial);
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              title: Text('$title (${temp.length}/$maxItems)'),
              content: SizedBox(
                width: 340,
                height: 360,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      description,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (context, idx) {
                          final item = items[idx];
                          final checked = temp.contains(item.id);
                          final blocked = !checked && temp.length >= maxItems;
                          return CheckboxListTile(
                            dense: true,
                            value: checked,
                            onChanged: blocked
                                ? null
                                : (val) {
                                    setDlgState(() {
                                      if (val == true) {
                                        temp.add(item.id);
                                      } else if (temp.length > 1) {
                                        temp.remove(item.id);
                                      }
                                    });
                                  },
                            title: Text(item.label),
                            subtitle: Text(
                              'Lunas: ${formatRupiah(item.nominal)}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dlgCtx).pop(),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: temp.isEmpty
                      ? null
                      : () => Navigator.of(dlgCtx).pop(temp),
                  child: const Text('Terapkan'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _openSelectDesaDialog(
    List<BlokRecord> kecRecords,
    List<String> desaCodes,
  ) async {
    final desaNom = <String, int>{for (final k in desaCodes) k: 0};
    for (final r in kecRecords) {
      final d = r.nop.replaceAll(RegExp(r'[^0-9]'), '');
      if (d.length == 18 && r.isPaid) {
        final k = nopKelurahan(d);
        if (desaNom.containsKey(k)) {
          desaNom[k] = (desaNom[k] ?? 0) + r.jumlahPbbValue;
        }
      }
    }
    final items = [
      for (final k in desaCodes)
        (
          id: k,
          label: DhkpGrafikAnalytics.formatDesaLabel(k),
          nominal: desaNom[k] ?? 0,
        ),
    ];
    final picked = await _showChecklistCompareDialog(
      title: 'Pilih Desa Pembanding',
      description:
          'Pilih maksimal ${DhkpGrafikScopeController.maxCustomDesas} desa dalam 1 kecamatan agar perbandingan tetap rapi.',
      maxItems: DhkpGrafikScopeController.maxCustomDesas,
      items: items,
      currentSelected: _scopeController.customCompareDesas,
    );
    if (!mounted || picked == null || picked.isEmpty) return;
    setState(() {
      _scopeController.customCompareDesas
        ..clear()
        ..addAll(picked.take(DhkpGrafikScopeController.maxCustomDesas));
    });
  }

  Future<void> _runCancellablePrintJob({
    required String initialMessage,
    required String fileName,
    required String fallbackErrorMessage,
    required Future<Uint8List> Function() buildPdf,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final cancelToken = BlokPrintCancelToken();
      final pdfBytes = await runCancellableDhkpPrint<Uint8List>(
        context: context,
        cancelToken: cancelToken,
        title: 'Menyiapkan Cetakan Grafik',
        initialMessage: initialMessage,
        subtitle:
            'Anda dapat menekan Batal Cetak kapan saja sebelum dokumen dikirim ke printer.',
        task: (_) async {
          final bytes = await buildPdf();
          if (cancelToken.isCancelled) {
            throw const BlokPrintCancelledException();
          }
          return bytes;
        },
      );
      if (pdfBytes == null || cancelToken.isCancelled || !mounted) {
        if (cancelToken.isCancelled && mounted) {
          messenger.showSnackBar(
            const SnackBar(content: Text('Proses cetak DHKP dibatalkan.')),
          );
        }
        return;
      }
      await _printStrategy.deliver(
        context,
        DhkpFileDeliveryRequest(
          bytes: pdfBytes,
          fileName: fileName,
          mimeType: 'application/pdf',
        ),
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, fallback: fallbackErrorMessage),
            ),
          ),
        );
      }
    }
  }

  Future<void> _printSingleSelectedMonth(
    List<BlokRecord> murniRecords,
    int monthIndex,
  ) {
    final selectedTahun = _scopeController.selectedTahun;
    final monthRecords = DhkpGrafikAnalytics.getPaidRecordsForMonth(
      murniRecords,
      monthIndex,
      tahun: selectedTahun,
    );
    final monthName =
        (monthIndex >= 1 &&
            monthIndex <= DhkpGrafikAnalytics.fullMonthNames.length)
        ? DhkpGrafikAnalytics.fullMonthNames[monthIndex - 1]
        : 'Bulan_$monthIndex';
    return _runCancellablePrintJob(
      initialMessage: 'Menyusun rincian pembayaran bulan $monthName...',
      fileName: 'Laporan_Bayar_${monthName.toLowerCase()}_$selectedTahun.pdf',
      fallbackErrorMessage: 'Gagal menyiapkan cetak laporan bulanan.',
      buildPdf: () => generateDhkpRincianBulananPdfBytes(
        targetRecords: monthRecords,
        monthIndex: monthIndex,
        tahun: selectedTahun,
      ),
    );
  }

  /// Mencetak tampilan grafik/diagram aktif saat ini (dipanggil saat menekan Ctrl+P
  /// atau tombol Cetak di AppBar ketika tab Grafik sedang dibuka).
  Future<void> printCurrentSelection() async {
    final scope = _resolveScope();
    final murniRecords = scope.murniRecords;
    if (murniRecords.isEmpty) return;

    final tabSpec = DhkpGrafikTabSpec.of(_activeTab);
    if (tabSpec.isMonthlySeriesTab && _selectedItemLabel != null) {
      final selectedMonthIdx =
          DhkpGrafikAnalytics.monthNames.indexOf(_selectedItemLabel!) + 1;
      if (selectedMonthIdx >= 1 && selectedMonthIdx <= 12) {
        await _printSingleSelectedMonth(murniRecords, selectedMonthIdx);
        return;
      }
    }

    final groups = _resolveGroupsForSpec(tabSpec, scope);
    final descriptor = tabSpec.resolvePrintDescriptor(_selectedStyle);
    await _handlePrintSection(
      sectionKey: descriptor.sectionKey,
      title: descriptor.title,
      subtitle: descriptor.subtitle,
      groups: groups,
    );
  }

  Future<void> _handlePrintSection({
    required String sectionKey,
    required String title,
    required String subtitle,
    required List<DhkpGroupInfo> groups,
  }) async {
    // Jika di tab Tren Pembayaran dan pengguna sedang memilih 1 batang bulan tertentu,
    // cetak langsung laporan 1 bulan yang dipilih tersebut saja.
    if (DhkpGrafikTabSpec.of(_activeTab).isMonthlySeriesTab &&
        _selectedItemLabel != null) {
      final selectedMonthIdx =
          DhkpGrafikAnalytics.monthNames.indexOf(_selectedItemLabel!) + 1;
      if (selectedMonthIdx >= 1 && selectedMonthIdx <= 12) {
        final scope = _resolveScope();
        await _printSingleSelectedMonth(scope.murniRecords, selectedMonthIdx);
        return;
      }
    }

    await _runCancellablePrintJob(
      initialMessage: 'Menyusun $title...',
      fileName: DhkpGrafikExporter.buildSafeFileName(title, 'pdf'),
      fallbackErrorMessage: 'Gagal menyiapkan cetak grafik.',
      buildPdf: () => _generateSectionPdf(
        sectionKey: sectionKey,
        title: title,
        subtitle: subtitle,
        groups: groups,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    final scope = _resolveScope();
    final murniRecords = scope.murniRecords;
    final hasMultiDusun = scope.hasMultiDusun;
    final distinctBlokCount = scope.entityRecordsAcrossYears
        .map((r) => r.blok)
        .toSet()
        .length;
    final showScopeBar =
        !_isSpecificBlokFiltered &&
        (hasMultiDusun ||
            scope.hasMultiDesa ||
            scope.hasMultipleKecamatans ||
            distinctBlokCount > 1);

    final totalNop = murniRecords.length;
    final sudahBayarList = murniRecords.where((r) => r.isPaid).toList();
    final belumBayarList = murniRecords.where((r) => !r.isPaid).toList();

    final totalNominalTarget = murniRecords.fold<int>(
      0,
      (sum, r) => sum + r.jumlahPbbValue,
    );
    final sudahBayarNominal = sudahBayarList.fold<int>(
      0,
      (sum, r) => sum + r.jumlahPbbValue,
    );
    final belumBayarNominal = belumBayarList.fold<int>(
      0,
      (sum, r) => sum + r.jumlahPbbValue,
    );

    final lunasNopPct = totalNop > 0
        ? (sudahBayarList.length / totalNop * 100)
        : 0.0;
    final lunasNominalPct = (totalNominalTarget > 0 && belumBayarNominal > 0)
        ? (sudahBayarNominal / totalNominalTarget * 100)
        : (belumBayarList.isEmpty ? (totalNop > 0 ? 100.0 : 0.0) : lunasNopPct);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyP, control: true):
            printCurrentSelection,
        const SingleActivator(LogicalKeyboardKey.keyP, meta: true):
            printCurrentSelection,
      },
      child: Focus(
        autofocus: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. TOP TAB BAR: 5 KATEGORI UTAMA
              KeyedSubtree(
                key: _topTabsKey,
                child: _buildTopCategoryTabs(isDark, colorScheme),
              ),
              const SizedBox(height: 10),

              // 2. FILTER CEPAT WILAYAH (KECAMATAN/DESA/SE-DESA/DUSUN/BLOK)
              if (showScopeBar) ...[
                KeyedSubtree(
                  key: _scopeBarKey,
                  child: _buildScopeQuickBar(scope, isDark, colorScheme),
                ),
                const SizedBox(height: 10),
              ],

              // 3. KARTU RINGKASAN UTAMA DI ATAS (GAUGE REALISASI + 3 METRIK SPARKLINE)
              KeyedSubtree(
                key: _statCardsKey,
                child: _buildOverviewStatSection(
                  scope: scope,
                  distinctBlokCount: distinctBlokCount,
                  totalNop: totalNop,
                  sudahBayarCount: sudahBayarList.length,
                  belumBayarCount: belumBayarList.length,
                  sudahBayarNominal: sudahBayarNominal,
                  belumBayarNominal: belumBayarNominal,
                  totalNominalTarget: totalNominalTarget,
                  lunasNominalPct: lunasNominalPct,
                  lunasNopPct: lunasNopPct,
                  isDark: isDark,
                  colorScheme: colorScheme,
                ),
              ),
              const SizedBox(height: 10),

              // 4. TOOLBAR KONTROL: PILIH DIAGRAM + URUTAN + LIPAT/BUKA SEMUA
              KeyedSubtree(
                key: _controlToolbarKey,
                child: _buildControlToolbar(isDark, colorScheme),
              ),
              const SizedBox(height: 12),

              // 5. PANEL DETAIL INTERAKTIF (MUNCUL SAAT SALAH SATU WILAYAH DIKLIK)
              AppAnimatedSize(
                duration: AppMotion.component,
                curve: AppMotion.smoothCurve,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: AppMotion.resolve(context, AppMotion.component),
                  switchInCurve: AppMotion.enterCurve,
                  switchOutCurve: AppMotion.exitCurve,
                  child: _selectedItemLabel != null
                      ? Padding(
                          key: ValueKey(
                            'banner:${_activeTab.name}:$_selectedItemLabel',
                          ),
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _buildSelectedDetailBanner(scope, isDark),
                        )
                      : const SizedBox.shrink(key: ValueKey('banner:empty')),
                ),
              ),

              // 6. KONTEN GRAFIK & TABEL DENGAN FITUR LIPAT + UNDUH/BAGIKAN/CETAK
              KeyedSubtree(
                key: _chartContentKey,
                child: AnimatedBuilder(
                  animation: _animation,
                  builder: (context, _) {
                    final tabContent = KeyedSubtree(
                      key: ValueKey(_activeTab),
                      child: _buildActiveTabSection(
                        scope: scope,
                        sudahBayarCount: sudahBayarList.length,
                        sudahBayarNominal: sudahBayarNominal,
                        belumBayarNominal: belumBayarNominal,
                        totalNominalTarget: totalNominalTarget,
                        lunasNominalPct: lunasNominalPct,
                        isDark: isDark,
                      ),
                    );
                    return AnimatedSwitcher(
                      duration: AppMotion.resolve(
                        context,
                        const Duration(milliseconds: 380),
                      ),
                      switchInCurve: const UnityAnimationCurve(),
                      switchOutCurve: AppMotion.exitCurve,
                      layoutBuilder: (currentChild, previousChildren) => Stack(
                        alignment: Alignment.topCenter,
                        children: [...previousChildren, ?currentChild],
                      ),
                      transitionBuilder: (child, anim) {
                        final slide = Tween<Offset>(
                          begin: const Offset(0, 0.015),
                          end: Offset.zero,
                        ).animate(anim);
                        return FadeTransition(
                          opacity: anim,
                          child: SlideTransition(position: slide, child: child),
                        );
                      },
                      child: tabContent,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewStatSection({
    required DhkpResolvedScope scope,
    required int distinctBlokCount,
    required int totalNop,
    required int sudahBayarCount,
    required int belumBayarCount,
    required int sudahBayarNominal,
    required int belumBayarNominal,
    required int totalNominalTarget,
    required double lunasNominalPct,
    required double lunasNopPct,
    required bool isDark,
    required ColorScheme colorScheme,
  }) {
    final overviewGroups = _groupData(
      scope,
      scope.murniRecords,
      applySort: false,
    );
    final prevYear = _scopeController.resolvePreviousYearData(scope);
    final gaugeScopeTitle = _scopeController.formatGaugeScopeTitle(
      scope,
      scope.murniRecords,
      distinctBlokCount,
    );
    final gaugeSummary = DhkpGrafikAnalytics.buildGaugeSummary(
      scopeTitle: gaugeScopeTitle,
      tahun: _scopeController.selectedTahun,
      paidNominal: sudahBayarNominal,
      targetNominal: totalNominalTarget,
      paidCount: sudahBayarCount,
      totalCount: totalNop,
      achievedPct: lunasNominalPct,
      objPct: lunasNopPct,
      accentColor: _themeAccent,
      previousYearRecords: prevYear.records,
      previousYearLabel: prevYear.label,
    );
    final highlightItems = DhkpGrafikAnalytics.buildHighlightStats(
      activeTab: _activeTab,
      totalNop: totalNop,
      sudahBayarCount: sudahBayarCount,
      belumBayarCount: belumBayarCount,
      sudahBayarNominal: sudahBayarNominal,
      belumBayarNominal: belumBayarNominal,
      totalNominalTarget: totalNominalTarget,
      lunasNominalPct: lunasNominalPct,
      lunasNopPct: lunasNopPct,
      records: scope.murniRecords,
      tahun: _scopeController.selectedTahun,
      previousYearRecords: prevYear.records,
      previousYearLabel: prevYear.label,
      groups: overviewGroups,
      colorScheme: colorScheme,
    );

    return buildDhkpKpiWithGaugeOverview(
      items: highlightItems,
      gauge: gaugeSummary,
      isDark: isDark,
    );
  }

  Widget _buildActiveTabSection({
    required DhkpResolvedScope scope,
    required int sudahBayarCount,
    required int sudahBayarNominal,
    required int belumBayarNominal,
    required int totalNominalTarget,
    required double lunasNominalPct,
    required bool isDark,
  }) {
    final tabSpec = DhkpGrafikTabSpec.of(_activeTab);
    final groups = _resolveGroupsForSpec(tabSpec, scope);
    var trendSeries = const <DhkpTrendSeries>[];
    String? activeCompareYear;
    Widget? trendHeaderFilter;
    Widget? trendFooterTrailing;

    if (tabSpec.isMonthlySeriesTab) {
      trendSeries = _scopeController.buildTrendSeriesForScope(
        scope,
        isDark: isDark,
        isSpecificBlokFiltered: _isSpecificBlokFiltered,
      );
      final canCompare = _scopeController.canCompareYearsForScope(
        scope,
        isSpecificBlokFiltered: _isSpecificBlokFiltered,
      );
      activeCompareYear = canCompare
          ? _scopeController.resolveValidCompareYear(scope.availableYears)
          : null;
      final showDesaPicker =
          activeCompareYear == null &&
          scope.isKecamatanAggregate &&
          !_scopeController.seDesaMode &&
          scope.desaCodes.length > DhkpGrafikScopeController.maxCustomDesas;
      if (showDesaPicker) {
        trendHeaderFilter = _buildDesaTrendFilterBar(scope, isDark);
      }
      trendFooterTrailing = _buildBottomComparisonControl(
        scope: scope,
        isDark: isDark,
        canCompare: canCompare,
        activeCompareYear: activeCompareYear,
      );
    }

    return tabSpec.buildSection(
      DhkpTabRenderContext(
        scope: scope,
        groups: groups,
        selectedTahun: _scopeController.selectedTahun,
        selectedStyle: _selectedStyle,
        sortMode: _sortMode,
        fitColumnBars: _fitColumnBars,
        seDesaMode: _scopeController.seDesaMode,
        drillDownDusun: _scopeController.drillDownDusun,
        isDark: isDark,
        themeAccent: _themeAccent,
        themeSlicePalette: _themeSlicePalette,
        selectedItemLabel: _selectedItemLabel,
        animationValue: _animation.value,
        onSelectLabel: _onSelectLabel,
        buildCard: _buildCollapsibleSectionCard,
        sudahBayarCount: sudahBayarCount,
        sudahBayarNominal: sudahBayarNominal,
        belumBayarNominal: belumBayarNominal,
        totalNominalTarget: totalNominalTarget,
        lunasNominalPct: lunasNominalPct,
        trendSeries: trendSeries,
        activeCompareYear: activeCompareYear,
        isCapturingExport: _isCapturingExport,
        trendHeaderFilter: trendHeaderFilter,
        trendFooterTrailing: trendFooterTrailing,
      ),
    );
  }

  Widget _buildDesaTrendFilterBar(DhkpResolvedScope scope, bool isDark) {
    const maxCustomDesas = DhkpGrafikScopeController.maxCustomDesas;
    final customDesas = _scopeController.customCompareDesas;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Filter ${scope.desaCodes.length} Desa:',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
            ),
          ),
          _buildScopeChip(
            label: 'Top $maxCustomDesas Desa',
            isSelected: customDesas.isEmpty,
            accent: _themeAccent,
            isDark: isDark,
            onTap: () {
              setState(() => customDesas.clear());
            },
          ),
          _buildScopeChip(
            label: customDesas.isEmpty
                ? 'Pilih Desa (Maks. $maxCustomDesas)'
                : 'Desa Pilihan (${customDesas.length}/$maxCustomDesas)',
            isSelected: customDesas.isNotEmpty,
            accent: _themeAccent,
            isDark: isDark,
            leadingIcon: Icons.checklist_rounded,
            onTap: () => _openSelectDesaDialog(
              scope.allScopedRecordsAcrossYears,
              scope.desaCodes,
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // 1. TOP CATEGORY TABS (5 DATA UTAMA)
  // =========================================================================
  Widget _buildTopCategoryTabs(bool isDark, ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surfaceContainerHighest
            : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white12 : Colors.grey.shade300,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 620;
          final tabWidgets = [
            for (final tab in DhkpGrafikTab.values)
              _buildSingleTabButton(tab, isWide, isDark),
          ];

          if (isWide) {
            return Row(
              children: [
                for (int i = 0; i < tabWidgets.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(child: tabWidgets[i]),
                ],
              ],
            );
          }

          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                for (int i = 0; i < tabWidgets.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  tabWidgets[i],
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSingleTabButton(DhkpGrafikTab tab, bool isWide, bool isDark) {
    final isSelected = _activeTab == tab;
    return InkWell(
      onTap: () => _switchTab(tab),
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: EdgeInsets.symmetric(
          horizontal: isWide ? 8 : 14,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(
                  colors: [_themeAccent.shade600, _themeAccent.shade800],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected ? null : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: _themeAccent.withValues(alpha: 0.35),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              tab.icon,
              size: 16,
              color: isSelected
                  ? Colors.white
                  : (isDark ? Colors.grey.shade300 : _themeAccent.shade700),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                tab.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color: isSelected
                      ? Colors.white
                      : (isDark ? Colors.grey.shade300 : Colors.grey.shade800),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // 2. QUICK SCOPE BAR (KECAMATAN/PER DESA/SE-DESA/SEMUA DUSUN/BLOK/DUSUN)
  // =========================================================================
  Widget _buildDesaSubScopeRow(
    DhkpResolvedScope scope,
    MaterialColor accent,
    bool isDark, {
    String prefixLabel = 'Wilayah:',
  }) {
    final isAtDesaSubScope =
        !scope.hasMultiDesa || scope.effectiveDesaCode != null;
    final distinctBlokCount = scope.entityRecordsAcrossYears
        .map((r) => r.blok)
        .toSet()
        .length;
    final seDesaMode = _scopeController.seDesaMode;
    final drillDownDusun = _scopeController.drillDownDusun;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Icon(Icons.place_rounded, size: 15, color: accent.shade700),
          const SizedBox(width: 6),
          Text(
            prefixLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
            ),
          ),
          const SizedBox(width: 8),
          if (scope.hasMultipleKecamatans && !scope.hasMultiDesa) ...[
            _buildScopeMetaBadge(
              label:
                  '${DhkpGrafikScopeController.formatKecamatanLabel(scope.primaryKecamatanCode)} (1 Kec)',
              accent: accent,
              isDark: isDark,
              tooltip:
                  'Data lintas kecamatan dibatasi ke 1 kecamatan utama agar grafik tetap fokus dan terbaca.',
            ),
            const SizedBox(width: 6),
          ],
          if (scope.isKedusunanScope) ...[
            _buildScopeChip(
              label: 'Se-Kedusunan',
              isSelected: seDesaMode,
              accent: accent,
              isDark: isDark,
              onTap: () {
                setState(() {
                  _scopeController.drillDownDusun = null;
                  _scopeController.seDesaMode = true;
                  _selectedItemLabel = null;
                });
                _savePreferences();
                _replayAnimation();
              },
            ),
            const SizedBox(width: 4),
            _buildScopeChip(
              label: 'Semua Blok',
              isSelected: !seDesaMode,
              accent: accent,
              isDark: isDark,
              onTap: () {
                setState(() {
                  _scopeController.drillDownDusun = null;
                  _scopeController.seDesaMode = false;
                  _scopeController.compareYear = null;
                  _selectedItemLabel = null;
                });
                _savePreferences();
                _replayAnimation();
              },
            ),
          ] else ...[
            _buildScopeChip(
              label: 'Se-Desa',
              isSelected:
                  isAtDesaSubScope && drillDownDusun == null && seDesaMode,
              accent: accent,
              isDark: isDark,
              onTap: () {
                setState(() {
                  _scopeController.drillDownDusun = null;
                  _scopeController.seDesaMode = true;
                  _selectedItemLabel = null;
                });
                _savePreferences();
                _replayAnimation();
              },
            ),
            if (scope.hasMultiDusun) ...[
              const SizedBox(width: 4),
              _buildScopeChip(
                label: 'Semua Dusun',
                isSelected:
                    isAtDesaSubScope && drillDownDusun == null && !seDesaMode,
                accent: accent,
                isDark: isDark,
                onTap: () {
                  setState(() {
                    _scopeController.drillDownDusun = null;
                    _scopeController.seDesaMode = false;
                    _scopeController.compareYear = null;
                    _selectedItemLabel = null;
                  });
                  _savePreferences();
                  _replayAnimation();
                },
              ),
            ],
            if (!scope.hasMultiDusun &&
                scope.uniqueDusuns.isEmpty &&
                distinctBlokCount > 1) ...[
              const SizedBox(width: 4),
              _buildScopeChip(
                label: 'Per Blok',
                isSelected:
                    isAtDesaSubScope && drillDownDusun == null && !seDesaMode,
                accent: accent,
                isDark: isDark,
                onTap: () {
                  setState(() {
                    _scopeController.drillDownDusun = null;
                    _scopeController.seDesaMode = false;
                    _scopeController.compareYear = null;
                    _selectedItemLabel = null;
                  });
                  _savePreferences();
                  _replayAnimation();
                },
              ),
            ],
            if (scope.uniqueDusuns.isNotEmpty) ...[
              Container(
                height: 16,
                width: 1,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: isDark ? Colors.white24 : Colors.grey.shade300,
              ),
              for (final dNum in scope.uniqueDusuns)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: _buildScopeChip(
                    label: 'Dusun $dNum',
                    isSelected:
                        isAtDesaSubScope &&
                        (drillDownDusun == dNum ||
                            (!scope.hasMultiDusun &&
                                drillDownDusun == null &&
                                !seDesaMode)),
                    accent: accent,
                    isDark: isDark,
                    onTap: () {
                      setState(() {
                        final isCurrentlySelected =
                            drillDownDusun == dNum ||
                            (!scope.hasMultiDusun &&
                                drillDownDusun == null &&
                                !seDesaMode);
                        if (isCurrentlySelected) {
                          _scopeController.drillDownDusun = null;
                          _scopeController.seDesaMode = !scope.hasMultiDusun;
                        } else {
                          _scopeController.drillDownDusun = dNum;
                          _scopeController.seDesaMode = false;
                        }
                        _selectedItemLabel = null;
                      });
                      _savePreferences();
                      _replayAnimation();
                    },
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildScopeMetaBadge({
    required String label,
    required MaterialColor accent,
    required bool isDark,
    required String tooltip,
  }) {
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: isDark ? 0.16 : 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: accent.withValues(alpha: isDark ? 0.42 : 0.30),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shield_outlined,
              size: 12,
              color: isDark ? accent.shade200 : accent.shade700,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: isDark ? accent.shade200 : accent.shade800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScopeQuickBar(
    DhkpResolvedScope scope,
    bool isDark,
    ColorScheme colorScheme,
  ) {
    final accent = _themeAccent;
    final kecLabel = DhkpGrafikScopeController.formatKecamatanLabel(
      scope.primaryKecamatanCode,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surfaceContainerLow : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.white10 : Colors.grey.shade200,
        ),
      ),
      child: scope.hasMultiDesa
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildScopeMetaBadge(
                        label: scope.hasMultipleKecamatans
                            ? '$kecLabel (Maks. 1 Kec)'
                            : kecLabel,
                        accent: accent,
                        isDark: isDark,
                        tooltip:
                            'Antisipasi data kecamatan: grafik dibatasi 1 kecamatan ($kecLabel) dan dapat dilihat per desa.',
                      ),
                      const SizedBox(width: 8),
                      _buildScopeChip(
                        label: 'Se-Kecamatan',
                        isSelected:
                            scope.isKecamatanAggregate &&
                            _scopeController.seDesaMode,
                        accent: accent,
                        isDark: isDark,
                        onTap: () {
                          setState(() {
                            _scopeController.selectedDesaCode = null;
                            _scopeController.drillDownDusun = null;
                            _scopeController.seDesaMode = true;
                            _selectedItemLabel = null;
                          });
                          _savePreferences();
                          _replayAnimation();
                        },
                      ),
                      const SizedBox(width: 4),
                      _buildScopeChip(
                        label: 'Per Desa',
                        isSelected:
                            scope.isKecamatanAggregate &&
                            !_scopeController.seDesaMode,
                        accent: accent,
                        isDark: isDark,
                        onTap: () {
                          setState(() {
                            _scopeController.selectedDesaCode = null;
                            _scopeController.drillDownDusun = null;
                            _scopeController.seDesaMode = false;
                            _scopeController.compareYear = null;
                            _selectedItemLabel = null;
                          });
                          _savePreferences();
                          _replayAnimation();
                        },
                      ),
                      Container(
                        height: 16,
                        width: 1,
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        color: isDark ? Colors.white24 : Colors.grey.shade300,
                      ),
                      for (final kel in scope.desaCodes)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: _buildScopeChip(
                            label: DhkpGrafikAnalytics.formatDesaLabel(kel),
                            isSelected: scope.effectiveDesaCode == kel,
                            accent: accent,
                            isDark: isDark,
                            onTap: () {
                              setState(() {
                                if (_scopeController.selectedDesaCode == kel) {
                                  _scopeController.selectedDesaCode = null;
                                } else {
                                  _scopeController.selectedDesaCode = kel;
                                }
                                _scopeController.drillDownDusun = null;
                                _scopeController.seDesaMode = false;
                                _selectedItemLabel = null;
                              });
                              _savePreferences();
                              _replayAnimation();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                if (scope.effectiveDesaCode != null) ...[
                  const SizedBox(height: 6),
                  _buildDesaSubScopeRow(
                    scope,
                    accent,
                    isDark,
                    prefixLabel: 'Dalam Desa:',
                  ),
                ],
              ],
            )
          : _buildDesaSubScopeRow(scope, accent, isDark),
    );
  }

  Widget _buildScopeChip({
    required String label,
    required bool isSelected,
    required MaterialColor accent,
    required bool isDark,
    required VoidCallback onTap,
    IconData? leadingIcon,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? accent.withValues(alpha: isDark ? 0.3 : 0.15)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.grey.shade100),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? accent.shade600 : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leadingIcon != null) ...[
              Icon(
                leadingIcon,
                size: 13,
                color: isSelected
                    ? (isDark ? accent.shade200 : accent.shade800)
                    : (isDark ? Colors.grey.shade400 : Colors.grey.shade700),
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? (isDark ? accent.shade200 : accent.shade800)
                    : (isDark ? Colors.grey.shade400 : Colors.grey.shade700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // 4. CONTROL TOOLBAR (PEMILIH DIAGRAM, URUTKAN, BUKA/LIPAT SEMUA)
  // =========================================================================
  Widget _buildControlToolbar(bool isDark, ColorScheme colorScheme) {
    final accent = _themeAccent;
    final tabSpec = DhkpGrafikTabSpec.of(_activeTab);

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Pemilih Jenis Diagram (Batang / Mendatar / Lingkaran / Semua)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: isDark
                  ? colorScheme.surfaceContainerHigh
                  : Colors.grey.shade200,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final style in ChartStyle.values)
                  InkWell(
                    onTap: () => _switchStyle(style),
                    borderRadius: BorderRadius.circular(8),
                    child: AnimatedContainer(
                      duration: AppMotion.resolve(context, AppMotion.component),
                      curve: AppMotion.smoothCurve,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _selectedStyle == style
                            ? (isDark ? colorScheme.surface : Colors.white)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: _selectedStyle == style
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            tabSpec.styleChipIcon(style),
                            size: 14,
                            color: _selectedStyle == style
                                ? accent.shade700
                                : colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            tabSpec.styleChipLabel(style),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: _selectedStyle == style
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: _selectedStyle == style
                                  ? accent.shade700
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),

        // Kanan: Pengurutan & Tombol Lipat/Buka Semua (Wrap aman di 360dp mobile)
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // Mode Pas Layar / Bisa Digeser (Khusus Diagram Batang)
            if (tabSpec.supportsFitColumnBars &&
                (_selectedStyle == ChartStyle.batang ||
                    _selectedStyle == ChartStyle.semua))
              Tooltip(
                message: _fitColumnBars
                    ? 'Mode Pas Layar: Semua blok dirapatkan agar muat dalam satu layar tanpa digeser. Ketuk untuk beralih ke Mode Geser.'
                    : 'Mode Geser: Data dapat digeser secara horizontal dengan mouse atau sentuhan. Ketuk untuk beralih ke Mode Pas Layar.',
                child: InkWell(
                  onTap: () {
                    setState(() => _fitColumnBars = !_fitColumnBars);
                    _savePreferences();
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? colorScheme.surfaceContainerHigh
                          : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _fitColumnBars
                            ? accent.shade600
                            : Colors.transparent,
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _fitColumnBars
                              ? Icons.fit_screen_rounded
                              : Icons.open_with_rounded,
                          size: 15,
                          color: _fitColumnBars
                              ? accent.shade700
                              : colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _fitColumnBars ? 'Pas Layar' : 'Bisa Digeser',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _fitColumnBars
                                ? accent.shade700
                                : (isDark
                                      ? Colors.white
                                      : Colors.grey.shade800),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (tabSpec.supportsSortControl)
              PopupMenuButton<GrafikSortMode>(
                tooltip: 'Urutkan Grafik & Tabel',
                initialValue: _sortMode,
                onSelected: (mode) {
                  setState(() => _sortMode = mode);
                  _savePreferences();
                },
                itemBuilder: (context) => [
                  for (final m in GrafikSortMode.values)
                    PopupMenuItem(
                      value: m,
                      child: Row(
                        children: [
                          Icon(
                            m.icon,
                            size: 16,
                            color: _sortMode == m ? accent.shade700 : null,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            m.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: _sortMode == m
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? colorScheme.surfaceContainerHigh
                        : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.swap_vert_rounded,
                        size: 15,
                        color: accent.shade700,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _sortMode.label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : Colors.grey.shade800,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.arrow_drop_down_rounded, size: 16),
                    ],
                  ),
                ),
              ),

            // Tombol Lipat Semua / Buka Semua
            InkWell(
              onTap: _toggleExpandCollapseAll,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? colorScheme.surfaceContainerHigh
                      : Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _allCollapsed
                          ? Icons.unfold_more_rounded
                          : Icons.unfold_less_rounded,
                      size: 15,
                      color: accent.shade700,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _allCollapsed ? 'Buka Semua' : 'Lipat Semua',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.grey.shade800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // =========================================================================
  // 5. PANEL DETAIL SAAT ITEM GRAFIK DIKLIK (INTERACTIVE SELECTION)
  // =========================================================================
  Widget _buildSelectedDetailBanner(DhkpResolvedScope scope, bool isDark) {
    final tabSpec = DhkpGrafikTabSpec.of(_activeTab);
    final records = scope.murniRecords;
    final groups = tabSpec.isMonthlySeriesTab
        ? DhkpGrafikAnalytics.buildMonthGroups(
            records,
            tahun: _scopeController.selectedTahun,
          )
        : _groupData(scope, records, applySort: false);

    final match = groups
        .where((g) => g.label == _selectedItemLabel)
        .firstOrNull;
    if (match == null) return const SizedBox.shrink();

    final accent = _themeAccent;
    final isDusunItem = match.label.startsWith('Dusun ');
    final dusunNum = isDusunItem
        ? int.tryParse(match.label.replaceFirst('Dusun ', ''))
        : null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [accent.shade900.withValues(alpha: 0.5), Colors.grey.shade900]
              : [accent.shade50, Colors.white],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.shade400, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: accent.shade700,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  match.label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Capaian: ${match.lunasPct.toStringAsFixed(1)}% (${match.lunasNop} dari ${match.totalNop} objek pajak)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : accent.shade900,
                  ),
                ),
              ),
              if (scope.hasMultiDusun &&
                  dusunNum != null &&
                  _scopeController.drillDownDusun == null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                  ),
                  onPressed: () {
                    setState(() {
                      _scopeController.drillDownDusun = dusunNum;
                      _scopeController.seDesaMode = false;
                      _selectedItemLabel = null;
                    });
                    _savePreferences();
                    _replayAnimation();
                  },
                  icon: Icon(
                    Icons.zoom_in_rounded,
                    size: 15,
                    color: accent.shade700,
                  ),
                  label: Text(
                    'Lihat Blok',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: accent.shade700,
                    ),
                  ),
                ),
              if (match.label.startsWith('Desa ') &&
                  _scopeController.selectedDesaCode == null)
                () {
                  final kelMatch =
                      DhkpGrafikAnalytics.resolveDesaCodesInKecamatan(
                            records,
                            '',
                          )
                          .where(
                            (k) =>
                                DhkpGrafikAnalytics.formatDesaLabel(k) ==
                                match.label,
                          )
                          .firstOrNull;
                  if (kelMatch == null) return const SizedBox.shrink();
                  return TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        _scopeController.selectedDesaCode = kelMatch;
                        _scopeController.drillDownDusun = null;
                        _scopeController.seDesaMode = false;
                        _selectedItemLabel = null;
                      });
                      _savePreferences();
                      _replayAnimation();
                    },
                    icon: Icon(
                      Icons.zoom_in_rounded,
                      size: 15,
                      color: accent.shade700,
                    ),
                    label: Text(
                      'Lihat Desa',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: accent.shade700,
                      ),
                    ),
                  );
                }(),
              if (tabSpec.isMonthlySeriesTab) ...[
                () {
                  final mIdx =
                      DhkpGrafikAnalytics.monthNames.indexOf(match.label) + 1;
                  if (mIdx <= 0) return const SizedBox.shrink();
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                          ),
                          onPressed: () {
                            showDhkpRincianBulananDialog(
                              context,
                              allRecords: records,
                              monthIndex: mIdx,
                              tahun: _scopeController.selectedTahun,
                              isDark: isDark,
                            );
                          },
                          icon: const Icon(
                            Icons.receipt_long_rounded,
                            size: 15,
                          ),
                          label: const Text(
                            'Rincian',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                          ),
                          onPressed: () =>
                              _printSingleSelectedMonth(records, mIdx),
                          icon: const Icon(Icons.print_outlined, size: 15),
                          label: const Text(
                            'Cetak Bulan Ini',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                }(),
              ],
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => setState(() => _selectedItemLabel = null),
                icon: const Icon(Icons.close_rounded, size: 18),
                tooltip: 'Tutup rincian',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              _buildMiniDetailStat(
                'Sudah Bayar',
                '${formatRupiah(match.lunasNominal)} (${match.lunasNop} objek)',
                _themeAccent,
                isDark,
              ),
              if (!tabSpec.isMonthlySeriesTab) ...[
                _buildMiniDetailStat(
                  'Belum Bayar',
                  '${formatRupiah(match.belumBayarNominal)} (${match.belumBayarNop} objek)',
                  _themeTertiaryAccent,
                  isDark,
                ),
                _buildMiniDetailStat(
                  'Total Ketetapan',
                  '${formatRupiah(match.totalNominal)} (${match.totalNop} objek)',
                  _themeSecondaryAccent,
                  isDark,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniDetailStat(
    String label,
    String val,
    MaterialColor color,
    bool isDark,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color.shade600,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 11,
            color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
          ),
        ),
        Text(
          val,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.grey.shade900,
          ),
        ),
      ],
    );
  }

  // =========================================================================
  // KOMPONEN KARTU LIPAT DENGAN TOMBOL UNDUH, BAGIKAN, CETAK DI SAMPING PANAH
  // =========================================================================
  Widget _buildCollapsibleSectionCard({
    required String sectionKey,
    required IconData icon,
    required String title,
    required String subtitle,
    required String badgeText,
    required MaterialColor accentColor,
    required bool isDark,
    required List<DhkpGroupInfo> groups,
    required Widget child,
  }) {
    final isCollapsed = _collapsedSections.contains(sectionKey);
    final boundaryKey = _getBoundaryKey(sectionKey);
    final supportsFitColumnBars = DhkpGrafikTabSpec.of(
      _activeTab,
    ).supportsFitColumnBars;

    return Card(
      elevation: isCollapsed ? 0.5 : 2,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isCollapsed
              ? (isDark ? Colors.white12 : Colors.grey.shade300)
              : accentColor.withValues(alpha: isDark ? 0.35 : 0.25),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _toggleSection(sectionKey),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isCollapsed
                    ? Colors.transparent
                    : accentColor.withValues(alpha: isDark ? 0.08 : 0.04),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(
                        alpha: isDark ? 0.22 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(icon, size: 17, color: accentColor.shade700),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          isCollapsed
                              ? 'Terlipat • $badgeText'
                              : '$subtitle • $badgeText',
                          style: TextStyle(
                            fontSize: 10,
                            color: isDark
                                ? Colors.grey.shade400
                                : Colors.grey.shade600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (sectionKey == 'batang' && supportsFitColumnBars) ...[
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: const EdgeInsets.all(4),
                      tooltip: _fitColumnBars
                          ? 'Beralih ke Mode Geser (Lebarkan batang)'
                          : 'Beralih ke Mode Pas Layar (Rapatkan semua blok)',
                      icon: Icon(
                        _fitColumnBars
                            ? Icons.fit_screen_rounded
                            : Icons.open_with_rounded,
                        size: 18,
                        color: _fitColumnBars
                            ? accentColor.shade700
                            : (isDark
                                  ? Colors.grey.shade300
                                  : Colors.grey.shade700),
                      ),
                      onPressed: () {
                        setState(() => _fitColumnBars = !_fitColumnBars);
                        _savePreferences();
                      },
                    ),
                  ],
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: const EdgeInsets.all(4),
                    tooltip: 'Unduh Grafik',
                    icon: Icon(
                      Icons.download_outlined,
                      size: 18,
                      color: isDark
                          ? Colors.grey.shade300
                          : accentColor.shade700,
                    ),
                    onPressed: () => _handleDownloadSection(
                      sectionKey: sectionKey,
                      title: title,
                      subtitle: subtitle,
                      groups: groups,
                    ),
                  ),
                  if (Platform.isAndroid)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: const EdgeInsets.all(4),
                      tooltip: 'Bagikan Grafik (Gambar / PDF)',
                      icon: Icon(
                        Icons.share_outlined,
                        size: 17,
                        color: isDark
                            ? Colors.grey.shade300
                            : accentColor.shade700,
                      ),
                      onPressed: () => _handleShareSection(
                        sectionKey: sectionKey,
                        title: title,
                        subtitle: subtitle,
                        groups: groups,
                      ),
                    ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: const EdgeInsets.all(4),
                    tooltip: 'Cetak Grafik',
                    icon: Icon(
                      Icons.print_outlined,
                      size: 18,
                      color: isDark
                          ? Colors.grey.shade300
                          : accentColor.shade700,
                    ),
                    onPressed: () => _handlePrintSection(
                      sectionKey: sectionKey,
                      title: title,
                      subtitle: subtitle,
                      groups: groups,
                    ),
                  ),
                  const SizedBox(width: 2),
                  AnimatedRotation(
                    turns: isCollapsed ? 0.0 : 0.5,
                    duration: AppMotion.resolve(context, AppMotion.dialog),
                    curve: AppMotion.smoothCurve,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 22,
                      color: accentColor.shade700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Builder(
            builder: (ctx) {
              final expandedSection = RepaintBoundary(
                key: boundaryKey,
                child: Container(
                  color: isDark ? Theme.of(ctx).cardColor : Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: child,
                ),
              );
              if (AppMotion.isReducedMotion(ctx)) {
                return isCollapsed
                    ? const SizedBox(width: double.infinity, height: 0)
                    : expandedSection;
              }
              return AnimatedCrossFade(
                firstChild: const SizedBox(width: double.infinity, height: 0),
                secondChild: expandedSection,
                crossFadeState: isCollapsed
                    ? CrossFadeState.showFirst
                    : CrossFadeState.showSecond,
                duration: AppMotion.page,
                sizeCurve: AppMotion.smoothCurve,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBottomComparisonControl({
    required DhkpResolvedScope scope,
    required bool isDark,
    required bool canCompare,
    required String? activeCompareYear,
  }) {
    final selectedTahun = _scopeController.selectedTahun;
    final years = scope.availableYears;
    final candidateYears = years.where((y) => y != selectedTahun).toList();
    final suggestedYear = _scopeController.suggestDefaultCompareYear(years);
    final accent = _themeAccent;

    if (candidateYears.isEmpty || suggestedYear == null) {
      return Semantics(
        container: true,
        button: true,
        label: 'Bandingkan Tahun (perlu minimal 2 tahun data)',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _applyCompareYear(selectedTahun, scope: scope),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.grey.shade300,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.compare_arrows_rounded,
                    size: 14,
                    color: isDark ? Colors.grey.shade500 : Colors.grey.shade600,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Bandingkan',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? Colors.grey.shade400
                          : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final palette = DhkpGrafikAnalytics.trendSeriesPalette(isDark: isDark);
    final compareColor = palette.length > 1
        ? palette[1]
        : (isDark ? _themeAccent.shade200 : _themeAccent.shade700);

    List<PopupMenuEntry<String>> buildMenuItems({required bool includeClear}) {
      return [
        PopupMenuItem<String>(
          enabled: false,
          height: 30,
          child: Text(
            !canCompare
                ? 'Bandingkan di ${scope.isKecamatanAggregate ? "Se-Kecamatan" : (scope.isKedusunanScope ? "Se-Kedusunan" : "Se-Desa")} vs $selectedTahun'
                : 'Bandingkan $selectedTahun dengan:',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isDark ? accent.shade200 : accent.shade700,
            ),
          ),
        ),
        const PopupMenuDivider(height: 6),
        for (final y in candidateYears)
          PopupMenuItem<String>(
            value: y,
            height: 36,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  activeCompareYear == y
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 15,
                  color: activeCompareYear == y
                      ? compareColor
                      : Colors.grey.shade500,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'vs $y',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: activeCompareYear == y
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
                if (y == suggestedYear) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: isDark ? 0.25 : 0.12),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      'Tahun lalu',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? accent.shade100 : accent.shade800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (includeClear) ...[
          const PopupMenuDivider(height: 6),
          PopupMenuItem<String>(
            value: '__clear__',
            height: 34,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.close_rounded,
                  size: 15,
                  color: isDark ? Colors.red.shade300 : Colors.red.shade700,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Hentikan perbandingan',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.red.shade300 : Colors.red.shade700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ];
    }

    if (activeCompareYear == null) {
      return Semantics(
        container: true,
        child: Material(
          color: Colors.transparent,
          child: Container(
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.18 : 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: accent.withValues(alpha: isDark ? 0.42 : 0.28),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: () => _applyCompareYear(suggestedYear, scope: scope),
                  child: Padding(
                    padding: const EdgeInsets.only(
                      left: 10,
                      right: 8,
                      top: 6,
                      bottom: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.compare_arrows_rounded,
                          size: 14,
                          color: isDark ? accent.shade200 : accent.shade700,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Bandingkan',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? accent.shade100 : accent.shade800,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(
                              alpha: isDark ? 0.28 : 0.14,
                            ),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            'vs $suggestedYear',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: isDark ? accent.shade100 : accent.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  width: 1,
                  height: 20,
                  color: accent.withValues(alpha: isDark ? 0.35 : 0.22),
                ),
                PopupMenuButton<String>(
                  tooltip: '',
                  padding: EdgeInsets.zero,
                  position: PopupMenuPosition.over,
                  constraints: const BoxConstraints(
                    minWidth: 200,
                    maxWidth: 320,
                  ),
                  onSelected: (value) => _applyCompareYear(value, scope: scope),
                  itemBuilder: (_) => buildMenuItems(includeClear: false),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: isDark ? accent.shade100 : accent.shade800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            color: compareColor.withValues(alpha: isDark ? 0.16 : 0.10),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: compareColor.withValues(alpha: isDark ? 0.55 : 0.45),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PopupMenuButton<String>(
                tooltip: '',
                padding: EdgeInsets.zero,
                position: PopupMenuPosition.over,
                constraints: const BoxConstraints(minWidth: 200, maxWidth: 320),
                onSelected: (value) {
                  if (value == '__clear__') {
                    _applyCompareYear(null, scope: scope);
                  } else {
                    _applyCompareYear(value, scope: scope);
                  }
                },
                itemBuilder: (_) => buildMenuItems(includeClear: true),
                child: Padding(
                  padding: const EdgeInsets.only(
                    left: 10,
                    right: 6,
                    top: 6,
                    bottom: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 15,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (int i = 0; i < 3; i++)
                              Container(
                                width: 3.6,
                                height: 2.2,
                                decoration: BoxDecoration(
                                  color: compareColor,
                                  borderRadius: BorderRadius.circular(1),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'vs $activeCompareYear',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : Colors.grey.shade900,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: isDark
                            ? Colors.grey.shade200
                            : Colors.grey.shade800,
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                width: 1,
                height: 20,
                color: compareColor.withValues(alpha: isDark ? 0.35 : 0.30),
              ),
              Tooltip(
                message: 'Hentikan perbandingan tahun',
                child: InkWell(
                  onTap: () => _applyCompareYear(null, scope: scope),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 6,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 15,
                      color: isDark
                          ? Colors.grey.shade200
                          : Colors.grey.shade700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
