import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../base_http_client.dart';
import '../kolektif_nop_berkas.dart';
import '../staff_portal_token_extractor.dart';
import '../user_friendly_error.dart';
import 'staff_portal_models.dart';
import 'staff_portal_parser.dart';
import 'staff_portal_session.dart';

/// Kontrak gerbang modul Pembayaran Kolektif (`m179`).
abstract interface class IKolektifPortalGateway {
  Future<KolektifFormOptions> fetchKolektifFormOptions();

  Future<KolektifActionResult> createKolektifGroup({
    required String namaGroup,
    required String keterangan,
    required String namaKolektor,
    required String noHpKolektor,
    required String kecamatanCode,
    required String kelurahanCode,
  });

  Future<KolektifActionResult> updateKolektifGroup({
    required String editGroupId,
    required String namaGroup,
    required String keterangan,
    required String namaKolektor,
    required String noHpKolektor,
    required String kecamatanCode,
    required String kelurahanCode,
  });

  Future<KolektifActionResult> finalkanKolektifGroup({
    required String groupId,
  });

  Future<Uint8List> fetchSuratPengantarPdf(String groupId);

  Future<KolektifActionResult> deleteKolektifGroup({
    required String groupId,
    required String alasan,
  });

  Future<KolektifMemberListResult> fetchKolektifMembers({
    required String groupId,
    required String status,
    int length = 500,
  });

  Future<KolektifActionResult> addKolektifMember({
    required String groupId,
    required String nop,
    required String tahunPajak,
    required String buku,
    required String kelurahanCode,
  });

  Future<HasilImporNop> addKolektifMembersFromList({
    required String groupId,
    required List<String> nopList,
    required String tahunPajak,
    required String buku,
    required String kelurahanCode,
    void Function(int selesai, int total)? onProgress,
    bool Function()? batal,
    Duration jeda = const Duration(milliseconds: 250),
  });

  Future<KolektifActionResult> deleteKolektifMembers({
    required List<KolektifMember> members,
  });

  Future<KolektifListResult> fetchKolektifGroups({
    String bulan = '0',
    String status = '',
    String tahun = '',
    String tglAwal = '',
    String tglAkhir = '',
  });
}

/// Implementasi [IKolektifPortalGateway] berbasis [StaffPortalSession].
class StaffKolektifClient implements IKolektifPortalGateway {
  static const _kolektifMemberColumns = [
    '',
    'NOP',
    'SPPT_TAHUN_PAJAK',
    'SPPT_TANGGAL_JATUH_TEMPO',
    'WP_NAMA',
    'OP_KECAMATAN',
    'OP_KELURAHAN',
    'SPPT_PBB_HARUS_DIBAYAR',
    'test',
    'test',
  ];

  static const _kolektifColumns = [
    'AKSI',
    'CPM_CG_NAME',
    'CPM_CG_COLLECTOR',
    'CPM_CG_HP_COLLECTOR',
    'JML_ANGGOTA',
    'CPM_CG_PAYMENT_CODE',
    'CPM_CG_STATUS',
    'NAMA_KECAMATAN',
    'NAMA_KELURAHAN',
    'CPM_CG_DESC',
    'CPM_CG_EXPIRED_DATE',
    'CPM_CG_EXPIRED_DATE',
  ];

  final StaffPortalSession _session;

  StaffKolektifClient(this._session);

  Future<String> _ensureKolektifPage({bool forceReload = false}) {
    return _session.ensurePage(
      StaffPortalSession.kolektifParam,
      forceReload: forceReload,
    );
  }

  Future<KolektifActionResult> _postKolektifAction(
    Map<String, dynamic> data,
  ) async {
    final response = await _session.postForm('/main.php', data: data);
    _session.invalidatePage(StaffPortalSession.kolektifParam);
    return StaffPortalParser.parseKolektifActionJson(
      response.data ?? '',
      statusCode: response.statusCode,
      location: response.headers.value('location'),
    );
  }

