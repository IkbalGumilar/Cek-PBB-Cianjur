import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart';

import '../staff_portal_token_extractor.dart';
import 'secure_cookie_storage.dart';
import 'staff_portal_parser.dart';

/// Mengenkapsulasi sesi HTTP Portal Petugas (`cianjurkab.v-tax.id`):
/// - Pengelolaan cookie terenkripsi ([SecureCookieStorage] + `ignoreExpires: false`)
/// - Validasi & normalisasi header redirect
/// - Cache HTML per-modul (`ensurePage`)
/// - Helper transport seragam (`postForm`, `getPlain`, `getBytes`)
/// - Pembangun query DataTables bersama (`buildDataTablesQuery`)
class StaffPortalSession {
  static const String baseUrl = 'https://cianjurkab.v-tax.id';

  /// `param=` tetap (base64 dari `a=aPBB&m=mMonitoringWilayahV3`) untuk masuk
  /// ke modul Monitoring Wilayah — bagian ini statis, tidak terikat sesi.
  static const String monitoringParam =
      'YT1hUEJCJm09bU1vbml0b3JpbmdXaWxheWFoVjM=';

  /// `param=` tetap (base64 dari `a=aPBB&m=m179`) untuk modul Pembayaran
  /// Kolektif.
  static const String kolektifParam = 'YT1hUEJCJm09bTE3OQ==';

  static CookieJar? _sharedCookieJar;

  final Dio dio;
  final CookieJar? customCookieJar;
  final Map<String, String> _pageCache = <String, String>{};
  final List<VoidCallback> _resetListeners = <VoidCallback>[];
  bool _cookieManagerAttached = false;

  StaffPortalSession({required this.dio, this.customCookieJar});

  @visibleForTesting
  static void resetSharedCookieJarForTesting() {
    _sharedCookieJar = null;
  }

  /// Daftarkan callback yang akan dipanggil saat sesi dibersihkan (logout).
  void registerOnSessionReset(VoidCallback listener) {
    _resetListeners.add(listener);
  }

  /// Mengembalikan cookie jar aktif. Cookie sesi (`PHPSESSID`, `centraldata`)
  /// disimpan terenkripsi lewat [SecureCookieStorage] dengan masa kedaluwarsa
  /// tetap dipatuhi (`ignoreExpires: false`).
  CookieJar resolveCookieJar() {
    if (customCookieJar != null) return customCookieJar!;
    return _sharedCookieJar ??= PersistCookieJar(
      ignoreExpires: false,
      storage: SecureCookieStorage(),
    );
  }

  Future<void> ensureCookieManager() async {
    final jar = resolveCookieJar();
    if (!_cookieManagerAttached) {
      dio.interceptors.add(CookieManager(jar));
      _cookieManagerAttached = true;
    }
  }

  /// Menghapus seluruh cookie lokal, cache halaman modul, serta cache turunan
  /// milik sub-klien yang terdaftar.
  Future<void> clearSession() async {
    await resolveCookieJar().deleteAll();
    for (final interceptor in dio.interceptors) {
      if (interceptor is CookieManager) {
        await interceptor.cookieJar.deleteAll();
      }
    }
    invalidateAllPages();
    for (final listener in _resetListeners) {
      listener();
    }
  }

  void invalidatePage(String moduleParam) {
    _pageCache.remove(moduleParam);
  }

  void invalidateAllPages() {
    _pageCache.clear();
  }

  /// Muat halaman modul (`main.php?param=<moduleParam>`) sekali per sesi login
  /// dan simpan dalam cache, dengan deteksi sesi kedaluwarsa otomatis.
  Future<String> ensurePage(
    String moduleParam, {
    bool forceReload = false,
    VoidCallback? onInvalidated,
  }) async {
    final cached = _pageCache[moduleParam];
    if (!forceReload && cached != null && cached.isNotEmpty) {
      return cached;
    }
    await ensureCookieManager();
    try {
      final response = await dio.get<String>(
        '/main.php',
        queryParameters: {'param': moduleParam},
        options: Options(responseType: ResponseType.plain),
      );
      final location = response.headers.value('location');
      final data = response.data ?? '';
      if (StaffPortalParser.isSessionExpired(
        data,
        statusCode: response.statusCode,
        location: location,
      )) {
        _pageCache.remove(moduleParam);
        onInvalidated?.call();
        return '';
      }
      _pageCache[moduleParam] = data;
      return data;
    } catch (_) {
      _pageCache.remove(moduleParam);
      onInvalidated?.call();
      rethrow;
    }
  }

