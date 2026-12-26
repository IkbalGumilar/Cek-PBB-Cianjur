import 'base_table_exporter.dart';
import 'tax_record.dart';

class ResultExporter extends BaseTableExporter<List<TaxRecord>> {
  const ResultExporter();

  static const ResultExporter instance = ResultExporter();

  @override
  List<String> get headers => const [
    'NOP',
    'Nama WP',
    'Status',
    'Tanggal Bayar',
    'No. STAN',
    'Nominal',
  ];

  @override
  List<List<String>> mapRows(List<TaxRecord> records) => [
    for (final r in records)
      [
        r.nop,
        r.namaWajibPajak ?? '-',
        r.status,
        r.tanggalBayar ?? '-',
        r.nomorStan ?? '-',
        r.jumlahPbb ?? '-',
      ],
  ];

  static Future<String?> saveCsv(List<TaxRecord> records) async {
    final bytes = instance.buildCsvBytes(records);
    final fileName = BaseTableExporter.formatFileName(
      prefix: 'hasil_cek_pbb',
      format: AppExportFormat.csv,
    );
    return BaseTableExporter.saveExportedBytes(
      bytes: bytes,
      fileName: fileName,
    );
  }
}
