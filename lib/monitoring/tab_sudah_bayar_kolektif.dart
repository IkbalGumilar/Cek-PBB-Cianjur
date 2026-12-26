import 'package:material_ui/material_ui.dart';

import '../staff_portal_client.dart';
import 'monitoring_form_fields.dart';
import 'monitoring_tab_base.dart';

class _SudahBayarKolektifQuery implements IMonitoringReportQuery {
  final String tglAwal;
  final String tglAkhir;
  final String kodeBayarKolektif;
  final String namaGrup;
  final String namaKolektor;
  final String kelurahan;
  final String kecamatan;

  const _SudahBayarKolektifQuery({
    required this.tglAwal,
    required this.tglAkhir,
    required this.kodeBayarKolektif,
    required this.namaGrup,
    required this.namaKolektor,
    required this.kelurahan,
    required this.kecamatan,
  });

  @override
  String? validate() {
    if (tglAwal.isEmpty || tglAkhir.isEmpty) {
      return 'Tanggal Pembayaran wajib diisi.';
    }
    return null;
  }

  @override
  Map<String, String> toExportParams() => {
    'tgl_pembayaran_1': tglAwal,
    'tgl_pembayaran_2': tglAkhir,
    'nama_grup': namaGrup,
    'nama_kolektor': namaKolektor,
    'kc': kecamatan,
    'kl': kelurahan,
    'kode_bayar_kolektif': kodeBayarKolektif,
    'tgl_cutoff_belum_bayar': '',
    'tgl_cutoff_kadaluarsa': '',
    'st': '1',
    'exp': '',
    'LBL_KEL': 'Desa/Kelurahan',
    'ADMIN_SW_DBNAME': 'SW_PBB',
  };
}

/// Tab "Sudah Bayar Kolektif" — replika field-per-field dari tab kelima
/// Monitoring Wilayah asli.
class TabSudahBayarKolektif extends StatefulWidget {
  final StaffPortalClient client;
  const TabSudahBayarKolektif({super.key, required this.client});

  @override
  State<TabSudahBayarKolektif> createState() => _TabSudahBayarKolektifState();
}

class _TabSudahBayarKolektifState
    extends BaseMonitoringTabState<TabSudahBayarKolektif> {
  static const _config = MonitoringTabConfig(
    reportTitle: 'Sudah Bayar Kolektif',
    excelQueueFunctionName: 'loadDataDownloadExcelSudahBayarKolektif',
    toExcelFunctionName: 'toExcelSudahBayarKolektif',
    queryName: 'Sudah_Bayar_Kolektif',
    st: 1,
    isKolektif: true,
  );

  late final TextEditingController _tglAwal;
  late final TextEditingController _tglAkhir;
  late final TextEditingController _kodeBayarKolektif;
  late final TextEditingController _namaGrup;
  late final TextEditingController _namaKolektor;

  @override
  StaffPortalClient get client => widget.client;

  @override
  MonitoringTabConfig get tabConfig => _config;

  @override
  void initControllers() {
    _tglAwal = registerController(text: todayYmd());
    _tglAkhir = registerController(text: todayYmd());
    _kodeBayarKolektif = registerController(optional: true);
    _namaGrup = registerController(optional: true);
    _namaKolektor = registerController(optional: true);
  }

  @override
  _SudahBayarKolektifQuery buildQuery() => _SudahBayarKolektifQuery(
    tglAwal: _tglAwal.text,
    tglAkhir: _tglAkhir.text,
    kodeBayarKolektif: _kodeBayarKolektif.text.trim(),
    namaGrup: _namaGrup.text.trim(),
    namaKolektor: _namaKolektor.text.trim(),
    kelurahan: kelurahan,
    kecamatan: kecamatan,
  );

  @override
  Future<MonitoringTableResult?> executeFetch(_SudahBayarKolektifQuery query) {
    return client.fetchSudahBayarKolektif(
      tglBayarAwal: query.tglAwal,
      tglBayarAkhir: query.tglAkhir,
      kodeBayarKolektif: query.kodeBayarKolektif,
      namaGrup: query.namaGrup,
      namaKolektor: query.namaKolektor,
      kelurahan: query.kelurahan,
      kecamatan: query.kecamatan,
    );
  }

  @override
  List<Widget> buildFormFields(BuildContext context, bool loading) => [
    MonitoringDateRangeRow(
      sectionTitle: 'Tanggal Pembayaran',
      startController: _tglAwal,
      endController: _tglAkhir,
      required: true,
    ),
    const SizedBox(height: 12),
    KolektifOptionalFilterFields(
      kodeBayarKolektifController: _kodeBayarKolektif,
      namaGrupController: _namaGrup,
      namaKolektorController: _namaKolektor,
      activeFilterCount: activeOptionalCount,
    ),
  ];
}