  /// Kirim permintaan POST bertipe `application/x-www-form-urlencoded` dengan
  /// respons teks mentah (`ResponseType.plain`).
  Future<Response<String>> postForm(
    String path, {
    Map<String, dynamic>? queryParameters,
    Object? data,
  }) async {
    await ensureCookieManager();
    return dio.post<String>(
      path,
      queryParameters: queryParameters,
      data: data,
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        responseType: ResponseType.plain,
      ),
    );
  }

  /// Kirim permintaan GET dengan respons teks mentah (`ResponseType.plain`).
  Future<Response<String>> getPlain(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    await ensureCookieManager();
    return dio.get<String>(
      path,
      queryParameters: queryParameters,
      options: Options(responseType: ResponseType.plain),
    );
  }

  /// Kirim permintaan GET dengan respons biner (`ResponseType.bytes`).
  Future<Uint8List> getBytes(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    await ensureCookieManager();
    final response = await dio.get<List<int>>(
      path,
      queryParameters: queryParameters,
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data ?? const []);
  }

  /// Mengikuti satu tingkat header `Location` (jika ada) setelah divalidasi
  /// oleh [normalizeRedirectLocation].
  Future<String> followAndRead(Response<String> response) async {
    final location = response.headers.value('location');
    if (location == null || location.trim().isEmpty) {
      return response.data ?? '';
    }
    final normalized = normalizeRedirectLocation(location);
    final next = await getPlain(normalized);
    return next.data ?? '';
  }

  /// Mengambil nama kecamatan untuk sebuah kode — replika `showKecamatanAll()`.
  /// Dipakai bersama oleh modul Monitoring Wilayah dan Pembayaran Kolektif.
  Future<String> fetchKecamatanName(String html, String code) async {
    final funcMode = StaffPortalTokenExtractor.extractFuncMode(
      html,
      'showKecamatanAll',
      window: 600,
    );
    if (funcMode == null) return '';
    try {
      final response = await postForm(
        '/main.php',
        data: {'id': '3205', 'funcMode': funcMode},
      );
      return StaffPortalParser.parseKecamatanNameFromJson(
        response.data ?? '',
        code,
      );
    } on DioException {
      return '';
    }
  }

  /// Membangun parameter query standar jQuery DataTables server-side.
  static Map<String, String> buildDataTablesQuery({
    required Map<String, String> baseParams,
    required List<String> columns,
    required int length,
    required int orderColumn,
    required String orderDir,
    int draw = 1,
    int start = 0,
  }) {
    final queryParameters = <String, String>{
      ...baseParams,
      'draw': '$draw',
      'start': '$start',
      'length': '$length',
      'search[value]': '',
      'search[regex]': 'false',
      'order[0][column]': '$orderColumn',
      'order[0][dir]': orderDir,
    };
    for (var i = 0; i < columns.length; i++) {
      queryParameters['columns[$i][data]'] = '$i';
      queryParameters['columns[$i][name]'] = columns[i];
      queryParameters['columns[$i][searchable]'] = 'true';
      queryParameters['columns[$i][orderable]'] = 'true';
      queryParameters['columns[$i][search][value]'] = '';
      queryParameters['columns[$i][search][regex]'] = 'false';
    }
    return queryParameters;
  }

  /// Memvalidasi dan menormalisasi header `Location` redirect agar hanya
  /// mengarah ke path internal atau `https://cianjurkab.v-tax.id`.
  /// Menolak domain eksternal, skema non-HTTPS, protocol-relative URL (`//`),
  /// atau kredensial URL (`userInfo`).
  static String normalizeRedirectLocation(String location) {
    final trimmed = location.trim();
    if (trimmed.isEmpty ||
        RegExp(r'[\x00-\x1F\x7F]').hasMatch(trimmed) ||
        trimmed.startsWith('//') ||
        trimmed.contains('\\')) {
      throw FormatException('Lokasi redirect tidak valid: $location');
    }

    if (trimmed.contains('://') ||
        trimmed.toLowerCase().startsWith('http:') ||
        trimmed.toLowerCase().startsWith('https:')) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null ||
          uri.scheme.toLowerCase() != 'https' ||
          uri.host.toLowerCase() != 'cianjurkab.v-tax.id' ||
          uri.userInfo.isNotEmpty ||
          (uri.hasPort && uri.port != 443)) {
        throw FormatException(
          'Redirect ke domain atau skema eksternal ditolak: $location',
        );
      }
      final path = uri.path.isEmpty ? '/' : uri.path;
      if (path.startsWith('//')) {
        throw FormatException('Path redirect tidak valid: $location');
      }
      return uri.hasQuery ? '$path?${uri.query}' : path;
    }

    final relUri = Uri.tryParse(trimmed);
    if (relUri == null || relUri.hasScheme || relUri.hasAuthority) {
      throw FormatException('Lokasi redirect relatif tidak valid: $location');
    }
    return trimmed.startsWith('/') ? trimmed : '/$trimmed';
  }
}
