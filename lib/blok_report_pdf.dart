import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'base_table_exporter.dart';
import 'blok_record.dart';
import 'dhkp/blok_catatan_models.dart';
import 'tagihan_result.dart' show formatRupiah;

typedef BlokSummaryBucket = ({int count, int nominal});

/// Skema kolom dan pemetaan baris terpadu untuk laporan DHKP (PDF, Excel, CSV).
class BlokReportTableSchema {
  const BlokReportTableSchema._();

  static const List<String> headers = [
    'No',
    'Blok',
    'Nama WP',
    'NOP',
    'Tahun',
    'Tanggal Bayar',
    'Jumlah PBB',
    'Status Bayar',
    'Target Pemda',
    'Catatan',
  ];

  static String formatPbb(BlokRecord record) => record.jumlahPbbValue > 0
      ? formatRupiah(record.jumlahPbbValue)
      : (record.jumlahPbb.isEmpty ? '-' : formatRupiah(record.jumlahPbb));

  static List<String> mapRecordRow(
    int index,
    BlokRecord record, {
    bool sanitizeForPdf = false,
    String targetPemdaLabel = 'Target Pemda',
  }) {
    String text(String value) => sanitizeForPdf
        ? BaseTableExporter.cleanPdfText(value, stripTabunganTag: true)
        : value;
    return [
      '${index + 1}',
      record.blok,
      text(record.namaWajibPajak),
      record.formattedNop,
      record.tahunBayar,
      record.tanggalBayar,
      formatPbb(record),
      text(record.statusBayar),
      record.isTargetPemda ? targetPemdaLabel : '-',
      text(record.catatan),
    ];
  }

  static List<List<String>> mapRecords(
    List<BlokRecord> records, {
    bool sanitizeForPdf = false,
    String targetPemdaLabel = 'Target Pemda',
  }) => [
    for (var i = 0; i < records.length; i++)
      mapRecordRow(
        i,
        records[i],
        sanitizeForPdf: sanitizeForPdf,
        targetPemdaLabel: targetPemdaLabel,
      ),
  ];

  /// Baris ringkasan akhir standar untuk ekspor spreadsheet (CSV / Excel).
  static List<List<String>> buildSummaryRows(List<BlokRecord> records) {
    final m = DhkpSummaryMetrics.compute(records);
    String pct(int nominal) =>
        (m.totalNominal > 0 ? nominal / m.totalNominal * 100 : 0.0)
            .toStringAsFixed(1);
    List<String> row(
      String label,
      int nominal,
      String detail, [
      String note = '',
    ]) => ['', '', '', '', '', label, formatRupiah(nominal), detail, note, ''];

    return [
      row(
        'Sudah Bayar',
        m.sudahBayarNominal,
        '${m.sudahBayarCount} NOP (${pct(m.sudahBayarNominal)}%)',
      ),
      row(
        'Kurang Bayar',
        m.belumBayarNominal,
        '${m.belumBayarCount} NOP (${pct(m.belumBayarNominal)}%)',
      ),
      row(
        'Target Pemda (Hanya Tampil)',
        m.targetPemdaNominal,
        '${m.targetPemdaCount} NOP (Dipisah)',
        'Hanya Tampil - Tidak Dihitung ke Target Desa',
      ),
      row(
        'Total Keseluruhan (Bayar + Kurang Bayar)',
        m.totalNominal,
        '${m.totalCount} NOP (100.0%)',
        'Kewenangan Desa',
      ),
    ];
  }
}

