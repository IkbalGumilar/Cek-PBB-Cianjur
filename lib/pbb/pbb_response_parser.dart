import 'dart:convert';
import 'dart:typed_data';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../currency_format.dart';
import '../qris_result.dart';
import '../tagihan_result.dart';
import '../va_result.dart';

class SttsExtractResult {
  final String tanggalBayar;
  final String? nomorStan;
  final String? namaWajibPajak;
  final String? jumlahPbb;
  final Uint8List? pdfBytes;

  const SttsExtractResult({
    required this.tanggalBayar,
    this.nomorStan,
    this.namaWajibPajak,
    this.jumlahPbb,
    this.pdfBytes,
  });
}

class PbbResult {
  final String status;
  final String rawText;
  final String? namaWajibPajak;
  final String? tanggalBayar;
  final String? jumlahPbb;
  final String? nomorStan;
  final Uint8List? sttsPdfBytes;

  PbbResult(
    this.status,
    this.rawText, {
    this.namaWajibPajak,
    this.tanggalBayar,
    this.jumlahPbb,
    this.nomorStan,
    this.sttsPdfBytes,
  });

  bool get isPaid {
    final s = status.toLowerCase();
    if (s.contains('belum')) return false;
    return s.contains('sudah') ||
        s.contains('lunas') ||
        (tanggalBayar != null &&
            tanggalBayar!.trim().isNotEmpty &&
            tanggalBayar!.trim() != '-' &&
            tanggalBayar!.trim() != '0');
  }
}

class CaptchaError implements Exception {
  final String message;

  CaptchaError(this.message);
}

class TunggakanPdfInfo {
  final Set<String> unpaidYears;
  final String? namaWajibPajak;
  final bool isRp0;

  const TunggakanPdfInfo({
    required this.unpaidYears,
    this.namaWajibPajak,
    required this.isRp0,
  });
}

/// Parser murni untuk respons HTML, JSON, dan PDF portal publik PBB Bapenda Cianjur.
class PbbResponseParser {
  static const _captchaErrorKeywords = [
    'kode verifikasi harus benar',
    'kode verifikasi salah',
    'verifikasi salah',
    'captcha salah',
    'kode salah',
    'captcha tidak sesuai',
    'kode tidak sesuai',
  ];

  const PbbResponseParser();

  /// Memeriksa apakah payload biner adalah dokumen PDF berdasarkan magic header `%PDF`
  /// atau header `content-type`.
  bool isPdfBytes(List<int> bytes, {String? contentType}) {
    final hasMagicHeader =
        bytes.length >= 4 &&
        bytes[0] == 0x25 && // %
        bytes[1] == 0x50 && // P
        bytes[2] == 0x44 && // D
        bytes[3] == 0x46; // F
    final isPdfContentType =
        contentType?.toLowerCase().contains('pdf') ?? false;
    return hasMagicHeader || isPdfContentType;
  }

  /// Mengekstrak teks dari dokumen PDF secara in-memory dan memastikan handle dibebaskan.
  String extractPdfText(List<int> bytes) {
    final document = PdfDocument(inputBytes: bytes);
    try {
      return PdfTextExtractor(document).extractText();
    } finally {
      document.dispose();
    }
  }

