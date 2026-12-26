import '../blok_record.dart';
import '../dhkp/dhkp_grafik_analytics.dart';
import '../nop_helper.dart';

/// Data hasil parsing satu baris tabel dari Portal Staf.
class ParsedStaffRow {
  final String nop;
  final String namaWp;
  final String alamatWp;
  final String alamatOp;
  final String rtOp;
  final String rwOp;
  final String luasBumi;
  final String njopBumi;
  final String luasBangunan;
  final String njopBangunan;
  final String tanggalBayar;
  final String jumlahPbb;
  final String status;
  final String tahun;

  const ParsedStaffRow({
    required this.nop,
    required this.namaWp,
    this.alamatWp = '',
    required this.alamatOp,
    this.rtOp = '',
    this.rwOp = '',
    this.luasBumi = '',
    this.njopBumi = '',
    this.luasBangunan = '',
    this.njopBangunan = '',
    required this.tanggalBayar,
    required this.jumlahPbb,
    this.status = '',
    this.tahun = '',
  });

  /// Mengonversi baris hasil parsing menjadi [BlokRecord] baru.
  BlokRecord toBlokRecord({
    required String tahunBayar,
    required String statusBayar,
    required String jumlahPbb,
    required String kecamatan,
    required String kelurahan,
    String? tanggalBayar,
    String? fallbackNamaWp,
    String fallbackAlamatObjek = 'Kp. Terdata Server',
    bool isTargetPemda = false,
    String? namaFoto,
    String catatan = '',
  }) {
    return BlokRecord(
      nop: nop,
      namaWajibPajak: namaWp.isNotEmpty
          ? namaWp
          : (fallbackNamaWp ?? 'WP ${nopBlok(nop)}/${nopWilayah(nop)}'),
      tahunBayar: tahunBayar,
      tanggalBayar: tanggalBayar ?? this.tanggalBayar,
      jumlahPbb: jumlahPbb,
      statusBayar: statusBayar,
      alamatObjek: alamatOp.isNotEmpty ? alamatOp : fallbackAlamatObjek,
      alamatWp: alamatWp,
      rtObjek: rtOp,
      kecamatan: kecamatan,
      kelurahan: kelurahan,
      luasBumi: luasBumi,
      njopBumi: njopBumi,
      luasBangunan: luasBangunan,
      njopBangunan: njopBangunan,
      isTargetPemda: isTargetPemda,
      namaFoto: namaFoto,
      catatan: catatan,
    );
  }

  /// Memperkaya [existing] dengan metadata non-kosong dari baris server ini.
  BlokRecord enrichRecord(
    BlokRecord existing, {
    String? statusBayar,
    String? tanggalBayar,
    String? jumlahPbb,
    String? kecamatan,
    String? kelurahan,
    bool overrideWilayah = false,
    bool? isTargetPemda,
    String? catatan,
  }) {
    final resolvedKec = overrideWilayah
        ? (kecamatan ?? existing.kecamatan)
        : (existing.kecamatan.isNotEmpty
              ? existing.kecamatan
              : (kecamatan ?? existing.kecamatan));
    final resolvedKel = overrideWilayah
        ? (kelurahan ?? existing.kelurahan)
        : (existing.kelurahan.isNotEmpty
              ? existing.kelurahan
              : (kelurahan ?? existing.kelurahan));

    return existing.copyWith(
      statusBayar: statusBayar,
      tanggalBayar: tanggalBayar,
      jumlahPbb: jumlahPbb,
      namaWajibPajak: namaWp.isNotEmpty ? namaWp : existing.namaWajibPajak,
      alamatObjek: alamatOp.isNotEmpty ? alamatOp : existing.alamatObjek,
      alamatWp: alamatWp.isNotEmpty ? alamatWp : existing.alamatWp,
      rtObjek: rtOp.isNotEmpty ? rtOp : existing.rtObjek,
      kecamatan: resolvedKec,
      kelurahan: resolvedKel,
      luasBumi: luasBumi.isNotEmpty ? luasBumi : existing.luasBumi,
      njopBumi: njopBumi.isNotEmpty ? njopBumi : existing.njopBumi,
      luasBangunan: luasBangunan.isNotEmpty
          ? luasBangunan
          : existing.luasBangunan,
      njopBangunan: njopBangunan.isNotEmpty
          ? njopBangunan
          : existing.njopBangunan,
      isTargetPemda: isTargetPemda,
      catatan: catatan,
    );
  }
}

