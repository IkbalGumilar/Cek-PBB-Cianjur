import 'package:material_ui/material_ui.dart';

import '../staff_portal_client.dart';
import '../ui/app_design_system.dart';
import 'monitoring_form_fields.dart';
import 'monitoring_tab_base.dart';

class _SudahBayarQuery implements IMonitoringReportQuery {
  final String tglAwal;
  final String tglAkhir;
  final String tahunAwal;
  final String tahunAkhir;
  final String bukuMin;
  final String bukuMax;
  final String bank;
  final String nop;
  final String namaWp;
  final String kodeBayarIndividu;
  final String kodeBayarKolektif;
  final String va;
  final String qris;
  final String operator;
  final String kelurahan;
  final String kecamatan;

  const _SudahBayarQuery({
    required this.tglAwal,
    required this.tglAkhir,
    required this.tahunAwal,
    required this.tahunAkhir,
    required this.bukuMin,
    required this.bukuMax,
    required this.bank,
    required this.nop,
    required this.namaWp,
    required this.kodeBayarIndividu,
    required this.kodeBayarKolektif,
    required this.va,
    required this.qris,
    required this.operator,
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
    'tahun_1': tahunAwal,
    'tahun_2': tahunAkhir,
    'nop': nop,
    'nama_wp': namaWp,
    'bank': bank,
    'merchant': '',
    'mitrabank': '',
    'st': '1',
    'tgl_pembayaran_1': tglAwal,
    'tgl_pembayaran_2': tglAkhir,
    'kec': kecamatan,
    'kel': kelurahan,
    'buku_1': bukuMin,
    'buku_2': bukuMax,
    'tgl_pelimpahan_1': '',
    'tgl_pelimpahan_2': '',
    'kode_bayar_individu': kodeBayarIndividu,
    'kode_bayar_kolektif': kodeBayarKolektif,
    'va': va,
    'qris': qris,
    'tgl_cutoff': '',
    'operator': operator,
    'LBL_KEL': 'Desa/Kelurahan',
  };
}

/// Tab "Sudah Bayar" — replika field-per-field dari tab pertama Monitoring
/// Wilayah asli.
class TabSudahBayar extends StatefulWidget {
  final StaffPortalClient client;
  const TabSudahBayar({super.key, required this.client});

  @override
  State<TabSudahBayar> createState() => _TabSudahBayarState();
}

class _TabSudahBayarState extends BaseMonitoringTabState<TabSudahBayar> {
  static const _config = MonitoringTabConfig(
    reportTitle: 'Sudah Bayar',
    excelQueueFunctionName: 'loadDataDownloadExcelSudahBayar',
    toExcelFunctionName: 'toExcelSudahBayar',
    queryName: 'Sudah_Bayar',
    st: 1,
  );

  late final TextEditingController _tglAwal;
  late final TextEditingController _tglAkhir;
  late final TextEditingController _tahunAwal;
  late final TextEditingController _tahunAkhir;
  late final TextEditingController _nop;
  late final TextEditingController _namaWp;
  late final TextEditingController _kodeBayarIndividu;
  late final TextEditingController _kodeBayarKolektif;
  late final TextEditingController _va;
  late final TextEditingController _qris;
  late final TextEditingController _operator;
  String _buku = 'semua';
  String _bank = '';

  @override
  StaffPortalClient get client => widget.client;

  @override
  MonitoringTabConfig get tabConfig => _config;

  @override
  void initControllers() {
    _tglAwal = registerController(text: todayMinus30DaysYmd());
    _tglAkhir = registerController(text: todayYmd());
    _tahunAwal = registerController(optional: true);
    _tahunAkhir = registerController(optional: true);
    _nop = registerController(optional: true);
    _namaWp = registerController(optional: true);
    _kodeBayarIndividu = registerController(optional: true);
    _kodeBayarKolektif = registerController(optional: true);
    _va = registerController(optional: true);
    _qris = registerController(optional: true);
    _operator = registerController(optional: true);
  }

  @override
  int get extraActiveOptionalCount =>
      (_buku != 'semua' ? 1 : 0) + (_bank.isNotEmpty ? 1 : 0);

  @override
  _SudahBayarQuery buildQuery() {
    final (bukuMin, bukuMax) = BukuDropdown.rangeFor(_buku);
    return _SudahBayarQuery(
      tglAwal: _tglAwal.text,
      tglAkhir: _tglAkhir.text,
      tahunAwal: _tahunAwal.text.trim(),
      tahunAkhir: _tahunAkhir.text.trim(),
      bukuMin: bukuMin,
      bukuMax: bukuMax,
      bank: _bank,
      nop: _nop.text.trim(),
      namaWp: _namaWp.text.trim(),
      kodeBayarIndividu: _kodeBayarIndividu.text.trim(),
      kodeBayarKolektif: _kodeBayarKolektif.text.trim(),
      va: _va.text.trim(),
      qris: _qris.text.trim(),
      operator: _operator.text.trim(),
      kelurahan: kelurahan,
      kecamatan: kecamatan,
    );
  }

  @override
  Future<MonitoringTableResult?> executeFetch(_SudahBayarQuery query) {
    return client.fetchSudahBayar(
      tglBayarAwal: query.tglAwal,
      tglBayarAkhir: query.tglAkhir,
      tahunAwal: query.tahunAwal,
      tahunAkhir: query.tahunAkhir,
      bukuMin: query.bukuMin,
      bukuMax: query.bukuMax,
      bank: query.bank,
      nop: query.nop,
      namaWp: query.namaWp,
      kodeBayarIndividu: query.kodeBayarIndividu,
      kodeBayarKolektif: query.kodeBayarKolektif,
      va: query.va,
      qris: query.qris,
      operator: query.operator,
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
    AppCollapsibleFilterSection(
      title: 'Filter Tambahan (Opsional)',
      subtitle: 'Tahun Pajak, Buku, Bank, NOP, Nama WP, VA, QRIS',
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
        BankDropdown(
          client: client,
          value: _bank,
          onChanged: (v) => setState(() => _bank = v),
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
          controller: _operator,
          decoration: const InputDecoration(
            labelText: 'Petugas Pembayaran',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _kodeBayarIndividu,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Kode Bayar Individu',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _kodeBayarKolektif,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Kode Bayar Kolektif',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _va,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'VA',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _qris,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'QRIS',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  ];
}
