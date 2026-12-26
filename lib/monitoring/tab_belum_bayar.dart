import 'package:material_ui/material_ui.dart';

import '../staff_portal_client.dart';
import '../ui/app_design_system.dart';
import 'monitoring_form_fields.dart';
import 'monitoring_tab_base.dart';

class _BelumBayarQuery implements IMonitoringReportQuery {
  final String tglCutoff;
  final String tahunAwal;
  final String tahunAkhir;
  final String nop;
  final String namaWp;
  final String kodeBayarIndividu;
  final String bukuMin;
  final String bukuMax;
  final String kelurahan;
  final String kecamatan;

  const _BelumBayarQuery({
    required this.tglCutoff,
    required this.tahunAwal,
    required this.tahunAkhir,
    required this.nop,
    required this.namaWp,
    required this.kodeBayarIndividu,
    required this.bukuMin,
    required this.bukuMax,
    required this.kelurahan,
    required this.kecamatan,
  });

  @override
  String? validate() {
    if (tglCutoff.isEmpty) {
      return 'Tanggal Cutoff Belum Bayar wajib diisi.';
    }
    return null;
  }

  @override
  Map<String, String> toExportParams() => {
    'tahun_1': tahunAwal,
    'tahun_2': tahunAkhir,
    'nop': nop,
    'nama_wp': namaWp,
    'bank': '',
    'merchant': '',
    'mitrabank': '',
    'st': '2',
    'tgl_pembayaran_1': '',
    'tgl_pembayaran_2': '',
    'kec': kecamatan,
    'kel': kelurahan,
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
  };
}

/// Tab "Belum Bayar" — replika field-per-field dari tab kedua Monitoring
/// Wilayah asli.
class TabBelumBayar extends StatefulWidget {
  final StaffPortalClient client;
  const TabBelumBayar({super.key, required this.client});

  @override
  State<TabBelumBayar> createState() => _TabBelumBayarState();
}

class _TabBelumBayarState extends BaseMonitoringTabState<TabBelumBayar> {
  static const _config = MonitoringTabConfig(
    reportTitle: 'Belum Bayar',
    excelQueueFunctionName: 'loadDataDownloadExcelBelumBayar',
    toExcelFunctionName: 'toExcelBelumBayar',
    queryName: 'Belum_Bayar',
    st: 2,
  );

  late final TextEditingController _tglCutoff;
  late final TextEditingController _tahunAwal;
  late final TextEditingController _tahunAkhir;
  late final TextEditingController _nop;
  late final TextEditingController _namaWp;
  late final TextEditingController _kodeBayarIndividu;
  String _buku = 'semua';

  @override
  StaffPortalClient get client => widget.client;

  @override
  MonitoringTabConfig get tabConfig => _config;

  @override
  void initControllers() {
    _tglCutoff = registerController(text: todayYmd());
    _tahunAwal = registerController(optional: true);
    _tahunAkhir = registerController(optional: true);
    _nop = registerController(optional: true);
    _namaWp = registerController(optional: true);
    _kodeBayarIndividu = registerController(optional: true);
  }

  @override
  int get extraActiveOptionalCount => _buku != 'semua' ? 1 : 0;

  @override
  _BelumBayarQuery buildQuery() {
    final (bukuMin, bukuMax) = BukuDropdown.rangeFor(_buku);
    return _BelumBayarQuery(
      tglCutoff: _tglCutoff.text,
      tahunAwal: _tahunAwal.text.trim(),
      tahunAkhir: _tahunAkhir.text.trim(),
      nop: _nop.text.trim(),
      namaWp: _namaWp.text.trim(),
      kodeBayarIndividu: _kodeBayarIndividu.text.trim(),
      bukuMin: bukuMin,
      bukuMax: bukuMax,
      kelurahan: kelurahan,
      kecamatan: kecamatan,
    );
  }

  @override
  Future<MonitoringTableResult?> executeFetch(_BelumBayarQuery query) {
    return client.fetchBelumBayar(
      tglCutoff: query.tglCutoff,
      tahunAwal: query.tahunAwal,
      tahunAkhir: query.tahunAkhir,
      nop: query.nop,
      namaWp: query.namaWp,
      kodeBayarIndividu: query.kodeBayarIndividu,
      bukuMin: query.bukuMin,
      bukuMax: query.bukuMax,
      kelurahan: query.kelurahan,
      kecamatan: query.kecamatan,
    );
  }

  @override
  List<Widget> buildFormFields(BuildContext context, bool loading) => [
    const MonitoringSectionTitle('Tanggal Cutoff Belum Bayar'),
    MonitoringDateField(
      label: 'Tanggal Cutoff',
      controller: _tglCutoff,
      required: true,
    ),
    const SizedBox(height: 12),
    AppCollapsibleFilterSection(
      title: 'Filter Tambahan (Opsional)',
      subtitle: 'Tahun Pajak, Buku, NOP, Nama WP, Kode Bayar',
      activeFilterCount: activeOptionalCount,
      children: [
        MonitoringYearRangeRow(
          startController: _tahunAwal,
          endController: _tahunAkhir,
        ),
        const MonitoringSectionTitle('Filter lainnya (opsional)'),
        BukuDropdown(
          value: _buku,
          onChanged: (v) => setState(() => _buku = v),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _nop,
          decoration: const InputDecoration(
            labelText: 'NOP',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _namaWp,
          decoration: const InputDecoration(
            labelText: 'Nama WP',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _kodeBayarIndividu,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Kode Bayar',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    ),
  ];
}
