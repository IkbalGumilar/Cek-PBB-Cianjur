import 'package:material_ui/material_ui.dart';

import '../blok_data_store.dart';
import '../blok_record.dart';
import '../dhkp/blok_catatan_models.dart';
import '../nop_helper.dart';
import '../staff_portal_client.dart';
import 'staff_dhkp_sync_manager.dart';
import 'staff_dhkp_sync_service.dart';
import 'staff_dhkp_sync_widgets.dart';

/// Menampilkan dialog pemilih Blok & Tahun untuk memulai sinkronisasi langsung dari Portal Staf.
Future<void> showStaffDhkpSyncDialog(
  BuildContext context, {
  required StaffPortalClient client,
  String? kelurahan,
  String? kecamatan,
}) async {
  final effKel = (kelurahan != null && kelurahan.isNotEmpty)
      ? kelurahan
      : client.activeKelurahanCode;
  final effKec = (kecamatan != null && kecamatan.isNotEmpty)
      ? kecamatan
      : client.activeKecamatanCode;
  await showDialog<void>(
    context: context,
    builder: (ctx) => _StaffDhkpSyncConfigDialog(
      client: client,
      kelurahan: effKel,
      kecamatan: effKec,
    ),
  );
}

class _StaffDhkpSyncConfigDialog extends StatefulWidget {
  final StaffPortalClient client;
  final String kelurahan;
  final String kecamatan;

  const _StaffDhkpSyncConfigDialog({
    required this.client,
    required this.kelurahan,
    required this.kecamatan,
  });

  @override
  State<_StaffDhkpSyncConfigDialog> createState() =>
      _StaffDhkpSyncConfigDialogState();
}

