import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../base_http_client.dart';
import '../staff_portal_token_extractor.dart';
import '../user_friendly_error.dart';
import 'staff_portal_models.dart';
import 'staff_portal_parser.dart';
import 'staff_portal_session.dart';

typedef MonitoringWilayahOptions = ({
  String kecamatanCode,
  String kecamatanName,
  String kelurahanCode,
  List<KolektifKelurahan> kelurahan,
});

/// Kontrak gerbang modul Monitoring Wilayah (`mMonitoringWilayahV3`).
abstract interface class IMonitoringPortalGateway {
  String get activeKecamatanCode;
  String get activeKecamatanName;
  String get activeKelurahanCode;
  String get activeKelurahanName;
  List<KolektifKelurahan> get activeKelurahanOptions;

  void setCustomWilayah({
    String? kecamatanCode,
    String? kecamatanName,
    String? kelurahanCode,
    String? kelurahanName,
  });

  Future<MonitoringTableResult> fetchSudahBayar({
    required String tglBayarAwal,
    required String tglBayarAkhir,
    String tahunAwal = '',
    String tahunAkhir = '',
    String bukuMin = '',
    String bukuMax = '',
    String bank = '',
    String nop = '',
    String namaWp = '',
    String kodeBayarIndividu = '',
    String kodeBayarKolektif = '',
    String va = '',
    String qris = '',
    String operator = '',
    String tglPelimpahanAwal = '',
    String tglPelimpahanAkhir = '',
    String kelurahan = '',
    String kecamatan = '',
    int page = 1,
  });

  Future<MonitoringTableResult> fetchBelumBayar({
    required String tglCutoff,
    String tahunAwal = '',
    String tahunAkhir = '',
    String nop = '',
    String namaWp = '',
    String kodeBayarIndividu = '',
    String bukuMin = '',
    String bukuMax = '',
    String kelurahan = '',
    String kecamatan = '',
    int page = 1,
  });

  Future<MonitoringTableResult> fetchRealisasi({
    required String tglBayarAwal,
    required String tglBayarAkhir,
    required String tglCutoff,
    String tahunAwal = '',
    String tahunAkhir = '',
    String bukuMin = '',
    String bukuMax = '',
    String bank = '',
    String tglPelimpahanAwal = '',
    String tglPelimpahanAkhir = '',
    String kelurahan = '',
    String kecamatan = '',
    String namaKelurahan = '',
    String namaKecamatan = '',
  });

  Future<MonitoringTableResult> fetchPiutang({
    required String tglBayarAwal,
    required String tglBayarAkhir,
    required String tglCutoff,
    String tahunAwal = '',
    String tahunAkhir = '',
    String bukuMin = '',
    String bukuMax = '',
    String tglPelimpahanAwal = '',
    String tglPelimpahanAkhir = '',
    String orderBy = 'tahun',
    String kelurahan = '',
    String kecamatan = '',
    String namaKelurahan = '',
    String namaKecamatan = '',
  });

  Future<MonitoringTableResult> fetchSudahBayarKolektif({
    required String tglBayarAwal,
    required String tglBayarAkhir,
    String kodeBayarKolektif = '',
    String namaGrup = '',
    String namaKolektor = '',
    String kelurahan = '',
    String kecamatan = '',
  });

  Future<MonitoringTableResult> fetchBelumBayarKolektif({
    required String tglCutoffBelumBayar,
    required String tglCutoffKadaluarsa,
    String kodeBayarKolektif = '',
    String namaGrup = '',
    String namaKolektor = '',
    String kelurahan = '',
    String kecamatan = '',
  });

  Future<MonitoringTableResult> fetchRangkingRealisasi({
    String bukuFilter = '123',
    String tahun = '',
    String kelurahan = '',
    String kecamatan = '',
    String namaKecamatan = '',
  });

  Future<MonitoringWilayahOptions> fetchMonitoringWilayahOptions();

  Future<List<BankOption>> fetchBankOptions();

  Future<MonitoringExcelQueueResult> fetchExcelQueue({
    required String jsFunctionName,
    required int st,
  });

  Future<({bool success, String message})> requestExportExcel({
    required String jsFunctionName,
    required String query,
    required Map<String, String> params,
  });

