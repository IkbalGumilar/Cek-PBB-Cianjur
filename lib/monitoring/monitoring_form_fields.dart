import 'package:material_ui/material_ui.dart';

import '../staff_portal_client.dart';
import '../ui/app_design_system.dart';

String todayYmd() {
  final now = DateTime.now();
  return _formatYmd(now);
}

// Dulu default tab "Sudah Bayar" pakai rentang setahun penuh, tapi query
// tanpa filter selebar itu kena timeout 60 detik di server nyata (sudah
// dites) — jadi dipersempit ke 30 hari, cukup buat "Tampilkan" langsung
// berhasil begitu tab dibuka, staf tetap bisa perlebar manual kalau perlu.
String todayMinus30DaysYmd() {
  final now = DateTime.now();
  return _formatYmd(now.subtract(const Duration(days: 30)));
}

String _formatYmd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Field tanggal read-only yang membuka [showDatePicker] saat disentuh —
/// dipakai di semua tab Monitoring Wilayah untuk field-field tanggal.
class MonitoringDateField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool required;

  const MonitoringDateField({
    super.key,
    required this.label,
    required this.controller,
    this.required = false,
  });

  Future<void> _pick(BuildContext context) async {
    final initial = DateTime.tryParse(controller.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1993),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    controller.text = _formatYmd(picked);
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      readOnly: true,
      onTap: () => _pick(context),
      decoration: InputDecoration(
        labelText: required ? '$label *' : label,
        border: const OutlineInputBorder(),
        suffixIcon: const Icon(Icons.calendar_today, size: 18),
      ),
    );
  }
}

/// Judul bagian kecil di dalam form filter — sekadar pemisah visual, sama
/// dipakai di semua tab.
class MonitoringSectionTitle extends StatelessWidget {
  final String text;
  const MonitoringSectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }
}

/// Satu dropdown "Buku" yang menggabungkan pasangan field Buku Min/Buku Max
/// dari halaman asli (dua dropdown dengan nilai yang tidak sinkron: mis.
/// "Buku 1" di dropdown min bernilai 1, tapi "Buku 1" di dropdown max
/// bernilai 100000) menjadi satu pilihan yang lebih gampang dipahami —
/// meniru pola dropdown "Buku" tunggal yang halaman asli sendiri pakai di
/// modul Kolektif & Rangking Realisasi, hasil (min,max) yang dikirim ke
/// server tetap sama persis.
class BukuDropdown extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const BukuDropdown({super.key, required this.value, required this.onChanged});

  static const options = <(String key, String label, String min, String max)>[
    ('semua', 'Semua Buku', '', ''),
    ('1', 'Buku 1', '1', '100000'),
    ('12', 'Buku 1 - 2', '1', '500000'),
    ('123', 'Buku 1 - 3', '1', '2000000'),
    ('2', 'Buku 2', '100001', '500000'),
    ('23', 'Buku 2 - 3', '100001', '2000000'),
    ('3', 'Buku 3', '500001', '2000000'),
  ];

  static (String min, String max) rangeFor(String key) {
    final match = options.firstWhere(
      (o) => o.$1 == key,
      orElse: () => options.first,
    );
    return (match.$3, match.$4);
  }

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Buku',
        border: OutlineInputBorder(),
      ),
      items: [
        for (final o in options)
          DropdownMenuItem(value: o.$1, child: Text(o.$2)),
      ],
      onChanged: (v) => onChanged(v ?? 'semua'),
    );
  }
}

/// Dropdown filter Bank — daftarnya dimuat dinamis dari server lewat
/// [StaffPortalClient.fetchBankOptions] (bukan nilai tetap).
class BankDropdown extends StatefulWidget {
  final StaffPortalClient client;
  final String value;
  final ValueChanged<String> onChanged;

  const BankDropdown({
    super.key,
    required this.client,
    required this.value,
    required this.onChanged,
  });

  @override
  State<BankDropdown> createState() => _BankDropdownState();
}

class _BankDropdownState extends State<BankDropdown> {
  late Future<List<BankOption>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.client.fetchBankOptions();
  }

  @override
  void didUpdateWidget(covariant BankDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) {
      _future = widget.client.fetchBankOptions();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<BankOption>>(
      future: _future,
      builder: (context, snapshot) {
        final rawOptions = snapshot.data ?? const <BankOption>[];
        // Deduplikasi berdasarkan id agar DropdownButtonFormField tidak pernah duplikat item
        final seenIds = <String>{''};
        final options = <BankOption>[
          for (final o in rawOptions)
            if (seenIds.add(o.id)) o,
        ];
        final selectedValue = options.any((o) => o.id == widget.value)
            ? widget.value
            : '';
        return DropdownButtonFormField<String>(
          key: ValueKey('bank_dropdown_$selectedValue'),
          initialValue: selectedValue,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Bank (opsional)',
            border: const OutlineInputBorder(),
            suffixIcon: snapshot.connectionState == ConnectionState.waiting
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('Pilih Semua')),
            for (final o in options)
              DropdownMenuItem(
                value: o.id,
                child: Text(o.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => widget.onChanged(v ?? ''),
        );
      },
    );
  }
}