/// Menghasilkan format judul dinamis sesuai filter yang dipilih:
/// - Jika Semua Blok & Semua Data: "Laporan Data Blok - Semua Blok Tahun 2026"
/// - Jika Semua Blok & Sudah Bayar: "Laporan Data Blok - Sudah Bayar Tahun 2026"
/// - Jika Blok tertentu (misal 017) & Sudah Bayar: "Laporan Data Blok 017 - Sudah Bayar Tahun 2026"
/// - Tahun tidak dibungkus tanda kurung, namun tetap dinamis sesuai filter.
String buildReportJudul({
  String? blokTitle,
  DhkpKategoriFilter? kategoriFilter,
  String? tahun,
}) {
  final isSemuaBlok =
      blokTitle == null ||
      blokTitle.isEmpty ||
      blokTitle == 'Semua Blok' ||
      blokTitle == semuaBlokValue;

  final filterLabel =
      (kategoriFilter != null && kategoriFilter != DhkpKategoriFilter.semua)
      ? kategoriFilter.label
      : '';

  final String middlePart;
  if (isSemuaBlok) {
    middlePart = filterLabel.isNotEmpty ? ' - $filterLabel' : ' - Semua Blok';
  } else {
    final cleanBlok = blokTitle
        .replaceFirst(RegExp(r'^Blok\s+', caseSensitive: false), '')
        .trim();
    middlePart = filterLabel.isNotEmpty
        ? ' $cleanBlok - $filterLabel'
        : ' $cleanBlok';
  }

  final tahunPart = (tahun == null || tahun.trim().isEmpty)
      ? 'Semua Tahun'
      : 'Tahun ${tahun.trim()}';

  return 'Laporan Data Blok$middlePart $tahunPart';
}

/// Value object terenkapsulasi untuk ringkasan kartu statistik PDF laporan blok.
/// Aman dikirim lintas isolate karena hanya menyimpan primitif, record, & enum.
class BlokReportSummary {
  final DhkpKategoriFilter? kategoriFilter;
  final BlokSummaryBucket sudahBayar;
  final BlokSummaryBucket belumBayar;
  final BlokSummaryBucket targetPemda;
  final BlokSummaryBucket blacklist;
  final BlokSummaryBucket bermasalah;
  final BlokSummaryBucket total;

  const BlokReportSummary({
    this.kategoriFilter,
    required this.sudahBayar,
    required this.belumBayar,
    required this.targetPemda,
    required this.blacklist,
    required this.bermasalah,
    required this.total,
  });

  factory BlokReportSummary.fromRecords(
    List<BlokRecord> records, {
    DhkpKategoriFilter? kategoriFilter,
    int totalPbb = 0,
  }) {
    final effectiveTotalPbb = totalPbb != 0
        ? totalPbb
        : records.fold<int>(0, (sum, r) => sum + r.jumlahPbbValue);
    final metrics = DhkpSummaryMetrics.compute(records);

    var blCount = 0;
    var blNom = 0;
    var bmCount = 0;
    var bmNom = 0;
    for (final r in records) {
      if (r.isBlacklist) {
        blCount++;
        blNom += r.jumlahPbbValue;
      } else if (r.isBermasalah) {
        bmCount++;
        bmNom += r.jumlahPbbValue;
      }
    }

    BlokSummaryBucket resolve(int count, int nominal, DhkpKategoriFilter target) => (
      count: count > 0
          ? count
          : (kategoriFilter == target ? records.length : 0),
      nominal: nominal > 0
          ? nominal
          : (kategoriFilter == target ? effectiveTotalPbb : 0),
    );

    return BlokReportSummary(
      kategoriFilter: kategoriFilter,
      sudahBayar: resolve(
        metrics.sudahBayarCount,
        metrics.sudahBayarNominal,
        DhkpKategoriFilter.sudahBayar,
      ),
      belumBayar: resolve(
        metrics.belumBayarCount,
        metrics.belumBayarNominal,
        DhkpKategoriFilter.belumBayar,
      ),
      targetPemda: resolve(
        metrics.targetPemdaCount,
        metrics.targetPemdaNominal,
        DhkpKategoriFilter.targetPemda,
      ),
      blacklist: resolve(blCount, blNom, DhkpKategoriFilter.blacklist),
      bermasalah: resolve(bmCount, bmNom, DhkpKategoriFilter.bermasalah),
      total: (
        count: metrics.totalCount > 0 ? metrics.totalCount : records.length,
        nominal: metrics.totalNominal > 0
            ? metrics.totalNominal
            : effectiveTotalPbb,
      ),
    );
  }

  bool get isFiltered =>
      kategoriFilter != null && kategoriFilter != DhkpKategoriFilter.semua;

  String _pct(int nominal) =>
      (total.nominal > 0 ? nominal / total.nominal * 100 : 0)
          .toStringAsFixed(1);