  Future<({bool success, String message})> deleteExportQueueItem({
    required String cpmId,
    bool isKolektif = false,
  });

  Future<Uint8List> downloadMonitoringExcelFile(String fileName);

  Future<Uint8List> downloadRangkingRealisasiExcel({
    String bukuFilter = '123',
    String tahun = '',
    String namakec = '',
    String namakel = '',
    String kecamatan = '',
    String kelurahan = '',
  });
}

/// Implementasi [IMonitoringPortalGateway] berbasis [StaffPortalSession].
class StaffMonitoringClient implements IMonitoringPortalGateway {
  static const _defaultMandeList = [
    KolektifKelurahan(code: '3205200001', name: 'MEKARJAYA'),
    KolektifKelurahan(code: '3205200002', name: 'SUKAMANAH'),
    KolektifKelurahan(code: '3205200003', name: 'KADEMANGAN'),
    KolektifKelurahan(code: '3205200004', name: 'BOBOJONG'),
    KolektifKelurahan(code: '3205200005', name: 'CIKIDANGBAYABANG'),
    KolektifKelurahan(code: '3205200006', name: 'MANDE'),
    KolektifKelurahan(code: '3205200007', name: 'MURNISARI'),
    KolektifKelurahan(code: '3205200008', name: 'MULYASARI'),
    KolektifKelurahan(code: '3205200009', name: 'JAMALI'),
    KolektifKelurahan(code: '3205200010', name: 'CIANDAM'),
    KolektifKelurahan(code: '3205200011', name: 'KUTAWARINGIN'),
    KolektifKelurahan(code: '3205200012', name: 'LEUWIKOJA'),
  ];

  final StaffPortalSession _session;
  String? _pageQ23;
  List<BankOption>? _bankOptionsCache;

  String? _activeKecamatanCode;
  String? _activeKecamatanName;
  String? _activeKelurahanCode;
  String? _activeKelurahanName;
  List<KolektifKelurahan> _activeKelurahanOptions = const [];

  StaffMonitoringClient(this._session) {
    _session.registerOnSessionReset(_clearCaches);
  }

  void _clearCaches() {
    _pageQ23 = null;
    _bankOptionsCache = null;
  }

  @override
  String get activeKecamatanCode => _activeKecamatanCode ?? '3205200';
  @override
  String get activeKecamatanName => _activeKecamatanName ?? 'MANDE';
  @override
  String get activeKelurahanCode => _activeKelurahanCode ?? '3205200004';
  @override
  String get activeKelurahanName => _activeKelurahanName ?? 'BOBOJONG';
  @override
  List<KolektifKelurahan> get activeKelurahanOptions => _activeKelurahanOptions;

  @override
  void setCustomWilayah({
    String? kecamatanCode,
    String? kecamatanName,
    String? kelurahanCode,
    String? kelurahanName,
  }) {
    if (kecamatanCode != null && kecamatanCode.isNotEmpty) {
      _activeKecamatanCode = kecamatanCode;
    }
    if (kecamatanName != null && kecamatanName.isNotEmpty) {
      _activeKecamatanName = kecamatanName;
    }
    if (kelurahanCode != null && kelurahanCode.isNotEmpty) {
      _activeKelurahanCode = kelurahanCode;
    }
    if (kelurahanName != null && kelurahanName.isNotEmpty) {
      _activeKelurahanName = kelurahanName;
    }
  }

  Future<String> _ensureMonitoringPage({bool forceReload = false}) {
    return _session.ensurePage(
      StaffPortalSession.monitoringParam,
      forceReload: forceReload,
      onInvalidated: () => _pageQ23 = null,
    );
  }

  Future<String?> _ensurePageQ23() async {
    if (_pageQ23 != null) return _pageQ23;
    final html = await _ensureMonitoringPage();
    _pageQ23 = StaffPortalTokenExtractor.extractLoadQ(
      html,
      'onSubmitSudahBayar',
    );
    return _pageQ23;
  }