  Map<String, String> _buildAddMemberPayload({
    required String userId,
    required String groupId,
    required String nop,
    required String kelurahanCode,
    required String tahunPajak,
    required String buku,
    required String funcMode,
  }) => {
    'userID': userId,
    'data-group-id': groupId,
    'data-group-name': '',
    'data-nop': nop,
    'data-kelurahan': kelurahanCode,
    'data-tahun-pajak': tahunPajak,
    'data-buku': buku,
    'blok': '',
    'blok2': '',
    'funcMode': funcMode,
  };

  @override
  Future<KolektifFormOptions> fetchKolektifFormOptions() async {
    final html = await _ensureKolektifPage();
    final kecamatan = StaffPortalTokenExtractor.extractKolektifKecamatanCode(
      html,
    );
    if (kecamatan == null) {
      return const KolektifFormOptions(
        errorMessage:
            'Gagal membaca wilayah dari halaman Pembayaran Kolektif — coba buka ulang menunya.',
      );
    }

    final options = StaffPortalParser.parseKolektifKelurahanOptions(html);
    if (options.isEmpty) {
      return const KolektifFormOptions(
        errorMessage:
            'Daftar kelurahan tidak ditemukan di halaman Pembayaran Kolektif.',
      );
    }

    return KolektifFormOptions(
      kecamatanCode: kecamatan,
      kecamatanName: await _session.fetchKecamatanName(html, kecamatan),
      kelurahan: options,
      bisaTambah:
          StaffPortalTokenExtractor.extractTambahGroupFuncMode(html) != null,
      bisaHapus:
          StaffPortalTokenExtractor.extractHapusGroupFuncMode(html) != null &&
          StaffPortalTokenExtractor.extractGlobalQ(html) != null,
    );
  }

  @override
  Future<KolektifActionResult> createKolektifGroup({
    required String namaGroup,
    required String keterangan,
    required String namaKolektor,
    required String noHpKolektor,
    required String kecamatanCode,
    required String kelurahanCode,
  }) {
    return _simpanKolektifGroup(
      editGroupId: '',
      namaGroup: namaGroup,
      keterangan: keterangan,
      namaKolektor: namaKolektor,
      noHpKolektor: noHpKolektor,
      kecamatanCode: kecamatanCode,
      kelurahanCode: kelurahanCode,
    );
  }

  @override
  Future<KolektifActionResult> updateKolektifGroup({
    required String editGroupId,
    required String namaGroup,
    required String keterangan,
    required String namaKolektor,
    required String noHpKolektor,
    required String kecamatanCode,
    required String kelurahanCode,
  }) {
    if (editGroupId.trim().isEmpty) {
      return Future.value(
        const KolektifActionResult(
          success: false,
          message:
              'ID grup tidak terbaca, jadi tidak ada yang diubah. '
              '(Melanjutkan tanpa ID justru akan membuat grup baru.)',
        ),
      );
    }
    return _simpanKolektifGroup(
      editGroupId: editGroupId.trim(),
      namaGroup: namaGroup,
      keterangan: keterangan,
      namaKolektor: namaKolektor,
      noHpKolektor: noHpKolektor,
      kecamatanCode: kecamatanCode,
      kelurahanCode: kelurahanCode,
    );
  }

  @override
  Future<KolektifActionResult> finalkanKolektifGroup({
    required String groupId,
  }) async {
    if (groupId.trim().isEmpty) {
      return const KolektifActionResult(
        success: false,
        message:
            'ID grup tidak terbaca dari daftar, jadi grup tidak difinalkan.',
      );
    }

    final html = await _ensureKolektifPage(forceReload: true);
    final userId = StaffPortalTokenExtractor.extractKolektifUserId(html);
    final funcMode = StaffPortalTokenExtractor.extractFinalkanFuncMode(html);
    if (userId == null || funcMode == null) {
      return const KolektifActionResult(
        success: false,
        message:
            'Token Finalkan tidak terbaca, jadi grup TIDAK difinalkan. '
            'Sesi mungkin sudah berakhir — masuk ulang lalu coba lagi.',
      );
    }

    return _postKolektifAction({
      'id': groupId.trim(),
      'userID': userId,
      'funcMode': funcMode,
    });
  }