class _StaffDhkpSyncConfigDialogState
    extends State<_StaffDhkpSyncConfigDialog> {
  static const String _semuaBlokKey = 'ALL';

  late String _selectedTahun;
  String _selectedBlok = _semuaBlokKey;
  StaffSyncMode _selectedMode = StaffSyncMode.paidOnly;
  StaffSyncDatePreset _selectedDatePreset = StaffSyncDatePreset.allYear;

  DateTime? _customStartDate;
  DateTime? _customEndDate;

  bool _loading = true;
  List<String> _bloks = [];
  List<BlokRecord> _allRecords = [];

  int _localTotalCount = 0;
  int _localPaidCount = 0;
  int _localUnpaidCount = 0;

  @override
  void initState() {
    super.initState();
    _selectedTahun = '${DateTime.now().year}';
    _loadLocalData();
  }

  ({String start, String end}) get _resolvedDateRange =>
      _selectedDatePreset.resolveDateRange(
        _selectedTahun,
        customStart: _customStartDate,
        customEnd: _customEndDate,
      );

  Future<void> _loadLocalData() async {
    final bloks = await BlokDataStore.instance.blokList();
    final records = await BlokDataStore.instance.loadAll();

    if (!mounted) return;
    setState(() {
      _bloks = bloks;
      _allRecords = records;
      _loading = false;
      _computeLocalStats();
    });
  }

  void _computeLocalStats() {
    final yearRecords = _allRecords.where(
      (r) => r.tahunBayar.isEmpty || r.tahunBayar == _selectedTahun,
    );

    final filtered = _selectedBlok == _semuaBlokKey
        ? yearRecords.toList()
        : yearRecords
              .where((r) => nopBlok(r.nop) == _selectedBlok.padLeft(3, '0'))
              .toList();

    _localTotalCount = filtered.length;
    _localPaidCount = filtered.where((r) => r.isPaid).length;
    _localUnpaidCount = filtered.where((r) => !r.isPaid).length;
  }

  void _onTahunChanged(String? val) {
    if (val == null) return;
    setState(() {
      _selectedTahun = val;
      _computeLocalStats();
    });
  }

  void _onBlokChanged(String? val) {
    if (val == null) return;
    setState(() {
      _selectedBlok = val;
      _computeLocalStats();
    });
  }

  Future<void> _pickCustomDate({required bool isStart}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (isStart ? _customStartDate : _customEndDate) ?? now,
      firstDate: DateTime(2010),
      lastDate: now,
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (isStart) {
        _customStartDate = picked;
      } else {
        _customEndDate = picked;
      }
    });
  }

  String _formatDateLabel(DateTime? date, String placeholder) {
    if (date == null) return placeholder;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  void _startSync() {
    final dateRange = _resolvedDateRange;
    Navigator.of(context).pop();

    final List<String> targetBloks = _selectedBlok == _semuaBlokKey
        ? (_bloks.isNotEmpty ? _bloks : ['001'])
        : [_selectedBlok];

    final blokLabel = _selectedBlok == _semuaBlokKey
        ? 'Semua Blok (${targetBloks.length} blok)'
        : 'Blok ${int.tryParse(_selectedBlok) ?? _selectedBlok}';

    StaffDhkpSyncManager.instance.startSync(
      context: context,
      client: widget.client,
      tahun: _selectedTahun,
      bloks: targetBloks,
      kelurahan: widget.kelurahan,
      kecamatan: widget.kecamatan,
      blokLabel: blokLabel,
      mode: _selectedMode,
      tglBayarAwal: dateRange.start,
      tglBayarAkhir: dateRange.end,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dateRange = _resolvedDateRange;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      actionsPadding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.teal.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.cloud_sync_rounded,
              color: Colors.teal.shade700,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Sinkronkan Status ke DHKP',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: _loading
          ? const SizedBox(
              height: 120,
              child: Center(child: CircularProgressIndicator()),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Menarik data lunas dan mendeteksi SPPT baru langsung dari tabel server Bapenda untuk memperbarui DHKP lokal kantor secara instan.',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark
                          ? Colors.grey.shade300
                          : Colors.grey.shade700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<String>(
                          initialValue: _selectedTahun,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Tahun Pajak',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                          ),
                          items: [
                            for (final y in availableDhkpYears())
                              DropdownMenuItem(value: '$y', child: Text('$y')),
                          ],
                          onChanged: _onTahunChanged,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<String>(
                          initialValue: _selectedBlok,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Pilihan Blok',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                          ),
                          items: [
                            DropdownMenuItem(
                              value: _semuaBlokKey,
                              child: Text(
                                _bloks.isNotEmpty
                                    ? 'Semua Blok (${_bloks.length})'
                                    : 'Semua Blok',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            for (final b in _bloks)
                              DropdownMenuItem(
                                value: b,
                                child: Text(
                                  'Blok ${int.tryParse(b) ?? b}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: _onBlokChanged,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<StaffSyncMode>(
                    initialValue: _selectedMode,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Cakupan Sinkronisasi',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                    items: [
                      for (final m in StaffSyncMode.values)
                        DropdownMenuItem(
                          value: m,
                          child: Text(
                            m.label,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedMode = val);
                    },
                  ),
                  if (_selectedMode == StaffSyncMode.paidOnly) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<StaffSyncDatePreset>(
                      initialValue: _selectedDatePreset,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Rentang Waktu Pelunasan',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                      items: [
                        for (final p in StaffSyncDatePreset.values)
                          DropdownMenuItem(
                            value: p,
                            child: Text(
                              p.label,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedDatePreset = val);
                        }
                      },
                    ),
                    if (_selectedDatePreset == StaffSyncDatePreset.custom) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _pickCustomDate(isStart: true),
                              icon: const Icon(Icons.date_range, size: 16),
                              label: Text(
                                _formatDateLabel(_customStartDate, 'Tgl Mulai'),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _pickCustomDate(isStart: false),
                              icon: const Icon(Icons.event, size: 16),
                              label: Text(
                                _formatDateLabel(_customEndDate, 'Tgl Selesai'),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    SyncStatusBanner(
                      icon: Icons.bolt,
                      iconColor: Colors.teal,
                      iconSize: 16,
                      iconSpacing: 6,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      borderRadius: 8,
                      backgroundColor: Colors.teal.withValues(alpha: 0.1),
                      borderColor: Colors.teal.withValues(alpha: 0.3),
                      message: 'Rentang: ${dateRange.start} s/d ${dateRange.end}',
                      textColor: Colors.teal,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ],
                  const SizedBox(height: 14),

                  // Kotak Status Konteks DHKP Tersimpan Saat Ini
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.teal.shade900.withValues(alpha: 0.25)
                          : Colors.teal.shade50.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? Colors.teal.shade700
                            : Colors.teal.shade200,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.storage_rounded,
                              size: 16,
                              color: isDark
                                  ? Colors.teal.shade200
                                  : Colors.teal.shade800,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Data DHKP Tersimpan Saat Ini:',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.teal.shade200
                                      : Colors.teal.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            SyncMetricTile.compact(
                              label: 'Total SPPT',
                              value: '$_localTotalCount',
                              color: Colors.blue,
                            ),
                            SyncMetricTile.compact(
                              label: 'Sudah Bayar',
                              value: '$_localPaidCount',
                              color: Colors.green,
                            ),
                            SyncMetricTile.compact(
                              label: 'Belum Bayar',
                              value: '$_localUnpaidCount',
                              color: Colors.orange,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: isDark
                            ? Colors.grey.shade400
                            : Colors.grey.shade600,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Jika server mendeteksi SPPT/NOP baru yang belum ada di DHKP, otomatis ditambahkan sebagai data baru.',
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark
                                ? Colors.grey.shade400
                                : Colors.grey.shade600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          onPressed: _loading ? null : _startSync,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.teal.shade700,
            foregroundColor: Colors.white,
          ),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Mulai Sinkronisasi'),
        ),
      ],
    );
  }
}
