import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter/foundation.dart';

import 'base_http_client.dart';
import 'kolektif_nop_berkas.dart';
import 'staff_portal/staff_auth_client.dart';
import 'staff_portal/staff_kolektif_client.dart';
import 'staff_portal/staff_monitoring_client.dart';
import 'staff_portal/staff_portal_models.dart';
import 'staff_portal/staff_portal_session.dart';

export 'staff_portal/staff_auth_client.dart' show IStaffAuthGateway;
export 'staff_portal/staff_kolektif_client.dart' show IKolektifPortalGateway;
export 'staff_portal/staff_monitoring_client.dart'
    show IMonitoringPortalGateway, MonitoringWilayahOptions;
export 'staff_portal/staff_portal_models.dart';

/// Facade klien HTTP untuk portal staf `cianjurkab.v-tax.id` — BEDA dari portal
/// publik `cektagihan.cianjurkab.v-tax.id` yang dipakai [PbbClient].
///
/// Mengomposisikan [StaffPortalSession] bersama tiga sub-klien terpisah di
/// balik kontrak antarmuka ([IStaffAuthGateway], [IMonitoringPortalGateway],
/// [IKolektifPortalGateway]) sambil mempertahankan seluruh tanda tangan publik
/// agar kompatibel mundur penuh dengan layar dan test fake turunan.
class StaffPortalClient extends BaseHttpClient
    implements
        IStaffAuthGateway,
        IMonitoringPortalGateway,
        IKolektifPortalGateway {
  late final StaffPortalSession _session;
  late final IStaffAuthGateway _auth;
  late final IMonitoringPortalGateway _monitoring;
  late final IKolektifPortalGateway _kolektif;

  @visibleForTesting
  static void resetSharedCookieJarForTesting() {
    // ignore: invalid_use_of_visible_for_testing_member
    StaffPortalSession.resetSharedCookieJarForTesting();
  }

  /// Memvalidasi dan menormalisasi header `Location` redirect agar hanya
  /// mengarah ke path internal atau `https://cianjurkab.v-tax.id`.
  static String normalizeRedirectLocation(String location) =>
      StaffPortalSession.normalizeRedirectLocation(location);

  StaffPortalClient({
    super.customDio,
    CookieJar? cookieJar,
    IStaffAuthGateway? authClient,
    IMonitoringPortalGateway? monitoringClient,
    IKolektifPortalGateway? kolektifClient,
  }) : super(
         baseUrl: StaffPortalSession.baseUrl,
         connectTimeout: const Duration(seconds: 15),
         sendTimeout: const Duration(seconds: 15),
         receiveTimeout: const Duration(seconds: 120),
       ) {
    dio.options.followRedirects = false;
    dio.options.validateStatus = (status) => status != null && status < 500;
    _session = StaffPortalSession(dio: dio, customCookieJar: cookieJar);
    _auth = authClient ?? StaffAuthClient(_session);
    _monitoring = monitoringClient ?? StaffMonitoringClient(_session);
    _kolektif = kolektifClient ?? StaffKolektifClient(_session);
  }

  IStaffAuthGateway get auth => _auth;
  IMonitoringPortalGateway get monitoring => _monitoring;
  IKolektifPortalGateway get kolektif => _kolektif;

  // --- Wilayah aktif (IMonitoringPortalGateway) ---

  @override
  String get activeKecamatanCode => _monitoring.activeKecamatanCode;
  @override
  String get activeKecamatanName => _monitoring.activeKecamatanName;
  @override
  String get activeKelurahanCode => _monitoring.activeKelurahanCode;
  @override
  String get activeKelurahanName => _monitoring.activeKelurahanName;
  @override
  List<KolektifKelurahan> get activeKelurahanOptions =>
      _monitoring.activeKelurahanOptions;

  @override
  void setCustomWilayah({
    String? kecamatanCode,
    String? kecamatanName,
    String? kelurahanCode,
    String? kelurahanName,
  }) {
    _monitoring.setCustomWilayah(
      kecamatanCode: kecamatanCode,
      kecamatanName: kecamatanName,
      kelurahanCode: kelurahanCode,
      kelurahanName: kelurahanName,
    );
  }

  // --- Autentikasi & Sesi (IStaffAuthGateway) ---

  @override
  Future<bool> hasActiveSession() => _auth.hasActiveSession();

  @override
  Future<void> logout() => _auth.logout();

  @override
  Future<Uint8List> fetchLoginCaptcha() => _auth.fetchLoginCaptcha();

  @override
  Future<StaffLoginResult> login({
    required String username,
    required String password,
    required String captchaCode,
  }) => _auth.login(
    username: username,
    password: password,
    captchaCode: captchaCode,
  );

  @override
  Future<StaffMfaResult> verifyMfa(String otp) => _auth.verifyMfa(otp);

  // --- Monitoring Wilayah (IMonitoringPortalGateway) ---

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
  }) => _monitoring.fetchSudahBayar(
    tglBayarAwal: tglBayarAwal,
    tglBayarAkhir: tglBayarAkhir,
    tahunAwal: tahunAwal,
    tahunAkhir: tahunAkhir,
    bukuMin: bukuMin,
    bukuMax: bukuMax,
    bank: bank,
    nop: nop,
    namaWp: namaWp,
    kodeBayarIndividu: kodeBayarIndividu,
    kodeBayarKolektif: kodeBayarKolektif,
    va: va,
    qris: qris,
    operator: operator,
    tglPelimpahanAwal: tglPelimpahanAwal,
    tglPelimpahanAkhir: tglPelimpahanAkhir,
    kelurahan: kelurahan,
    kecamatan: kecamatan,
    page: page,
  );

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
  }) => _monitoring.fetchBelumBayar(
    tglCutoff: tglCutoff,
    tahunAwal: tahunAwal,
    tahunAkhir: tahunAkhir,
    nop: nop,
    namaWp: namaWp,
    kodeBayarIndividu: kodeBayarIndividu,
    bukuMin: bukuMin,
    bukuMax: bukuMax,
    kelurahan: kelurahan,
    kecamatan: kecamatan,
    page: page,
  );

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
  }) => _monitoring.fetchRealisasi(
    tglBayarAwal: tglBayarAwal,
    tglBayarAkhir: tglBayarAkhir,
    tglCutoff: tglCutoff,
    tahunAwal: tahunAwal,
    tahunAkhir: tahunAkhir,
    bukuMin: bukuMin,
    bukuMax: bukuMax,
    bank: bank,
    tglPelimpahanAwal: tglPelimpahanAwal,
    tglPelimpahanAkhir: tglPelimpahanAkhir,
    kelurahan: kelurahan,
    kecamatan: kecamatan,
    namaKelurahan: namaKelurahan,
    namaKecamatan: namaKecamatan,
  );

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
  }) => _monitoring.fetchPiutang(
    tglBayarAwal: tglBayarAwal,
    tglBayarAkhir: tglBayarAkhir,
    tglCutoff: tglCutoff,
    tahunAwal: tahunAwal,
    tahunAkhir: tahunAkhir,
    bukuMin: bukuMin,
    bukuMax: bukuMax,
    tglPelimpahanAwal: tglPelimpahanAwal,
    tglPelimpahanAkhir: tglPelimpahanAkhir,
    orderBy: orderBy,
    kelurahan: kelurahan,
    kecamatan: kecamatan,
    namaKelurahan: namaKelurahan,
    namaKecamatan: namaKecamatan,
  );

  @override
  Future<MonitoringTableResult> fetchSudahBayarKolektif({
    required String tglBayarAwal,
    required String tglBayarAkhir,
    String kodeBayarKolektif = '',
    String namaGrup = '',
    String namaKolektor = '',
    String kelurahan = '',
    String kecamatan = '',
  }) => _monitoring.fetchSudahBayarKolektif(
    tglBayarAwal: tglBayarAwal,
    tglBayarAkhir: tglBayarAkhir,
    kodeBayarKolektif: kodeBayarKolektif,
    namaGrup: namaGrup,
    namaKolektor: namaKolektor,
    kelurahan: kelurahan,
    kecamatan: kecamatan,
  );

  @override
  Future<MonitoringTableResult> fetchBelumBayarKolektif({
    required String tglCutoffBelumBayar,
    required String tglCutoffKadaluarsa,
    String kodeBayarKolektif = '',
    String namaGrup = '',
    String namaKolektor = '',
    String kelurahan = '',
    String kecamatan = '',
  }) => _monitoring.fetchBelumBayarKolektif(
    tglCutoffBelumBayar: tglCutoffBelumBayar,
    tglCutoffKadaluarsa: tglCutoffKadaluarsa,
    kodeBayarKolektif: kodeBayarKolektif,
    namaGrup: namaGrup,
    namaKolektor: namaKolektor,
    kelurahan: kelurahan,
    kecamatan: kecamatan,
  );

  @override
  Future<MonitoringTableResult> fetchRangkingRealisasi({
    String bukuFilter = '123',
    String tahun = '',
    String kelurahan = '',
    String kecamatan = '',
    String namaKecamatan = '',
  }) => _monitoring.fetchRangkingRealisasi(
    bukuFilter: bukuFilter,
    tahun: tahun,
    kelurahan: kelurahan,
    kecamatan: kecamatan,
    namaKecamatan: namaKecamatan,
  );

  @override
  Future<MonitoringWilayahOptions> fetchMonitoringWilayahOptions() =>
      _monitoring.fetchMonitoringWilayahOptions();

  @override
  Future<List<BankOption>> fetchBankOptions() => _monitoring.fetchBankOptions();

  @override
  Future<MonitoringExcelQueueResult> fetchExcelQueue({
    required String jsFunctionName,
    required int st,
  }) => _monitoring.fetchExcelQueue(jsFunctionName: jsFunctionName, st: st);

  @override
  Future<({bool success, String message})> requestExportExcel({
    required String jsFunctionName,
    required String query,
    required Map<String, String> params,
  }) => _monitoring.requestExportExcel(
    jsFunctionName: jsFunctionName,
    query: query,
    params: params,
  );

  @override
  Future<({bool success, String message})> deleteExportQueueItem({
    required String cpmId,
    bool isKolektif = false,
  }) => _monitoring.deleteExportQueueItem(cpmId: cpmId, isKolektif: isKolektif);

  @override
  Future<Uint8List> downloadMonitoringExcelFile(String fileName) =>
      _monitoring.downloadMonitoringExcelFile(fileName);

  @override
  Future<Uint8List> downloadRangkingRealisasiExcel({
    String bukuFilter = '123',
    String tahun = '',
    String namakec = '',
    String namakel = '',
    String kecamatan = '',
    String kelurahan = '',
  }) => _monitoring.downloadRangkingRealisasiExcel(
    bukuFilter: bukuFilter,
    tahun: tahun,
    namakec: namakec,
    namakel: namakel,
    kecamatan: kecamatan,
    kelurahan: kelurahan,
  );

  // --- Pembayaran Kolektif (IKolektifPortalGateway) ---

  @override
  Future<KolektifFormOptions> fetchKolektifFormOptions() =>
      _kolektif.fetchKolektifFormOptions();

  @override
  Future<KolektifActionResult> createKolektifGroup({
    required String namaGroup,
    required String keterangan,
    required String namaKolektor,
    required String noHpKolektor,
    required String kecamatanCode,
    required String kelurahanCode,
  }) => _kolektif.createKolektifGroup(
    namaGroup: namaGroup,
    keterangan: keterangan,
    namaKolektor: namaKolektor,
    noHpKolektor: noHpKolektor,
    kecamatanCode: kecamatanCode,
    kelurahanCode: kelurahanCode,
  );

  @override
  Future<KolektifActionResult> updateKolektifGroup({
    required String editGroupId,
    required String namaGroup,
    required String keterangan,
    required String namaKolektor,
    required String noHpKolektor,
    required String kecamatanCode,
    required String kelurahanCode,
  }) => _kolektif.updateKolektifGroup(
    editGroupId: editGroupId,
    namaGroup: namaGroup,
    keterangan: keterangan,
    namaKolektor: namaKolektor,
    noHpKolektor: noHpKolektor,
    kecamatanCode: kecamatanCode,
    kelurahanCode: kelurahanCode,
  );

  @override
  Future<KolektifActionResult> finalkanKolektifGroup({
    required String groupId,
  }) => _kolektif.finalkanKolektifGroup(groupId: groupId);

  @override
  Future<Uint8List> fetchSuratPengantarPdf(String groupId) =>
      _kolektif.fetchSuratPengantarPdf(groupId);

  @override
  Future<KolektifActionResult> deleteKolektifGroup({
    required String groupId,
    required String alasan,
  }) => _kolektif.deleteKolektifGroup(groupId: groupId, alasan: alasan);

  @override
  Future<KolektifMemberListResult> fetchKolektifMembers({
    required String groupId,
    required String status,
    int length = 500,
  }) => _kolektif.fetchKolektifMembers(
    groupId: groupId,
    status: status,
    length: length,
  );

  @override
  Future<KolektifActionResult> addKolektifMember({
    required String groupId,
    required String nop,
    required String tahunPajak,
    required String buku,
    required String kelurahanCode,
  }) => _kolektif.addKolektifMember(
    groupId: groupId,
    nop: nop,
    tahunPajak: tahunPajak,
    buku: buku,
    kelurahanCode: kelurahanCode,
  );

  @override
  Future<HasilImporNop> addKolektifMembersFromList({
    required String groupId,
    required List<String> nopList,
    required String tahunPajak,
    required String buku,
    required String kelurahanCode,
    void Function(int selesai, int total)? onProgress,
    bool Function()? batal,
    Duration jeda = const Duration(milliseconds: 250),
  }) => _kolektif.addKolektifMembersFromList(
    groupId: groupId,
    nopList: nopList,
    tahunPajak: tahunPajak,
    buku: buku,
    kelurahanCode: kelurahanCode,
    onProgress: onProgress,
    batal: batal,
    jeda: jeda,
  );

  @override
  Future<KolektifActionResult> deleteKolektifMembers({
    required List<KolektifMember> members,
  }) => _kolektif.deleteKolektifMembers(members: members);

  @override
  Future<KolektifListResult> fetchKolektifGroups({
    String bulan = '0',
    String status = '',
    String tahun = '',
    String tglAwal = '',
    String tglAkhir = '',
  }) => _kolektif.fetchKolektifGroups(
    bulan: bulan,
    status: status,
    tahun: tahun,
    tglAwal: tglAwal,
    tglAkhir: tglAkhir,
  );
}
