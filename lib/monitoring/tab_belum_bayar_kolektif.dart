import 'package:material_ui/material_ui.dart';

import '../staff_portal_client.dart';
import 'monitoring_form_fields.dart';
import 'monitoring_tab_base.dart';

class _BelumBayarKolektifQuery implements IMonitoringReportQuery {
  final String tglCutoffBelumBayar;
  final String tglCutoffKadaluarsa;
  final String kodeBayarKolektif;
  final String namaGrup;
  final String namaKolektor;
  final String kelurahan;
  final String kecamatan;

  const _BelumBayarKolektifQuery({
    required this.tglCutoffBelumBayar,
    required this.tglCutoffKadaluarsa,
    required this.kodeBayarKolektif,
    required this.namaGrup,
    required this.namaKolektor,
    required this.kelurahan,
    required this.kecamatan,
  });

  @override
  String? validate() {
    if (tglCutoffBelumBayar.isEmpty) {
      return 'Tanggal batas belum bayar wajib diisi.';
    }
    if (tglCutoffKadaluarsa.isEmpty) {
      return 'Tanggal batas kedaluwarsa wajib diisi.';
    }
    return null;
  }

  @override
  Map<String, String> toExportParams() => {
    'tgl_pembayaran_1': '',
    'tgl_pembayaran_2': '',
    'nama_grup': namaGrup,
    'nama_kolektor': namaKolektor,
    'kode_bayar_kolektif': kodeBayarKolektif,
    'tgl_cutoff_belum_bayar': tglCutoffBelumBayar,
    'tgl_cutoff_kadaluarsa': tglCutoffKadaluarsa,
    'st': '2',
    'kc': kecamatan,
    'kl': kelurahan,
    'exp': '',
    'LBL_KEL': 'Desa/Kelurahan',
  };
}

/// Tab "Belum Bayar Kolektif" — replika field-per-field dari tab keenam
/// Monitoring Wilayah asli.
class TabBelumBayarKolektif extends StatefulWidget {
  final StaffPortalClient client;
  const TabBelumBayarKolektif({super.key, required this.client});

  @override
  State<TabBelumBayarKolektif> createState() => _TabBelumBayarKolektifState();
}

class _TabBelumBayarKolektifState
    extends BaseMonitoringTabState<TabBelumBayarKolektif> {
  static const _config = MonitoringTabConfig(
    reportTitle: 'Belum Bayar Kolektif',
    excelQueueFunctionName: 'loadDataDownloadExcelBelumBayarKolektif',
    toExcelFunctionName: 'toExcelBelumBayarKolektif',
    queryName: 'Belum_Bayar_Kolektif',
    st: 2,
    isKolektif: true,
  );

  late final TextEditingController _tglCutoffBelumBayar;
  late final TextEditingController _tglCutoffKadaluarsa;
  late final TextEditingController _kodeBayarKolektif;
  late final TextEditingController _namaGrup;
  late final TextEditingController _namaKolektor;

  @override
  StaffPortalClient get client => widget.client;

  @override
  MonitoringTabConfig get tabConfig => _config;

  @override
  void initControllers() {
    _tglCutoffBelumBayar = registerController(text: todayYmd());
    _tglCutoffKadaluarsa = registerController(text: todayYmd());
    _kodeBayarKolektif = registerController(optional: true);
    _namaGrup = registerController(optional: true);
    _namaKolektor = registerController(optional: true);
  }

  @override
  _BelumBayarKolektifQuery buildQuery() => _BelumBayarKolektifQuery(
    tglCutoffBelumBayar: _tglCutoffBelumBayar.text,
    tglCutoffKadaluarsa: _tglCutoffKadaluarsa.text,
    kodeBayarKolektif: _kodeBayarKolektif.text.trim(),
    namaGrup: _namaGrup.text.trim(),
    namaKolektor: _namaKolektor.text.trim(),
    kelurahan: kelurahan,
    kecamatan: kecamatan,
  );

  @override
  Future<MonitoringTableResult?> executeFetch(_BelumBayarKolektifQuery query) {
    return client.fetchBelumBayarKolektif(
      tglCutoffBelumBayar: query.tglCutoffBelumBayar,
      tglCutoffKadaluarsa: query.tglCutoffKadaluarsa,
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
      sectionTitle: 'Tanggal Batas',
      startController: _tglCutoffBelumBayar,
      endController: _tglCutoffKadaluarsa,
      startLabel: 'Belum Bayar',
      endLabel: 'Kedaluwarsa',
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