/// Peta indeks kolom bertipe kuat hasil resolusi header tabel HTML Portal Staf.
class _ColumnIndexMap {
  final int nop;
  final int nama;
  final int alamatWp;
  final int alamatOp;
  final int rt;
  final int rw;
  final int luasBumi;
  final int njopBumi;
  final int luasBangunan;
  final int njopBangunan;
  final int pokokBayar;
  final int pokokKetetapan;
  final int total;
  final int fallbackPokok;
  final int status;
  final int tanggal;
  final int jam;
  final int tahun;

  const _ColumnIndexMap({
    required this.nop,
    required this.nama,
    required this.alamatWp,
    required this.alamatOp,
    required this.rt,
    required this.rw,
    required this.luasBumi,
    required this.njopBumi,
    required this.luasBangunan,
    required this.njopBangunan,
    required this.pokokBayar,
    required this.pokokKetetapan,
    required this.total,
    required this.fallbackPokok,
    required this.status,
    required this.tanggal,
    required this.jam,
    required this.tahun,
  });

  factory _ColumnIndexMap.fromHeaders(List<String> headers) {
    var nopIdx = -1;
    var namaIdx = -1;
    var alamatWpIdx = -1;
    var alamatOpIdx = -1;
    var rtIdx = -1;
    var rwIdx = -1;
    var luasBumiIdx = -1;
    var njopBumiIdx = -1;
    var luasBgnIdx = -1;
    var njopBgnIdx = -1;
    var pokokBayarIdx = -1;
    var pokokKetetapanIdx = -1;
    var totalIdx = -1;
    var fallbackPokokIdx = -1;
    var statusIdx = -1;
    var tglIdx = -1;
    var jamIdx = -1;
    var tahunIdx = -1;

    for (var i = 0; i < headers.length; i++) {
      final h = headers[i].toUpperCase();
      if (h == 'NOP' || (nopIdx == -1 && h.contains('NOP'))) {
        nopIdx = i;
      } else if (h.contains('ALAMAT WP') || h.contains('ALAMAT WAJIB')) {
        alamatWpIdx = i;
      } else if (h.contains('ALAMAT OP') ||
          h.contains('LETAK') ||
          (alamatOpIdx == -1 && h.contains('ALAMAT'))) {
        alamatOpIdx = i;
      } else if (h.contains('NAMA')) {
        namaIdx = i;
      } else if (h.contains('RT OP') || h == 'RT') {
        rtIdx = i;
      } else if (h.contains('RW OP') || h == 'RW') {
        rwIdx = i;
      } else if (h.contains('LUAS BUMI') || h.contains('LUAS TANAH')) {
        luasBumiIdx = i;
      } else if (h.contains('NJOP BUMI') || h.contains('NJOP TANAH')) {
        njopBumiIdx = i;
      } else if (h.contains('LUAS BANGUNAN')) {
        luasBgnIdx = i;
      } else if (h.contains('NJOP BANGUNAN')) {
        njopBgnIdx = i;
      } else if (h.contains('POKOK PEMBAYARAN') ||
          h.contains('ESTIMASI_POKOK') ||
          h.contains('ESTIMASI POKOK')) {
        pokokBayarIdx = i;
      } else if (h.contains('POKOK KETETAPAN')) {
        pokokKetetapanIdx = i;
      } else if (h == 'TOTAL' || (totalIdx == -1 && h.contains('TOTAL'))) {
        totalIdx = i;
      } else if (fallbackPokokIdx == -1 &&
          (h.contains('POKOK') ||
              h.contains('KETETAPAN') ||
              h.contains('TAGIHAN') ||
              h.contains('NOMINAL') ||
              h.contains('JUMLAH'))) {
        fallbackPokokIdx = i;
      } else if (h.contains('TANGGAL PEMBAYARAN') ||
          (tglIdx == -1 &&
              (h.contains('TGL') ||
                  h.contains('TANGGAL') ||
                  h.contains('BAYAR')))) {
        tglIdx = i;
      } else if (h.contains('JAM') ||
          h.contains('WAKTU') ||
          h.contains('PUKUL')) {
        jamIdx = i;
      } else if (h == 'THN' ||
          h == 'TAHUN' ||
          h.contains('THN PAJAK') ||
          h.contains('TAHUN PAJAK') ||
          h.contains('THN_PAJAK')) {
        tahunIdx = i;
      } else if (h == 'STATUS') {
        statusIdx = i;
      }
    }

    return _ColumnIndexMap(
      nop: nopIdx,
      nama: namaIdx,
      alamatWp: alamatWpIdx,
      alamatOp: alamatOpIdx,
      rt: rtIdx,
      rw: rwIdx,
      luasBumi: luasBumiIdx,
      njopBumi: njopBumiIdx,
      luasBangunan: luasBgnIdx,
      njopBangunan: njopBgnIdx,
      pokokBayar: pokokBayarIdx,
      pokokKetetapan: pokokKetetapanIdx,
      total: totalIdx,
      fallbackPokok: fallbackPokokIdx,
      status: statusIdx,
      tanggal: tglIdx,
      jam: jamIdx,
      tahun: tahunIdx,
    );
  }

