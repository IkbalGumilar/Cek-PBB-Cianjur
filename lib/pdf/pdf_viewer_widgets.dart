import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import 'pdf_text_engine.dart';

/// AppBar pencarian di dalam dokumen PDF.
class PdfSearchAppBar extends StatelessWidget implements PreferredSizeWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String searchQuery;
  final int matchCount;
  final int currentMatchIndex;
  final VoidCallback onClose;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onPrevMatch;
  final VoidCallback onNextMatch;
  final VoidCallback onClear;

  const PdfSearchAppBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.searchQuery,
    required this.matchCount,
    required this.currentMatchIndex,
    required this.onClose,
    required this.onQueryChanged,
    required this.onPrevMatch,
    required this.onNextMatch,
    required this.onClear,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.arrow_back),
        tooltip: 'Tutup Pencarian',
        onPressed: onClose,
      ),
      title: TextField(
        controller: controller,
        focusNode: focusNode,
        decoration: const InputDecoration(
          hintText: 'Cari teks atau NOP di dokumen...',
          border: InputBorder.none,
        ),
        style: const TextStyle(fontSize: 16),
        onChanged: onQueryChanged,
      ),
      actions: [
        if (searchQuery.isNotEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: Text(
                matchCount == 0
                    ? '0/0'
                    : '${currentMatchIndex + 1}/$matchCount',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        IconButton(
          icon: const Icon(Icons.keyboard_arrow_up),
          tooltip: 'Sebelumnya',
          onPressed: matchCount > 0 ? onPrevMatch : null,
        ),
        IconButton(
          icon: const Icon(Icons.keyboard_arrow_down),
          tooltip: 'Berikutnya',
          onPressed: matchCount > 0 ? onNextMatch : null,
        ),
        IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Bersihkan',
          onPressed: onClear,
        ),
      ],
    );
  }
}