  pw.Widget buildWidget() {
    final cards = isFiltered
        ? [_buildFilteredCard(kategoriFilter!)]
        : [
            _buildCard(
              'Sudah Bayar',
              sudahBayar.nominal,
              '${sudahBayar.count} NOP (${_pct(sudahBayar.nominal)}%)',
              PdfColors.green800,
            ),
            _buildCard(
              'Kurang Bayar',
              belumBayar.nominal,
              '${belumBayar.count} NOP (${_pct(belumBayar.nominal)}%)',
              PdfColors.orange800,
            ),
            _buildCard(
              'Target Pemda (Hanya Tampil)',
              targetPemda.nominal,
              '${targetPemda.count} NOP (Dipisah)',
              PdfColors.red800,
            ),
            _buildCard(
              'Total Keseluruhan (Bayar + Kurang)',
              total.nominal,
              '${total.count} NOP (Kewenangan Desa)',
              PdfColors.blue800,
            ),
          ];

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
        color: PdfColors.grey100,
      ),
      child: pw.Row(
        mainAxisAlignment: isFiltered
            ? pw.MainAxisAlignment.end
            : pw.MainAxisAlignment.spaceBetween,
        children: cards,
      ),
    );
  }

  BlokSummaryBucket _fallbackToBelumBayar(BlokSummaryBucket primary) => (
    count: primary.count > 0 ? primary.count : belumBayar.count,
    nominal: primary.nominal > 0 ? primary.nominal : belumBayar.nominal,
  );

  pw.Widget _buildFilteredCard(DhkpKategoriFilter filter) => switch (filter) {
    DhkpKategoriFilter.sudahBayar => _buildCard(
      'Sudah Bayar',
      sudahBayar.nominal,
      '${sudahBayar.count} NOP',
      PdfColors.green800,
    ),
    DhkpKategoriFilter.belumBayar => _buildCard(
      'Kurang Bayar',
      belumBayar.nominal,
      '${belumBayar.count} NOP',
      PdfColors.orange800,
    ),
    DhkpKategoriFilter.blacklist => () {
      final bucket = _fallbackToBelumBayar(blacklist);
      return _buildCard(
        'Kurang Bayar (Blacklist)',
        bucket.nominal,
        '${bucket.count} NOP',
        PdfColors.orange800,
      );
    }(),
    DhkpKategoriFilter.bermasalah => () {
      final bucket = _fallbackToBelumBayar(bermasalah);
      return _buildCard(
        'Kurang Bayar (Bermasalah)',
        bucket.nominal,
        '${bucket.count} NOP',
        PdfColors.red800,
      );
    }(),
    DhkpKategoriFilter.targetPemda => _buildCard(
      'Target Pemda (Hanya Tampil)',
      targetPemda.nominal,
      '${targetPemda.count} NOP (Dipisah)',
      PdfColors.red800,
    ),
    DhkpKategoriFilter.nihil || DhkpKategoriFilter.semua => _buildCard(
      'Total Terfilter',
      total.nominal,
      '${total.count} NOP',
      PdfColors.blue800,
    ),
  };

  static pw.Widget _buildCard(
    String title,
    int nominal,
    String subtitle,
    PdfColor titleColor,
  ) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(
        title,
        style: pw.TextStyle(
          fontSize: 8,
          fontWeight: pw.FontWeight.bold,
          color: titleColor,
        ),
      ),
      pw.SizedBox(height: 2),
      pw.Text(
        formatRupiah(nominal),
        style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
      ),
      pw.Text(
        subtitle,
        style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
      ),
    ],
  );
}

class _PdfIsolateParam {
  final SendPort sendPort;
  final List<List<String>> rows;
  final String judul;
  final BlokReportSummary summary;

  const _PdfIsolateParam({
    required this.sendPort,
    required this.rows,
    required this.judul,
    required this.summary,
  });
}

int _estimateTotalPages(int rowCount) =>
    rowCount <= 24 ? 1 : 1 + ((rowCount - 24) / 26).ceil();

