import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:printing/printing.dart';

import 'base_table_exporter.dart';
import 'pdf/pdf_text_engine.dart';
import 'pdf/pdf_viewer_widgets.dart';
import 'pdf/pdf_zoom_controller.dart';
import 'user_friendly_error.dart';
import 'viewers/sandboxed_viewer_state.dart';

export 'pdf/pdf_zoom_controller.dart' show DesktopPdfScrollPhysics;

/// Pembaca Dokumen PDF bergaya Google PDF Viewer (Camelot):
/// 1. **Lapisan Teks Presisi Dapat Dipilih & Disalin (Selectable Text Layer)**:
///    Teks di atas kanvas PDF dipetakan per kata/kolom oleh [PdfDocumentTextEngine]
///    sehingga dapat langsung diblok/disalin di atas halaman PDF (`SelectionArea`).
/// 2. **Cetak Langsung Driver OS di Desktop (Direct Print Driver)**:
///    Memanggil dialog driver printer sistem operasi secara langsung di PC/Desktop
///    maupun lewat pintasan `Ctrl + P`.
/// 3. **UX Navigasi & Zoom Halus ala Camelot / Google PDF**:
///    Dikelola oleh [PdfZoomController] (double-tap zoom, Ctrl+Scroll, focal zoom)
///    serta [PdfFastScrollbar] dan [PdfBottomDock].
/// 4. **Validasi Keamanan & Mode Kotak Pasir (Sandboxed)**:
///    Verifikasi magic bytes `%PDF-`, batas ukuran 150 MB, dan siklus hidup
///    [SandboxedViewerState].
class DocumentPreviewScreen extends StatefulWidget {
  final Uint8List? pdfBytes;
  final File? pdfFile;
  final String fileName;
  final bool isExternal;

  const DocumentPreviewScreen({
    super.key,
    this.pdfBytes,
    this.pdfFile,
    required this.fileName,
    this.isExternal = false,
  }) : assert(
         pdfBytes != null || pdfFile != null,
         'Salah satu dari pdfBytes atau pdfFile wajib disediakan.',
       );

  /// Override khusus pengujian untuk mensimulasikan platform Desktop/Mobile.
  @visibleForTesting
  static bool? debugIsDesktopOverride;

  /// Handler kustom khusus pengujian ketika mencetak langsung ke driver OS.
  @visibleForTesting
  static Future<void> Function(Uint8List pdfBytes, String fileName)?
  debugPrintHandler;

  /// Apakah aplikasi sedang berjalan pada perangkat Desktop (Windows, Linux, macOS).
  static bool get isDesktop {
    if (debugIsDesktopOverride != null) return debugIsDesktopOverride!;
    return !kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
  }

