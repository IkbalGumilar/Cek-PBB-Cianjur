import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../blok_record.dart';
import 'staff_dhkp_sync_service.dart';
import 'staff_dhkp_sync_widgets.dart';

bool _isStaffSyncReportDialogOpen = false;

/// Status apakah dialog laporan hasil sinkronisasi sedang terbuka.
bool get isStaffDhkpSyncReportDialogOpen => _isStaffSyncReportDialogOpen;

/// Reset status dialog laporan sinkronisasi untuk pengujian.
void resetStaffDhkpSyncReportDialogForTesting() {
  _isStaffSyncReportDialogOpen = false;
}

/// Menampilkan popup laporan rinci audit sinkronisasi Portal Staf.
/// Dilindungi guard agar tidak pernah muncul ganda meskipun notifikasi diketuk
/// berulang kali atau dipicu bersamaan dari beberapa sumber.
Future<void> showStaffDhkpSyncReportDialog(
  BuildContext context,
  StaffDhkpSyncOutcome outcome,
) async {
  if (_isStaffSyncReportDialogOpen) return;
  _isStaffSyncReportDialogOpen = true;
  try {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _StaffDhkpSyncReportDialog(outcome: outcome),
    );
  } finally {
    _isStaffSyncReportDialogOpen = false;
  }
}

class _StaffDhkpSyncReportDialog extends StatefulWidget {
  final StaffDhkpSyncOutcome outcome;

  const _StaffDhkpSyncReportDialog({required this.outcome});

  @override
  State<_StaffDhkpSyncReportDialog> createState() =>
      _StaffDhkpSyncReportDialogState();
}

