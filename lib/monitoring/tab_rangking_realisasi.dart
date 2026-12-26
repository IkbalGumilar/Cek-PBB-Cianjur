import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../download_helper.dart';
import '../native_file_helper.dart';
import '../staff_portal_client.dart';
import '../user_friendly_error.dart';
import 'monitoring_form_fields.dart';
import 'monitoring_tab_base.dart';

class _RangkingRealisasiQuery implements IMonitoringReportQuery {
  final String bukuFilter;
  final String tahun;
  final String kelurahan;
  final String kecamatan;
  final String namaKelurahan;
  final String namaKecamatan;

  const _RangkingRealisasiQuery({
    required this.bukuFilter,
    required this.tahun,
    required this.kelurahan,
    required this.kecamatan,
    required this.namaKelurahan,
    required this.namaKecamatan,
  });

  @override
  String? validate() => null;

  @override
  Map<String, String> toExportParams() => {
    'buku': bukuFilter,
    'tahun': tahun,
    'kelurahan': kelurahan,
    'kecamatan': kecamatan,
    'namakel': kelurahan.isEmpty ? '' : namaKelurahan,
    'namakec': namaKecamatan,
  };
}

/// Tab "Peringkat Realisasi" — replika field-per-field dari tab ketujuh
/// Monitoring Wilayah asli.
class TabRangkingRealisasi extends StatefulWidget {
  final StaffPortalClient client;
  const TabRangkingRealisasi({super.key, required this.client});

  @override
  State<TabRangkingRealisasi> createState() => _TabRangkingRealisasiState();
}

class _TabRangkingRealisasiState
    extends BaseMonitoringTabState<TabRangkingRealisasi> {
  static const _config = MonitoringTabConfig(
    reportTitle: 'Peringkat Realisasi',
  );

  String _bukuFilter = '123';
  String _tahun = '${DateTime.now().year}';

  @override
  StaffPortalClient get client => widget.client;

  @override
  MonitoringTabConfig get tabConfig => _config;

  @override
  String get initialKelurahan => '';

  @override
  String get initialNamaKelurahan => 'Semua Desa';

  @override
  bool get allowAllKelurahan => true;

  @override
  String get allKelurahanLabel => 'Semua Desa / Kelurahan (Se-Kecamatan)';

  @override
  Future<void> Function()? get directExcelExport => _directExcelExport;

  @override
  _RangkingRealisasiQuery buildQuery() => _RangkingRealisasiQuery(
    bukuFilter: _bukuFilter,
    tahun: _tahun,
    kelurahan: kelurahan,
    kecamatan: kecamatan,
    namaKelurahan: namaKelurahan,
    namaKecamatan: namaKecamatan,
  );

  @override
  Future<MonitoringTableResult?> executeFetch(_RangkingRealisasiQuery query) {
    return client.fetchRangkingRealisasi(
      bukuFilter: query.bukuFilter,
      tahun: query.tahun,
      kelurahan: query.kelurahan,
      kecamatan: query.kecamatan,
      namaKecamatan: query.namaKecamatan,
    );
  }

  Future<void> _directExcelExport() async {
    try {
      final query = buildQuery();
      final bytes = await client.downloadRangkingRealisasiExcel(
        bukuFilter: query.bukuFilter,
        tahun: query.tahun,
        kelurahan: query.kelurahan,
        kecamatan: query.kecamatan,
        namakel: query.kelurahan.isEmpty ? '' : query.namaKelurahan,
        namakec: query.namaKecamatan,
      );
      final suffixTahun = query.tahun.isNotEmpty ? '_${query.tahun}' : '';
      final fileName =
          'peringkat_realisasi_buku_${query.bukuFilter}$suffixTahun.xlsx';
      final location = await DownloadHelper.saveBytes(bytes, fileName);
      if (!mounted || location == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Berhasil mengunduh ${friendlyFileName(location)}'),
          action: isDesktopPlatform
              ? SnackBarAction(
                  label: 'Buka Folder',
                  onPressed: () => NativeFileHelper.showInFileManager(location),
                )
              : (Platform.isAndroid
                    ? SnackBarAction(
                        label: 'Bagikan',
                        onPressed: () => NativeFileHelper.shareBytes(
                          bytes: bytes,
                          fileName: fileName,
                          mimeType: DownloadHelper.mimeTypeFor(fileName),
                        ),
                      )
                    : null),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              e,
              fallback:
                  'Gagal mengunduh Peringkat Realisasi. Silakan coba lagi.',
            ),
          ),
        ),
      );
    }
  }

  @override
  List<Widget> buildFormFields(BuildContext context, bool loading) => [
    const MonitoringSectionTitle('Tahun Pajak'),
    DropdownButtonFormField<String>(
      initialValue: _tahun,
      decoration: const InputDecoration(
        labelText: 'Tahun Pajak',
        border: OutlineInputBorder(),
      ),
      items: [
        for (var y = DateTime.now().year; y >= 2015; y--)
          DropdownMenuItem(value: '$y', child: Text('$y')),
      ],
      onChanged: (v) => setState(() => _tahun = v ?? '${DateTime.now().year}'),
    ),
    const MonitoringSectionTitle('Buku'),
    DropdownButtonFormField<String>(
      initialValue: _bukuFilter,
      decoration: const InputDecoration(
        labelText: 'Buku',
        border: OutlineInputBorder(),
      ),
      items: const [
        DropdownMenuItem(value: '1', child: Text('Buku 1')),
        DropdownMenuItem(value: '12', child: Text('Buku 1, 2')),
        DropdownMenuItem(value: '123', child: Text('Buku 1, 2, 3')),
        DropdownMenuItem(value: '2', child: Text('Buku 2')),
        DropdownMenuItem(value: '23', child: Text('Buku 2, 3')),
        DropdownMenuItem(value: '3', child: Text('Buku 3')),
      ],
      onChanged: (v) => setState(() => _bukuFilter = v ?? '123'),
    ),
  ];
}
