import 'dart:typed_data';

import '../base_table_exporter.dart';
import '../staff_portal_client.dart';

export '../base_table_exporter.dart' show AppExportFormat;

typedef MonitoringExportFormat = AppExportFormat;

/// Ekspor hasil tabel generik Monitoring Wilayah (headers+rows apa adanya
/// dari server, beda-beda tiap tab) ke CSV/Excel/PDF — mengimplementasikan
/// Template Method [BaseTableExporter].
class MonitoringResultExporter
    extends BaseTableExporter<MonitoringTableResult> {
  const MonitoringResultExporter();

  static const MonitoringResultExporter instance = MonitoringResultExporter();

  @override
  List<String> headersFor(MonitoringTableResult data) => data.headers;

  @override
  List<List<String>> mapRows(MonitoringTableResult data) => data.rows;

  static Future<Uint8List> build(
    MonitoringExportFormat format,
    MonitoringTableResult result,
    String title,
  ) => instance.buildBytes(format, result, title: title);

  /// [prefix] memisahkan berkas antar-modul yang sama-sama memakai pengekspor
  /// ini (mis. `monitoring_…` vs `anggota_…`), supaya berkas unduhan tidak
  /// tercampur di folder Dokumen.
  static String fileName(
    MonitoringExportFormat format,
    String title, {
    String prefix = 'monitoring',
  }) => BaseTableExporter.formatFileName(
    prefix: prefix,
    identifier: title,
    format: format,
  );
}
