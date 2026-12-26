import 'package:material_ui/material_ui.dart';

import '../staff_portal_client.dart';
import '../ui/app_design_system.dart';
import 'monitoring_form_fields.dart';
import 'monitoring_tab_base.dart';

class _PiutangQuery implements IMonitoringReportQuery {
  final String tglAwal;
  final String tglAkhir;
  final String tglCutoff;
  final String tahunAwal;
  final String tahunAkhir;
  final String bukuMin;
  final String bukuMax;
  final String tglPelimpahanAwal;
  final String tglPelimpahanAkhir;
  final String kelurahan;
  final String kecamatan;
  final String namaKelurahan;
  final String namaKecamatan;

  const _PiutangQuery({
    required this.tglAwal,
    required this.tglAkhir,
    required this.tglCutoff,
    required this.tahunAwal,
    required this.tahunAkhir,
    required this.bukuMin,
    required this.bukuMax,
    required this.tglPelimpahanAwal,
    required this.tglPelimpahanAkhir,
    required this.kelurahan,
    required this.kecamatan,
    required this.namaKelurahan,
    required this.namaKecamatan,
  });

  @override
  String? validate() {
    if (tglAwal.isEmpty || tglAkhir.isEmpty) {
      return 'Tanggal Pembayaran wajib diisi.';
    }
    if (tglCutoff.isEmpty) {
      return 'Tanggal Cutoff Belum Bayar wajib diisi.';
    }
    if (bukuMin.isEmpty || bukuMax.isEmpty) {
      return 'Buku wajib dipilih.';
    }
    return null;
  }

  @override
  Map<String, String> toExportParams() => {
    'tahunawal': tahunAwal,
    'tahunakhir': tahunAkhir,
    'st': '1',
    'kecamatan': kecamatan,
    'namakec': namaKecamatan,
    'kelurahan': kelurahan,
    'namakel': namaKelurahan,
    'tglawal': tglAwal,
    'tglakhir': tglAkhir,
    'tglpelimpahanawal': tglPelimpahanAwal,
    'tglpelimpahanakhir': tglPelimpahanAkhir,
    'tglcutoff': tglCutoff,
    'bukumin': bukuMin,
    'bukumax': bukuMax,
    'orderby': 'tahun',
    'exp': '',
    'LBL_KEL': 'Desa/Kelurahan',
  };
}

/// Tab "Piutang" — replika field-per-field dari tab keempat Monitoring
/// Wilayah asli.
class TabPiutang extends StatefulWidget {
  final StaffPortalClient client;
  const TabPiutang({super.key, required this.client});

  @override
  State<TabPiutang> createState() => _TabPiutangState();
}

class _TabPiutangState extends BaseMonitoringTabState<TabPiutang> {
  static const _config = MonitoringTabConfig(
    reportTitle: 'Piutang',
    excelQueueFunctionName: 'loadDataDownloadExcelPiutang',
    toExcelFunctionName: 'toExcelPiutang',
    queryName: 'Piutang',
    st: 1,
  );

  late final TextEditingController _tglAwal;
  late final TextEditingController _tglAkhir;
  late final TextEditingController _tglCutoff;
  late final TextEditingController _tahunAwal;
  late final TextEditingController _tahunAkhir;
  late final TextEditingController _tglPelimpahanAwal;
  late final TextEditingController _tglPelimpahanAkhir;
  String _buku = 'semua';

  @override
  StaffPortalClient get client => widget.client;

  @override
  MonitoringTabConfig get tabConfig => _config;

  @override
  void initControllers() {
    _tglAwal = registerController(text: todayYmd());
    _tglAkhir = registerController(text: todayYmd());
    _tglCutoff = registerController(text: todayYmd());
    _tahunAwal = registerController(optional: true);
    _tahunAkhir = registerController(optional: true);
    _tglPelimpahanAwal = registerController(optional: true);
    _tglPelimpahanAkhir = registerController(optional: true);
  }

  @override
  _PiutangQuery buildQuery() {
    final (bukuMin, bukuMax) = BukuDropdown.rangeFor(_buku);
    return _PiutangQuery(
      tglAwal: _tglAwal.text,
      tglAkhir: _tglAkhir.text,
      tglCutoff: _tglCutoff.text,
      tahunAwal: _tahunAwal.text.trim(),
      tahunAkhir: _tahunAkhir.text.trim(),
      bukuMin: bukuMin,
      bukuMax: bukuMax,
      tglPelimpahanAwal: _tglPelimpahanAwal.text,
      tglPelimpahanAkhir: _tglPelimpahanAkhir.text,
      kelurahan: kelurahan,
      kecamatan: kecamatan,
      namaKelurahan: namaKelurahan,
      namaKecamatan: namaKecamatan,
    );
  }

  @override
  Future<MonitoringTableResult?> executeFetch(_PiutangQuery query) {
    return client.fetchPiutang(
      tglBayarAwal: query.tglAwal,
      tglBayarAkhir: query.tglAkhir,
      tglCutoff: query.tglCutoff,
      tahunAwal: query.tahunAwal,
      tahunAkhir: query.tahunAkhir,
      bukuMin: query.bukuMin,
      bukuMax: query.bukuMax,
      tglPelimpahanAwal: query.tglPelimpahanAwal,
      tglPelimpahanAkhir: query.tglPelimpahanAkhir,
      kelurahan: query.kelurahan,
      kecamatan: query.kecamatan,
      namaKelurahan: query.namaKelurahan,
      namaKecamatan: query.namaKecamatan,
    );
  }

  @override
  List<Widget> buildFormFields(BuildContext context, bool loading) => [
    const MonitoringSectionTitle('Buku'),
    BukuDropdown(value: _buku, onChanged: (v) => setState(() => _buku = v)),
    MonitoringDateRangeRow(
      sectionTitle: 'Tanggal Pembayaran',
      startController: _tglAwal,
      endController: _tglAkhir,
      required: true,
    ),
    const MonitoringSectionTitle('Tanggal Cutoff Belum Bayar'),
    MonitoringDateField(
      label: 'Tanggal Cutoff',
      controller: _tglCutoff,
      required: true,
    ),
    const SizedBox(height: 12),
    AppCollapsibleFilterSection(
      title: 'Filter Tambahan (Opsional)',
      subtitle: 'Tahun Pajak, Tanggal Pelimpahan',
      activeFilterCount: activeOptionalCount,
      children: [
        MonitoringYearRangeRow(
          startController: _tahunAwal,
          endController: _tahunAkhir,
        ),
        MonitoringDateRangeRow(
          sectionTitle: 'Tanggal Pelimpahan (opsional)',
          startController: _tglPelimpahanAwal,
          endController: _tglPelimpahanAkhir,
        ),
      ],
    ),
  ];
}