const _pdfColumnWidths = <int, pw.TableColumnWidth>{
  0: pw.FixedColumnWidth(26), // No
  1: pw.FixedColumnWidth(28), // Blok (017)
  2: pw.FlexColumnWidth(2.0), // Nama WP
  3: pw.FixedColumnWidth(94), // NOP (32.05.200.004.017-0006.0)
  4: pw.FixedColumnWidth(28), // Tahun (2026)
  5: pw.FixedColumnWidth(54), // Tanggal Bayar
  6: pw.FixedColumnWidth(58), // Jumlah PBB (Rp 51.425)
  7: pw.FixedColumnWidth(52), // Status Bayar
  8: pw.FixedColumnWidth(36), // Target Pemda (Ya / -)
  9: pw.FlexColumnWidth(3.0), // Catatan
};

const _pdfColumnAlignments = <int, pw.AlignmentGeometry>{
  0: pw.Alignment.center,
  1: pw.Alignment.center,
  2: pw.Alignment.centerLeft,
  3: pw.Alignment.center,
  4: pw.Alignment.center,
  5: pw.Alignment.center,
  6: pw.Alignment.centerRight,
  7: pw.Alignment.center,
  8: pw.Alignment.center,
  9: pw.Alignment.centerLeft,
};

void _pdfWorkerEntry(_PdfIsolateParam param) async {
  try {
    if (param.rows.isEmpty) {
      final bytes = await BaseTableExporter.buildEmptyPdfBytes(
        title: param.judul,
        emptyMessage: 'Tidak ada data yang tersedia.',
      );
      param.sendPort.send({'type': 'done', 'bytes': bytes});
      return;
    }

    final doc = pw.Document();
    final totalHalaman = _estimateTotalPages(param.rows.length);

    param.sendPort.send({
      'type': 'progress',
      'current': 1,
      'total': totalHalaman,
    });

    doc.addPage(
      pw.MultiPage(
        maxPages: 10000,
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  param.judul,
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
                pw.Text(
                  'Hal ${context.pageNumber} dari ${context.pagesCount}',
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ],
            ),
            pw.SizedBox(height: 8),
          ],
        ),
        build: (context) => [
          pw.TableHelper.fromTextArray(
            headers: BlokReportTableSchema.headers,
            data: param.rows,
            columnWidths: _pdfColumnWidths,
            cellStyle: const pw.TextStyle(fontSize: 6.8),
            headerStyle: pw.TextStyle(
              fontSize: 7,
              fontWeight: pw.FontWeight.bold,
            ),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellAlignment: pw.Alignment.centerLeft,
            cellAlignments: _pdfColumnAlignments,
            headerAlignments: _pdfColumnAlignments,
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 2.5,
              vertical: 2,
            ),
          ),
          pw.SizedBox(height: 10),
          param.summary.buildWidget(),
        ],
      ),
    );

    final bytes = await doc.save();
    final actualPages = doc.document.pdfPageList.pages.length;
    final finalPages = actualPages > 0 ? actualPages : totalHalaman;
    param.sendPort.send({
      'type': 'done',
      'bytes': bytes,
      'totalPages': finalPages,
    });
  } catch (e) {
    param.sendPort.send({'type': 'error', 'error': e.toString()});
  }
}

/// Pengecualian ketika pengguna membatalkan proses pembuatan dokumen cetak DHKP.
class BlokPrintCancelledException implements Exception {
  final String message;
  const BlokPrintCancelledException([
    this.message = 'Proses penyusunan dokumen cetak DHKP dibatalkan.',
  ]);

  @override
  String toString() => message;
}

/// Token pembatalan kooperatif untuk menghentikan isolate pembuatan PDF DHKP
/// seketika jika pengguna menekan Batal Cetak.
class BlokPrintCancelToken {
  bool _isCancelled = false;
  final List<void Function()> _listeners = <void Function()>[];

  bool get isCancelled => _isCancelled;

  void cancel() {
    if (_isCancelled) return;
    _isCancelled = true;
    final snapshot = List<void Function()>.from(_listeners);
    _listeners.clear();
    for (final listener in snapshot) {
      listener();
    }
  }

