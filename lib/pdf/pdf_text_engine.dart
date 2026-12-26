import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Hasil pencarian kata kunci beserta koordinat ternormalisasi pada halaman PDF.
class PdfSearchMatch {
  final int pageIndex;
  final String text;
  final Rect bounds;
  final Rect normalizedBounds;
  final String snippet;

  const PdfSearchMatch({
    required this.pageIndex,
    required this.text,
    required this.bounds,
    required this.normalizedBounds,
    required this.snippet,
  });
}

/// Satu segmen teks/kata/kolom terpetakan koordinatnya secara presisi pada
/// halaman PDF untuk lapisan seleksi teks langsung di atas kanvas.
class PdfSelectableLine {
  final String text;
  final Rect normalizedBounds;

  const PdfSelectableLine({
    required this.text,
    required this.normalizedBounds,
  });
}

/// Mesin ekstraksi teks, pemetaan span seleksi kolom-sadar, dan pencarian
/// dokumen PDF berbasis Syncfusion.
class PdfDocumentTextEngine {
  sf.PdfDocument? _pdfDocument;
  final List<Size> _pageSizes = [];
  final List<String> _pageTexts = [];
  final Map<int, List<PdfSelectableLine>> _pageSelectableLines = {};
  final List<PdfSearchMatch> _matches = [];

  int _extractionToken = 0;
  int _currentMatchIndex = 0;
  String _searchQuery = '';

  List<PdfSearchMatch> get matches => List.unmodifiable(_matches);
  int get currentMatchIndex => _currentMatchIndex;
  String get searchQuery => _searchQuery;

  PdfSearchMatch? get currentMatch {
    if (_matches.isEmpty ||
        _currentMatchIndex < 0 ||
        _currentMatchIndex >= _matches.length) {
      return null;
    }
    return _matches[_currentMatchIndex];
  }

  /// Mengembalikan daftar span teks yang dapat diseleksi pada [pageIndex].
  List<PdfSelectableLine> selectableLinesForPage(int pageIndex) {
    return _pageSelectableLines[pageIndex] ?? const <PdfSelectableLine>[];
  }

  /// Mengumpulkan seluruh kecocokan pencarian untuk [pageIndex] terpetakan
  /// berdasarkan indeks global hasil pencarian.
  Map<int, PdfSearchMatch> matchesForPage(int pageIndex) {
    final result = <int, PdfSearchMatch>{};
    for (int m = 0; m < _matches.length; m++) {
      if (_matches[m].pageIndex == pageIndex) {
        result[m] = _matches[m];
      }
    }
    return result;
  }

  /// Memuat dokumen PDF dari [bytes] dan mengekstrak teks serta koordinat
  /// kata/kolom secara bertahap (non-blocking) agar UI tetap 60fps.
  Future<void> loadDocument(
    Uint8List bytes, {
    required bool Function() isActive,
    void Function(int totalPages)? onPageCountResolved,
    VoidCallback? onProgressUpdate,
  }) async {
    final token = ++_extractionToken;
    try {
      _pdfDocument?.dispose();
      final doc = sf.PdfDocument(inputBytes: bytes);
      _pdfDocument = doc;
      final pageCount = doc.pages.count;

      _pageSizes
        ..clear()
        ..addAll(List.generate(pageCount, (i) => doc.pages[i].size));
      _pageTexts
        ..clear()
        ..addAll(List.filled(pageCount, ''));
      _pageSelectableLines.clear();
      onPageCountResolved?.call(math.max(1, pageCount));

      final extractor = sf.PdfTextExtractor(doc);

      for (int i = 0; i < pageCount; i++) {
        if (!isActive() || token != _extractionToken) return;

        final pSize = _pageSizes[i];
        _pageTexts[i] = extractor.extractText(
          startPageIndex: i,
          endPageIndex: i,
        );

        if (pSize.width > 0 && pSize.height > 0) {
          try {
            final lines = extractor.extractTextLines(
              startPageIndex: i,
              endPageIndex: i,
            );
            _pageSelectableLines[i] = [
              for (final span in buildTightSelectableSpans(lines, pSize))
                PdfSelectableLine(
                  text: span.text,
                  normalizedBounds: span.normalizedBounds,
                ),
            ];
          } catch (_) {
            // Abaikan bila halaman tertentu gagal diekstrak koordinat barisnya.
          }
        }

        if (i == 0 || i == pageCount - 1) {
          if (isActive()) onProgressUpdate?.call();
        }
        // Beri jeda microtask setiap 2 halaman agar UI tetap responsif 60fps
        if (i % 2 == 1) {
          await Future<void>.delayed(Duration.zero);
        }
      }
    } catch (e) {
      debugPrint('Gagal mengekstrak teks PDF: $e');
    }
  }