  Future<MonitoringTableResult> _fetchTab({
    required String jsFunctionName,
    required String query,
    required Map<String, String> params,
    int page = 1,
  }) async {
    String html;
    try {
      html = await _ensureMonitoringPage();
    } on DioException catch (e) {
      return MonitoringTableResult(
        errorMessage: BaseHttpClient.describeNetworkError(
          e,
          serviceName: 'Portal Petugas',
        ),
      );
    } catch (e) {
      return MonitoringTableResult(
        errorMessage: friendlyErrorMessage(
          e,
          fallback: 'Gagal terhubung ke Portal Petugas.',
        ),
      );
    }

    final q = StaffPortalTokenExtractor.extractLoadQ(html, jsFunctionName);
    final funcMode = StaffPortalTokenExtractor.extractFuncMode(
      html,
      jsFunctionName,
    );
    if (q == null || funcMode == null) {
      _session.invalidatePage(StaffPortalSession.monitoringParam);
      _pageQ23 = null;
      return const MonitoringTableResult(
        errorMessage:
            'Sesi halaman Monitoring tidak dapat dibaca atau sudah berakhir. '
            'Silakan masuk kembali melalui Portal Petugas.',
      );
    }

    try {
      final response = await _session.postForm(
        '/main.php',
        queryParameters: {'q': q, if (page > 1) 'p': '$page'},
        data: {
          'query': query,
          ...params,
          'funcMode': funcMode,
          if (page > 1) 'p': '$page',
        },
      );

      final location = response.headers.value('location');
      final body = response.data ?? '';
      if (StaffPortalParser.isSessionExpired(
        body,
        statusCode: response.statusCode,
        location: location,
      )) {
        _session.invalidatePage(StaffPortalSession.monitoringParam);
        _pageQ23 = null;
        return const MonitoringTableResult(
          errorMessage:
              'Sesi Portal Petugas telah berakhir. Silakan masuk kembali.',
        );
      }

      return StaffPortalParser.parseGenericTable(
        body,
        statusCode: response.statusCode,
        location: location,
      );
    } on DioException catch (e) {
      return MonitoringTableResult(
        errorMessage: BaseHttpClient.describeNetworkError(
          e,
          serviceName: 'Portal Petugas',
        ),
      );
    } catch (e) {
      return MonitoringTableResult(
        errorMessage: friendlyErrorMessage(
          e,
          fallback: 'Gagal memuat data dari server.',
        ),
      );
    }
  }

  @override
  Future<MonitoringTableResult> fetchSudahBayar({
    required String tglBayarAwal,
    required String tglBayarAkhir,
    String tahunAwal = '',
    String tahunAkhir = '',
    String bukuMin = '',
    String bukuMax = '',
    String bank = '',
    String nop = '',
    String namaWp = '',
    String kodeBayarIndividu = '',
    String kodeBayarKolektif = '',
    String va = '',
    String qris = '',
    String operator = '',
    String tglPelimpahanAwal = '',
    String tglPelimpahanAkhir = '',
    String kelurahan = '',
    String kecamatan = '',
    int page = 1,
  }) {
    final effKec = kecamatan.isNotEmpty ? kecamatan : activeKecamatanCode;
    final effKel = kelurahan.isNotEmpty ? kelurahan : activeKelurahanCode;
    return _fetchTab(
      jsFunctionName: 'onSubmitSudahBayar',
      query: 'Sudah_Bayar',
      page: page,
      params: {
        'tahun_1': tahunAwal,
        'tahun_2': tahunAkhir,
        'nop': nop,
        'nama_wp': namaWp,
        'bank': bank,
        'merchant': '',
        'mitrabank': '',
        'st': '1',
        'tgl_pembayaran_1': tglBayarAwal,
        'tgl_pembayaran_2': tglBayarAkhir,
        'kec': effKec,
        'kel': effKel,
        'buku_1': bukuMin,
        'buku_2': bukuMax,
        'tgl_pelimpahan_1': tglPelimpahanAwal,
        'tgl_pelimpahan_2': tglPelimpahanAkhir,
        'kode_bayar_individu': kodeBayarIndividu,
        'kode_bayar_kolektif': kodeBayarKolektif,
        'va': va,
        'qris': qris,
        'tgl_cutoff': '',
        'operator': operator,
        'exp': '',
        'LBL_KEL': 'Desa/Kelurahan',
      },
    );
  }

