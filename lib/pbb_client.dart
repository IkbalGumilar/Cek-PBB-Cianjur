import 'dart:convert';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';

import 'base_http_client.dart';
import 'check_mode.dart';
import 'pbb/pbb_response_parser.dart';
import 'qris_result.dart';
import 'tagihan_result.dart';
import 'va_result.dart';

export 'pbb/pbb_response_parser.dart'
    show CaptchaError, PbbResult, SttsExtractResult;

class PbbClient extends BaseHttpClient {
  static const _host = 'https://cektagihan.cianjurkab.v-tax.id';
  static const _baseUrl = '$_host/portlet.php';
  static const _captchaBaseUrl = '$_host/image-2018/securimage_show.php';

  final PbbResponseParser _parser;

  PbbClient({
    Dio? dio,
    CookieJar? cookieJar,
    this._parser = const PbbResponseParser(),
  }) : super(
         connectTimeout: const Duration(seconds: 10),
         sendTimeout: const Duration(seconds: 10),
         receiveTimeout: const Duration(seconds: 15),
         enableCookies: true,
         customCookieJar: cookieJar,
         customDio: dio,
       );

  @override
  String get serviceName => 'Bapenda';

  Future<Uint8List> fetchCaptchaImage(CheckMode mode) async {
    await dio.get(_baseUrl);
    final namespace = mode == CheckMode.statusBayar ? 'pbb' : 'single';
    final response = await dio.get<List<int>>(
      '$_captchaBaseUrl?namespace=$namespace',
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data!);
  }