  void addListener(void Function() listener) {
    if (_isCancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}

/// Membuat PDF laporan data blok. [records] harus sudah diurutkan sebelum
/// dipanggil (laporan selalu urut blok lalu nomor wilayah menaik).
///
/// Menggunakan background isolate agar antarmuka (UI) bebas dari lag.
class BlokReportPdf {
  static Future<Uint8List> build(
    List<BlokRecord> records, {
    String? tahun,
    String? blokTitle,
    DhkpKategoriFilter? kategoriFilter,
    String? customJudul,
    int totalPbb = 0,
    Future<void> Function(int current, int total)? onProgress,
    int pacingDelayMs = 120,
    BlokPrintCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) {
      throw const BlokPrintCancelledException();
    }

    final judul =
        customJudul ??
        buildReportJudul(
          blokTitle: blokTitle,
          kategoriFilter: kategoriFilter,
          tahun: tahun,
        );

    if (records.isEmpty) {
      final bytes = await BaseTableExporter.buildEmptyPdfBytes(
        title: judul,
        emptyMessage: 'Tidak ada data yang tersedia.',
      );
      if (cancelToken?.isCancelled == true) {
        throw const BlokPrintCancelledException();
      }
      return bytes;
    }

    final allRows = BlokReportTableSchema.mapRecords(
      records,
      sanitizeForPdf: true,
      targetPemdaLabel: 'Ya',
    );
    final totalHalaman = _estimateTotalPages(records.length);

    Timer? progressTimer;
    var currentHalaman = 1;
    if (onProgress != null) {
      if (cancelToken?.isCancelled == true) {
        throw const BlokPrintCancelledException();
      }
      onProgress(1, totalHalaman);
      if (totalHalaman > 1) {
        final intervalMs = pacingDelayMs.clamp(60, 250);
        progressTimer = Timer.periodic(Duration(milliseconds: intervalMs), (
          timer,
        ) {
          if (cancelToken?.isCancelled == true) {
            timer.cancel();
            return;
          }
          if (currentHalaman < totalHalaman) {
            currentHalaman++;
            onProgress(currentHalaman, totalHalaman);
          } else {
            timer.cancel();
          }
        });
      }
    }

    final receivePort = ReceivePort();
    final completer = Completer<Uint8List>();
    completer.future.ignore();
    Isolate? spawnedIsolate;

    void onCancelRequested() {
      progressTimer?.cancel();
      spawnedIsolate?.kill(priority: Isolate.immediate);
      spawnedIsolate = null;
      receivePort.close();
      if (!completer.isCompleted) {
        completer.completeError(const BlokPrintCancelledException());
      }
    }

    cancelToken?.addListener(onCancelRequested);

    receivePort.listen((dynamic message) {
      if (cancelToken?.isCancelled == true) {
        onCancelRequested();
        return;
      }
      if (message is Map<String, dynamic>) {
        final type = message['type'] as String?;
        if (type == 'progress') {
          final cur = message['current'] as int;
          final tot = message['total'] as int;
          if (onProgress != null &&
              cur > currentHalaman &&
              cancelToken?.isCancelled != true) {
            currentHalaman = cur;
            onProgress(cur, tot);
          }
        } else if (type == 'done') {
          progressTimer?.cancel();
          final finalTotal = message['totalPages'] as int? ?? totalHalaman;
          if (onProgress != null && cancelToken?.isCancelled != true) {
            onProgress(finalTotal, finalTotal);
          }
          if (!completer.isCompleted) {
            completer.complete(message['bytes'] as Uint8List);
          }
          receivePort.close();
        } else if (type == 'error') {
          progressTimer?.cancel();
          if (!completer.isCompleted) {
            completer.completeError(Exception(message['error']));
          }
          receivePort.close();
        }
      }
    });

    final param = _PdfIsolateParam(
      sendPort: receivePort.sendPort,
      rows: allRows,
      judul: judul,
      summary: BlokReportSummary.fromRecords(
        records,
        kategoriFilter: kategoriFilter,
        totalPbb: totalPbb,
      ),
    );

    try {
      spawnedIsolate = await Isolate.spawn(_pdfWorkerEntry, param);
      if (cancelToken?.isCancelled == true) {
        onCancelRequested();
      }
      return await completer.future;
    } finally {
      progressTimer?.cancel();
      cancelToken?.removeListener(onCancelRequested);
    }
  }
}
