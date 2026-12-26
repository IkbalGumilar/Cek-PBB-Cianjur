import 'package:material_ui/material_ui.dart';

import '../staff_portal_client.dart';
import 'monitoring_form_fields.dart';
import 'monitoring_tab_scaffold.dart';

/// Kontrak polimorfik untuk parameter kueri setiap tab Monitoring Wilayah.
/// Memisahkan validasi input wajib dan serialisasi parameter ekspor Excel dari widget UI.
abstract interface class IMonitoringReportQuery {
  /// Mengembalikan pesan error jika input wajib belum terpenuhi, atau `null` bila valid.
  String? validate();

  /// Mengembalikan peta parameter POST untuk antrean ekspor Excel server Bapenda.
  Map<String, String> toExportParams();
}

/// Value object deklaratif berisi metadata konfigurasi satu tab Monitoring Wilayah.
class MonitoringTabConfig {
  final String reportTitle;
  final String? excelQueueFunctionName;
  final String? toExcelFunctionName;
  final String? queryName;
  final int st;
  final bool isKolektif;

  const MonitoringTabConfig({
    required this.reportTitle,
    this.excelQueueFunctionName,
    this.toExcelFunctionName,
    this.queryName,
    this.st = 1,
    this.isKolektif = false,
  });
}

/// Kelas dasar abstrak untuk [State] ketujuh tab Monitoring Wilayah.
/// Mengelola registrasi & pembuangan otomatis [TextEditingController], penghitungan
/// filter opsional aktif, state wilayah terpilih, dan alur standar validasi-lalu-fetch.
abstract class BaseMonitoringTabState<T extends StatefulWidget>
    extends State<T> {
  final List<TextEditingController> _managedControllers = [];
  final List<TextEditingController> _optionalControllers = [];

  @protected
  late String kelurahan;

  @protected
  late String namaKelurahan;

  @protected
  StaffPortalClient get client;

  @protected
  MonitoringTabConfig get tabConfig;

  @protected
  String get initialKelurahan => client.activeKelurahanCode;

  @protected
  String get initialNamaKelurahan => client.activeKelurahanName;

  @protected
  bool get allowAllKelurahan => false;

  @protected
  String get allKelurahanLabel => 'Semua Desa / Kelurahan';

  @protected
  String get kecamatan => client.activeKecamatanCode;

  @protected
  String get namaKecamatan => client.activeKecamatanName;

  /// Hook inisialisasi controller teks yang dipanggil otomatis dari [initState].
  @protected
  void initControllers() {}

  /// Membuat dan mendaftarkan [TextEditingController] agar otomatis dibersihkan di [dispose].
  /// Jika [optional] bernilai `true`, controller turut dihitung dalam [activeOptionalCount].
  @protected
  TextEditingController registerController({
    String text = '',
    bool optional = false,
  }) {
    final controller = TextEditingController(text: text);
    _managedControllers.add(controller);
    if (optional) {
      _optionalControllers.add(controller);
    }
    return controller;
  }

  /// Tambahan jumlah filter opsional non-teks (mis. dropdown Buku atau Bank).
  @protected
  int get extraActiveOptionalCount => 0;

  /// Total filter opsional yang sedang terisi/aktif.
  @protected
  int get activeOptionalCount {
    var count = extraActiveOptionalCount;
    for (final c in _optionalControllers) {
      if (c.text.trim().isNotEmpty) count++;
    }
    return count;
  }

  /// Menyusun objek kueri laporan aktif berdasarkan state formulir saat ini.
  @protected
  IMonitoringReportQuery buildQuery();

  /// Mengeksekusi pemanggilan API Portal Staf setelah [IMonitoringReportQuery.validate] lulus.
  @protected
  Future<MonitoringTableResult?> executeFetch(
    covariant IMonitoringReportQuery query,
  );

  /// Callback ekspor Excel langsung (hanya untuk tab tanpa antrean server, mis. Peringkat Realisasi).
  @protected
  Future<void> Function()? get directExcelExport => null;

  /// Membangun daftar widget field formulir (ditempatkan tepat di bawah pemilih wilayah).
  @protected
  List<Widget> buildFormFields(BuildContext context, bool loading);

  /// Bagian pemilih wilayah Desa/Kelurahan standar yang dipakai seluruh tab.
  @protected
  List<Widget> buildWilayahSection() => [
    const MonitoringSectionTitle('Wilayah Desa / Kelurahan'),
    DesaKelurahanDropdown(
      client: client,
      value: kelurahan,
      allowAll: allowAllKelurahan,
      allLabel: allKelurahanLabel,
      onChanged: (v) => setState(() => kelurahan = v),
      onNameChanged: (name) => setState(() => namaKelurahan = name),
    ),
  ];

  @override
  void initState() {
    super.initState();
    kelurahan = initialKelurahan;
    namaKelurahan = initialNamaKelurahan;
    initControllers();
  }

  @override
  void dispose() {
    for (final c in _managedControllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<MonitoringTableResult?> _handleFetch() async {
    final query = buildQuery();
    final validationError = query.validate();
    if (validationError != null) {
      return MonitoringTableResult(errorMessage: validationError);
    }
    return executeFetch(query);
  }

  @override
  Widget build(BuildContext context) {
    return MonitoringTabScaffold(
      config: tabConfig,
      client: client,
      getExportParams: () => buildQuery().toExportParams(),
      onDirectExcelExport: directExcelExport,
      onFetch: _handleFetch,
      formBuilder: (context, loading) => [
        ...buildWilayahSection(),
        ...buildFormFields(context, loading),
      ],
    );
  }
}