  Future<PbbResult> checkStatusBayar({
    required String nop,
    required String tahun,
    required String captchaCode,
  }) async {
    final response = await dio.post<String>(
      _baseUrl,
      data: {
        'fungsi': 'cek-stts-pbb',
        'area': '',
        'client': '',
        'nop2': nop,
        'thn2': tahun,
        'cImage2': captchaCode,
      },
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        responseType: ResponseType.plain,
      ),
    );
    return _parser.classifyStatusBayar(response.data ?? '');
  }

  /// Cek status bayar NOP secara langsung via endpoint dokumen print-pdf tanpa captcha.
  /// Endpoint ini digunakan khusus untuk proses Cek Massal berurutan yang aman dan efisien.
  Future<PbbResult> checkStatusViaDocument(String nop, {String? tahun}) async {
    final cleanNop = nop.replaceAll(RegExp(r'[^0-9]'), '');
    final targetYear = tahun ?? DateTime.now().year.toString();
    final response = await dio.get<List<int>>(
      '$_host/print-pdf.php',
      queryParameters: {'nop': cleanNop},
      options: Options(
        responseType: ResponseType.bytes,
        validateStatus: (status) => status != null && status < 500,
      ),
    );

    final bytes = response.data ?? [];
    final contentType = response.headers.value('content-type');
    if (_parser.isPdfBytes(bytes, contentType: contentType)) {
      return _resolveDocumentPdfStatus(
        bytes: bytes,
        cleanNop: cleanNop,
        targetYear: targetYear,
      );
    }

    final html = utf8.decode(bytes, allowMalformed: true);
    final lowered = html.toLowerCase();

    if (lowered.contains('tidak ada tunggakan') ||
        lowered.contains('lunas') ||
        lowered.contains('alert-success')) {
      final stts = await extractSttsInMemory(nop: cleanNop, tahun: targetYear);
      return PbbResult(
        'Sudah Bayar',
        'NOP ini tidak ada tunggakan PBB (LUNAS)',
        namaWajibPajak: stts?.namaWajibPajak,
        tanggalBayar: stts?.tanggalBayar,
        jumlahPbb: stts?.jumlahPbb,
        nomorStan: stts?.nomorStan,
        sttsPdfBytes: stts?.pdfBytes,
      );
    }

    if (lowered.contains('alert-danger') ||
        lowered.contains('aktif sampai dengan') ||
        lowered.contains('peratian') ||
        lowered.contains('perhatian')) {
      return PbbResult(
        'Blacklist',
        'NOP aktif sampai dengan tahun lampau / SPPT tidak aktif',
      );
    }

    return PbbResult('Perlu Cek Manual', html);
  }

  Future<PbbResult> _resolveDocumentPdfStatus({
    required List<int> bytes,
    required String cleanNop,
    required String targetYear,
  }) async {
    final info = _parser.parseTunggakanPdf(bytes);
    final isTargetYearUnpaid = info.unpaidYears.contains(targetYear);

    if (!isTargetYearUnpaid && info.unpaidYears.isNotEmpty) {
      try {
        final stts = await extractSttsInMemory(
          nop: cleanNop,
          tahun: targetYear,
        );
        return PbbResult(
          'Sudah Bayar',
          'PBB tahun $targetYear LUNAS (terdapat riwayat tunggakan tahun lain: ${info.unpaidYears.join(", ")})',
          namaWajibPajak: stts?.namaWajibPajak ?? info.namaWajibPajak,
          tanggalBayar: stts?.tanggalBayar,
          jumlahPbb: stts?.jumlahPbb,
          nomorStan: stts?.nomorStan,
          sttsPdfBytes: stts?.pdfBytes,
        );
      } catch (_) {}
    }

    if (info.isRp0) {
      return PbbResult(
        'Sudah Bayar',
        'Ketetapan PBB Rp 0 (Lunas / Bebas Pajak)',
        namaWajibPajak: info.namaWajibPajak,
        tanggalBayar: targetYear,
        jumlahPbb: 'Rp 0',
      );
    }

    if (!isTargetYearUnpaid) {
      try {
        final stts = await extractSttsInMemory(
          nop: cleanNop,
          tahun: targetYear,
        );
        if (stts != null && stts.tanggalBayar.trim().isNotEmpty) {
          return PbbResult(
            'Sudah Bayar',
            'PBB tahun $targetYear LUNAS (terdapat riwayat tunggakan tahun lain)',
            namaWajibPajak: stts.namaWajibPajak ?? info.namaWajibPajak,
            tanggalBayar: stts.tanggalBayar,
            jumlahPbb: stts.jumlahPbb,
            nomorStan: stts.nomorStan,
            sttsPdfBytes: stts.pdfBytes,
          );
        }
      } catch (_) {}
    }

    return PbbResult(
      'Belum Bayar',
      'Terdapat tagihan tunggakan PBB aktif (Tahun: ${info.unpaidYears.isNotEmpty ? info.unpaidYears.join(", ") : targetYear})',
      namaWajibPajak: info.namaWajibPajak,
    );
  }

  /// Mengekstrak rincian bukti bayar (STTS) secara in-memory (di RAM)
  /// tanpa menyimpan berkas fisik PDF ke penyimpanan disk internal.
  Future<SttsExtractResult?> extractSttsInMemory({
    required String nop,
    required String tahun,
  }) async {
    try {
      final pdfBytes = await _fetchSttsPdfBytes(nop: nop, tahun: tahun);
      if (pdfBytes == null) return null;
      return _parser.parseSttsPdf(pdfBytes);
    } catch (_) {
      return null;
    }
  }

  /// Ambil berkas PDF STTS asli untuk satu NOP+tahun, khusus untuk diunduh
  /// pada Cek Massal. Berkas hanya dikembalikan bila bukti bayarnya benar-benar
  /// sudah terbit (kolom "Tanggal Transaksi" terisi). Error jaringan dilempar
  /// ke pemanggil agar bisa dicoba ulang.
  Future<Uint8List?> fetchSttsPdfIfIssued({
    required String nop,
    required String tahun,
  }) async {
    final pdfBytes = await _fetchSttsPdfBytes(nop: nop, tahun: tahun);
    if (pdfBytes == null) return null;

    try {
      return _parser.parseSttsPdf(pdfBytes) != null ? pdfBytes : null;
    } catch (_) {
      return null;
    }
  }

  Future<TagihanResult> checkTagihan({
    required String nop,
    required String captchaCode,
  }) async {
    final response = await dio.post<String>(
      _baseUrl,
      data: {
        'fungsi': 'cek-tagihan-pbb',
        'area': '',
        'client': '',
        'tahun-pajak-1': '',
        'tahun-pajak-2': '',
        'nop': nop,
        'cImagePBB': captchaCode,
      },
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        responseType: ResponseType.plain,
      ),
    );
    return _parser.parseTagihan(response.data ?? '');
  }

  TagihanResult parseTagihanResponse(String html) => _parser.parseTagihan(html);

  PbbResult classifyStatusBayarResponse(String html) =>
      _parser.classifyStatusBayar(html);

  /// Ambil bytes PDF "Tagihan PBB" (satu dokumen untuk seluruh tahun NOP ini),
  /// mereplikasi tombol "Cetak PDF" di atas tabel hasil Cek Tagihan.
  Future<Uint8List> fetchTagihanPdf({required String nop}) async {
    final response = await dio.get<List<int>>(
      '$_host/print-pdf.php',
      queryParameters: {
        'nop': nop,
        'idwp': '',
        'thn1': '',
        'thn2': '',
        'act': '(Cetak PDF)',
        'fungsi': 'cek-tagihan-pbb',
      },
      options: Options(responseType: ResponseType.bytes),
    );
    return _requirePdfBytes(response);
  }

  /// Ambil bytes PDF "Bukti Bayar" (STTS) untuk satu NOP+tahun, mereplikasi
  /// tombol cetak di kolom STTS hasil Cek Status Bayar.
  Future<Uint8List> fetchBuktiBayarPdf({
    required String nop,
    required String tahun,
  }) async {
    final pdfBytes = await _fetchSttsPdfBytes(
      nop: nop,
      tahun: tahun,
      cleanNopDigits: false,
      allowNon2xx: false,
    );
    if (pdfBytes == null) {
      throw Exception(
        'Server tidak mengembalikan PDF (sesi mungkin sudah habis, coba cek ulang).',
      );
    }
    return pdfBytes;
  }

  Future<Uint8List?> _fetchSttsPdfBytes({
    required String nop,
    required String tahun,
    bool cleanNopDigits = true,
    bool allowNon2xx = true,
  }) async {
    final resolvedNop = cleanNopDigits
        ? nop.replaceAll(RegExp(r'[^0-9]'), '')
        : nop;
    final response = await dio.get<List<int>>(
      '$_host/stts-pdf-pbb.php',
      queryParameters: {
        'nop': resolvedNop,
        'thn': tahun,
        'act': '(Cetak STTS)',
        'fungsi': 'cek-stts-pbb',
      },
      options: Options(
        responseType: ResponseType.bytes,
        validateStatus: allowNon2xx
            ? (status) => status != null && status < 500
            : null,
      ),
    );

    final data = response.data;
    if (data == null || data.isEmpty) return null;
    final contentType = response.headers.value('content-type');
    if (!_parser.isPdfBytes(data, contentType: contentType)) return null;
    return Uint8List.fromList(data);
  }

  Uint8List _requirePdfBytes(Response<List<int>> response) {
    final data = response.data;
    final contentType = response.headers.value('content-type');
    if (data == null || !_parser.isPdfBytes(data, contentType: contentType)) {
      throw Exception(
        'Server tidak mengembalikan PDF (sesi mungkin sudah habis, coba cek ulang).',
      );
    }
    return Uint8List.fromList(data);
  }

  Future<QrisResult> generateQrisPbb({
    required String nop,
    required String tahun,
  }) async {
    final result = await _postBapendaPayment(
      endpoint: 'svcGenerateQrcode.php',
      nop: nop,
      tahun: tahun,
      paymentServiceName: 'QRIS Bapenda',
      createError: QrisGenerationError.new,
      conflictMessage:
          'NOP ini untuk tahun $tahun sudah pernah membuat Virtual Account. Silakan gunakan pembayaran VA.',
      requireJson: false,
    );
    return _parser.parseQrisHtml(result.raw);
  }

  /// Generate Virtual Account BJB untuk pembayaran PBB, replika tombol
  /// "Payment VA" di portal resmi (JS: generateVA -> svcGenerateVA.php).
  Future<VaResult> generateVaPbb({
    required String nop,
    required String tahun,
    required String paymentCode,
  }) async {
    final result = await _postBapendaPayment(
      endpoint: 'svcGenerateVA.php',
      nop: nop,
      tahun: tahun,
      paymentServiceName: 'VA Bapenda',
      createError: VaGenerationError.new,
      conflictMessage:
          'NOP ini untuk tahun $tahun sudah pernah membuat kode QRIS. Silakan gunakan pembayaran QRIS.',
      requireJson: true,
      extraData: {'payment_code': paymentCode},
    );
    return _parser.parseVaJson(result.json!);
  }

  Future<({String raw, Map<dynamic, dynamic>? json})> _postBapendaPayment({
    required String endpoint,
    required String nop,
    required String tahun,
    required String paymentServiceName,
    required Exception Function(String message) createError,
    required String conflictMessage,
    required bool requireJson,
    Map<String, String> extraData = const {},
  }) async {
    final Response<String> response;
    try {
      response = await dio.post<String>(
        '$_host/$endpoint',
        data: {
          'modul': 'pbb',
          'kdbayar': nop,
          'tahun': tahun,
          'area': '3205',
          'tax_type': '2',
          ...extraData,
          'email': '',
          'telp': '',
          'kode_bank': '3202110',
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          responseType: ResponseType.plain,
        ),
      );
    } on DioException catch (e) {
      throw createError(describeError(e, serviceName: paymentServiceName));
    }

    final raw = response.data ?? '';
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      if (requireJson) {
        throw createError(
          'Respons server $paymentServiceName tidak dapat dibaca.',
        );
      }
      return (raw: raw, json: null);
    }

    if (decoded is Map && decoded['rc'] != '0000') {
      if (decoded['rc'] == '0014') {
        throw createError(conflictMessage);
      }
      final rcm = requireJson ? decoded['rcm'] as String? : null;
      throw createError(
        rcm ?? 'Terjadi kesalahan sistem, silakan dicoba beberapa saat lagi.',
      );
    }

    if (requireJson && (decoded is! Map || decoded['rc'] != '0000')) {
      throw createError(
        'Terjadi kesalahan sistem, silakan dicoba beberapa saat lagi.',
      );
    }

    return (raw: raw, json: decoded is Map ? decoded : null);
  }
}