  @override
  Future<MonitoringTableResult> fetchBelumBayar({
    required String tglCutoff,
    String tahunAwal = '',
    String tahunAkhir = '',
    String nop = '',
    String namaWp = '',
    String kodeBayarIndividu = '',
    String bukuMin = '',
    String bukuMax = '',
    String kelurahan = '',
    String kecamatan = '',
    int page = 1,
  }) {
    final effKec = kecamatan.isNotEmpty ? kecamatan : activeKecamatanCode;
    final effKel = kelurahan.isNotEmpty ? kelurahan : activeKelurahanCode;
    return _fetchTab(
      jsFunctionName: 'onSubmitBelumBayar',
      query: 'Belum_Bayar',
      page: page,
      params: {
        'tahun_1': tahunAwal,
        'tahun_2': tahunAkhir,
        'nop': nop,
        'nama_wp': namaWp,
        'bank': '',
        'merchant': '',
        'st': '2',
        'tgl_pembayaran_1': '',
        'tgl_pembayaran_2': '',
        'kec': effKec,
        'kel': effKel,
        'buku_1': bukuMin,
        'buku_2': bukuMax,
        'tgl_pelimpahan_1': '',
        'tgl_pelimpahan_2': '',
        'kode_bayar_individu': kodeBayarIndividu,
        'kode_bayar_kolektif': '',
        'va': '',
        'qris': '',
        'tgl_cutoff': tglCutoff,
        'operator': '',
        'exp': '',
        'LBL_KEL': 'Desa/Kelurahan',
      },
    );
  }

  @override
  Future<MonitoringTableResult> fetchRealisasi({
    required String tglBayarAwal,
    required String tglBayarAkhir,
    required String tglCutoff,
    String tahunAwal = '',
    String tahunAkhir = '',
    String bukuMin = '',
    String bukuMax = '',
    String bank = '',
    String tglPelimpahanAwal = '',
    String tglPelimpahanAkhir = '',
    String kelurahan = '',
    String kecamatan = '',
    String namaKelurahan = '',
    String namaKecamatan = '',
  }) {
    final effKec = kecamatan.isNotEmpty ? kecamatan : activeKecamatanCode;
    final effKel = kelurahan.isNotEmpty ? kelurahan : activeKelurahanCode;
    final effNamaKec = namaKecamatan.isNotEmpty
        ? namaKecamatan
        : activeKecamatanName;
    final effNamaKel = namaKelurahan.isNotEmpty
        ? namaKelurahan
        : activeKelurahanName;
    return _fetchTab(
      jsFunctionName: 'showModelRealisasi1',
      query: 'Realisasi',
      params: {
        'bk_min': bukuMin,
        'bk_max': bukuMax,
        'th': tahunAwal,
        'th2': tahunAkhir,
        'st': '1',
        'kc': effKec,
        'n': effNamaKec,
        'kl': effKel,
        'nl': effNamaKel,
        'eperiode': tglBayarAwal,
        'eperiode2': tglBayarAkhir,
        'tgl_pelimpahan': tglPelimpahanAwal,
        'tgl_pelimpahan_2': tglPelimpahanAkhir,
        'tgl_cutoff': tglCutoff,
        'bank': bank,
        'merchant': '',
        'mitrabank': '',
        'target_ketetapan': 'semua',
        'exp': '',
        'LBL_KEL': 'Desa/Kelurahan',
      },
    );
  }

  @override
  Future<MonitoringTableResult> fetchPiutang({
    required String tglBayarAwal,
    required String tglBayarAkhir,
    required String tglCutoff,
    String tahunAwal = '',
    String tahunAkhir = '',
    String bukuMin = '',
    String bukuMax = '',
    String tglPelimpahanAwal = '',
    String tglPelimpahanAkhir = '',
    String orderBy = 'tahun',
    String kelurahan = '',
    String kecamatan = '',
    String namaKelurahan = '',
    String namaKecamatan = '',
  }) {
    final effKec = kecamatan.isNotEmpty ? kecamatan : activeKecamatanCode;
    final effKel = kelurahan.isNotEmpty ? kelurahan : activeKelurahanCode;
    final effNamaKec = namaKecamatan.isNotEmpty
        ? namaKecamatan
        : activeKecamatanName;
    final effNamaKel = namaKelurahan.isNotEmpty
        ? namaKelurahan
        : activeKelurahanName;
    return _fetchTab(
      jsFunctionName: 'showModelPiutang',
      query: 'Piutang',
      params: {
        'tahunawal': tahunAwal,
        'tahunakhir': tahunAkhir,
        'st': '1',
        'kecamatan': effKec,
        'namakec': effNamaKec,
        'kelurahan': effKel,
        'namakel': effNamaKel,
        'tglawal': tglBayarAwal,
        'tglakhir': tglBayarAkhir,
        'tglpelimpahanawal': tglPelimpahanAwal,
        'tglpelimpahanakhir': tglPelimpahanAkhir,
        'tglcutoff': tglCutoff,
        'bukumin': bukuMin,
        'bukumax': bukuMax,
        'orderby': orderBy,
        'exp': '',
        'LBL_KEL': 'Desa/Kelurahan',
      },
    );
  }