  Future<KolektifActionResult> _simpanKolektifGroup({
    required String editGroupId,
    required String namaGroup,
    required String keterangan,
    required String namaKolektor,
    required String noHpKolektor,
    required String kecamatanCode,
    required String kelurahanCode,
  }) async {
    final html = await _ensureKolektifPage(forceReload: true);
    final funcMode = StaffPortalTokenExtractor.extractTambahGroupFuncMode(html);
    final userId = StaffPortalTokenExtractor.extractKolektifUserId(html);
    if (funcMode == null || userId == null) {
      return KolektifActionResult(
        success: false,
        message:
            'Token halaman Pembayaran Kolektif tidak terbaca, jadi grup TIDAK '
            '${editGroupId.isEmpty ? 'dibuat' : 'diubah'}. '
            'Sesi mungkin sudah berakhir — masuk ulang lalu coba lagi.',
      );
    }

    return _postKolektifAction({
      'userID': userId,
      'data-edit-group-id': editGroupId,
      'data-id-group': '',
      'data-nama': namaGroup,
      'data-keterangan': keterangan,
      'data-nama-kolektor': namaKolektor,
      'data-no-kolektor': noHpKolektor,
      'data-kecamatan-group': kecamatanCode,
      'data-kelurahan-group': kelurahanCode,
      'funcMode': funcMode,
    });
  }

  @override
  Future<Uint8List> fetchSuratPengantarPdf(String groupId) async {
    final bytes = await _session.getBytes(
      '/view/PBB/pembayaran_va/setPDFGroupInfo.php',
      queryParameters: {'id': groupId},
    );
    if (bytes.length < 5 || String.fromCharCodes(bytes.take(4)) != '%PDF') {
      throw StateError(
        'Server tidak mengirim berkas PDF. Sesi mungkin sudah berakhir — buka ulang menu Monitoring lalu coba lagi.',
      );
    }
    return bytes;
  }

  @override
  Future<KolektifActionResult> deleteKolektifGroup({
    required String groupId,
    required String alasan,
  }) async {
    if (groupId.trim().isEmpty) {
      return const KolektifActionResult(
        success: false,
        message:
            'ID grup tidak terbaca dari daftar, jadi tidak ada yang dihapus.',
      );
    }
    if (alasan.trim().isEmpty) {
      return const KolektifActionResult(
        success: false,
        message: 'Alasan penghapusan wajib diisi.',
      );
    }

    final html = await _ensureKolektifPage(forceReload: true);
    final q = StaffPortalTokenExtractor.extractGlobalQ(html);
    final funcMode = StaffPortalTokenExtractor.extractHapusGroupFuncMode(html);
    if (q == null || funcMode == null) {
      return const KolektifActionResult(
        success: false,
        message:
            'Token halaman Pembayaran Kolektif tidak terbaca, jadi grup TIDAK dihapus. '
            'Sesi mungkin sudah berakhir — masuk ulang lalu coba lagi.',
      );
    }

    return _postKolektifAction({
      'q': q,
      'id': groupId,
      'alasan': alasan,
      'funcMode': funcMode,
    });
  }

