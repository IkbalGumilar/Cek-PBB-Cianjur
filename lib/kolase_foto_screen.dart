import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import 'blok_data_store.dart';
import 'dkhp_package_helper.dart';
import 'document_preview_screen.dart';
import 'download_helper.dart';
import 'feature_tour/feature_tour.dart';
import 'image_crop_helper.dart';
import 'kolase/kolase_widgets.dart';
import 'kolase_foto_exporter.dart';
import 'unity_lerp_widgets.dart';
import 'user_friendly_error.dart';

/// Layar untuk membuat dan mencetak kolase foto dokumentasi penyerahan SPPT.
///
/// Fitur:
/// 1. Tampilan antarmuka ala *Photo Grid Merger* dengan canvas preview gelap.
/// 2. Pilihan template grid: 1x2, 2x1, 2x2, 2x3, 3x2, 3x3.
/// 3. Cetak 1 Wilayah Penuh atau Per-Blok tertentu.
/// 4. Judul HANYA muncul di halaman pertama di bagian paling atas.
/// 5. Dokumen PDF ukuran standar F4 (Folio).
/// 6. Dapat dicetak langsung, dibagikan, dan disimpan ke `Android/media/id.cianjur.pbb/files/`.
class KolaseFotoScreen extends StatefulWidget {
  final String? initialBlok;
  final List<String> bloks;

  const KolaseFotoScreen({super.key, this.initialBlok, this.bloks = const []});

  @override
  State<KolaseFotoScreen> createState() => _KolaseFotoScreenState();
}

class _KolaseFotoScreenState extends State<KolaseFotoScreen> {
  late String _selectedBlok;
  KolaseGridTemplate _template = KolaseGridTemplate.grid3x3;
  bool _loading = true;
  bool _busyExport = false;
  String _busyExportMessage = 'Menyiapkan dokumen PDF F4...';

  final List<File> _photoFiles = [];
  final List<Uint8List> _photoBytes = [];

  final PageController _pageController = PageController();
  int _currentPreviewPage = 0;

  final _filterBlokKey = GlobalKey(debugLabel: 'tour_kolase_filter_blok');
  final _previewCanvasKey = GlobalKey(debugLabel: 'tour_kolase_preview_canvas');
  final _templateGridBarKey = GlobalKey(debugLabel: 'tour_kolase_template_bar');
  final _bottomActionRowKey = GlobalKey(
    debugLabel: 'tour_kolase_bottom_actions',
  );

  @override
  void initState() {
    super.initState();
    _selectedBlok =
        (widget.initialBlok == null ||
            widget.initialBlok!.isEmpty ||
            widget.initialBlok == 'Semua' ||
            widget.initialBlok == 'Semua Blok')
        ? 'Semua'
        : widget.initialBlok!;
    _loadPhotos();
  }

  @override
  void dispose() {
    FeatureTourController.dismissActiveTour();
    _pageController.dispose();
    super.dispose();
  }

  void showTour() {
    if (!mounted || _loading) return;
    FeatureTourController.showTour(
      context: context,
      tourId: 'kolase_foto_screen',
      steps: _buildTourSteps(),
    );
  }