  @override
  Future<MonitoringTableResult> fetchSudahBayarKolektif({
    required String tglBayarAwal,
    required String tglBayarAkhir,
    String kodeBayarKolektif = '',
    String namaGrup = '',
    String namaKolektor = '',
    String kelurahan = '',
    String kecamatan = '',
  }) {
    final effKec = kecamatan.isNotEmpty ? kecamatan : activeKecamatanCode;
    final effKel = kelurahan.isNotEmpty ? kelurahan : activeKelurahanCode;
    return _fetchTab(
      jsFunctionName: 'onSubmitSudahBayarKolektif',
      query: 'Sudah_Bayar_Kolektif',
      params: {
        'tgl_pembayaran_1': tglBayarAwal,
        'tgl_pembayaran_2': tglBayarAkhir,
        'nama_grup': namaGrup,
        'nama_kolektor': namaKolektor,
        'kc': effKec,
        'kl': effKel,
        'kode_bayar_kolektif': kodeBayarKolektif,
        'tgl_cutoff_belum_bayar': '',
        'tgl_cutoff_kadaluarsa': '',
        'st': '1',
        'exp': '',
        'LBL_KEL': 'Desa/Kelurahan',
        'ADMIN_SW_DBNAME': 'SW_PBB',
      },
    );
  }

  @override
  Future<MonitoringTableResult> fetchBelumBayarKolektif({
    required String tglCutoffBelumBayar,
    required String tglCutoffKadaluarsa,
    String kodeBayarKolektif = '',
    String namaGrup = '',
    String namaKolektor = '',
    String kelurahan = '',
    String kecamatan = '',
  }) {
    final effKec = kecamatan.isNotEmpty ? kecamatan : activeKecamatanCode;
    final effKel = kelurahan.isNotEmpty ? kelurahan : activeKelurahanCode;
    return _fetchTab(
      jsFunctionName: 'onSubmitBelumBayarKolektif',
      query: 'Belum_Bayar_Kolektif',
      params: {
        'tgl_pembayaran_1': '',
        'tgl_pembayaran_2': '',
        'nama_grup': namaGrup,
        'nama_kolektor': namaKolektor,
        'kode_bayar_kolektif': kodeBayarKolektif,
        'tgl_cutoff_belum_bayar': tglCutoffBelumBayar,
        'tgl_cutoff_kadaluarsa': tglCutoffKadaluarsa,
        'st': '2',
        'kc': effKec,
        'kl': effKel,
        'exp': '',
        'LBL_KEL': 'Desa/Kelurahan',
      },
    );
  }

  @override
  Future<MonitoringTableResult> fetchRangkingRealisasi({
    String bukuFilter = '123',
    String tahun = '',
    String kelurahan = '',
    String kecamatan = '',
    String namaKecamatan = '',
  }) {
    final effKec = kecamatan.isNotEmpty ? kecamatan : activeKecamatanCode;
    final effNamaKec = namaKecamatan.isNotEmpty
        ? namaKecamatan
        : activeKecamatanName;
    return _fetchTab(
      jsFunctionName: 'showRangkingRealisasi',
      query: 'Ranking_Realisasi',
      params: {
        'th': tahun,
        'st': '1',
        'kc': effKec,
        'kl': kelurahan,
        'n': effNamaKec,
        'bukuFilter': bukuFilter,
        'eperiode': '',
      },
    );
  }

