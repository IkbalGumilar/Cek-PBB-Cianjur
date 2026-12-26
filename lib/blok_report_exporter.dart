import 'dart:typed_data';

import 'base_table_exporter.dart';
import 'blok_record.dart';
import 'blok_report_pdf.dart';
import 'dhkp/blok_catatan_models.dart';

export 'base_table_exporter.dart' show AppExportFormat;

typedef BlokExportFormat = AppExportFormat;

/// Membangun berkas laporan data blok (CSV/Excel/PDF) dari daftar record yang
/// sama — mengimplementasikan Template Method [BaseTableExporter] dan berbagi
/// [BlokReportTableSchema] dengan [BlokReportPdf].
class BlokReportExporter extends BaseTableExporter<List<BlokRecord>> {
  const BlokReportExporter();

  static const BlokReportExporter instance = BlokReportExporter();

  @override
  List<String> get headers => BlokReportTableSchema.headers;

  @override
  List<List<String>> mapRows(List<BlokRecord> records) => [
    ...BlokReportTableSchema.mapRecords(records),
    ...BlokReportTableSchema.buildSummaryRows(records),
  ];

  static Future<Uint8List> build(
    BlokExportFormat format,
    List<BlokRecord> records, {
    String? tahun,
    String? blokTitle,
    DhkpKategoriFilter? kategoriFilter,
    Future<void> Function(int current, int total)? onProgress,
    int pacingDelayMs = 120,
    BlokPrintCancelToken? cancelToken,
  }) async {
    switch (format) {
      case BlokExportFormat.csv:
        return instance.buildCsvBytes(records);
      case BlokExportFormat.excel:
        return instance.buildExcelBytes(records);
      case BlokExportFormat.pdf:
        return BlokReportPdf.build(
          records,
          tahun: tahun,
          blokTitle: blokTitle,
          kategoriFilter: kategoriFilter,
          totalPbb: records.fold<int>(0, (sum, r) => sum + r.jumlahPbbValue),
          onProgress: onProgress,
          pacingDelayMs: pacingDelayMs,
          cancelToken: cancelToken,
        );
    }
  }

  static String fileName(
    BlokExportFormat format, {
    String? tahun,
    String prefix = 'laporan_data_blok',
    DhkpKategoriFilter? kategoriFilter,
  }) {
    final katSlug = kategoriFilter?.fileSlug ?? '';
    final finalPrefix = katSlug.isEmpty ? prefix : '${prefix}_$katSlug';
    final tahunPart = (tahun == null || tahun.isEmpty) ? 'semua_tahun' : tahun;
    return BaseTableExporter.formatFileName(
      prefix: finalPrefix,
      identifier: tahunPart,
      format: format,
    );
  }
}