  String cell(List<String> cells, int index) {
    if (index != -1 && index < cells.length) {
      return cells[index].trim();
    }
    return '';
  }

  String cellDigits(List<String> cells, int index, RegExp nonDigitRegex) {
    if (index != -1 && index < cells.length) {
      return cells[index].replaceAll(nonDigitRegex, '');
    }
    return '';
  }

  bool isExcludedFromYearFallback(int index) {
    return index == nop ||
        index == luasBumi ||
        index == njopBumi ||
        index == luasBangunan ||
        index == njopBangunan ||
        index == pokokBayar ||
        index == pokokKetetapan ||
        index == total ||
        index == fallbackPokok;
  }
}

/// Parser terpusat untuk baris tabel HTML Monitoring Wilayah Portal Staf.
class StaffTableRowParser {
  StaffTableRowParser._();

  static final RegExp _nonDigitRegex = RegExp(r'[^0-9]');
  static final RegExp _timeRegex = RegExp(r'\d{1,2}:\d{1,2}');
  static final RegExp _yearRegex = RegExp(r'^(19\d\d|20\d\d)$');
  static final RegExp _isoDateTimeRegex = RegExp(
    r'^\d{4}-\d{2}-\d{2}(?:\s+\d{1,2}:\d{1,2}(?::\d{1,2})?)?$',
  );

  static List<String>? _cachedHeadersRef;
  static _ColumnIndexMap? _cachedColumns;

  static _ColumnIndexMap _resolveColumns(List<String> headers) {
    if (identical(_cachedHeadersRef, headers) && _cachedColumns != null) {
      return _cachedColumns!;
    }
    final resolved = _ColumnIndexMap.fromHeaders(headers);
    _cachedHeadersRef = headers;
    _cachedColumns = resolved;
    return resolved;
  }