  @override
  Future<MonitoringWilayahOptions> fetchMonitoringWilayahOptions() async {
    final html = await _ensureMonitoringPage();
    final idKec =
        StaffPortalTokenExtractor.extractMonitoringIdKec(html) ??
        _activeKecamatanCode ??
        '3205200';
    final idKel =
        StaffPortalTokenExtractor.extractMonitoringIdKel(html) ??
        _activeKelurahanCode ??
        '3205200004';

    _activeKecamatanCode = idKec;
    _activeKelurahanCode = idKel;

    if (_activeKecamatanName == null ||
        _activeKecamatanName!.isEmpty ||
        (_activeKecamatanName == 'MANDE' && idKec != '3205200')) {
      final name = await _session.fetchKecamatanName(html, idKec);
      if (name.isNotEmpty) {
        _activeKecamatanName = name;
      }
    }

    var options = StaffPortalParser.parseMonitoringKelurahanOptions(html);

    if (options.length <= 1) {
      final remoteList = await _fetchKelurahanList(html, idKec);
      if (remoteList.isNotEmpty) {
        options = remoteList;
      }
    }

    if (options.isEmpty) {
      if (idKec == '3205200') {
        options = List.of(_defaultMandeList);
      } else {
        options = [
          KolektifKelurahan(code: idKel, name: _activeKelurahanName ?? idKel),
        ];
      }
    } else if (idKec == '3205200') {
      for (final item in _defaultMandeList) {
        if (!options.any((o) => o.code == item.code)) {
          options.add(item);
        }
      }
    }

    _activeKelurahanOptions = options;

    final found = options.where((o) => o.code == idKel).firstOrNull;
    if (found != null && found.name.isNotEmpty) {
      _activeKelurahanName = found.name;
    }

    return (
      kecamatanCode: idKec,
      kecamatanName: _activeKecamatanName ?? 'MANDE',
      kelurahanCode: idKel,
      kelurahan: options,
    );
  }