  @override
  Future<KolektifMemberListResult> fetchKolektifMembers({
    required String groupId,
    required String status,
    int length = 500,
  }) async {
    final html = await _ensureKolektifPage();
    final funcMode = StaffPortalTokenExtractor.extractListAnggotaFuncMode(html);
    if (funcMode == null) {
      return const KolektifMemberListResult(
        errorMessage:
            'Sesi halaman daftar anggota tidak dapat dibaca — coba buka ulang menu Pembayaran Kolektif.',
      );
    }

    final queryParameters = StaffPortalSession.buildDataTablesQuery(
      baseParams: {
        'status': status,
        'group_id': groupId,
        'funcMode': funcMode,
      },
      columns: _kolektifMemberColumns,
      length: length,
      orderColumn: 1,
      orderDir: 'asc',
    );

    try {
      final response = await _session.getPlain(
        '/main.php',
        queryParameters: queryParameters,
      );
      return StaffPortalParser.parseKolektifMemberJson(
        response.data ?? '',
        statusCode: response.statusCode,
        location: response.headers.value('location'),
      );
    } on DioException catch (e) {
      return KolektifMemberListResult(
        errorMessage: BaseHttpClient.describeNetworkError(
          e,
          serviceName: 'Portal Petugas',
        ),
      );
    } catch (e) {
      return KolektifMemberListResult(
        errorMessage: friendlyErrorMessage(
          e,
          fallback: 'Gagal memuat daftar anggota grup.',
        ),
      );
    }
  }

