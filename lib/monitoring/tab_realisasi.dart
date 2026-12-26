import 'package:material_ui/material_ui.dart';

import '../staff_portal_client.dart';
import '../ui/app_design_system.dart';
import 'monitoring_form_fields.dart';
import 'monitoring_tab_base.dart';

class _RealisasiQuery implements IMonitoringReportQuery {
  final String tglAwal;
  final String tglAkhir;
  final String tglCutoff;
  final String tahunAwal;
  final String tahunAkhir;
  final String bukuMin;
  final String bukuMax;
  final String bank;
  final String tglPelimpahanAwal;
  final String tglPelimpahanAkhir;
  final String kelurahan;
  final String kecamatan;
  final String namaKelurahan;
  final String namaKecamatan;

  const _RealisasiQuery({
    required this.tglAwal,
    required this.tglAkhir,
    required this.tglCutoff,
    required this.tahunAwal,
    required this.tahunAkhir,
    required this.bukuMin,
    required this.bukuMax,
    required this.bank,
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
    return null;
  }

  @override
  Map<String, String> toExportParams() => {
    'bk_min': bukuMin,
    'bk_max': bukuMax,
    'th': tahunAwal,
    'th2': tahunAkhir,
    'st': '1',
    'kc': kecamatan,
    'n': namaKecamatan,
    'kl': kelurahan,
    'nl': namaKelurahan,
    'eperiode': tglAwal,
    'eperiode2': tglAkhir,
    'tgl_pelimpahan': tglPelimpahanAwal,
    'tgl_pelimpahan_2': tglPelimpahanAkhir,
    'tgl_cutoff': tglCutoff,
    'bank': bank,
    'merchant': '',
    'mitrabank': '',
    'target_ketetapan': 'semua',
    'exp': '',
    'LBL_KEL': 'Desa/Kelurahan',
  };
}

/// Tab "Realisasi" — replika field-per-field dari tab ketiga Monitoring
/// Wilayah asli.
class TabRealisasi extends StatefulWidget {
  final StaffPortalClient client;
  const TabRealisasi({super.key, required this.client});

  @override
  State<TabRealisasi> createState() => _TabRealisasiState();
}

class _TabRealisasiState extends BaseMonitoringTabState<TabRealisasi> {
  static const _config = MonitoringTabConfig(
    reportTitle: 'Realisasi',
    excelQueueFunctionName: 'loadDataDownloadExcelRealisasi',
    toExcelFunctionName: 'toExcelRealisasi1',
    queryName: 'Realisasi',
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
  String _bank = '';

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
  int get extraActiveOptionalCount =>
      (_buku != 'semua' ? 1 : 0) + (_bank.isNotEmpty ? 1 : 0);

  @override
  _RealisasiQuery buildQuery() {
    final (bukuMin, bukuMax) = BukuDropdown.rangeFor(_buku);
    return _RealisasiQuery(
      tglAwal: _tglAwal.text,
      tglAkhir: _tglAkhir.text,
      tglCutoff: _tglCutoff.text,
      tahunAwal: _tahunAwal.text.trim(),
      tahunAkhir: _tahunAkhir.text.trim(),
      bukuMin: bukuMin,
      bukuMax: bukuMax,
      bank: _bank,
      tglPelimpahanAwal: _tglPelimpahanAwal.text,
      tglPelimpahanAkhir: _tglPelimpahanAkhir.text,
      kelurahan: kelurahan,
      kecamatan: kecamatan,
      namaKelurahan: namaKelurahan,
      namaKecamatan: namaKecamatan,
    );
  }

  @override
  Future<MonitoringTableResult?> executeFetch(_RealisasiQuery query) {
    return client.fetchRealisasi(
      tglBayarAwal: query.tglAwal,
      tglBayarAkhir: query.tglAkhir,
      tglCutoff: query.tglCutoff,
      tahunAwal: query.tahunAwal,
      tahunAkhir: query.tahunAkhir,
      bukuMin: query.bukuMin,
      bukuMax: query.bukuMax,
      bank: query.bank,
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
      subtitle: 'Tahun Pajak, Buku, Bank, Tanggal Pelimpahan',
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
        MonitoringDateRangeRow(
          sectionTitle: 'Tanggal Pelimpahan (opsional)',
          startController: _tglPelimpahanAwal,
          endController: _tglPelimpahanAkhir,
        ),
      ],
    ),
  ];
}