  Future<List<KolektifKelurahan>> _fetchKelurahanList(
    String html,
    String kecamatanCode,
  ) async {
    final funcMode = StaffPortalTokenExtractor.extractFuncMode(
      html,
      'showKelurahan',
      window: 800,
    );
    if (funcMode == null) return const [];
    try {
      final response = await _session.postForm(
        '/main.php',
        data: {'id': kecamatanCode, 'kel': '1', 'funcMode': funcMode},
      );
      return StaffPortalParser.parseKelurahanListFromJson(response.data ?? '');
    } on DioException {
      return const [];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<BankOption>> fetchBankOptions() async {
    if (_bankOptionsCache != null) return _bankOptionsCache!;
    final html = await _ensureMonitoringPage();
    final q = await _ensurePageQ23();
    final funcMode = StaffPortalTokenExtractor.extractFuncMode(
      html,
      'showBank',
    );
    if (q == null || funcMode == null) return const [];
    final response = await _session.postForm(
      '/main.php',
      data: {'q': q, 'config_filter_bank': '1', 'funcMode': funcMode},
    );
    final options = StaffPortalParser.parseBankJson(response.data ?? '');
    _bankOptionsCache = options;
    return options;
  }

  @override
  Future<MonitoringExcelQueueResult> fetchExcelQueue({
    required String jsFunctionName,
    required int st,
  }) async {
    final html = await _ensureMonitoringPage();
    final q =
        StaffPortalTokenExtractor.extractLoadQ(html, jsFunctionName) ??
        await _ensurePageQ23();
    final funcMode = StaffPortalTokenExtractor.extractFuncMode(
      html,
      jsFunctionName,
    );
    if (q == null || funcMode == null) {
      return const MonitoringExcelQueueResult(
        errorMessage:
            'Sesi halaman Monitoring tidak dapat dibaca. Silakan muat ulang atau masuk kembali.',
      );
    }
    try {
      final response = await _session.postForm(
        '/main.php',
        queryParameters: {'q': q},
        data: {'st': '$st', 'funcMode': funcMode},
      );
      return StaffPortalParser.parseExcelQueueTable(
        response.data ?? '',
        statusCode: response.statusCode,
        location: response.headers.value('location'),
      );
    } on DioException catch (e) {
      return MonitoringExcelQueueResult(
        errorMessage: BaseHttpClient.describeNetworkError(
          e,
          serviceName: 'Portal Petugas',
        ),
      );
    } catch (e) {
      return MonitoringExcelQueueResult(
        errorMessage: friendlyErrorMessage(
          e,
          fallback: 'Gagal memuat antrean unduhan Excel.',
        ),
      );
    }
  }

  @override
  Future<({bool success, String message})> requestExportExcel({
    required String jsFunctionName,
    required String query,
    required Map<String, String> params,
  }) async {
    final html = await _ensureMonitoringPage();
    final q =
        StaffPortalTokenExtractor.extractLoadQ(html, 'onSubmitSudahBayar') ??
        await _ensurePageQ23();
    final funcMode = StaffPortalTokenExtractor.extractFuncMode(
      html,
      jsFunctionName,
    );
    if (q == null || funcMode == null) {
      return (
        success: false,
        message:
            'Sesi ekspor Excel tidak dapat dibaca. Silakan muat ulang atau masuk kembali.',
      );
    }
    final response = await _session.postForm(
      '/main.php',
      queryParameters: {'q': q},
      data: {'query': query, ...params, 'funcMode': funcMode},
    );
    final body = response.data?.trim() ?? '';
    return (
      success: true,
      message: body.isNotEmpty
          ? body
          : 'Permintaan ekspor Excel berhasil dikirim ke server.',
    );
  }

  @override
  Future<({bool success, String message})> deleteExportQueueItem({
    required String cpmId,
    bool isKolektif = false,
  }) async {
    final html = await _ensureMonitoringPage();
    final uid = StaffPortalTokenExtractor.extractMonitoringUid(html) ?? 'u468';
    final qPayload = {
      'a': 'aPBB',
      'm': 'mMonitoringWilayahV3',
      's': '23',
      'uid': uid,
    };
    final qBase64 = base64Encode(utf8.encode(jsonEncode(qPayload)));

    final endpoint = isKolektif
        ? '/view/PBB/monitoring_wilayah_v3/svc-monitoring-hapus-kolektif.php'
        : '/view/PBB/monitoring_wilayah_v3/svc-monitoring-hapus.php';

    final response = await _session.postForm(
      endpoint,
      data: {'id': cpmId, 'q': qBase64},
    );

    try {
      final decoded = jsonDecode(response.data ?? '');
      if (decoded is Map) {
        final msg = decoded['msg']?.toString() ?? 'Berkas berhasil dihapus.';
        return (success: true, message: msg);
      }
    } catch (_) {}

    return (
      success: response.statusCode == 200,
      message: response.data ?? 'Selesai memproses penghapusan.',
    );
  }

  @override
  Future<Uint8List> downloadMonitoringExcelFile(String fileName) {
    return _session.getBytes(
      '/view/PBB/monitoring_wilayah_v3/download-link-monitoring.php',
      queryParameters: {'file': fileName},
    );
  }

  @override
  Future<Uint8List> downloadRangkingRealisasiExcel({
    String bukuFilter = '123',
    String tahun = '',
    String namakec = '',
    String namakel = '',
    String kecamatan = '',
    String kelurahan = '',
  }) async {
    final html = await _ensureMonitoringPage();
    final q =
        StaffPortalTokenExtractor.extractLoadQ(html, 'showRangkingRealisasi') ??
        await _ensurePageQ23();
    final funcMode = StaffPortalTokenExtractor.extractFuncMode(
      html,
      'excelRangkingRealisasi',
    );
    final effKec = kecamatan.isNotEmpty ? kecamatan : activeKecamatanCode;
    final effNamaKec = namakec.isNotEmpty ? namakec : activeKecamatanName;
    return _session.getBytes(
      '/main.php',
      queryParameters: {
        'q': q,
        'query': 'Ranking_Realisasi',
        'n': effNamaKec,
        'nKel': namakel,
        'kc': effKec,
        'kl': kelurahan,
        'st': '1',
        'th': tahun,
        'eperiode': '',
        'bukuFilter': bukuFilter,
        'target_rangking-realisasi': 'semua',
        'funcMode': ?funcMode,
      },
    );
  }
}