  /// Pada PC/Desktop, langsung memanggil driver printer bawaan OS (`Printing.layoutPdf`)
  /// tanpa membuka layar pratinjau terlebih dahulu. Pada perangkat Mobile, membuka
  /// layar pratinjau dokumen PDF.
  static Future<void> printOrPreview(
    BuildContext context, {
    required Uint8List pdfBytes,
    required String fileName,
    PdfPageFormat? format,
  }) async {
    if (isDesktop) {
      if (debugPrintHandler != null) {
        await debugPrintHandler!(pdfBytes, fileName);
        return;
      }
      await Printing.layoutPdf(
        onLayout: (_) async => pdfBytes,
        name: fileName,
        format: format ?? PdfPageFormat.standard,
      );
      return;
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            DocumentPreviewScreen(pdfBytes: pdfBytes, fileName: fileName),
      ),
    );
  }

  /// Mengekstrak segmen teks terpetakan per kata/kolom pada halaman PDF
  /// untuk keperluan pengujian unit (`@visibleForTesting`).
  @visibleForTesting
  static List<({String text, Rect normalizedBounds})>
  extractTightSelectableSpansForTest(Uint8List pdfBytes, {int pageIndex = 0}) {
    return PdfDocumentTextEngine.extractTightSelectableSpans(
      pdfBytes,
      pageIndex: pageIndex,
    );
  }

  /// Batas ukuran maksimal berkas PDF yang aman diproses dalam memori (150 MB).
  static const int maxSafePdfSizeBytes = 150 * 1024 * 1024;

  /// Memeriksa header magic bytes `%PDF-` untuk memastikan berkas benar-benar format PDF.
  static bool hasPdfHeader(List<int> bytes) {
    if (bytes.length < 5) return false;
    return bytes[0] == 0x25 && // %
        bytes[1] == 0x50 && // P
        bytes[2] == 0x44 && // D
        bytes[3] == 0x46 && // F
        bytes[4] == 0x2D; // -
  }

  /// Membuka berkas [File] PDF eksternal secara aman dan menampilkannya di pembaca.
  static Future<void> openPdfFile(
    BuildContext context,
    File file, {
    String? title,
    bool isExternal = false,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (!await file.exists()) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Berkas PDF tidak ditemukan atau sudah dipindahkan.'),
          ),
        );
        return;
      }

      final fileSize = await file.length();
      if (fileSize > maxSafePdfSizeBytes) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Ukuran berkas PDF terlalu besar (maksimal 150 MB).'),
          ),
        );
        return;
      }

      final raf = await file.open(mode: FileMode.read);
      final header = await raf.read(5);
      await raf.close();

      if (!hasPdfHeader(header)) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Format berkas tidak valid atau bukan dokumen PDF asli.',
            ),
          ),
        );
        return;
      }

      final fileName = title ?? file.uri.pathSegments.last;
      if (!context.mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DocumentPreviewScreen(
            pdfFile: file,
            fileName: fileName,
            isExternal: isExternal,
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
                fallback: 'Gagal membuka dokumen PDF.',
              ),
            ),
          ),
        );
      }
    }
  }

  /// Membuka dialog pemilih berkas untuk memilih dan membaca PDF lokal perangkat.
  static Future<void> pickAndOpenPdf(BuildContext context) async {
    try {
      final picked = await SafeFilePicker.pickSingleFile(
        allowedExtensions: const ['pdf'],
      );
      if (picked == null || !context.mounted) return;
      await openPdfFile(context, picked.file, title: picked.name);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
                fallback: 'Gagal memilih berkas PDF.',
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  State<DocumentPreviewScreen> createState() => _DocumentPreviewScreenState();
}

class _DocumentPreviewScreenState
    extends SandboxedViewerState<DocumentPreviewScreen>
    with SingleTickerProviderStateMixin {
  Uint8List? _loadedBytes;
  bool _isLoading = false;
  String? _errorMessage;
  bool _isFullscreen = false;

  final GlobalKey _viewportKey = GlobalKey(debugLabel: 'pdf_viewport');
  late final PdfZoomController _zoomController;
  final PdfDocumentTextEngine _textEngine = PdfDocumentTextEngine();

  final ScrollController _pageScrollController = ScrollController();
  final List<GlobalKey> _pageKeys = [];

  final ValueNotifier<int> _currentPageNotifier = ValueNotifier<int>(1);
  final ValueNotifier<int> _totalPagesNotifier = ValueNotifier<int>(1);
  final ValueNotifier<bool> _showPageIndicatorNotifier = ValueNotifier<bool>(
    true,
  );
  final ValueNotifier<double> _scrollFractionNotifier = ValueNotifier<double>(
    0.0,
  );
  final ValueNotifier<bool> _isDraggingScrollbarNotifier = ValueNotifier<bool>(
    false,
  );
  Timer? _pageIndicatorTimer;

  bool _isSearchOpen = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  @override
  bool get isExternalViewer => widget.isExternal;

  @override
  bool handleViewerBack() {
    if (_isSearchOpen) {
      _closeSearch();
      return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _zoomController = PdfZoomController(
      vsync: this,
      viewportSizeProvider: _viewportSize,
    );
    _pageScrollController.addListener(_updateCurrentPageOnScroll);
    if (widget.pdfBytes != null) {
      _loadedBytes = widget.pdfBytes;
      _extractDocumentTextAsync();
    } else if (widget.pdfFile != null) {
      _loadFileBytes();
    }
  }

  Size _viewportSize() {
    final ctx = _viewportKey.currentContext;
    if (ctx != null) {
      final box = ctx.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) return box.size;
    }
    return MediaQuery.sizeOf(context);
  }

  Future<void> _loadFileBytes() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final bytes = await widget.pdfFile!.readAsBytes();
      if (!DocumentPreviewScreen.hasPdfHeader(bytes)) {
        throw const FormatException(
          'Format berkas tidak valid atau bukan dokumen PDF asli.',
        );
      }
      if (mounted) {
        setState(() {
          _loadedBytes = bytes;
          _isLoading = false;
        });
        _extractDocumentTextAsync();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = friendlyErrorMessage(
            e,
            fallback: 'Gagal membaca dokumen PDF.',
          );
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _extractDocumentTextAsync() async {
    final bytes = _loadedBytes;
    if (bytes == null) return;
    await _textEngine.loadDocument(
      bytes,
      isActive: () => mounted,
      onPageCountResolved: (count) => _totalPagesNotifier.value = count,
      onProgressUpdate: () {
        if (mounted) setState(() {});
      },
    );
  }

  void _updateCurrentPageOnScroll() {
    if (!mounted) return;
    if (_pageScrollController.hasClients) {
      final maxExtent = _pageScrollController.position.maxScrollExtent;
      final pixels = _pageScrollController.position.pixels;
      final fraction = maxExtent > 0
          ? (pixels / maxExtent).clamp(0.0, 1.0)
          : 0.0;
      _scrollFractionNotifier.value = fraction;
    }

    if (_pageKeys.isEmpty) return;
    int foundPage = 1;
    for (int i = 0; i < _pageKeys.length; i++) {
      final ctx = _pageKeys[i].currentContext;
      if (ctx != null) {
        final box = ctx.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize) {
          final pos = box.localToGlobal(Offset.zero);
          if (pos.dy <= 360) {
            foundPage = i + 1;
          }
        }
      }
    }
    if (_currentPageNotifier.value != foundPage) {
      _currentPageNotifier.value = foundPage;
    }
    _triggerPageIndicatorVisibility();
  }

  void _triggerPageIndicatorVisibility() {
    if (!_showPageIndicatorNotifier.value) {
      _showPageIndicatorNotifier.value = true;
    }
    _pageIndicatorTimer?.cancel();
    _pageIndicatorTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted && !_isDraggingScrollbarNotifier.value) {
        _showPageIndicatorNotifier.value = false;
      }
    });
  }

  void _jumpToPage(int pageIndex) {
    final total = _totalPagesNotifier.value;
    if (pageIndex < 0 || pageIndex >= total) return;

    if (pageIndex < _pageKeys.length) {
      final pageCtx = _pageKeys[pageIndex].currentContext;
      if (pageCtx != null) {
        Scrollable.ensureVisible(
          pageCtx,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: 0.05,
        );
        _currentPageNotifier.value = pageIndex + 1;
        _triggerPageIndicatorVisibility();
        return;
      }
    }

    if (_pageScrollController.hasClients && total > 1) {
      final maxScroll = _pageScrollController.position.maxScrollExtent;
      final targetOffset = (pageIndex / (total - 1)) * maxScroll;
      _pageScrollController.animateTo(
        targetOffset.clamp(0.0, maxScroll),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
      _currentPageNotifier.value = pageIndex + 1;
      _triggerPageIndicatorVisibility();
    }
  }

  Future<void> _showJumpToPageDialog() async {
    final total = _totalPagesNotifier.value;
    if (total <= 1) return;
    final controller = TextEditingController(
      text: '${_currentPageNotifier.value}',
    );
    int? result;
    try {
      result = await showDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Lompat ke Halaman'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Nomor Halaman (1 - $total)',
              hintText: 'Contoh: 1',
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (val) => Navigator.pop(ctx, int.tryParse(val)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(ctx, int.tryParse(controller.text)),
              child: const Text('Lompat'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
    if (!mounted) return;
    if (result != null && result >= 1 && result <= total) {
      _jumpToPage(result - 1);
    }
  }

  void _openSearch() {
    setState(() => _isSearchOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _searchFocusNode.requestFocus();
    });
  }

  void _closeSearch() {
    setState(() {
      _isSearchOpen = false;
      _textEngine.clearSearch();
      _searchController.clear();
    });
  }

  void _performSearch(String query) {
    final results = _textEngine.search(query);
    if (results.isNotEmpty) {
      _scrollToMatch(results.first);
    }
    setState(() {});
  }

  void _nextMatch() {
    final match = _textEngine.nextMatch();
    if (match == null) return;
    setState(() {});
    _scrollToMatch(match);
  }

  void _prevMatch() {
    final match = _textEngine.prevMatch();
    if (match == null) return;
    setState(() {});
    _scrollToMatch(match);
  }

  void _scrollToMatch(PdfSearchMatch match) {
    if (match.pageIndex < _pageKeys.length) {
      final pageCtx = _pageKeys[match.pageIndex].currentContext;
      if (pageCtx != null) {
        final align = (match.normalizedBounds.top - 0.15).clamp(0.0, 0.85);
        Scrollable.ensureVisible(
          pageCtx,
          duration: const Duration(milliseconds: 250),
          alignment: align,
        );
      }
    }
  }

  Future<void> _openWithExternalApp() async {
    final bytes = _loadedBytes;
    if (bytes == null) return;
    try {
      if (Platform.isAndroid) {
        const channel = MethodChannel('id.cianjur.cekpbb.cek_pbb_app/files');
        await channel.invokeMethod('openWithExternalApp', {
          'filePath': widget.pdfFile?.path,
          'fileName': widget.fileName,
          'bytes': bytes,
          'mimeType': 'application/pdf',
        });
        return;
      }
    } catch (e) {
      debugPrint('openWithExternalApp error: $e');
    }
    await Printing.sharePdf(bytes: bytes, filename: widget.fileName);
  }

  Future<void> _download(BuildContext context) async {
    final bytes = _loadedBytes;
    if (bytes == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final location = await BaseTableExporter.saveExportedBytes(
        bytes: bytes,
        fileName: widget.fileName,
      );
      if (location == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Dokumen ${friendlyFileName(location)} berhasil disimpan.',
          ),
          action: SnackBarAction(label: 'Tutup', onPressed: () {}),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              e,
              fallback: 'Gagal menyimpan dokumen PDF.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _printDocument() async {
    final bytes = _loadedBytes;
    if (bytes == null) return;
    if (DocumentPreviewScreen.debugPrintHandler != null) {
      await DocumentPreviewScreen.debugPrintHandler!(bytes, widget.fileName);
      return;
    }
    await Printing.layoutPdf(
      onLayout: (_) => bytes,
      name: widget.fileName,
    );
  }

  void _toggleFullscreen() {
    setState(() => _isFullscreen = !_isFullscreen);
    if (isMobilePlatform) {
      SystemChrome.setEnabledSystemUIMode(
        _isFullscreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    }
  }

  Future<void> _handleMenuAction(String val) async {
    switch (val) {
      case 'fullscreen':
        _toggleFullscreen();
      case 'share':
        if (_loadedBytes != null) {
          await Printing.sharePdf(
            bytes: _loadedBytes!,
            filename: widget.fileName,
          );
        }
      case 'open_with':
        await _openWithExternalApp();
      case 'download':
        await _download(context);
      case 'print':
        await _printDocument();
      case 'open_other':
        if (mounted) {
          await DocumentPreviewScreen.pickAndOpenPdf(context);
        }
    }
  }

  @override
  void dispose() {
    _textEngine.dispose();
    _pageIndicatorTimer?.cancel();
    _pageScrollController.removeListener(_updateCurrentPageOnScroll);
    _zoomController.dispose();
    _currentPageNotifier.dispose();
    _totalPagesNotifier.dispose();
    _showPageIndicatorNotifier.dispose();
    _scrollFractionNotifier.dispose();
    _isDraggingScrollbarNotifier.dispose();
    _pageScrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    if (_isFullscreen && isMobilePlatform) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeMatch = _textEngine.currentMatch;

    return buildSandboxedPopScope(
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.equal, control: true):
              _zoomController.zoomIn,
          const SingleActivator(LogicalKeyboardKey.add, control: true):
              _zoomController.zoomIn,
          const SingleActivator(LogicalKeyboardKey.numpadAdd, control: true):
              _zoomController.zoomIn,
          const SingleActivator(LogicalKeyboardKey.minus, control: true):
              _zoomController.zoomOut,
          const SingleActivator(
            LogicalKeyboardKey.numpadSubtract,
            control: true,
          ): _zoomController.zoomOut,
          const SingleActivator(LogicalKeyboardKey.digit0, control: true):
              _zoomController.resetZoom,
          const SingleActivator(LogicalKeyboardKey.numpad0, control: true):
              _zoomController.resetZoom,
          const SingleActivator(LogicalKeyboardKey.keyF, control: true):
              _openSearch,
          const SingleActivator(LogicalKeyboardKey.keyP, control: true):
              _printDocument,
          const SingleActivator(LogicalKeyboardKey.keyP, meta: true):
              _printDocument,
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (_isSearchOpen) {
              _closeSearch();
            } else if (_isFullscreen) {
              _toggleFullscreen();
            }
          },
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            appBar: _isFullscreen
                ? null
                : (_isSearchOpen
                      ? PdfSearchAppBar(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          searchQuery: _textEngine.searchQuery,
                          matchCount: _textEngine.matches.length,
                          currentMatchIndex: _textEngine.currentMatchIndex,
                          onClose: _closeSearch,
                          onQueryChanged: _performSearch,
                          onPrevMatch: _prevMatch,
                          onNextMatch: _nextMatch,
                          onClear: () {
                            _searchController.clear();
                            _performSearch('');
                          },
                        )
                      : PdfStandardAppBar(
                          fileName: widget.fileName,
                          isDesktop: DocumentPreviewScreen.isDesktop,
                          isExternal: widget.isExternal,
                          onBack: exitViewer,
                          onOpenSearch: _openSearch,
                          onDownload: () => _download(context),
                          onPrint: _printDocument,
                          onMenuAction: _handleMenuAction,
                        )),
            body: Stack(
              key: _viewportKey,
              children: [
                if (_isLoading)
                  const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('Memuat dokumen PDF...'),
                      ],
                    ),
                  )
                else if (_errorMessage != null)
                  PdfViewerErrorView(
                    message: _errorMessage!,
                    onBack: exitViewer,
                  )
                else if (_loadedBytes != null)
                  SelectionArea(
                    child: PdfPreview.builder(
                      build: (format) async => _loadedBytes!,
                      useActions: false,
                      dpi: 170,
                      loadingWidget: const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 16),
                            Text('Menyiapkan pratinjau dokumen...'),
                          ],
                        ),
                      ),
                      scrollViewDecoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF16181A)
                            : const Color(0xFF323639),
                      ),
                      pagesBuilder: (context, pages) {
                        if (_totalPagesNotifier.value != pages.length &&
                            pages.isNotEmpty) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) {
                              _totalPagesNotifier.value = pages.length;
                            }
                          });
                        }
                        while (_pageKeys.length < pages.length) {
                          _pageKeys.add(GlobalKey());
                        }

                        return Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerSignal: _zoomController.handlePointerSignal,
                          child: GestureDetector(
                            onDoubleTapDown: (details) =>
                                _zoomController.recordDoubleTapPosition(
                                  details.localPosition,
                                ),
                            onDoubleTap: _zoomController.handleDoubleTap,
                            child: ValueListenableBuilder<bool>(
                              valueListenable:
                                  _zoomController.isZoomedNotifier,
                              builder: (context, isZoomed, _) {
                                return InteractiveViewer(
                                  transformationController:
                                      _zoomController.transformationController,
                                  minScale: PdfZoomController.minScale,
                                  maxScale: PdfZoomController.maxScale,
                                  scaleFactor: double.maxFinite,
                                  panEnabled: isZoomed,
                                  boundaryMargin: EdgeInsets.zero,
                                  child: Center(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 960,
                                      ),
                                      child: SingleChildScrollView(
                                        controller: _pageScrollController,
                                        physics:
                                            const DesktopPdfScrollPhysics(),
                                        padding: const EdgeInsets.only(
                                          top: 16,
                                          bottom: 96,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            for (
                                              int i = 0;
                                              i < pages.length;
                                              i++
                                            )
                                              PdfPageCanvasItem(
                                                key: _pageKeys[i],
                                                pageData: pages[i],
                                                selectableLines: _textEngine
                                                    .selectableLinesForPage(i),
                                                pageMatches: _textEngine
                                                    .matchesForPage(i),
                                                currentMatchIndex: _textEngine
                                                    .currentMatchIndex,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                PdfFastScrollbar(
                  isFullscreen: _isFullscreen,
                  pageScrollController: _pageScrollController,
                  currentPageNotifier: _currentPageNotifier,
                  totalPagesNotifier: _totalPagesNotifier,
                  showPageIndicatorNotifier: _showPageIndicatorNotifier,
                  scrollFractionNotifier: _scrollFractionNotifier,
                  isDraggingScrollbarNotifier: _isDraggingScrollbarNotifier,
                  onJumpToPageTap: _showJumpToPageDialog,
                  onDragEnd: _triggerPageIndicatorVisibility,
                ),
                if (_isSearchOpen && activeMatch != null)
                  PdfSearchBanner(
                    match: activeMatch,
                    onPrevMatch: _prevMatch,
                    onNextMatch: _nextMatch,
                  ),
                if (_loadedBytes != null &&
                    _errorMessage == null &&
                    !_isLoading)
                  PdfBottomDock(
                    isDesktop: DocumentPreviewScreen.isDesktop,
                    currentPageNotifier: _currentPageNotifier,
                    totalPagesNotifier: _totalPagesNotifier,
                    currentZoomScaleNotifier:
                        _zoomController.currentZoomScaleNotifier,
                    onJumpToPageIndex: _jumpToPage,
                    onShowJumpDialog: _showJumpToPageDialog,
                    onZoomOut: _zoomController.zoomOut,
                    onZoomIn: _zoomController.zoomIn,
                    onResetZoom: () => _zoomController.resetZoom(animate: true),
                  ),
                if (_isFullscreen)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 12,
                    right: 16,
                    child: Material(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(24),
                      child: IconButton(
                        icon: const Icon(
                          Icons.fullscreen_exit,
                          color: Colors.white,
                        ),
                        tooltip: DocumentPreviewScreen.isDesktop
                            ? 'Tampilkan Bilah Alat'
                            : 'Keluar Layar Penuh',
                        onPressed: _toggleFullscreen,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