  /// Mencari [query] di seluruh halaman dokumen (dengan fallback regex jika
  /// pencarian berbasis koordinat tidak mengembalikan hasil).
  List<PdfSearchMatch> search(String query) {
    _searchQuery = query.trim();
    _matches.clear();
    _currentMatchIndex = 0;
    if (_searchQuery.isEmpty) {
      return matches;
    }

    final doc = _pdfDocument;
    if (doc != null) {
      try {
        final extractor = sf.PdfTextExtractor(doc);
        final rawMatches = extractor.findText([_searchQuery]);
        for (final m in rawMatches) {
          if (m.pageIndex >= _pageSizes.length) continue;
          final pSize = _pageSizes[m.pageIndex];
          if (pSize.width <= 0 || pSize.height <= 0) continue;
          final normRect = Rect.fromLTWH(
            (m.bounds.left / pSize.width).clamp(0.0, 1.0),
            (m.bounds.top / pSize.height).clamp(0.0, 1.0),
            (m.bounds.width / pSize.width).clamp(0.0, 1.0),
            (m.bounds.height / pSize.height).clamp(0.0, 1.0),
          );

          final pText = m.pageIndex < _pageTexts.length
              ? _pageTexts[m.pageIndex]
              : '';
          final snippet = extractSnippet(pText, _searchQuery);

          _matches.add(
            PdfSearchMatch(
              pageIndex: m.pageIndex,
              text: m.text,
              bounds: m.bounds,
              normalizedBounds: normRect,
              snippet: snippet,
            ),
          );
        }
      } catch (e) {
        debugPrint('Error finding text matches via findText: $e');
      }
    }

    // Fallback pencarian teks jika ekstraksi koordinat tidak menemukan hasil
    if (_matches.isEmpty) {
      final pattern = RegExp(RegExp.escape(_searchQuery), caseSensitive: false);
      for (int p = 0; p < _pageTexts.length; p++) {
        final text = _pageTexts[p];
        final allMatches = pattern.allMatches(text);
        for (final _ in allMatches) {
          final snippet = extractSnippet(text, _searchQuery);
          _matches.add(
            PdfSearchMatch(
              pageIndex: p,
              text: _searchQuery,
              bounds: Rect.zero,
              normalizedBounds: Rect.zero,
              snippet: snippet,
            ),
          );
        }
      }
    }

    return matches;
  }

  /// Membersihkan status pencarian dan seluruh hasil kecocokan.
  void clearSearch() {
    _searchQuery = '';
    _matches.clear();
    _currentMatchIndex = 0;
  }

  /// Berpindah ke kecocokan berikutnya (berputar di akhir daftar).
  PdfSearchMatch? nextMatch() {
    if (_matches.isEmpty) return null;
    _currentMatchIndex = (_currentMatchIndex + 1) % _matches.length;
    return _matches[_currentMatchIndex];
  }

  /// Berpindah ke kecocokan sebelumnya (berputar di awal daftar).
  PdfSearchMatch? prevMatch() {
    if (_matches.isEmpty) return null;
    _currentMatchIndex =
        (_currentMatchIndex - 1 + _matches.length) % _matches.length;
    return _matches[_currentMatchIndex];
  }

