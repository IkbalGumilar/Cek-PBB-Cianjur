import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../kolase_foto_exporter.dart';
import '../user_friendly_error.dart';

/// Sub-header informasi cakupan wilayah/blok dan jumlah foto pada layar kolase.
class KolaseScopeSubHeader extends StatelessWidget {
  final String selectedBlok;
  final int photoCount;

  const KolaseScopeSubHeader({
    super.key,
    required this.selectedBlok,
    required this.photoCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: const Color(0xFF2B2B2B),
      child: Row(
        children: [
          Expanded(
            child: Text(
              selectedBlok == 'Semua'
                  ? '1 Wilayah Penuh (Semua Blok)'
                  : 'Wilayah: Blok $selectedBlok',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.teal.shade900,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$photoCount Foto • Kertas F4',
              style: TextStyle(
                color: Colors.teal.shade200,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tampilan kosong ketika belum ada foto dokumentasi pada blok terpilih.
class KolaseEmptyState extends StatelessWidget {
  final String selectedBlok;
  final VoidCallback onReload;

  const KolaseEmptyState({
    super.key,
    required this.selectedBlok,
    required this.onReload,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.photo_library_outlined,
              size: 64,
              color: Colors.grey.shade600,
            ),
            const SizedBox(height: 16),
            Text(
              selectedBlok == 'Semua'
                  ? 'Belum ada foto dokumentasi di semua blok.'
                  : 'Belum ada foto dokumentasi di Blok $selectedBlok.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Kolase memuat gambar dokumentasi petugas yang tersimpan di Data DHKP.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: onReload,
              icon: const Icon(Icons.refresh, color: Colors.tealAccent),
              label: const Text(
                'Muat Ulang Foto',
                style: TextStyle(color: Colors.white),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.teal),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pratinjau satu lembar kertas ukuran F4 (Folio) beserta grid foto 1:1.
class KolaseF4PagePreview extends StatelessWidget {
  final List<Uint8List> pageImages;
  final KolaseGridTemplate template;
  final bool isFirstPage;
  final String judul;

  const KolaseF4PagePreview({
    super.key,
    required this.pageImages,
    required this.template,
    required this.isFirstPage,
    required this.judul,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: AspectRatio(
          aspectRatio: 21.5 / 33.0,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(4),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(120),
                  blurRadius: 12,
                  spreadRadius: 2,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isFirstPage)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      judul,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.black87,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var r = 0; r < template.rows; r++)
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var c = 0; c < template.cols; c++)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: _buildCell(r * template.cols + c),
                                  ),
                                ),
                            ],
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
    );
  }

  Widget _buildCell(int idx) {
    if (idx >= pageImages.length) {
      return const SizedBox();
    }
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        border: Border.all(color: Colors.grey.shade300, width: 0.5),
      ),
      child: Center(
        child: AspectRatio(
          aspectRatio: 1.0,
          child: Image.memory(
            pageImages[idx],
            fit: BoxFit.cover,
            cacheWidth: 400,
          ),
        ),
      ),
    );
  }
}

/// Bar indikator halaman di bawah pratinjau PageView kolase.
class KolasePageIndicator extends StatelessWidget {
  final int currentPage;
  final int totalPages;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  const KolasePageIndicator({
    super.key,
    required this.currentPage,
    required this.totalPages,
    this.onPrevious,
    this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left, color: Colors.white70),
            onPressed: onPrevious,
          ),
          Text(
            'Halaman ${currentPage + 1} dari $totalPages',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right, color: Colors.white70),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

/// Toolbar bawah kolase: pemilih template grid & tombol aksi PDF.
class KolaseBottomToolbar extends StatelessWidget {
  final KolaseGridTemplate selectedTemplate;
  final bool busyExport;
  final Key? templateGridBarKey;
  final Key? bottomActionRowKey;
  final ValueChanged<KolaseGridTemplate> onTemplateSelected;
  final VoidCallback onSavePdf;
  final VoidCallback onPrintDirect;
  final VoidCallback onSharePdf;
  final VoidCallback onOpenFullPreview;

  const KolaseBottomToolbar({
    super.key,
    required this.selectedTemplate,
    required this.busyExport,
    this.templateGridBarKey,
    this.bottomActionRowKey,
    required this.onTemplateSelected,
    required this.onSavePdf,
    required this.onPrintDirect,
    required this.onSharePdf,
    required this.onOpenFullPreview,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF262626),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              key: templateGridBarKey,
              height: 84,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final t in KolaseGridTemplate.values)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: KolaseTemplateCard(
                        template: t,
                        isSelected: selectedTemplate == t,
                        onTap: () => onTemplateSelected(t),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(color: Colors.white12, height: 1),
            Padding(
              key: bottomActionRowKey,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: busyExport ? null : onSavePdf,
                    icon: const Icon(Icons.save_alt_rounded, size: 18),
                    label: const Text('Simpan PDF'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: busyExport ? null : onPrintDirect,
                    icon: const Icon(Icons.print_rounded, size: 18),
                    label: const Text('Cetak'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: busyExport ? null : onSharePdf,
                    icon: Icon(
                      isDesktopPlatform
                          ? Icons.open_in_new_outlined
                          : Icons.share_outlined,
                      color: Colors.white70,
                    ),
                    tooltip: isDesktopPlatform
                        ? 'Buka PDF'
                        : 'Bagikan Dokumen PDF',
                  ),
                  const Spacer(),
                  FloatingActionButton.small(
                    onPressed: busyExport ? null : onOpenFullPreview,
                    backgroundColor: Colors.teal,
                    foregroundColor: Colors.white,
                    tooltip: 'Lihat Pratinjau & Selesai',
                    child: busyExport
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check, size: 22),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu thumbnail template grid kolase (1x2, 2x1, 2x2, 2x3, 3x2, 3x3).
class KolaseTemplateCard extends StatelessWidget {
  final KolaseGridTemplate template;
  final bool isSelected;
  final VoidCallback onTap;

  const KolaseTemplateCard({
    super.key,
    required this.template,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 58,
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.teal.withAlpha(50)
              : const Color(0xFF333333),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? Colors.tealAccent : Colors.white12,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        padding: const EdgeInsets.all(4),
        child: Column(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Column(
                  children: [
                    for (var r = 0; r < template.rows; r++)
                      Expanded(
                        child: Row(
                          children: [
                            for (var c = 0; c < template.cols; c++)
                              Expanded(
                                child: Container(
                                  margin: const EdgeInsets.all(1),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? Colors.teal.shade200
                                        : Colors.white60,
                                    borderRadius: BorderRadius.circular(1),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              template.label,
              style: TextStyle(
                color: isSelected ? Colors.tealAccent : Colors.white70,
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
