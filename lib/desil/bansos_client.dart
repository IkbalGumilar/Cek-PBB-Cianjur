import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../base_http_client.dart';

enum BansosErrorKind { captcha, notFound, service, network }

class BansosException implements Exception {
  final String message;
  final BansosErrorKind kind;

  const BansosException(this.message, {this.kind = BansosErrorKind.service});

  @override
  String toString() => message;
}

abstract interface class _BansosHtmlParser {
  BansosResult? tryParse(Document document);
}

String _cleanText(String? raw) =>
    (raw ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

String _dashIfEmpty(String? raw) {
  final text = _cleanText(raw);
  return (text.isEmpty || text == '-') ? '—' : text;
}

void _throwIfErrorText(String loweredText, {required bool allowLooseCaptcha}) {
  if (loweredText.isEmpty) return;

  final isCaptchaError = allowLooseCaptcha
      ? (loweredText.contains('captcha') || loweredText.contains('huruf kode'))
      : (loweredText.contains('kode captcha salah') ||
            loweredText.contains('captcha tidak sesuai'));
  if (isCaptchaError) {
    throw const BansosException(
      'Captcha salah atau sudah kedaluwarsa.',
      kind: BansosErrorKind.captcha,
    );
  }

  const notFoundKeywords = [
    'tidak ditemukan',
    'data tidak ada',
    'tidak terdaftar',
    'belum terdaftar',
  ];
  if (notFoundKeywords.any(loweredText.contains)) {
    throw const BansosException(
      'Data penerima manfaat tidak ditemukan.',
      kind: BansosErrorKind.notFound,
    );
  }
}

({String status, String periode, String ekstra}) _extractDlFields(
  Element programEl,
) {
  var status = '—';
  var periode = '—';
  var ekstra = '—';

  final dlDivs = programEl.querySelectorAll('.cb-dl > div');
  final pairs = dlDivs.isNotEmpty
      ? dlDivs.map(
          (item) => (
            _cleanText(item.querySelector('dt')?.text).toLowerCase(),
            _dashIfEmpty(item.querySelector('dd')?.text),
          ),
        )
      : () {
          final dts = programEl.querySelectorAll('dt');
          final dds = programEl.querySelectorAll('dd');
          final count = dts.length < dds.length ? dts.length : dds.length;
          return List.generate(
            count,
            (i) => (
              _cleanText(dts[i].text).toLowerCase(),
              _dashIfEmpty(dds[i].text),
            ),
          );
        }();

  for (final (dt, dd) in pairs) {
    if (dt.contains('status')) {
      status = dd;
    } else if (dt.contains('periode')) {
      periode = dd;
    } else if (dt.contains('keterangan') || dt.contains('info')) {
      ekstra = dd;
    }
  }
  return (status: status, periode: periode, ekstra: ekstra);
}

class _CbV4HtmlParser implements _BansosHtmlParser {
  const _CbV4HtmlParser();

  @override
  BansosResult? tryParse(Document document) {
    final profileNameEl = document.querySelector(
      '.cb-profile .cb-name, .cb-v4 .cb-name',
    );
    if (profileNameEl == null) return null;

    final nama = _dashIfEmpty(profileNameEl.text);
    var desil = _dashIfEmpty(
      document.querySelector('.cb-desil, .cb-stat-desil .cb-stat-value')?.text,
    );
    var periodeDtsen = _cleanText(
      document.querySelector('.cb-hero .cb-chip, .badge')?.text,
    );
    var keteranganPbi = '—';
    var statusKpd = '—';

    for (final stat in document.querySelectorAll('.cb-profile-stats .cb-stat')) {
      if (stat.classes.contains('cb-stat-desil')) {
        if (desil == '—') {
          desil = _dashIfEmpty(
            stat.querySelector('.cb-desil, .cb-stat-value')?.text,
          );
        }
        continue;
      }
      final kicker = _cleanText(
        stat.querySelector('.cb-kicker')?.text,
      ).toLowerCase();
      final val = _dashIfEmpty(
        stat.querySelector('.cb-stat-value, .cb-desil')?.text,
      );
      if (kicker.contains('kpd') || kicker.contains('disabilitas')) {
        statusKpd = val;
      } else if (kicker.contains('pbi') || kicker.contains('keterangan')) {
        keteranganPbi = val;
      } else if (kicker.contains('periode') || kicker.contains('dtsen')) {
        if (periodeDtsen.isEmpty && val != '—') {
          periodeDtsen = val;
        }
      }
    }

    var sembako = (status: '—', periode: '—');
    var pkh = (status: '—', periode: '—');
    var pbi = (status: '—', periode: '—');

    for (final prog in document.querySelectorAll('.cb-program')) {
      final title = _cleanText(
        prog.querySelector('.cb-program-head h3, h3, .cb-kicker')?.text,
      ).toLowerCase();
      final fields = _extractDlFields(prog);

      if (title.contains('sembako') || title.contains('bpnt')) {
        sembako = (status: fields.status, periode: fields.periode);
      } else if (title.contains('pkh')) {
        pkh = (status: fields.status, periode: fields.periode);
      } else if (title.contains('pbi')) {
        pbi = (status: fields.status, periode: fields.periode);
        if (fields.ekstra != '—' && keteranganPbi == '—') {
          keteranganPbi = fields.ekstra;
        }
      } else if (title.contains('kpd') || title.contains('disabilitas')) {
        if (fields.status != '—') statusKpd = fields.status;
      }
    }

    return BansosResult(
      periodeDtsen: periodeDtsen,
      nama: nama,
      desil: desil,
      sembakoStatus: sembako.status,
      sembakoPeriode: sembako.periode,
      pkhStatus: pkh.status,
      pkhPeriode: pkh.periode,
      pbiJkStatus: pbi.status,
      pbiJkPeriode: pbi.periode,
      keteranganPbi: keteranganPbi,
      statusKpd: statusKpd,
    );
  }
}

class _LegacyTableHtmlParser implements _BansosHtmlParser {
  const _LegacyTableHtmlParser();

  @override
  BansosResult? tryParse(Document document) {
    final row = document.querySelector('table tbody tr');
    if (row == null) return null;

    final cells = row
        .querySelectorAll('td')
        .map((cell) => _dashIfEmpty(cell.text))
        .toList();
    if (cells.length < 10) {
      throw const BansosException(
        'Format hasil layanan berubah. Silakan coba lagi nanti.',
      );
    }

    return BansosResult(
      periodeDtsen: _cleanText(document.querySelector('.badge')?.text),
      nama: cells[0],
      desil: cells[1],
      sembakoStatus: cells[2],
      sembakoPeriode: cells[3],
      pkhStatus: cells[4],
      pkhPeriode: cells[5],
      pbiJkStatus: cells[6],
      pbiJkPeriode: cells[7],
      keteranganPbi: cells[8],
      statusKpd: cells[9],
    );
  }
}

class BansosResult {
  static const List<_BansosHtmlParser> _parsers = [
    _CbV4HtmlParser(),
    _LegacyTableHtmlParser(),
  ];

  final String periodeDtsen;
  final String nama;
  final String desil;
  final String sembakoStatus;
  final String sembakoPeriode;
  final String pkhStatus;
  final String pkhPeriode;
  final String pbiJkStatus;
  final String pbiJkPeriode;
  final String keteranganPbi;
  final String statusKpd;

  const BansosResult({
    required this.periodeDtsen,
    required this.nama,
    required this.desil,
    required this.sembakoStatus,
    required this.sembakoPeriode,
    required this.pkhStatus,
    required this.pkhPeriode,
    required this.pbiJkStatus,
    required this.pbiJkPeriode,
    required this.keteranganPbi,
    required this.statusKpd,
  });

  factory BansosResult.fromHtml(String html) {
    final document = html_parser.parse(html);

    // 1. Cek pesan alert eksplisit (.cb-alert / .alert) & kartu kosong (.cb-empty)
    final alertText = _cleanText(
      document.querySelector('.cb-alert, .alert-danger, .alert')?.text,
    ).toLowerCase();
    _throwIfErrorText(alertText, allowLooseCaptcha: true);

    if (document.querySelector('.cb-empty') != null) {
      throw const BansosException(
        'Data penerima manfaat tidak ditemukan.',
        kind: BansosErrorKind.notFound,
      );
    }

    // 2. Jalankan rantai strategi parser (cb-v4 lalu tabel legacy)
    for (final parser in _parsers) {
      final parsed = parser.tryParse(document);
      if (parsed != null) return parsed;
    }

    // 3. Jika tak ada format hasil yang cocok, periksa teks body untuk error
    final hasSearchForm =
        document.querySelector('form[action*="cekbansos_nik"]') != null;
    final bodyText = _cleanText(document.body?.text).toLowerCase();
    _throwIfErrorText(bodyText, allowLooseCaptcha: !hasSearchForm);

    throw const BansosException(
      'Hasil dari layanan belum dapat diproses. Silakan coba lagi nanti.',
    );
  }
}

class BansosClient extends BaseHttpClient {
  static const _baseUrl = 'https://cekbansos.kemensos.go.id';
  static const _formUrl =
      '$_baseUrl/?page_title=FORM%20PENCARIAN%20PM%20%28PENERIMA%20MANFAAT%29';
  String? _csrfToken;
  String? _captchaUrl;

  BansosClient({Dio? dio})
    : super(
        connectTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        headers: const {
          'Accept':
              'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        },
        enableCookies: true,
        customDio: dio,
      );

  @override
  String get serviceName => 'Kemensos';

  Future<Uint8List> fetchCaptchaImage({bool forceNewSession = false}) async {
    try {
      String targetUrl;
      if (forceNewSession || _csrfToken == null || _captchaUrl == null) {
        await _loadHome();
        targetUrl = (_captchaUrl != null && _captchaUrl!.isNotEmpty)
            ? _captchaUrl!
            : '$_baseUrl/captcha/flat';
      } else {
        // Sama seperti tombol refresh resmi Kemensos: pakai sesi aktif & cache-buster acak.
        targetUrl =
            '$_baseUrl/captcha/flat?${DateTime.now().millisecondsSinceEpoch}';
      }
      final useQueryTimestamp = !targetUrl.contains('?');
      final response = await dio.get<List<int>>(
        targetUrl,
        queryParameters: useQueryTimestamp
            ? {'_': DateTime.now().microsecondsSinceEpoch}
            : null,
        options: Options(
          responseType: ResponseType.bytes,
          headers: const {'Referer': _formUrl},
        ),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        throw const BansosException('Captcha tidak dapat dimuat.');
      }
      return Uint8List.fromList(bytes);
    } on DioException catch (error) {
      _logNetworkError('captcha', error);
      throw BansosException(
        _networkMessage(error),
        kind: BansosErrorKind.network,
      );
    }
  }

  Future<BansosResult> checkByNik({
    required String nik,
    required String captcha,
  }) async {
    try {
      if (_csrfToken == null) await _loadHome();
      final response = await dio.post<String>(
        '$_baseUrl/cekbansos_nik',
        data: {'_token': _csrfToken, 'nik_input': nik, 'captcha': captcha},
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          responseType: ResponseType.plain,
          // Kemensos memakai pola POST-Redirect-GET (302 ke /hasil-nik atau /).
          followRedirects: false,
          validateStatus: (status) => status != null && status < 400,
          headers: const {'Origin': _baseUrl, 'Referer': _formUrl},
        ),
      );
      final responseHtml = await _redirectedResponseHtml(response);
      _updateTokensFromHtml(responseHtml);
      return BansosResult.fromHtml(responseHtml);
    } on DioException catch (error) {
      _logNetworkError('cek NIK', error);
      if (error.response?.statusCode == 419) {
        _csrfToken = null;
        _captchaUrl = null;
        throw const BansosException(
          'Sesi captcha sudah kedaluwarsa. Kode baru sedang dimuat.',
          kind: BansosErrorKind.captcha,
        );
      }
      throw BansosException(
        _networkMessage(error),
        kind: BansosErrorKind.network,
      );
    }
  }

  Future<void> _loadHome() async {
    final response = await dio.get<String>(
      _formUrl,
      options: Options(responseType: ResponseType.plain),
    );
    final html = response.data ?? '';
    _updateTokensFromHtml(html);
    if (_csrfToken == null || _csrfToken!.isEmpty) {
      throw const BansosException(
        'Sesi layanan tidak dapat dibuat. Coba beberapa saat lagi.',
      );
    }
  }

  void _updateTokensFromHtml(String html) {
    if (html.isEmpty) return;
    final document = html_parser.parse(html);
    final token =
        document
            .querySelector('input[name="_token"]')
            ?.attributes['value']
            ?.trim() ??
        document
            .querySelector('meta[name="csrf-token"]')
            ?.attributes['content']
            ?.trim();
    if (token != null && token.isNotEmpty) {
      _csrfToken = token;
    }

    final rawCapSrc = document
        .querySelector('img#captchaCode2, img.cb-captcha-img')
        ?.attributes['src']
        ?.trim();
    if (rawCapSrc != null && rawCapSrc.isNotEmpty) {
      final resolved = Uri.parse(_baseUrl).resolve(rawCapSrc);
      if (resolved.host == Uri.parse(_baseUrl).host) {
        _captchaUrl = resolved.toString();
      }
    }
  }

  Future<String> _redirectedResponseHtml(Response<String> response) async {
    final statusCode = response.statusCode;
    if (statusCode == null || statusCode < 300 || statusCode >= 400) {
      return response.data ?? '';
    }

    final location = response.headers.value('location');
    if (location == null || location.isEmpty) {
      throw const BansosException(
        'Layanan Kemensos belum mengembalikan halaman hasil. Silakan coba lagi.',
      );
    }

    final baseUri = Uri.parse(_baseUrl);
    final resultUri = baseUri.resolve(location);
    if (resultUri.scheme != baseUri.scheme || resultUri.host != baseUri.host) {
      throw const BansosException(
        'Respons layanan Kemensos tidak dikenali. Silakan coba beberapa saat lagi.',
      );
    }

    final resultResponse = await dio.get<String>(
      resultUri.toString(),
      options: Options(
        responseType: ResponseType.plain,
        headers: const {'Referer': _formUrl},
      ),
    );
    return resultResponse.data ?? '';
  }

  String _networkMessage(DioException error) {
    if (error.type == DioExceptionType.badResponse) {
      final status = error.response?.statusCode;
      if (status == 429) {
        return 'Layanan Kemensos sedang sibuk karena banyak permintaan. Tunggu sebentar lalu coba lagi.';
      }
      if (status == null || status < 500) {
        return 'Layanan Kemensos belum dapat memproses permintaan. Silakan muat ulang kode lalu coba lagi.';
      }
    }
    return describeError(error);
  }

  static void _logNetworkError(String operation, DioException error) {
    developer.log(
      '$operation gagal: type=${error.type}, status=${error.response?.statusCode ?? '-'}',
      name: 'CekDesil',
    );
  }
}