/// Dropdown pilihan Desa/Kelurahan untuk membatasi query Monitoring Wilayah
/// agar tidak memuat seluruh Kabupaten Cianjur.
class DesaKelurahanDropdown extends StatefulWidget {
  final StaffPortalClient client;
  final String value;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onNameChanged;
  final bool allowAll;
  final String allLabel;

  final void Function(String kecCode, String kecName)? onKecamatanChanged;

  const DesaKelurahanDropdown({
    super.key,
    required this.client,
    required this.value,
    required this.onChanged,
    this.onNameChanged,
    this.onKecamatanChanged,
    this.allowAll = false,
    this.allLabel = 'Semua Desa / Kelurahan',
  });

  @override
  State<DesaKelurahanDropdown> createState() => _DesaKelurahanDropdownState();
}

class _DesaKelurahanDropdownState extends State<DesaKelurahanDropdown> {
  int _requestToken = 0;
  late Future<
    ({
      String kecamatanCode,
      String kecamatanName,
      String kelurahanCode,
      List<KolektifKelurahan> kelurahan,
    })
  >
  _future;

  @override
  void initState() {
    super.initState();
    _future = _startFetch();
  }

  @override
  void didUpdateWidget(covariant DesaKelurahanDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) {
      _future = _startFetch();
    }
  }

  Future<
    ({
      String kecamatanCode,
      String kecamatanName,
      String kelurahanCode,
      List<KolektifKelurahan> kelurahan,
    })
  >
  _startFetch() {
    final token = ++_requestToken;
    return widget.client.fetchMonitoringWilayahOptions().then((res) {
      if (mounted &&
          token == _requestToken &&
          widget.onKecamatanChanged != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && token == _requestToken) {
            widget.onKecamatanChanged?.call(
              res.kecamatanCode,
              res.kecamatanName,
            );
          }
        });
      }
      return res;
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<
      ({
        String kecamatanCode,
        String kecamatanName,
        String kelurahanCode,
        List<KolektifKelurahan> kelurahan,
      })
    >(
      future: _future,
      builder: (context, snapshot) {
        final rawOptions =
            snapshot.data?.kelurahan ??
            (widget.client.activeKelurahanOptions.isNotEmpty
                ? widget.client.activeKelurahanOptions
                : (widget.client.activeKelurahanCode.isNotEmpty
                      ? [
                          KolektifKelurahan(
                            code: widget.client.activeKelurahanCode,
                            name: widget.client.activeKelurahanName,
                          ),
                        ]
                      : const <KolektifKelurahan>[]));

        final seenCodes = <String>{if (widget.allowAll) ''};
        final options = <KolektifKelurahan>[
          for (final o in rawOptions)
            if (o.code.isNotEmpty && seenCodes.add(o.code)) o,
        ];

        final defaultKel =
            snapshot.data?.kelurahanCode ?? widget.client.activeKelurahanCode;

        String? selectedValue;
        if (widget.allowAll && widget.value.isEmpty) {
          selectedValue = '';
        } else if (options.any((o) => o.code == widget.value)) {
          selectedValue = widget.value;
        } else if (options.any((o) => o.code == defaultKel)) {
          selectedValue = defaultKel;
        } else if (options.isNotEmpty) {
          selectedValue = options.first.code;
        } else if (widget.allowAll) {
          selectedValue = '';
        } else {
          selectedValue = null;
        }

        return DropdownButtonFormField<String>(
          key: ValueKey(
            'desa_dropdown_${selectedValue ?? 'none'}_${options.length}',
          ),
          initialValue: selectedValue,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Desa / Kelurahan *',
            prefixIcon: const Icon(Icons.holiday_village_outlined, size: 20),
            border: const OutlineInputBorder(),
            helperText: widget.allowAll
                ? 'Pilih satu desa atau Semua Desa untuk melihat perbandingan ranking se-kecamatan'
                : 'Penting: Membatasi data wilayah agar tidak memuat seluruh Kab. Cianjur',
            helperMaxLines: 2,
            suffixIcon: snapshot.connectionState == ConnectionState.waiting
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
          items: [
            if (widget.allowAll)
              DropdownMenuItem(
                value: '',
                child: Text(widget.allLabel, overflow: TextOverflow.ellipsis),
              ),
            for (final o in options)
              DropdownMenuItem(
                value: o.code,
                child: Text(
                  '${o.name} (${o.code})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            if (v == null) return;
            widget.onChanged(v);
            if (widget.onNameChanged != null) {
              if (v.isEmpty) {
                widget.onNameChanged!(widget.allLabel);
              } else {
                final found = options.where((o) => o.code == v).firstOrNull;
                if (found != null) {
                  widget.onNameChanged!(found.name);
                } else if (options.isNotEmpty) {
                  widget.onNameChanged!(options.first.name);
                }
              }
            }
          },
        );
      },
    );
  }
}