  /// Memecah baris teks Syncfusion menjadi span seleksi ketat yang memisahkan
  /// kolom-kolom berjauhan pada baris yang sama.
  static List<({String text, Rect normalizedBounds})> buildTightSelectableSpans(
    List<sf.TextLine> lines,
    Size pageSize,
  ) {
    final mapped = <({String text, Rect normalizedBounds})>[];

    void addNormalizedSpan(String text, Rect bounds) {
      final clean = text.trim();
      if (clean.isEmpty || bounds.width <= 0 || bounds.height <= 0) return;
      final norm = Rect.fromLTWH(
        (bounds.left / pageSize.width).clamp(0.0, 0.995),
        (bounds.top / pageSize.height).clamp(0.0, 0.995),
        (bounds.width / pageSize.width).clamp(0.004, 1.0),
        (bounds.height / pageSize.height).clamp(0.005, 1.0),
      );
      mapped.add((text: clean, normalizedBounds: norm));
    }

    for (final line in lines) {
      final lineClean = line.text.trim();
      if (lineClean.isEmpty ||
          line.bounds.width <= 0 ||
          line.bounds.height <= 0) {
        continue;
      }

      final words = line.wordCollection;
      if (words.isEmpty) {
        addNormalizedSpan(lineClean, line.bounds);
        continue;
      }

      final validWords = <sf.TextWord>[
        for (final w in words)
          if (w.text.trim().isNotEmpty &&
              w.bounds.width > 0 &&
              w.bounds.height > 0)
            w,
      ];

      if (validWords.isEmpty) {
        addNormalizedSpan(lineClean, line.bounds);
        continue;
      }

      final sb = StringBuffer(validWords.first.text.trim());
      Rect groupBounds = validWords.first.bounds;

      for (int wIdx = 1; wIdx < validWords.length; wIdx++) {
        final w = validWords[wIdx];
        final wText = w.text.trim();
        final horizontalGap = w.bounds.left - groupBounds.right;
        final maxWordSpaceGap = math.max(6.5, groupBounds.height * 0.75);
        final sameBaseline =
            (w.bounds.top - groupBounds.top).abs() <= groupBounds.height * 0.65;

        if (horizontalGap >= -2.0 &&
            horizontalGap <= maxWordSpaceGap &&
            sameBaseline) {
          sb.write(' ');
          sb.write(wText);
          groupBounds = groupBounds.expandToInclude(w.bounds);
        } else {
          addNormalizedSpan(sb.toString(), groupBounds);
          sb
            ..clear()
            ..write(wText);
          groupBounds = w.bounds;
        }
      }
      addNormalizedSpan(sb.toString(), groupBounds);
    }

    return mapped;
  }

  /// Helper statis untuk mengekstrak span seleksi teks satu halaman langsung
  /// dari byte PDF (digunakan oleh utilitas & pengujian unit).
  static List<({String text, Rect normalizedBounds})>
  extractTightSelectableSpans(Uint8List pdfBytes, {int pageIndex = 0}) {
    final doc = sf.PdfDocument(inputBytes: pdfBytes);
    try {
      final pSize = doc.pages[pageIndex].size;
      final lines = sf.PdfTextExtractor(
        doc,
      ).extractTextLines(startPageIndex: pageIndex, endPageIndex: pageIndex);
      return buildTightSelectableSpans(lines, pSize);
    } finally {
      doc.dispose();
    }
  }

  /// Membuat potongan cuplikan teks di sekitar kata kunci pencarian.
  static String extractSnippet(String text, String query) {
    if (text.isEmpty) return query;
    final idx = text.toLowerCase().indexOf(query.toLowerCase());
    if (idx < 0) return query;
    final start = (idx - 25).clamp(0, text.length);
    final end = (idx + query.length + 25).clamp(0, text.length);
    final prefix = start > 0 ? '...' : '';
    final suffix = end < text.length ? '...' : '';
    return '$prefix${text.substring(start, end).replaceAll(RegExp(r'\s+'), ' ')}$suffix';
  }

  /// Membatalkan ekstraksi yang sedang berjalan dan melepas sumber daya PDF.
  void dispose() {
    _extractionToken++;
    _pdfDocument?.dispose();
    _pdfDocument = null;
  }
}