  /// Mengurai bukti bayar STTS dari bytes PDF. Mengembalikan `null` bila kolom
  /// "Tanggal Transaksi" belum terisi (tanda NOP belum dibayar).
  SttsExtractResult? parseSttsPdf(Uint8List pdfBytes) {
    final text = extractPdfText(pdfBytes);
    if (text.isEmpty) return null;

    final rawTanggal = RegExp(
      r'Tanggal\s+Transaksi\s*:\s*([0-9\-\:\s]+)',
      caseSensitive: false,
    ).firstMatch(text)?.group(1)?.trim();
    final tanggal = rawTanggal?.split('\n').first.trim();
    if (tanggal == null || tanggal.isEmpty) return null;

    final stan = RegExp(
      r'Nomor\s+bukti/stan\s*:\s*([A-Za-z0-9]+)',
      caseSensitive: false,
    ).firstMatch(text)?.group(1)?.trim();
    final nama = RegExp(
      r'Nama\s+Objek\s+Pajak\s*:\s*([^\n\r]+)',
      caseSensitive: false,
    ).firstMatch(text)?.group(1)?.trim();
    final rawJumlah = RegExp(
      r'Jumlah\s*:\s*Rp\s*([0-9\.\,]+)',
      caseSensitive: false,
    ).firstMatch(text)?.group(1)?.trim();

    return SttsExtractResult(
      tanggalBayar: tanggal,
      nomorStan: stan,
      namaWajibPajak: nama,
      jumlahPbb: rawJumlah != null && rawJumlah.isNotEmpty
          ? cleanNominalRupiah(rawJumlah)
          : null,
      pdfBytes: pdfBytes,
    );
  }

  /// Mengurai PDF tunggakan dari `print-pdf.php` untuk mengetahui daftar tahun
  /// tertunggak, nama wajib pajak fallback, dan status ketetapan Rp 0.
  TunggakanPdfInfo parseTunggakanPdf(List<int> bytes) {
    final pdfText = extractPdfText(bytes);

    final matchTabelTunggakan = RegExp(
      r'TAHUN\s*\n\s*PAJAK([\s\S]*?)TOTAL\s+PBB',
      caseSensitive: false,
    ).firstMatch(pdfText);

    final unpaidYears = <String>{};
    if (matchTabelTunggakan != null) {
      final block = matchTabelTunggakan.group(1) ?? '';
      unpaidYears.addAll(
        RegExp(r'\b(20\d{2})\b').allMatches(block).map((m) => m.group(1)!),
      );
    }

    String? namaFromPdf;
    final lines = pdfText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final wpIdx = lines.indexWhere(
      (l) =>
          l.toLowerCase() == 'nama wajib pajak' ||
          l.toLowerCase() == 'nama wp',
    );
    if (wpIdx != -1) {
      for (var i = wpIdx + 1; i < lines.length && i <= wpIdx + 4; i++) {
        final line = lines[i];
        if (line != ':' &&
            line.isNotEmpty &&
            !line.toLowerCase().contains('alamat')) {
          namaFromPdf = line.replaceAll(RegExp(r'^:\s*'), '').trim();
          break;
        }
      }
    }

    final isRp0 = RegExp(
      r'JUMLAH\s+YANG\s+HARUS\s+DIBAYAR[\s:]+Rp\s*0\b',
      caseSensitive: false,
    ).hasMatch(pdfText);

    return TunggakanPdfInfo(
      unpaidYears: unpaidYears,
      namaWajibPajak: namaFromPdf,
      isRp0: isRp0,
    );
  }

  PbbResult classifyStatusBayar(String html) {
    final document = html_parser.parse(html);
    final text = _responseText(document);
    _throwIfCaptchaError(text);
    final lowered = text.toLowerCase();

    final inactiveMessage = _inactiveSpptMessage(lowered);
    if (inactiveMessage != null) {
      return PbbResult(inactiveMessage, text);
    }

    if (lowered.contains('data tidak ditemukan')) {
      return PbbResult('Belum Bayar (Data Tidak Ditemukan)', text);
    }

    final nama = _extractColumn(
      document,
      (h) => h.contains('nama wajib pajak'),
    );
    final rawJumlahPbb = _extractColumn(document, (h) => h == 'pbb');
    final jumlahPbb = rawJumlahPbb != null && rawJumlahPbb.isNotEmpty
        ? cleanNominalRupiah(rawJumlahPbb)
        : null;

    final match = RegExp(
      r'lunas\s+([\d\-:\s]+)',
      caseSensitive: false,
    ).firstMatch(text);
    if (match != null) {
      final tanggal = match.group(1)!.trim();
      return PbbResult(
        'Sudah Bayar (LUNAS $tanggal)',
        text,
        namaWajibPajak: nama,
        tanggalBayar: tanggal,
        jumlahPbb: jumlahPbb,
      );
    }
    if (lowered.contains('lunas')) {
      return PbbResult(
        'Sudah Bayar (LUNAS)',
        text,
        namaWajibPajak: nama,
        jumlahPbb: jumlahPbb,
      );
    }

    return PbbResult(
      'Perlu Cek Manual (status tidak dikenali)',
      text,
      namaWajibPajak: nama,
    );
  }