/// Baris info wilayah terpilih
class WilayahBadge extends StatelessWidget {
  final String? label;
  final StaffPortalClient? client;

  const WilayahBadge({super.key, this.label, this.client});

  @override
  Widget build(BuildContext context) {
    final effectiveLabel =
        label ??
        (client != null
            ? 'Kec. ${client!.activeKecamatanName} - Desa ${client!.activeKelurahanName} (${client!.activeKelurahanCode})'
            : 'Kabupaten Cianjur');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.location_on_outlined, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Wilayah terpilih: $effectiveLabel',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

/// Baris komposit pasangan input tanggal Awal–Akhir (dengan judul bagian opsional).
class MonitoringDateRangeRow extends StatelessWidget {
  final String? sectionTitle;
  final TextEditingController startController;
  final TextEditingController endController;
  final String startLabel;
  final String endLabel;
  final bool required;

  const MonitoringDateRangeRow({
    super.key,
    this.sectionTitle,
    required this.startController,
    required this.endController,
    this.startLabel = 'Awal',
    this.endLabel = 'Akhir',
    this.required = false,
  });

  @override
  Widget build(BuildContext context) {
    final row = Row(
      children: [
        Expanded(
          child: MonitoringDateField(
            label: startLabel,
            controller: startController,
            required: required,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: MonitoringDateField(
            label: endLabel,
            controller: endController,
            required: required,
          ),
        ),
      ],
    );
    if (sectionTitle == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [MonitoringSectionTitle(sectionTitle!), row],
    );
  }
}

/// Baris komposit pasangan input Tahun Pajak 4 digit Awal–Akhir.
class MonitoringYearRangeRow extends StatelessWidget {
  final String? sectionTitle;
  final TextEditingController startController;
  final TextEditingController endController;
  final String startLabel;
  final String endLabel;

  const MonitoringYearRangeRow({
    super.key,
    this.sectionTitle = 'Tahun Pajak (opsional)',
    required this.startController,
    required this.endController,
    this.startLabel = 'Awal',
    this.endLabel = 'Akhir',
  });

  @override
  Widget build(BuildContext context) {
    final row = Row(
      children: [
        Expanded(
          child: TextField(
            controller: startController,
            keyboardType: TextInputType.number,
            maxLength: 4,
            decoration: InputDecoration(
              labelText: startLabel,
              border: const OutlineInputBorder(),
              counterText: '',
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: endController,
            keyboardType: TextInputType.number,
            maxLength: 4,
            decoration: InputDecoration(
              labelText: endLabel,
              border: const OutlineInputBorder(),
              counterText: '',
            ),
          ),
        ),
      ],
    );
    if (sectionTitle == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [MonitoringSectionTitle(sectionTitle!), row],
    );
  }
}

/// Panel filter tambahan komposit yang dipakai bersama tab Sudah/Belum Bayar Kolektif.
class KolektifOptionalFilterFields extends StatelessWidget {
  final TextEditingController kodeBayarKolektifController;
  final TextEditingController namaGrupController;
  final TextEditingController namaKolektorController;
  final int activeFilterCount;

  const KolektifOptionalFilterFields({
    super.key,
    required this.kodeBayarKolektifController,
    required this.namaGrupController,
    required this.namaKolektorController,
    required this.activeFilterCount,
  });

  @override
  Widget build(BuildContext context) {
    return AppCollapsibleFilterSection(
      title: 'Filter Tambahan (Opsional)',
      subtitle: 'Kode Bayar Kolektif, Nama Grup, Nama Kolektor',
      activeFilterCount: activeFilterCount,
      children: [
        const SizedBox(height: 8),
        TextField(
          controller: kodeBayarKolektifController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Kode Bayar Kolektif',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: namaGrupController,
          decoration: const InputDecoration(
            labelText: 'Nama Grup',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: namaKolektorController,
          decoration: const InputDecoration(
            labelText: 'Nama Kolektor',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }
}
