import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';

import '../base_table_exporter.dart';
import '../blok_record.dart';
import '../nop_helper.dart';

/// Codec terpusat untuk serialisasi dan deserialisasi CSV [BlokRecord].
///
/// Mempertahankan urutan 18 kolom standar serta kompatibilitas mundur
/// dengan backup CSV versi lama (minimal 4 kolom pada database lokal
/// dan minimal 2 kolom pada paket arsip `.dkhp`).
class BlokCsvCodec {
  BlokCsvCodec._();

  static const List<String> baseCsvHeader = [
    'Nama WP',
    'NOP',
    'Tahun Bayar',
    'Tanggal Bayar',
    'Jumlah PBB',
  ];

  static const List<String> fullCsvHeader = [
    ...baseCsvHeader,
    'Status Bayar',
    'Foto',
    'Target Pemda',
    'Catatan',
    'Luas Bumi',
    'Luas Bangunan',
    'NJOP Bumi',
    'NJOP Bangunan',
    'Kecamatan',
    'Kelurahan',
    'Alamat Objek',
    'Alamat WP',
    'RT Objek',
  ];

  /// Serialisasi internal untuk `blok_data.csv` dan `data.csv` paket `.dkhp`.
  /// Format penyimpanan internal tidak dimodifikasi agar pembacaan ulang tetap presisi.
  static String encodeRecords(Iterable<BlokRecord> records) {
    final rows = <List<String>>[
      fullCsvHeader,
      for (final r in records)
        [
          r.namaWajibPajak,
          r.nop,
          r.tahunBayar,
          r.tanggalBayar,
          r.jumlahPbb,
          r.statusBayar,
          r.namaFoto ?? '',
          r.isTargetPemda ? '1' : '0',
          r.catatan,
          r.luasBumi,
          r.luasBangunan,
          r.njopBumi,
          r.njopBangunan,
          r.kecamatan,
          r.kelurahan,
          r.alamatObjek,
          r.alamatWp,
          r.rtObjek,
        ],
    ];
    return Csv().encode(rows);
  }

  /// Serialisasi CSV laporan yang dibuka pengguna di aplikasi spreadsheet (disanitasi dari formula injection).
  static String encodeReportCsv(Iterable<BlokRecord> records) {
    final rows = <List<String>>[
      ['Blok', 'Nomor Wilayah', ...baseCsvHeader],
      for (final r in records)
        [
          BaseTableExporter.sanitizeSpreadsheetCell(r.blok),
          BaseTableExporter.sanitizeSpreadsheetCell(r.wilayah),
          BaseTableExporter.sanitizeSpreadsheetCell(r.namaWajibPajak),
          BaseTableExporter.sanitizeSpreadsheetCell(r.nop),
          BaseTableExporter.sanitizeSpreadsheetCell(r.tahunBayar),
          BaseTableExporter.sanitizeSpreadsheetCell(r.tanggalBayar),
          BaseTableExporter.sanitizeSpreadsheetCell(r.jumlahPbb),
        ],
    ];
    return Csv().encode(rows);
  }

  /// Membaca isi CSV database lokal `blok_data.csv` atau backup CSV legacy.
  static List<BlokRecord> decodeDatabaseCsv(String content) => _decodeRows(
    content,
    minColumns: 4,
    stripNopNonDigits: false,
    fallbackNamaFromNop: false,
    fallbackYear: null,
    inferTargetPemdaFromNominal: false,
  );

  /// Membaca isi `data.csv` dari dalam arsip `.dkhp` / `.dat`.
  static List<BlokRecord> decodeArchiveCsv(
    String content, {
    String? fallbackYear,
  }) => _decodeRows(
    content,
    minColumns: 2,
    stripNopNonDigits: true,
    fallbackNamaFromNop: true,
    fallbackYear: fallbackYear ?? '${DateTime.now().year}',
    inferTargetPemdaFromNominal: true,
  );

  static List<BlokRecord> _decodeRows(
    String content, {
    required int minColumns,
    required bool stripNopNonDigits,
    required bool fallbackNamaFromNop,
    required String? fallbackYear,
    required bool inferTargetPemdaFromNominal,
  }) {
    if (content.trim().isEmpty) return [];
    final rows = Csv().decode(content);
    final records = <BlokRecord>[];

    for (final row in rows.skip(1)) {
      if (row.length < minColumns) continue;
      final rawNop = row[1].toString().trim();
      final nop = stripNopNonDigits
          ? rawNop.replaceAll(RegExp(r'[^0-9]'), '')
          : rawNop;
      if (nop.length != 18) continue;

      final rawNama = row[0].toString().trim();
      final nama = (fallbackNamaFromNop && rawNama.isEmpty)
          ? 'WP ${nopBlok(nop)}/${nopWilayah(nop)}'
          : rawNama;
      final rawTahun = _cell(row, 2);
      final tahunBayar = (rawTahun.isEmpty && fallbackYear != null)
          ? fallbackYear
          : rawTahun;
      final tanggalBayar = _cell(row, 3);
      final pokok = _cell(row, 4);
      final rawStatus = _cell(row, 5);
      final rawFoto = _cell(row, 6);
      final namaFoto = rawFoto.isNotEmpty ? rawFoto : null;
      final rawTargetPemda = _cell(row, 7);

      final isTargetPemda =
          isTruthyTargetPemda(rawTargetPemda) ||
          (inferTargetPemdaFromNominal &&
              rawTargetPemda.isEmpty &&
              parseNominalRupiah(pokok) >= 2000000);

      final status =
          (!isTargetPemda && rawStatus.toLowerCase().contains('bermasalah'))
          ? 'Bermasalah'
          : ((tanggalBayar.isNotEmpty && tanggalBayar != '0')
                ? 'Sudah Bayar'
                : (rawStatus.isNotEmpty ? rawStatus : 'Belum Bayar'));

      records.add(
        BlokRecord(
          namaWajibPajak: nama,
          nop: nop,
          tahunBayar: tahunBayar,
          tanggalBayar: tanggalBayar,
          jumlahPbb: cleanNominalRupiah(pokok),
          statusBayar: status,
          namaFoto: namaFoto,
          isTargetPemda: isTargetPemda,
          catatan: _cell(row, 8),
          luasBumi: _cell(row, 9),
          luasBangunan: _cell(row, 10),
          njopBumi: _cell(row, 11),
          njopBangunan: _cell(row, 12),
          kecamatan: _cell(row, 13),
          kelurahan: _cell(row, 14),
          alamatObjek: _cell(row, 15),
          alamatWp: _cell(row, 16),
          rtObjek: _cell(row, 17),
        ),
      );
    }
    return records;
  }

  /// Backward-compat: mendeteksi CSV polos warisan yang diawali `Nama WP`.
  static String? tryDecodeLegacyPlainCsv(Uint8List fileBytes) {
    try {
      final text = utf8.decode(fileBytes);
      if (!text.trimLeft().startsWith(baseCsvHeader.first)) return null;
      return text;
    } catch (_) {
      return null;
    }
  }

  /// Memeriksa apakah nilai kolom `Target Pemda` bernilai benar (truthy).
  static bool isTruthyTargetPemda(String raw) {
    final value = raw.trim().toLowerCase();
    return value == '1' ||
        value == 'true' ||
        value == 'ya' ||
        value == 'yes' ||
        value.contains('target') ||
        value.contains('pemda');
  }

  static String _cell(List<dynamic> row, int index) =>
      row.length > index ? row[index].toString().trim() : '';
}