  List<FeatureTourStep> _buildTourSteps() {
    return [
      FeatureTourStep(
        targetKey: _filterBlokKey,
        title: 'Pilihan Blok Foto Dokumentasi',
        description:
            'Pilih apakah Anda ingin menggabungkan foto STTS dari seluruh blok sekaligus (1 Wilayah Penuh) atau hanya dari satu Blok tertentu saja.',
        icon: Icons.filter_list_rounded,
      ),
      FeatureTourStep(
        targetKey: _previewCanvasKey,
        title: 'Pratinjau Lembar Kertas F4 (Folio)',
        description:
            'Menampilkan susunan foto dokumentasi yang sudah dipotong rapi berbentuk persegi di atas lembaran kertas ukuran F4. '
            'Geser ke kiri atau kanan jika jumlah foto menghasilkan lebih dari satu halaman.',
        actionHint:
            'Judul laporan hanya ditampilkan pada bagian paling atas halaman pertama.',
        icon: Icons.auto_awesome_mosaic_outlined,
      ),
      FeatureTourStep(
        targetKey: _templateGridBarKey,
        title: 'Pilihan Tata Letak Kotak Foto',
        description:
            'Pilih jumlah susunan foto per halaman kertas sesuai kebutuhan Anda, mulai dari 2 foto per halaman (1x2) hingga 9 foto per halaman (3x3).',
        actionHint:
            'Susunan 3x3 memuat paling banyak foto dalam satu lembar kertas F4.',
        icon: Icons.grid_view_rounded,
      ),
      FeatureTourStep(
        targetKey: _bottomActionRowKey,
        title: isDesktopPlatform
            ? 'Simpan PDF, Cetak, Buka Eksternal & Pratinjau'
            : 'Simpan PDF, Cetak, Bagikan & Pratinjau',
        description: isDesktopPlatform
            ? '• Simpan PDF: Menyimpan dokumen PDF kolase ke perangkat.\n'
              '• Cetak: Mencetak lembaran kolase langsung ke printer.\n'
              '• Buka Eksternal: Membuka berkas PDF di aplikasi lain.\n'
              '• Tombol Centang Hijau: Membuka tampilan pratinjau PDF penuh.'
            : '• Simpan PDF: Menyimpan dokumen PDF kolase ke perangkat.\n'
              '• Cetak: Mencetak lembaran kolase langsung ke printer.\n'
              '• Bagikan: Mengirim berkas PDF kolase ke WhatsApp atau aplikasi lain.\n'
              '• Tombol Centang Hijau: Membuka tampilan pratinjau PDF layar penuh.',
        icon: Icons.print_rounded,
      ),
    ];
  }

  /// Memuat foto-foto dokumentasi dari BlokDataStore lokal sesuai blok yang dipilih.
  Future<void> _loadPhotos() async {
    setState(() => _loading = true);
    _photoFiles.clear();
    _photoBytes.clear();

    try {
      final records = await BlokDataStore.instance.loadAll();
      final photosDir = await DhkpPackageHelper.photosDirectory();
      final photoNames = await DhkpPackageHelper.refreshPhotoNamesCache();

      final filteredRecords = (_selectedBlok == 'Semua')
          ? records
          : records.where((r) => r.blok == _selectedBlok).toList();

      final seenFiles = <String>{};

      for (final r in filteredRecords) {
        final photo = DhkpPackageHelper.findPhotoForNopSync(
          r.nop,
          customFileName: r.namaFoto,
          photosDir: photosDir,
          cachedNames: photoNames,
        );

        if (photo != null && await photo.exists()) {
          final canonical = photo.path.toLowerCase();
          if (!seenFiles.contains(canonical)) {
            seenFiles.add(canonical);
            _photoFiles.add(photo);
            try {
              final bytes = await photo.readAsBytes();
              if (bytes.isNotEmpty) {
                final squareBytes = await ImageCropHelper.cropToSquareAsync(
                  bytes,
                );
                _photoBytes.add(squareBytes);
              }
            } catch (_) {}
          }
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _loading = false;
        _currentPreviewPage = 0;
      });
      FeatureTourController.startTourIfNeeded(
        context: context,
        tourId: 'kolase_foto_screen',
        steps: _buildTourSteps(),
      );
    }
  }

  String get _pdfFileName {
    final cleanBlok = _selectedBlok == 'Semua'
        ? 'semua_wilayah'
        : 'blok_$_selectedBlok';
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    return 'Dokumentasi_SPPT_${cleanBlok}_$stamp.pdf';
  }

  Future<Uint8List> _generatePdfBytes() {
    return KolaseFotoExporter.buildPdf(
      imageBytesList: _photoBytes,
      template: _template,
      blok: _selectedBlok == 'Semua' ? null : _selectedBlok,
      alreadyCropped: true,
    );
  }