/// AppBar utama pembaca PDF dengan tombol cari, unduh, cetak, dan menu lainnya.
class PdfStandardAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String fileName;
  final bool isDesktop;
  final bool isExternal;
  final VoidCallback onBack;
  final VoidCallback onOpenSearch;
  final VoidCallback onDownload;
  final VoidCallback onPrint;
  final ValueChanged<String> onMenuAction;

  const PdfStandardAppBar({
    super.key,
    required this.fileName,
    required this.isDesktop,
    required this.isExternal,
    required this.onBack,
    required this.onOpenSearch,
    required this.onDownload,
    required this.onPrint,
    required this.onMenuAction,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        tooltip: 'Kembali',
        onPressed: onBack,
      ),
      title: Text(
        fileName,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.search),
          tooltip: isDesktop ? 'Cari di dokumen (Ctrl+F)' : 'Cari di dokumen',
          onPressed: onOpenSearch,
        ),
        IconButton(
          icon: const Icon(Icons.download_outlined),
          tooltip: 'Unduh PDF',
          onPressed: onDownload,
        ),
        IconButton(
          icon: const Icon(Icons.print_outlined),
          tooltip: isDesktop ? 'Cetak (Ctrl+P)' : 'Cetak',
          onPressed: onPrint,
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          tooltip: 'Menu Lainnya',
          onSelected: onMenuAction,
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'fullscreen',
              child: Row(
                children: [
                  const Icon(Icons.fullscreen, size: 20),
                  const SizedBox(width: 12),
                  Text(isDesktop ? 'Sembunyikan Bilah Alat' : 'Layar Penuh'),
                ],
              ),
            ),
            const PopupMenuDivider(),
            if (!isDesktop)
              const PopupMenuItem(
                value: 'share',
                child: Row(
                  children: [
                    Icon(Icons.share_outlined, size: 20),
                    SizedBox(width: 12),
                    Text('Bagikan'),
                  ],
                ),
              ),
            PopupMenuItem(
              value: 'open_with',
              child: Row(
                children: [
                  const Icon(Icons.open_in_new_outlined, size: 20),
                  const SizedBox(width: 12),
                  Text(
                    isDesktop
                        ? 'Buka dengan Aplikasi Eksternal'
                        : 'Buka dengan...',
                  ),
                ],
              ),
            ),
            if (!isExternal)
              const PopupMenuItem(
                value: 'open_other',
                child: Row(
                  children: [
                    Icon(Icons.folder_open_outlined, size: 20),
                    SizedBox(width: 12),
                    Text('Buka Berkas PDF Lain'),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Banner hasil pencarian mengambang di bagian bawah layar pembaca PDF.
class PdfSearchBanner extends StatelessWidget {
  final PdfSearchMatch match;
  final VoidCallback onPrevMatch;
  final VoidCallback onNextMatch;

  const PdfSearchBanner({
    super.key,
    required this.match,
    required this.onPrevMatch,
    required this.onNextMatch,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Positioned(
      left: 16,
      right: 16,
      bottom: 84,
      child: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(16),
        color: theme.colorScheme.surfaceContainerHighest,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Hal ${match.pageIndex + 1}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  match.snippet,
                  style: const TextStyle(fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.keyboard_arrow_up, size: 20),
                tooltip: 'Sebelumnya',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: onPrevMatch,
              ),
              IconButton(
                icon: const Icon(Icons.keyboard_arrow_down, size: 20),
                tooltip: 'Berikutnya',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: onNextMatch,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Penggeser cepat (Fast Scrollbar Thumb + Pill Halaman) di sisi kanan layar
/// menyerupai pembaca PDF bawaan Google (Camelot).
class PdfFastScrollbar extends StatelessWidget {
  final bool isFullscreen;
  final ScrollController pageScrollController;
  final ValueListenable<int> currentPageNotifier;
  final ValueListenable<int> totalPagesNotifier;
  final ValueNotifier<bool> showPageIndicatorNotifier;
  final ValueListenable<double> scrollFractionNotifier;
  final ValueNotifier<bool> isDraggingScrollbarNotifier;
  final VoidCallback onJumpToPageTap;
  final VoidCallback onDragEnd;

  const PdfFastScrollbar({
    super.key,
    required this.isFullscreen,
    required this.pageScrollController,
    required this.currentPageNotifier,
    required this.totalPagesNotifier,
    required this.showPageIndicatorNotifier,
    required this.scrollFractionNotifier,
    required this.isDraggingScrollbarNotifier,
    required this.onJumpToPageTap,
    required this.onDragEnd,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: totalPagesNotifier,
      builder: (context, totalPages, _) {
        if (totalPages <= 1) return const SizedBox.shrink();
        return ValueListenableBuilder<bool>(
          valueListenable: showPageIndicatorNotifier,
          builder: (context, showIndicator, _) {
            return ValueListenableBuilder<bool>(
              valueListenable: isDraggingScrollbarNotifier,
              builder: (context, isDragging, _) {
                final visible = showIndicator || isDragging || isFullscreen;
                return Positioned(
                  top: isFullscreen
                      ? MediaQuery.of(context).padding.top + 56
                      : 16,
                  bottom: 88,
                  right: 6,
                  child: AnimatedOpacity(
                    opacity: visible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: IgnorePointer(
                      ignoring: !visible,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final trackHeight = math.max(
                            1.0,
                            constraints.maxHeight - 44.0,
                          );
                          return ValueListenableBuilder<double>(
                            valueListenable: scrollFractionNotifier,
                            builder: (context, fraction, _) {
                              final topOffset = (fraction * trackHeight).clamp(
                                0.0,
                                trackHeight,
                              );
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onVerticalDragStart: (_) {
                                  isDraggingScrollbarNotifier.value = true;
                                  showPageIndicatorNotifier.value = true;
                                },
                                onVerticalDragUpdate: (details) {
                                  if (!pageScrollController.hasClients) return;
                                  final maxScroll = pageScrollController
                                      .position
                                      .maxScrollExtent;
                                  if (maxScroll <= 0) return;
                                  final deltaFrac =
                                      details.delta.dy / trackHeight;
                                  final newFrac = (fraction + deltaFrac).clamp(
                                    0.0,
                                    1.0,
                                  );
                                  pageScrollController.jumpTo(
                                    newFrac * maxScroll,
                                  );
                                },
                                onVerticalDragEnd: (_) {
                                  isDraggingScrollbarNotifier.value = false;
                                  onDragEnd();
                                },
                                child: SizedBox(
                                  width: 132,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Positioned(
                                        top: topOffset,
                                        right: 0,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Material(
                                              elevation: 4,
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                              color: Colors.black87,
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(18),
                                                onTap: onJumpToPageTap,
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 5,
                                                      ),
                                                  child: ValueListenableBuilder<int>(
                                                    valueListenable:
                                                        currentPageNotifier,
                                                    builder:
                                                        (
                                                          context,
                                                          currentPage,
                                                          _,
                                                        ) {
                                                          return Text(
                                                            '$currentPage / $totalPages',
                                                            style:
                                                                const TextStyle(
                                                                  color: Colors
                                                                      .white,
                                                                  fontSize: 11,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .bold,
                                                                ),
                                                          );
                                                        },
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              width: 22,
                                              height: 42,
                                              decoration: BoxDecoration(
                                                color: isDragging
                                                    ? Theme.of(
                                                        context,
                                                      ).colorScheme.primary
                                                    : Colors.white.withValues(
                                                        alpha: 0.92,
                                                      ),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withValues(alpha: 0.3),
                                                    blurRadius: 6,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ],
                                              ),
                                              child: Icon(
                                                Icons.unfold_more_rounded,
                                                size: 16,
                                                color: isDragging
                                                    ? Theme.of(
                                                        context,
                                                      ).colorScheme.onPrimary
                                                    : Colors.black87,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

/// Bilah kontrol melayang di bagian bawah ala Google Drive PDF Viewer:
/// Menyediakan navigasi halaman (`Hal X / Y`) dan kontrol Zoom (`- 100% +`).
class PdfBottomDock extends StatelessWidget {
  final bool isDesktop;
  final ValueListenable<int> currentPageNotifier;
  final ValueListenable<int> totalPagesNotifier;
  final ValueListenable<double> currentZoomScaleNotifier;
  final ValueChanged<int> onJumpToPageIndex;
  final VoidCallback onShowJumpDialog;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomIn;
  final VoidCallback onResetZoom;

  const PdfBottomDock({
    super.key,
    required this.isDesktop,
    required this.currentPageNotifier,
    required this.totalPagesNotifier,
    required this.currentZoomScaleNotifier,
    required this.onJumpToPageIndex,
    required this.onShowJumpDialog,
    required this.onZoomOut,
    required this.onZoomIn,
    required this.onResetZoom,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Positioned(
      left: 12,
      right: 12,
      bottom: 16,
      child: Center(
        child: Material(
          elevation: 8,
          shadowColor: Colors.black54,
          borderRadius: BorderRadius.circular(28),
          color: theme.colorScheme.surface.withValues(alpha: 0.96),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ValueListenableBuilder<int>(
                    valueListenable: currentPageNotifier,
                    builder: (context, currentPage, _) {
                      return ValueListenableBuilder<int>(
                        valueListenable: totalPagesNotifier,
                        builder: (context, totalPages, _) {
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.chevron_left_rounded),
                                tooltip: 'Halaman Sebelumnya',
                                onPressed: currentPage > 1
                                    ? () => onJumpToPageIndex(currentPage - 2)
                                    : null,
                              ),
                              InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: onShowJumpDialog,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    'Hal $currentPage / $totalPages',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.chevron_right_rounded),
                                tooltip: 'Halaman Berikutnya',
                                onPressed: currentPage < totalPages
                                    ? () => onJumpToPageIndex(currentPage)
                                    : null,
                              ),
                            ],
                          );
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 20, child: VerticalDivider(width: 12)),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.remove_circle_outline, size: 19),
                    tooltip: isDesktop ? 'Perkecil (Ctrl+-)' : 'Perkecil',
                    onPressed: onZoomOut,
                  ),
                  ValueListenableBuilder<double>(
                    valueListenable: currentZoomScaleNotifier,
                    builder: (context, scale, _) {
                      final pct = (scale * 100).round();
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: onResetZoom,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 6,
                          ),
                          child: Text(
                            '$pct%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: pct != 100
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add_circle_outline, size: 19),
                    tooltip: isDesktop ? 'Perbesar (Ctrl++)' : 'Perbesar',
                    onPressed: onZoomIn,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Satu halaman PDF terkomposisi dengan gambar halaman, lapisan seleksi teks
/// transparan presisi per kolom/kata, dan sorotan hasil pencarian.
class PdfPageCanvasItem extends StatelessWidget {
  final PdfPreviewPageData pageData;
  final List<PdfSelectableLine> selectableLines;
  final Map<int, PdfSearchMatch> pageMatches;
  final int currentMatchIndex;

  const PdfPageCanvasItem({
    super.key,
    required this.pageData,
    required this.selectableLines,
    required this.pageMatches,
    required this.currentMatchIndex,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.38),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double renderWidth = constraints.maxWidth;
          final double aspectRatio = pageData.width > 0 && pageData.height > 0
              ? pageData.width / pageData.height
              : 0.707;
          final double renderHeight = renderWidth / aspectRatio;

          return SizedBox(
            width: renderWidth,
            height: renderHeight,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image(
                    image: pageData.image,
                    fit: BoxFit.contain,
                    width: renderWidth,
                    height: renderHeight,
                  ),
                ),
                if (selectableLines.isNotEmpty)
                  Positioned.fill(
                    child: Stack(
                      children: [
                        for (final line in selectableLines)
                          _buildSelectableTextLine(
                            line: line,
                            renderWidth: renderWidth,
                            renderHeight: renderHeight,
                          ),
                      ],
                    ),
                  ),
                if (pageMatches.isNotEmpty)
                  Positioned.fill(
                    child: Stack(
                      children: [
                        for (final entry in pageMatches.entries)
                          _buildHighlightBox(
                            match: entry.value,
                            isActive: entry.key == currentMatchIndex,
                            renderWidth: renderWidth,
                            renderHeight: renderHeight,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSelectableTextLine({
    required PdfSelectableLine line,
    required double renderWidth,
    required double renderHeight,
  }) {
    final norm = line.normalizedBounds;
    final left = norm.left * renderWidth;
    final top = norm.top * renderHeight;
    final width = math.max(4.0, norm.width * renderWidth);
    final height = math.max(5.0, norm.height * renderHeight);

    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.centerLeft,
        child: Text(
          line.text,
          style: const TextStyle(
            color: Color(0x01000000),
            fontSize: 14,
            height: 1.0,
          ),
        ),
      ),
    );
  }

  Widget _buildHighlightBox({
    required PdfSearchMatch match,
    required bool isActive,
    required double renderWidth,
    required double renderHeight,
  }) {
    final norm = match.normalizedBounds;
    if (norm.width <= 0 || norm.height <= 0) {
      return const SizedBox.shrink();
    }

    final left = norm.left * renderWidth;
    final top = norm.top * renderHeight;
    final width = norm.width * renderWidth;
    final height = norm.height * renderHeight;

    return Positioned(
      left: left - 2,
      top: top - 1,
      width: width + 4,
      height: height + 2,
      child: IgnorePointer(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: isActive
                ? Colors.amber.withValues(alpha: 0.65)
                : Colors.yellow.withValues(alpha: 0.35),
            border: Border.all(
              color: isActive ? Colors.deepOrange : Colors.amber.shade700,
              width: isActive ? 2.0 : 1.0,
            ),
            borderRadius: BorderRadius.circular(2),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: Colors.amber.withValues(alpha: 0.5),
                      blurRadius: 6,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
        ),
      ),
    );
  }
}

/// Tampilan status gagal membaca berkas PDF dengan tombol kembali.
class PdfViewerErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onBack;

  const PdfViewerErrorView({
    super.key,
    required this.message,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              'Gagal Membaca PDF',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Kembali'),
            ),
          ],
        ),
      ),
    );
  }
}
