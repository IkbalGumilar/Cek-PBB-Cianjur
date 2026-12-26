import 'dart:io';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';

import 'blok_record.dart';
import 'dhkp/blok_csv_codec.dart';
import 'dusun_data.dart';
import 'nop_helper.dart';
import 'tax_record.dart';

/// Kontrak sumber baris tabular mentah untuk format berkas yang berbeda (CSV, Excel).
abstract interface class _TabularRowSource {
  Future<List<List<dynamic>>> readRows(
    String path, {
    bool preferFullDhkpSheet = false,
  });
}

class _CsvRowSource implements _TabularRowSource {
  const _CsvRowSource();

  @override
  Future<List<List<dynamic>>> readRows(
    String path, {
    bool preferFullDhkpSheet = false,
  }) async {
    final content = await File(path).readAsString();
    return Csv().decode(content);
  }
}

class _ExcelRowSource implements _TabularRowSource {
  const _ExcelRowSource();

  @override
  Future<List<List<dynamic>>> readRows(
    String path, {
    bool preferFullDhkpSheet = false,
  }) async {
    final bytes = await File(path).readAsBytes();
    final workbook = Excel.decodeBytes(bytes);
    if (workbook.tables.isEmpty) return const [];

    var sheet = workbook.tables[workbook.tables.keys.first]!;
    if (preferFullDhkpSheet) {
      // Pilih sheet yang memiliki data tabel lengkap (mis. "Semua NOP" atau sheet pertama yang cocok)
      for (final name in workbook.tables.keys) {
        final lowerName = name.toLowerCase();
        if (lowerName.contains('semua nop') ||
            lowerName.contains('all') ||
            lowerName.contains('dhkp')) {
          sheet = workbook.tables[name]!;
          break;
        }
      }
    }

    return sheet.rows
        .map((row) => row.map((cell) => cell?.value?.toString() ?? '').toList())
        .toList();
  }
}

/// Pembaca sel terindeks yang mengenkapsulasi pencarian kolom header dan
/// pengecekan batas indeks baris agar pemetaan kolom tetap ringkas dan aman.
class _IndexedRowReader {
  final List<String> _headers;

  _IndexedRowReader(List<dynamic> headerRow)
    : _headers = headerRow
          .map((c) => c.toString().trim().toLowerCase())
          .toList();

  int findColumn(List<String> candidates) {
    for (final candidate in candidates) {
      final idx = _headers.indexOf(candidate.toLowerCase());
      if (idx != -1) return idx;
    }
    return -1;
  }

  String cell(List<dynamic> row, int col, {String fallback = ''}) {
    if (col < 0 || col >= row.length) return fallback;
    final value = row[col].toString().trim();
    return value.isEmpty ? fallback : value;
  }

  String? nullableCell(List<dynamic> row, int col) {
    final value = cell(row, col);
    return value.isEmpty ? null : value;
  }
}