  /// Parse satu baris data dari sel tabel HTML Monitoring Wilayah.
  static ParsedStaffRow? parseRow(
    List<String> cells,
    List<String> headers, {
    String? defaultTahun,
  }) {
    if (cells.isEmpty) return null;

    final cols = _resolveColumns(headers);

    var rawNop = '';
    if (cols.nop != -1 && cols.nop < cells.length) {
      rawNop = cells[cols.nop];
    } else {
      // Fallback: cari sel yang memuat tepat 18 digit
      for (final c in cells) {
        final digits = c.replaceAll(_nonDigitRegex, '');
        if (digits.length == 18) {
          rawNop = digits;
          break;
        }
      }
    }

    final cleanNop = rawNop.replaceAll(_nonDigitRegex, '');
    if (cleanNop.length != 18) return null;

    final tglRaw = cols.cell(cells, cols.tanggal);
    var tgl = (tglRaw.isNotEmpty && tglRaw != '-' && tglRaw != '0')
        ? normalizePaymentDate(tglRaw, defaultTahun: defaultTahun)
        : '';

    final jamRaw = cols.cell(cells, cols.jam);
    if (jamRaw.isNotEmpty &&
        _timeRegex.hasMatch(jamRaw) &&
        !tgl.contains(':')) {
      tgl = '$tgl $jamRaw';
    }

    var parsedTahun = '';
    if (cols.tahun != -1 && cols.tahun < cells.length) {
      final tDigits = cols.cellDigits(cells, cols.tahun, _nonDigitRegex).trim();
      if (tDigits.length == 4) {
        parsedTahun = tDigits;
      }
    }
    if (parsedTahun.isEmpty) {
      for (var i = 0; i < cells.length; i++) {
        if (cols.isExcludedFromYearFallback(i)) continue;
        final trimmed = cells[i].trim();
        if (_yearRegex.hasMatch(trimmed)) {
          parsedTahun = trimmed;
          break;
        }
      }
    }
    if (parsedTahun.isEmpty &&
        defaultTahun != null &&
        defaultTahun.isNotEmpty) {
      parsedTahun = defaultTahun;
    }

    final bayarDigits = cols.cellDigits(cells, cols.pokokBayar, _nonDigitRegex);
    final ketetapanDigits = cols.cellDigits(
      cells,
      cols.pokokKetetapan,
      _nonDigitRegex,
    );
    final fallbackDigits = cols.cellDigits(
      cells,
      cols.fallbackPokok,
      _nonDigitRegex,
    );
    final totalDigits = cols.cellDigits(cells, cols.total, _nonDigitRegex);

    final selectedPokok = _selectPokokNominal(
      bayarDigits: bayarDigits,
      ketetapanDigits: ketetapanDigits,
      fallbackDigits: fallbackDigits,
      totalDigits: totalDigits,
    );

    return ParsedStaffRow(
      nop: cleanNop,
      namaWp: cols.cell(cells, cols.nama),
      alamatWp: cols.cell(cells, cols.alamatWp),
      alamatOp: cols.cell(cells, cols.alamatOp),
      rtOp: cols.cell(cells, cols.rt),
      rwOp: cols.cell(cells, cols.rw),
      luasBumi: cols.cell(cells, cols.luasBumi),
      njopBumi: cols.cell(cells, cols.njopBumi),
      luasBangunan: cols.cell(cells, cols.luasBangunan),
      njopBangunan: cols.cell(cells, cols.njopBangunan),
      tanggalBayar: tgl,
      jumlahPbb: selectedPokok,
      status: cols.cell(cells, cols.status),
      tahun: parsedTahun,
    );
  }

  /// Prioritas pemilihan nilai PBB:
  /// 1. Pokok pembayaran / estimasi jika > 0 (pada tabel Belum Bayar V-Tax Cianjur,
  ///    pokok ketetapan sering bernilai 0 sementara nominal aktual ada di estimasi).
  /// 2. Pokok ketetapan jika > 0.
  /// 3. Kolom fallback jika > 0.
  /// 4. Total jika > 0.
  static String _selectPokokNominal({
    required String bayarDigits,
    required String ketetapanDigits,
    required String fallbackDigits,
    required String totalDigits,
  }) {
    if (bayarDigits.isNotEmpty && (int.tryParse(bayarDigits) ?? 0) > 0) {
      return bayarDigits;
    }
    if (ketetapanDigits.isNotEmpty && (int.tryParse(ketetapanDigits) ?? 0) > 0) {
      return ketetapanDigits;
    }
    if (fallbackDigits.isNotEmpty && (int.tryParse(fallbackDigits) ?? 0) > 0) {
      return fallbackDigits;
    }
    if (totalDigits.isNotEmpty && (int.tryParse(totalDigits) ?? 0) > 0) {
      return totalDigits;
    }
    if (bayarDigits.isNotEmpty) return bayarDigits;
    if (ketetapanDigits.isNotEmpty) return ketetapanDigits;
    return fallbackDigits;
  }

  /// Menormalkan format tanggal bayar ke format YYYY-MM-DD (dan jam jika tersedia).
  static String normalizePaymentDate(String raw, {String? defaultTahun}) {
    if (raw.isEmpty || raw == '0' || raw == '-') return '';

    if (_isoDateTimeRegex.hasMatch(raw)) {
      return raw;
    }

    final dt = parsePaymentDate(raw);
    if (dt != null) {
      final y = dt.year;
      final m = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final hasTime = dt.hour != 0 || dt.minute != 0 || dt.second != 0;
      if (hasTime) {
        final h = dt.hour.toString().padLeft(2, '0');
        final min = dt.minute.toString().padLeft(2, '0');
        final sec = dt.second.toString().padLeft(2, '0');
        return '$y-$m-$d $h:$min:$sec';
      }
      return '$y-$m-$d';
    }

    return raw;
  }
}