class _StaffDhkpSyncReportDialogState
    extends State<_StaffDhkpSyncReportDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _isStaffSyncReportDialogOpen = false;
    _searchCtrl.dispose();
    super.dispose();
  }

  void _copyAll(List<String> nops, String label) {
    if (nops.isEmpty) return;
    Clipboard.setData(ClipboardData(text: nops.join('\n')));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label (${nops.length} NOP) berhasil disalin.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _copySummary() {
    final o = widget.outcome;
    final text = StringBuffer()
      ..writeln('=== Laporan Sinkronisasi Portal Petugas Bapenda ===')
      ..writeln('Wilayah: ${o.blokLabel}')
      ..writeln('Tahun Pajak: ${o.tahun}')
      ..writeln('Total Baris Diperiksa: ${o.totalCheckedRows}')
      ..writeln('NOP Baru Lunas: ${o.updatedPaidCount}')
      ..writeln('NOP Baru Terdeteksi: ${o.newSpptCount}')
      ..writeln('Status: ${o.errorMessage ?? "Sukses"}');

    Clipboard.setData(ClipboardData(text: text.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Ringkasan sinkronisasi disalin ke papan klip.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  List<BlokRecord> _resolveItems(
    List<BlokRecord> records,
    List<String> fallbackNops,
    String fallbackName,
  ) {
    if (records.isNotEmpty) return records;
    return fallbackNops
        .map(
          (nop) => BlokRecord(
            nop: nop,
            namaWajibPajak: fallbackName,
            tahunBayar: widget.outcome.tahun,
            tanggalBayar: '',
            statusBayar: 'Sudah Bayar',
          ),
        )
        .toList();
  }

  List<BlokRecord> _filterByQuery(List<BlokRecord> items, String query) {
    if (query.isEmpty) return items;
    return items
        .where(
          (r) =>
              r.nop.toLowerCase().contains(query) ||
              r.namaWajibPajak.toLowerCase().contains(query),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final o = widget.outcome;
    final query = _searchQuery.trim().toLowerCase();

    final filteredNew = _filterByQuery(
      _resolveItems(o.newRecords, o.newNops, 'WP Baru (Bapenda)'),
      query,
    );
    final filteredPaid = _filterByQuery(
      _resolveItems(o.updatedRecords, o.updatedNops, 'Wajib Pajak'),
      query,
    );

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 680),
        child: DefaultTabController(
          length: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.teal.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.assessment_outlined,
                        color: Colors.teal,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Laporan Hasil Sinkronisasi',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${o.blokLabel} • Tahun Pajak ${o.tahun}',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: SyncMetricTile.badge(
                        label: 'Baru Lunas',
                        value: '${o.updatedPaidCount} NOP',
                        color: Colors.green,
                        icon: Icons.check_circle_rounded,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SyncMetricTile.badge(
                        label: 'NOP Baru Terbit',
                        value: '${o.newSpptCount} NOP',
                        color: Colors.blue,
                        icon: Icons.fiber_new_rounded,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SyncMetricTile.badge(
                        label: 'Diperiksa',
                        value: '${o.totalCheckedRows} baris',
                        color: Colors.purple,
                        icon: Icons.search_rounded,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Cari NOP atau Nama Wajib Pajak...',
                    hintStyle: const TextStyle(fontSize: 13),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    filled: true,
                    fillColor: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.grey.shade100,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
              ),

              const SizedBox(height: 8),

              TabBar(
                labelColor: Colors.teal.shade700,
                unselectedLabelColor: isDark ? Colors.white60 : Colors.black54,
                indicatorColor: Colors.teal.shade700,
                tabs: [
                  Tab(
                    icon: const Icon(Icons.fiber_new_rounded, size: 18),
                    text: 'NOP Baru Terbit (${filteredNew.length})',
                  ),
                  Tab(
                    icon: const Icon(Icons.check_circle_rounded, size: 18),
                    text: 'NOP Baru Lunas (${filteredPaid.length})',
                  ),
                ],
              ),

              Expanded(
                child: TabBarView(
                  children: [
                    _SyncReportRecordList(
                      records: filteredNew,
                      isPaidList: false,
                      emptyTitle: 'Tidak ada NOP baru terbit',
                      emptySubtitle:
                          'Semua data NOP yang diperiksa sudah terdaftar di DHKP lokal.',
                      onCopyAll: () => _copyAll(
                        filteredNew.map((r) => r.nop).toList(),
                        'Daftar NOP Baru Terbit',
                      ),
                    ),
                    _SyncReportRecordList(
                      records: filteredPaid,
                      isPaidList: true,
                      emptyTitle: 'Tidak ada NOP yang baru lunas',
                      emptySubtitle:
                          'Tidak ditemukan perubahan pelunasan baru pada periode sinkronisasi ini.',
                      onCopyAll: () => _copyAll(
                        filteredPaid.map((r) => r.nop).toList(),
                        'Daftar NOP Baru Lunas',
                      ),
                    ),
                  ],
                ),
              ),

              const Divider(height: 1),

              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Row(
                  children: [
                    TextButton.icon(
                      onPressed: _copySummary,
                      icon: const Icon(Icons.copy_all_rounded, size: 18),
                      label: const Text('Salin Ringkasan'),
                    ),
                    const Spacer(),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.teal.shade700,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Selesai'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncReportRecordList extends StatelessWidget {
  final List<BlokRecord> records;
  final bool isPaidList;
  final String emptyTitle;
  final String emptySubtitle;
  final VoidCallback onCopyAll;

  const _SyncReportRecordList({
    required this.records,
    required this.isPaidList,
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.onCopyAll,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (records.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isPaidList ? Icons.check_circle_outline : Icons.info_outline,
                size: 40,
                color: isDark ? Colors.white30 : Colors.grey.shade400,
              ),
              const SizedBox(height: 12),
              Text(
                emptyTitle,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                emptySubtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Menampilkan ${records.length} objek pajak',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              TextButton.icon(
                onPressed: onCopyAll,
                icon: const Icon(Icons.copy_rounded, size: 14),
                label: const Text(
                  'Salin Semua NOP',
                  style: TextStyle(fontSize: 11),
                ),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            itemCount: records.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (ctx, idx) => _SyncReportRecordTile(
              record: records[idx],
              isPaidList: isPaidList,
            ),
          ),
        ),
      ],
    );
  }
}

class _SyncReportRecordTile extends StatelessWidget {
  final BlokRecord record;
  final bool isPaidList;

  const _SyncReportRecordTile({required this.record, required this.isPaidList});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pokokText = record.jumlahPbb.isNotEmpty
        ? 'Rp ${formatRibuan(record.jumlahPbbValue)}'
        : '-';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? Colors.white12 : Colors.grey.shade200,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: isPaidList
                  ? Colors.green.withValues(alpha: 0.12)
                  : Colors.blue.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isPaidList
                  ? Icons.check_circle_outline
                  : Icons.fiber_new_rounded,
              color: isPaidList ? Colors.green.shade700 : Colors.blue.shade700,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.formattedNop,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  record.namaWajibPajak,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      'Pokok: $pokokText',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.teal.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (record.tanggalBayar.isNotEmpty) ...[
                      const Text(' • ', style: TextStyle(fontSize: 11)),
                      Text(
                        'Bayar: ${record.tanggalBayar}',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy_rounded, size: 16),
            tooltip: 'Salin NOP',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: record.nop));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('NOP ${record.nop} disalin.'),
                  duration: const Duration(seconds: 1),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