  TagihanResult parseTagihan(String html) {
    final document = html_parser.parse(html);
    final text = _responseText(document);
    _throwIfCaptchaError(text);
    final lowered = text.toLowerCase();

    final inactiveMessage = _inactiveSpptMessage(lowered);
    if (inactiveMessage != null) {
      return TagihanResult.message(
        inactiveMessage,
        text,
        inactiveUntilYear: _inactiveSpptYear(lowered),
      );
    }

    if (lowered.contains('tidak ditemukan') ||
        lowered.contains('data tidak ada')) {
      return TagihanResult.notFound(text);
    }

    final table = _findResultTable(document);
    if (table == null) {
      return TagihanResult.notFound(text);
    }

    final headerCells = _headerCells(table);
    int findColumn(List<String> keywords) => headerCells.indexWhere(
      (header) => keywords.any((kw) => header.contains(kw)),
    );

    final namaCol = findColumn(['nama wajib pajak']);
    final tahunCol = findColumn(['tahun pajak']);
    final pbbCol = findColumn(['pbb']);
    final dendaCol = findColumn(['denda']);
    final kurangCol = findColumn(['kurang bayar', 'kurangbayar']);
    final statusCol = findColumn(['status bayar', 'status pembayaran']);

    final rows = <TagihanYearRow>[];
    var namaWajibPajak = '';
    var totalPbb = '';
    var totalDenda = '';
    var totalKurangBayar = '';

    for (final tr in table.querySelectorAll('tr').skip(1)) {
      final cells = tr
          .querySelectorAll('td')
          .map((c) => c.text.trim())
          .toList();
      if (cells.isEmpty) continue;

      String cellAt(int idx) =>
          (idx >= 0 && idx < cells.length) ? cells[idx] : '';

      final nama = cellAt(namaCol);
      final tahun = cellAt(tahunCol);
      final pbb = cellAt(pbbCol);
      final denda = cellAt(dendaCol);
      final kurang = cellAt(kurangCol);

      if (nama.isEmpty && tahun.isEmpty && pbb.isNotEmpty) {
        totalPbb = pbb;
        totalDenda = denda;
        totalKurangBayar = kurang;
        continue;
      }
      if (tahun.isEmpty) continue;

      if (nama.isNotEmpty) namaWajibPajak = nama;
      rows.add(
        TagihanYearRow(
          tahun: tahun,
          pbb: pbb,
          denda: denda,
          kurangBayar: kurang,
          statusBayar: cellAt(statusCol),
          paymentCodeVa: _extractPaymentCodeVa(tr),
        ),
      );
    }

    if (rows.isEmpty) {
      return TagihanResult.notFound(text);
    }

    if (totalKurangBayar.isEmpty) {
      var sumPbb = 0;
      var sumDenda = 0;
      var sumKurang = 0;
      for (final r in rows) {
        sumPbb += parseNominalRupiah(r.pbb);
        sumDenda += parseNominalRupiah(r.denda);
        sumKurang += parseNominalRupiah(r.kurangBayar);
      }
      if (sumPbb > 0) totalPbb = sumPbb.toString();
      if (sumDenda > 0) totalDenda = sumDenda.toString();
      if (sumKurang > 0) totalKurangBayar = sumKurang.toString();
    }

    return TagihanResult(
      namaWajibPajak: namaWajibPajak,
      rows: rows,
      totalPbb: totalPbb,
      totalDenda: totalDenda,
      totalKurangBayar: totalKurangBayar,
      notFound: false,
      rawText: text,
    );
  }