  /// Template Method terpusat untuk seluruh aksi ekspor PDF kolase (pratinjau,
  /// simpan ke perangkat, cetak langsung, dan bagikan/buka eksternal).
  Future<void> _executePdfAction({
    required String emptyMessage,
    required String busyMessage,
    required String errorPrefix,
    required Future<void> Function(
      Uint8List pdfBytes,
      String fileName,
      ScaffoldMessengerState messenger,
    )
    action,
  }) async {
    if (_photoBytes.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(emptyMessage)));
      return;
    }

    setState(() {
      _busyExport = true;
      _busyExportMessage = busyMessage;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final pdfBytes = await _generatePdfBytes();
      await action(pdfBytes, _pdfFileName, messenger);
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('$errorPrefix: ${friendlyErrorMessage(e)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyExport = false);
    }
  }

  Future<void> _bukaPratinjauLengkap() => _executePdfAction(
    emptyMessage: 'Belum ada foto dokumentasi untuk dicetak.',
    busyMessage: 'Menyusun pratinjau kolase PDF F4...',
    errorPrefix: 'Gagal membuat dokumen PDF',
    action: (pdfBytes, fileName, _) async {
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              DocumentPreviewScreen(pdfBytes: pdfBytes, fileName: fileName),
        ),
      );
    },
  );

  Future<void> _simpanKeMedia() => _executePdfAction(
    emptyMessage: 'Belum ada foto dokumentasi untuk disimpan.',
    busyMessage: 'Menyimpan dokumen PDF F4 ke perangkat...',
    errorPrefix: 'Gagal menyimpan dokumen',
    action: (pdfBytes, fileName, messenger) async {
      final savedPath = await DownloadHelper.saveBytes(
        pdfBytes,
        fileName,
        subfolder: 'files',
      );
      if (savedPath == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Dokumen PDF berhasil disimpan: ${friendlyFileName(savedPath)}',
          ),
          backgroundColor: Colors.teal[800],
          duration: const Duration(seconds: 4),
        ),
      );
    },
  );

  Future<void> _cetakLangsung() => _executePdfAction(
    emptyMessage: 'Belum ada foto dokumentasi untuk dicetak.',
    busyMessage: 'Menyiapkan dokumen F4 untuk dicetak...',
    errorPrefix: 'Gagal membuka printer',
    action: (pdfBytes, fileName, _) => Printing.layoutPdf(
      onLayout: (format) async => pdfBytes,
      name: fileName,
    ),
  );

  Future<void> _bagikanPdf() => _executePdfAction(
    emptyMessage: isDesktopPlatform
        ? 'Belum ada foto dokumentasi untuk dibuka.'
        : 'Belum ada foto dokumentasi untuk dibagikan.',
    busyMessage: isDesktopPlatform
        ? 'Menyiapkan dokumen PDF F4 untuk dibuka...'
        : 'Menyiapkan dokumen PDF F4 untuk dibagikan...',
    errorPrefix: isDesktopPlatform
        ? 'Gagal membuka dokumen'
        : 'Gagal membagikan dokumen',
    action: (pdfBytes, fileName, _) =>
        Printing.sharePdf(bytes: pdfBytes, filename: fileName),
  );

  List<Uint8List> _imagesForPage(int pageIndex) {
    final capacity = _template.capacity;
    final startIndex = pageIndex * capacity;
    final endIndex = (startIndex + capacity > _photoBytes.length)
        ? _photoBytes.length
        : startIndex + capacity;
    return _photoBytes.sublist(startIndex, endIndex);
  }

  @override
  Widget build(BuildContext context) {
    final totalCapacity = _template.capacity;
    final totalPages = _photoBytes.isEmpty
        ? 1
        : (_photoBytes.length / totalCapacity).ceil();
    final judul = KolaseFotoExporter.formatJudul(
      blok: _selectedBlok == 'Semua' ? null : _selectedBlok,
    );

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyP, control: true):
            _cetakLangsung,
        const SingleActivator(LogicalKeyboardKey.keyP, meta: true):
            _cetakLangsung,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: const Color(0xFF1E1E1E),
          appBar: AppBar(
            backgroundColor: const Color(0xFF262626),
            foregroundColor: Colors.white,
            elevation: 0,
            title: const Text(
              'Gabungkan Beberapa Gambar',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            actions: [
              PopupMenuButton<String>(
                key: _filterBlokKey,
                tooltip: 'Pilih Cakupan Blok / Wilayah',
                icon: const Icon(Icons.filter_list_rounded),
                initialValue: _selectedBlok,
                onSelected: (val) {
                  if (val != _selectedBlok) {
                    setState(() => _selectedBlok = val);
                    _loadPhotos();
                  }
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 'Semua',
                    child: Text('Semua Blok (1 Wilayah Penuh)'),
                  ),
                  const PopupMenuDivider(),
                  for (final b in widget.bloks)
                    PopupMenuItem(value: b, child: Text('Blok $b')),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Muat Ulang Foto Dokumentasi',
                onPressed: _busyExport ? null : _loadPhotos,
              ),
              FeatureTourHelpButton(onPressed: showTour, color: Colors.white),
            ],
          ),
          body: Column(
            children: [
              KolaseScopeSubHeader(
                selectedBlok: _selectedBlok,
                photoCount: _photoBytes.length,
              ),
              SmoothActivityBanner(
                isActive: _busyExport,
                message: _busyExportMessage,
                icon: Icons.picture_as_pdf_outlined,
                accentColor: Colors.tealAccent.shade700,
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              ),
              Expanded(
                key: _previewCanvasKey,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: _loading
                      ? const SmoothLoadingCard(
                          key: ValueKey('kolase-loading'),
                          isDarkCanvas: true,
                          icon: Icons.auto_awesome_mosaic_outlined,
                          title: 'Memuat Gambar Dokumentasi',
                          subtitle:
                              'Menyiapkan & memotong gambar dokumentasi ke rasio persegi 1:1...',
                          badgeText: 'Memuat gambar dokumentasi',
                        )
                      : _photoBytes.isEmpty
                      ? KolaseEmptyState(
                          key: const ValueKey('kolase-empty'),
                          selectedBlok: _selectedBlok,
                          onReload: _loadPhotos,
                        )
                      : Column(
                          key: const ValueKey('kolase-content'),
                          children: [
                            Expanded(
                              child: PageView.builder(
                                controller: _pageController,
                                itemCount: totalPages,
                                onPageChanged: (idx) {
                                  setState(() => _currentPreviewPage = idx);
                                },
                                itemBuilder: (context, pageIdx) {
                                  return KolaseF4PagePreview(
                                    pageImages: _imagesForPage(pageIdx),
                                    template: _template,
                                    isFirstPage: pageIdx == 0,
                                    judul: judul,
                                  );
                                },
                              ),
                            ),
                            if (totalPages > 1)
                              KolasePageIndicator(
                                currentPage: _currentPreviewPage,
                                totalPages: totalPages,
                                onPrevious: _currentPreviewPage > 0
                                    ? () => _pageController.previousPage(
                                        duration: const Duration(
                                          milliseconds: 300,
                                        ),
                                        curve: Curves.easeInOut,
                                      )
                                    : null,
                                onNext: _currentPreviewPage < totalPages - 1
                                    ? () => _pageController.nextPage(
                                        duration: const Duration(
                                          milliseconds: 300,
                                        ),
                                        curve: Curves.easeInOut,
                                      )
                                    : null,
                              ),
                          ],
                        ),
                ),
              ),
              KolaseBottomToolbar(
                selectedTemplate: _template,
                busyExport: _busyExport,
                templateGridBarKey: _templateGridBarKey,
                bottomActionRowKey: _bottomActionRowKey,
                onTemplateSelected: (template) {
                  if (_template != template) {
                    setState(() {
                      _template = template;
                      _currentPreviewPage = 0;
                    });
                  }
                },
                onSavePdf: _simpanKeMedia,
                onPrintDirect: _cetakLangsung,
                onSharePdf: _bagikanPdf,
                onOpenFullPreview: _bukaPratinjauLengkap,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