  @override
  Future<KolektifActionResult> addKolektifMember({
    required String groupId,
    required String nop,
    required String tahunPajak,
    required String buku,
    required String kelurahanCode,
  }) async {
    if (nop.trim().isEmpty) {
      return const KolektifActionResult(
        success: false,
        message:
            'NOP wajib diisi. Menambahkan seluruh NOP sekelurahan sekaligus tidak disediakan di aplikasi ini.',
      );
    }

    final html = await _ensureKolektifPage(forceReload: true);
    final funcMode = StaffPortalTokenExtractor.extractCariNopFuncMode(html);
    final userId = StaffPortalTokenExtractor.extractKolektifUserId(html);
    if (funcMode == null || userId == null) {
      return const KolektifActionResult(
        success: false,
        message:
            'Sesi halaman Pembayaran Kolektif tidak terbaca, jadi tidak ada NOP yang ditambahkan. '
            'Silakan masuk ulang lalu coba lagi.',
      );
    }

    return _postKolektifAction(
      _buildAddMemberPayload(
        userId: userId,
        groupId: groupId,
        nop: nop.trim(),
        kelurahanCode: kelurahanCode,
        tahunPajak: tahunPajak,
        buku: buku,
        funcMode: funcMode,
      ),
    );
  }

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
  }) async {
    if (nopList.isEmpty) {
      return const HasilImporNop(
        errorFatal: 'Tidak ada NOP yang bisa dikirim.',
      );
    }

    final html = await _ensureKolektifPage(forceReload: true);
    final funcMode = StaffPortalTokenExtractor.extractCariNopFuncMode(html);
    final userId = StaffPortalTokenExtractor.extractKolektifUserId(html);
    if (funcMode == null || userId == null) {
      return const HasilImporNop(
        errorFatal:
            'Sesi halaman Pembayaran Kolektif tidak terbaca, jadi tidak ada NOP yang dikirim. '
            'Silakan masuk ulang lalu coba lagi.',
      );
    }

    final item = <ItemImporNop>[];
    var gagalBeruntun = 0;
    String? errorFatal;

    for (var i = 0; i < nopList.length; i++) {
      if (batal?.call() == true) {
        return HasilImporNop(item: item, dibatalkan: true);
      }
      final nop = nopList[i];

      KolektifActionResult hasil;
      try {
        final response = await _session.postForm(
          '/main.php',
          data: _buildAddMemberPayload(
            userId: userId,
            groupId: groupId,
            nop: nop,
            kelurahanCode: kelurahanCode,
            tahunPajak: tahunPajak,
            buku: buku,
            funcMode: funcMode,
          ),
        );
        hasil = StaffPortalParser.parseKolektifActionJson(
          response.data ?? '',
          statusCode: response.statusCode,
          location: response.headers.value('location'),
        );
      } on DioException {
        gagalBeruntun++;
        item.add(
          ItemImporNop(
            nop: nop,
            status: StatusImporNop.perluDiperiksa,
            pesan:
                'Koneksi terputus sebelum jawaban server sampai, jadi belum pasti masuk atau tidak.',
          ),
        );
        if (gagalBeruntun >= 3) {
          errorFatal =
              'Koneksi gagal tiga kali berturut-turut, jadi sisa NOP tidak dikirim. '
              'Periksa daftar anggota lalu ulangi untuk NOP yang belum masuk.';
          break;
        }
        onProgress?.call(i + 1, nopList.length);
        await Future<void>.delayed(jeda);
        continue;
      }

      if (!hasil.responsDikenali) {
        errorFatal =
            'Server berhenti menjawab dalam format yang dikenali di NOP ke-${i + 1} — '
            'biasanya berarti sesi login sudah berakhir. Sisa NOP tidak dikirim. '
            'Masuk ulang, periksa daftar anggota, lalu ulangi untuk yang belum masuk.';
        break;
      }

      gagalBeruntun = 0;
      item.add(
        ItemImporNop(
          nop: nop,
          status: klasifikasiHasilTambahNop(
            success: hasil.success,
            pesan: hasil.message,
          ),
          pesan: hasil.message,
        ),
      );
      onProgress?.call(i + 1, nopList.length);
      if (i < nopList.length - 1) await Future<void>.delayed(jeda);
    }

    _session.invalidatePage(StaffPortalSession.kolektifParam);
    return HasilImporNop(item: item, errorFatal: errorFatal);
  }

  @override
  Future<KolektifActionResult> deleteKolektifMembers({
    required List<KolektifMember> members,
  }) async {
    if (members.isEmpty) {
      return const KolektifActionResult(
        success: false,
        message: 'Silakan pilih data terlebih dahulu.',
      );
    }

    final html = await _ensureKolektifPage(forceReload: true);
    final funcMode = StaffPortalTokenExtractor.extractHapusAnggotaFuncMode(
      html,
    );
    if (funcMode == null) {
      return const KolektifActionResult(
        success: false,
        message:
            'Sesi halaman Pembayaran Kolektif tidak terbaca, jadi tidak ada anggota yang dihapus. '
            'Silakan masuk ulang lalu coba lagi.',
      );
    }

    return _postKolektifAction({
      'data': [
        for (final m in members) {'nop': m.nop, 'tahun': m.tahunPajak},
      ],
      'funcMode': funcMode,
    });
  }

  @override
  Future<KolektifListResult> fetchKolektifGroups({
    String bulan = '0',
    String status = '',
    String tahun = '',
    String tglAwal = '',
    String tglAkhir = '',
  }) async {
    final html = await _ensureKolektifPage();
    final funcMode = StaffPortalTokenExtractor.extractFuncMode(
      html,
      'reloadDataGroup',
      window: 800,
    );
    final userId = StaffPortalTokenExtractor.extractKolektifUserId(html);
    if (funcMode == null || userId == null) {
      return const KolektifListResult(
        errorMessage:
            'Sesi halaman Pembayaran Kolektif tidak dapat dibaca — coba buka ulang menunya.',
      );
    }

    final queryParameters = StaffPortalSession.buildDataTablesQuery(
      baseParams: {
        'userID': userId,
        'bulan': bulan,
        'status': status,
        'kec': '',
        'kel': '',
        'tahun': tahun,
        'tgl1': tglAwal,
        'tgl2': tglAkhir,
        'funcMode': funcMode,
      },
      columns: _kolektifColumns,
      length: 50,
      orderColumn: 11,
      orderDir: 'desc',
    );

    try {
      final response = await _session.getPlain(
        '/main.php',
        queryParameters: queryParameters,
      );
      return StaffPortalParser.parseKolektifGroupsJson(
        response.data ?? '',
        statusCode: response.statusCode,
        location: response.headers.value('location'),
      );
    } on DioException catch (e) {
      return KolektifListResult(
        errorMessage: BaseHttpClient.describeNetworkError(
          e,
          serviceName: 'Portal Petugas',
        ),
      );
    } catch (e) {
      return KolektifListResult(
        errorMessage: friendlyErrorMessage(
          e,
          fallback: 'Gagal memuat daftar grup kolektif.',
        ),
      );
    }
  }
}