  QrisResult parseQrisHtml(String html) {
    final imageMatch = RegExp(
      r'data:image/png;base64,([A-Za-z0-9+/=]+)',
    ).firstMatch(html);
    if (imageMatch == null) {
      throw QrisGenerationError('Gagal membaca QRIS dari respons server.');
    }

    final document = html_parser.parse(html);
    final texts = document
        .querySelectorAll('div')
        .map((d) => d.text.trim())
        .where((t) => t.isNotEmpty)
        .toList();

    String findText(bool Function(String) matcher, String fallback) =>
        texts.firstWhere(matcher, orElse: () => fallback);

    return QrisResult(
      qrImageBytes: base64Decode(imageMatch.group(1)!),
      transactionId: findText((t) => t.toUpperCase().startsWith('QRIS'), '-'),
      amount: findText((t) => t.toLowerCase().contains('rp'), '-'),
      expiredAt: findText((t) => t.toLowerCase().contains('masa berlaku'), '-'),
    );
  }

  VaResult parseVaJson(Map<dynamic, dynamic> json) {
    final data = json['data'] as Map;
    final amountValue =
        num.tryParse(data['trx_amount'].toString())?.round() ?? 0;
    return VaResult(
      virtualAccount: data['virtual_account'].toString(),
      customerName: data['customer_name'].toString(),
      amount: formatRibuan(amountValue),
      expiredAt: data['datetime_expired'].toString(),
    );
  }

  void _throwIfCaptchaError(String text) {
    final lowered = text.toLowerCase();
    for (final kw in _captchaErrorKeywords) {
      if (lowered.contains(kw)) {
        throw CaptchaError('Captcha salah/gagal, silakan coba lagi.');
      }
    }
  }

  String? _extractColumn(
    Document document,
    bool Function(String header) matchesHeader,
  ) {
    final table = _findResultTable(document);
    if (table == null) return null;

    final col = _headerCells(table).indexWhere(matchesHeader);
    if (col == -1) return null;

    final dataRows = table.querySelectorAll('tr').skip(1);
    if (dataRows.isEmpty) return null;

    final cells = dataRows.first
        .querySelectorAll('td')
        .map((c) => c.text.trim())
        .toList();
    if (col >= cells.length) return null;

    final value = cells[col];
    return value.isEmpty ? null : value;
  }

  List<String> _headerCells(Element table) =>
      table
          .querySelector('tr')
          ?.querySelectorAll('th, td')
          .map((c) => c.text.trim().toLowerCase())
          .toList() ??
      const [];

  String _responseText(Document document) =>
      (document.body?.text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

  String? _inactiveSpptMessage(String loweredText) {
    if (!loweredText.contains('aktif sampai dengan tahun')) return null;

    final year = _inactiveSpptYear(loweredText);
    return year == null || year.isEmpty
        ? 'SPPT tidak aktif. Silakan datang ke kantor Bapenda untuk menerbitkan SPPT terbaru.'
        : 'SPPT tidak aktif dari tahun $year. Silakan datang ke kantor Bapenda untuk menerbitkan SPPT terbaru.';
  }

  String? _inactiveSpptYear(String loweredText) => RegExp(
    r'aktif sampai dengan tahun\s*(\d{4})?',
  ).firstMatch(loweredText)?.group(1);

  String? _extractPaymentCodeVa(Element tr) {
    final button = tr
        .querySelectorAll('button')
        .firstWhere(
          (b) => (b.attributes['onclick'] ?? '').startsWith('confirmVA('),
          orElse: () => Element.tag('button'),
        );
    final onclick = button.attributes['onclick'];
    if (onclick == null) return null;
    return RegExp(
      r"confirmVA\(\s*\d+\s*,\s*'[^']*'\s*,\s*'([^']*)'\s*\)",
    ).firstMatch(onclick)?.group(1);
  }

  Element? _findResultTable(Document document) {
    final tables = document.querySelectorAll('table');
    if (tables.isEmpty) return null;
    tables.sort(
      (a, b) => b
          .querySelectorAll('td')
          .length
          .compareTo(a.querySelectorAll('td').length),
    );
    return tables.first;
  }
}