class FileImporter {
  static _TabularRowSource _rowSourceForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.csv')) return const _CsvRowSource();
    if (lower.endsWith('.xlsx') || lower.endsWith('.xls')) {
      return const _ExcelRowSource();
    }
    throw UnsupportedError('Format file tidak didukung: $path');
  }

  /// Impor daftar TaxRecord sederhana (hanya NOP). Kompatibel mundur dengan fitur cek massal.
  static Future<List<TaxRecord>> importFrom(String path) async {
    if (path.toLowerCase().endsWith('.txt')) {
      final content = await File(path).readAsString();
      return importFromText(content);
    }
    final rows = await _rowSourceForPath(path).readRows(path);
    return _extractNopColumn(rows);
  }

  /// Impor lengkap seluruh baris DHKP ke bentuk [BlokRecord] dari file Excel (.xlsx/.xls) atau .csv.
  ///
  /// Otomatis memetakan seluruh kolom (Nama WP, NOP, Pokok PBB, Status Bayar, Target Pemda,
  /// Luas, NJOP, Alamat, RT) dan memvalidasi aturan:
  /// 1. Pokok PBB >= Rp 2.000.000 otomatis berstatus Target Pemda (isTargetPemda = true).
  /// 2. Bila terdapat kolom Dusun, otomatis menyusun pemetaan Dusun dinamis di [DusunData].
  static Future<List<BlokRecord>> importBlokRecordsFrom(String path) async {
    final rows = await _rowSourceForPath(
      path,
    ).readRows(path, preferFullDhkpSheet: true);
    return _parseBlokRows(rows);
  }

  static List<BlokRecord> _parseBlokRows(List<List<dynamic>> rows) {
    if (rows.isEmpty) return [];

    // Cari baris header yang memuat kolom NOP
    var headerRowIdx = -1;
    for (var i = 0; i < rows.length && i < 15; i++) {
      final hasNop = rows[i].any(
        (c) => c.toString().trim().toLowerCase() == 'nop',
      );
      if (hasNop) {
        headerRowIdx = i;
        break;
      }
    }
    if (headerRowIdx == -1) return [];

    final reader = _IndexedRowReader(rows[headerRowIdx]);
    final nopCol = reader.findColumn(['nop']);
    final namaCol = reader.findColumn(['nama wp', 'nama_wp', 'nama']);
    final tahunCol = reader.findColumn(['tahun bayar', 'tahun_pajak', 'tahun']);
    final tglCol = reader.findColumn([
      'tanggal bayar',
      'tanggal_pembayaran',
      'tgl bayar',
      'tgl',
    ]);
    final pokokCol = reader.findColumn([
      'jumlah pbb',
      'pokok_tagihan',
      'pokok_ketetapan',
      'pokok',
      'pbb',
    ]);
    final statusCol = reader.findColumn(['status bayar', 'status']);
    final fotoCol = reader.findColumn(['foto', 'nama foto', 'gambar']);
    final tpCol = reader.findColumn(['target pemda', 'target_pemda', 'pemda']);
    final catatanCol = reader.findColumn(['catatan', 'keterangan']);
    final luasBumiCol = reader.findColumn(['luas bumi', 'luas_bumi']);
    final luasBngCol = reader.findColumn(['luas bangunan', 'luas_bangunan']);
    final njopBumiCol = reader.findColumn(['njop bumi', 'njop_bumi']);
    final njopBngCol = reader.findColumn(['njop bangunan', 'njop_bangunan']);
    final kecCol = reader.findColumn(['kecamatan', 'kecamatan_op']);
    final kelCol = reader.findColumn(['kelurahan', 'kelurahan_op']);
    final almtObjCol = reader.findColumn(['alamat objek', 'alamat_op']);
    final almtWpCol = reader.findColumn(['alamat wp', 'alamat_wp']);
    final rtCol = reader.findColumn(['rt objek', 'rt_op', 'rt']);
    final dusunCol = reader.findColumn(['dusun', 'wilayah']);

    final currentYear = '${DateTime.now().year}';
    final records = <BlokRecord>[];
    final dusunBlockMap = <int, Set<String>>{};

    for (var i = headerRowIdx + 1; i < rows.length; i++) {
      final row = rows[i];
      final rawNop = reader.cell(row, nopCol);
      final nopDigits = rawNop.replaceAll(RegExp(r'[^0-9]'), '');
      if (nopDigits.length != 18) continue;

      final detectedPrefix = nopDigits.substring(0, 10);
      if (activeNopPrefix != detectedPrefix) {
        activeNopPrefix = detectedPrefix;
      }

      final nama = reader.cell(row, namaCol);
      final tahun = reader.cell(row, tahunCol, fallback: currentYear);
      final tanggal = reader.cell(row, tglCol);
      final pokok = reader.cell(row, pokokCol);
      var status = reader.cell(
        row,
        statusCol,
        fallback: tanggal.isNotEmpty ? 'Sudah Bayar' : 'Belum Bayar',
      );
      if (status.toLowerCase() == 'belum lunas') status = 'Belum Bayar';
      if (status.toLowerCase() == 'lunas') status = 'Sudah Bayar';

      final pokokVal = parseNominalRupiah(pokok);
      final isTargetPemda =
          BlokCsvCodec.isTruthyTargetPemda(reader.cell(row, tpCol)) ||
          pokokVal >= 2000000;

      final kec = reader.cell(
        row,
        kecCol,
        fallback: lookupKecamatanName(nopKecamatan(nopDigits)),
      );
      final kel = reader.cell(
        row,
        kelCol,
        fallback: lookupKelurahanName(
          nopKelurahan(nopDigits),
          kecamatanCode: nopKecamatan(nopDigits),
        ),
      );

      // Deteksi dusun bila ada di baris
      final dStr = reader.cell(row, dusunCol);
      if (dStr.isNotEmpty) {
        final dNum = int.tryParse(dStr.replaceAll(RegExp(r'[^0-9]'), ''));
        if (dNum != null && dNum > 0) {
          dusunBlockMap.putIfAbsent(dNum, () => <String>{}).add(
            nopBlok(nopDigits),
          );
        }
      }

      records.add(
        BlokRecord(
          namaWajibPajak: nama.isEmpty
              ? 'WP ${nopBlok(nopDigits)}/${nopWilayah(nopDigits)}'
              : nama,
          nop: nopDigits,
          tahunBayar: tahun,
          tanggalBayar: tanggal,
          jumlahPbb: cleanNominalRupiah(pokok),
          statusBayar: status,
          namaFoto: reader.nullableCell(row, fotoCol),
          isTargetPemda: isTargetPemda,
          catatan: reader.cell(row, catatanCol),
          luasBumi: reader.cell(row, luasBumiCol),
          luasBangunan: reader.cell(row, luasBngCol),
          njopBumi: reader.cell(row, njopBumiCol),
          njopBangunan: reader.cell(row, njopBngCol),
          kecamatan: kec,
          kelurahan: kel,
          alamatObjek: reader.cell(row, almtObjCol),
          alamatWp: reader.cell(row, almtWpCol),
          rtObjek: reader.cell(row, rtCol),
        ),
      );
    }

    // Jika berhasil mendeteksi pembagian dusun dari file, perbarui DusunData secara dinamis
    if (dusunBlockMap.isNotEmpty) {
      final detectedDusuns = dusunBlockMap.entries.map((e) {
        final bloksList = e.value.toList()..sort();
        return Dusun(number: e.key, bloks: bloksList);
      }).toList()..sort((a, b) => a.number.compareTo(b.number));
      DusunData.instance.setDusuns(detectedDusuns);
    }

    return records;
  }

  static List<TaxRecord> importFromText(String content) {
    final tokens = content.split(RegExp(r'[,\n\r]+'));
    return _toRecords(tokens);
  }

  static List<TaxRecord> _extractNopColumn(List<List<dynamic>> rows) {
    if (rows.isEmpty) return [];

    var nopColumn = 0;
    var startRow = 0;
    final headerIndex = rows.first
        .map((c) => c.toString().trim().toLowerCase())
        .toList()
        .indexWhere((c) => c == 'nop');
    if (headerIndex != -1) {
      nopColumn = headerIndex;
      startRow = 1;
    }

    final tokens = <String>[
      for (var i = startRow; i < rows.length; i++)
        if (nopColumn < rows[i].length) rows[i][nopColumn].toString(),
    ];
    return _toRecords(tokens);
  }

  static List<TaxRecord> _toRecords(List<String> tokens) {
    final seen = <String>{};
    final records = <TaxRecord>[];
    for (final raw in tokens) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty || trimmed.toLowerCase() == 'nan') continue;
      final nop = expandNop(trimmed);
      if (!seen.add(nop)) continue;
      records.add(TaxRecord(nop: nop));
    }
    return records;
  }
}
