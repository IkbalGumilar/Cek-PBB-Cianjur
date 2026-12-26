import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../blok_record.dart';
import '../calculator/pbb_calculator_models.dart';
import '../currency_format.dart';
import 'dhkp_tool_dialog_shell.dart';

/// Membuka popup kalkulator terpadu untuk suatu objek pajak (Denda, Cicilan & Tabungan, dan AJB).
Future<void> showNopKalkulatorDialog(
  BuildContext context, {
  required BlokRecord record,
  int initialTab = 0,
  VoidCallback? onCekTagihan,
  ValueChanged<BlokRecord>? onRecordUpdated,
}) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => _NopKalkulatorDialogContent(
      record: record,
      initialTab: initialTab,
      onCekTagihan: onCekTagihan,
      onRecordUpdated: onRecordUpdated,
    ),
  );
}

/// Membuka kalkulator mandiri AJB & Simulasi NJOP (bisa dibuka tanpa data NOP).
Future<void> showStandaloneAjbDialog(
  BuildContext context, {
  double? initialLuas,
  int? initialNjop,
}) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => DhkpToolDialogScaffold(
      maxWidth: 500,
      maxHeight: 600,
      icon: Icons.gavel_outlined,
      title: 'KALKULATOR AJB & SIMULASI NJOP',
      titleLetterSpacing: null,
      body: DhkpAjbCalculatorPanel(
        initialLuas: initialLuas ?? 100.0,
        initialNjop: initialNjop ?? 100000,
        showNjopPresets: true,
      ),
    ),
  );
}

class _NopKalkulatorDialogContent extends StatefulWidget {
  final BlokRecord record;
  final int initialTab;
  final VoidCallback? onCekTagihan;
  final ValueChanged<BlokRecord>? onRecordUpdated;

  const _NopKalkulatorDialogContent({
    required this.record,
    required this.initialTab,
    this.onCekTagihan,
    this.onRecordUpdated,
  });

  @override
  State<_NopKalkulatorDialogContent> createState() =>
      _NopKalkulatorDialogContentState();
}

class _NopKalkulatorDialogContentState
    extends State<_NopKalkulatorDialogContent>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late BlokRecord _currentRecord;
  late int _effectivePokok;

  @override
  void initState() {
    super.initState();
    _currentRecord = widget.record;
    _effectivePokok = _currentRecord.jumlahPbbValue > 0
        ? _currentRecord.jumlahPbbValue
        : 50000;
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 2),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _handleRecordUpdated(BlokRecord updated) {
    setState(() => _currentRecord = updated);
    widget.onRecordUpdated?.call(updated);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final parsedLuas = parseNominalRupiah(_currentRecord.luasBumi);
    final parsedNjop = parseNominalRupiah(_currentRecord.njopBumi);

    return DhkpToolDialogScaffold(
      maxWidth: 560,
      maxHeight: 680,
      icon: Icons.calculate_outlined,
      title: 'KALKULATOR PAJAK & AKSI DHKP',
      subtitle:
          '${widget.record.formattedNop} • ${widget.record.namaWajibPajak}',
      headerBottom: TabBar(
        controller: _tabController,
        indicatorColor: theme.colorScheme.primary,
        labelColor: theme.colorScheme.primary,
        unselectedLabelColor: isDark ? Colors.white70 : Colors.black87,
        labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        tabs: const [
          Tab(
            icon: Icon(Icons.hourglass_bottom_rounded, size: 18),
            text: 'Denda Pajak',
          ),
          Tab(
            icon: Icon(Icons.savings_outlined, size: 18),
            text: 'Cicilan Warga',
          ),
          Tab(
            icon: Icon(Icons.gavel_outlined, size: 18),
            text: 'Kalkulator AJB',
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _DendaCalculatorTab(
            record: _currentRecord,
            initialPokok: _effectivePokok,
            onPokokChanged: (pokok) => setState(() => _effectivePokok = pokok),
          ),
          _CicilanTabunganTab(
            record: _currentRecord,
            pokokPbb: _effectivePokok,
            onCekTagihan: widget.onCekTagihan,
            onRecordUpdated: _handleRecordUpdated,
          ),
          DhkpAjbCalculatorPanel(
            initialLuas: parsedLuas > 0 ? parsedLuas.toDouble() : 100.0,
            initialNjop: parsedNjop > 0 ? parsedNjop : 100000,
            nop: widget.record.formattedNop,
            namaWp: widget.record.namaWajibPajak,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// TAB 1: DENDA KETERLAMBATAN
// ============================================================================

class _DendaCalculatorTab extends StatefulWidget {
  final BlokRecord record;
  final int initialPokok;
  final ValueChanged<int> onPokokChanged;

  const _DendaCalculatorTab({
    required this.record,
    required this.initialPokok,
    required this.onPokokChanged,
  });

  @override
  State<_DendaCalculatorTab> createState() => _DendaCalculatorTabState();
}

class _DendaCalculatorTabState
    extends DhkpKeepAliveTabState<_DendaCalculatorTab> {
  late final TextEditingController _pokokPbbCtrl;
  late DateTime _jatuhTempo;
  DateTime _rencanaBayar = DateTime.now();
  double _tarifBungaBulanan = 1.0;

  @override
  void initState() {
    super.initState();
    _pokokPbbCtrl = TextEditingController(text: widget.initialPokok.toString());
    final tahunInt =
        int.tryParse(widget.record.tahunBayar.trim()) ?? DateTime.now().year;
    _jatuhTempo = DateTime(tahunInt, 8, 31);
  }

  @override
  void dispose() {
    _pokokPbbCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate({
    required DateTime initialDate,
    required ValueChanged<DateTime> onSelected,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Pilih Tanggal',
      confirmText: 'Pilih',
      cancelText: 'Batal',
    );
    if (!mounted || picked == null) return;
    setState(() => onSelected(picked));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pokok = DhkpNumericInputParser.parseInt(_pokokPbbCtrl, 50000);
    final dendaResult = PbbCalculatorHelper.calculateDenda(
      pokokPbb: pokok,
      jatuhTempo: _jatuhTempo,
      rencanaBayar: _rencanaBayar,
      tarifBungaPerBulan: _tarifBungaBulanan,
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _pokokPbbCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Pokok Ketetapan PBB (Rp)',
            border: OutlineInputBorder(),
            isDense: true,
            prefixIcon: Icon(Icons.receipt_outlined),
          ),
          onChanged: (_) {
            setState(() {});
            widget.onPokokChanged(
              DhkpNumericInputParser.parseInt(
                _pokokPbbCtrl,
                widget.record.jumlahPbbValue,
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _DateFieldTile(
                label: 'Tgl Jatuh Tempo',
                icon: Icons.event_busy_outlined,
                date: _jatuhTempo,
                onTap: () => _pickDate(
                  initialDate: _jatuhTempo,
                  onSelected: (d) => _jatuhTempo = d,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _DateFieldTile(
                label: 'Tgl Rencana Bayar',
                icon: Icons.event_available_outlined,
                date: _rencanaBayar,
                onTap: () => _pickDate(
                  initialDate: _rencanaBayar,
                  onSelected: (d) => _rencanaBayar = d,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SegmentedButton<double>(
          segments: const [
            ButtonSegment(
              value: 1.0,
              label: Text(
                '1.0% / bln (UU HKPD)',
                style: TextStyle(fontSize: 11),
              ),
            ),
            ButtonSegment(
              value: 2.0,
              label: Text(
                '2.0% / bln (Perda Lama)',
                style: TextStyle(fontSize: 11),
              ),
            ),
          ],
          selected: {_tarifBungaBulanan},
          onSelectionChanged: (set) =>
              setState(() => _tarifBungaBulanan = set.first),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: dendaResult.tepatWaktu
                ? (isDark ? const Color(0xFF18331A) : const Color(0xFFE8F5E9))
                : (isDark ? const Color(0xFF3B1E1E) : const Color(0xFFFFEBEE)),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: dendaResult.tepatWaktu
                  ? Colors.green.shade600
                  : Colors.red.shade700,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    dendaResult.tepatWaktu
                        ? '✅ BEBAS DENDA (TEPAT WAKTU)'
                        : '⚠️ TERKENA DENDA (${dendaResult.bulanKeterlambatan} BULAN)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: dendaResult.tepatWaktu
                          ? (isDark
                                ? Colors.green.shade300
                                : Colors.green.shade900)
                          : (isDark
                                ? Colors.red.shade300
                                : Colors.red.shade900),
                    ),
                  ),
                  if (!dendaResult.tepatWaktu)
                    Text(
                      '+${dendaResult.totalPersenDenda.toStringAsFixed(1)}%',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.red,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                formatRupiah(dendaResult.totalBayar),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: dendaResult.tepatWaktu
                      ? (isDark ? Colors.green.shade200 : Colors.green.shade900)
                      : (isDark ? Colors.red.shade200 : Colors.red.shade900),
                ),
              ),
              const Divider(height: 16),
              DhkpCalculatorSummaryRow(
                label: 'Pokok Ketetapan:',
                value: formatRupiah(dendaResult.pokokPbb),
              ),
              const SizedBox(height: 4),
              DhkpCalculatorSummaryRow(
                label: 'Sanksi Bunga/Denda:',
                value: formatRupiah(dendaResult.nominalDenda),
                labelColor: dendaResult.nominalDenda > 0 ? Colors.red : null,
                valueColor: dendaResult.nominalDenda > 0 ? Colors.red : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        DhkpCopyShareBar(
          buildText: () => PbbCalculatorHelper.formatWhatsAppDenda(
            nop: widget.record.formattedNop,
            namaWp: widget.record.namaWajibPajak,
            dendaResult: dendaResult,
          ),
          copyButtonLabel: 'Salin Rincian WA',
          clipboardLabel: 'Rincian Denda Wajib Pajak',
          shareTitle: 'Rincian Denda PBB',
        ),
      ],
    );
  }
}

class _DateFieldTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final DateTime date;
  final VoidCallback onTap;

  const _DateFieldTile({
    required this.label,
    required this.icon,
    required this.date,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
          prefixIcon: Icon(icon),
        ),
        child: Text(
          '${date.day}/${date.month}/${date.year}',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
      ),
    );
  }
}

// ============================================================================
// TAB 2: CICILAN & TABUNGAN WARGA
// ============================================================================

class _CicilanTabunganTab extends StatefulWidget {
  final BlokRecord record;
  final int pokokPbb;
  final VoidCallback? onCekTagihan;
  final ValueChanged<BlokRecord> onRecordUpdated;

  const _CicilanTabunganTab({
    required this.record,
    required this.pokokPbb,
    required this.onRecordUpdated,
    this.onCekTagihan,
  });

  @override
  State<_CicilanTabunganTab> createState() => _CicilanTabunganTabState();
}

class _CicilanTabunganTabState
    extends DhkpKeepAliveTabState<_CicilanTabunganTab> {
  static const List<(String, int)> _quickNominalChips = [
    ('+10 rb', 10000),
    ('+25 rb', 25000),
    ('+50 rb', 50000),
    ('+100 rb', 100000),
  ];

  late BlokRecord _currentRecord;
  late PbbTabunganModel _tabungan;
  late final TextEditingController _nominalMutasiCtrl;
  late final TextEditingController _catatanTabunganCtrl;
  String _cicilanFrekuensi = 'Mingguan';
  int _cicilanDurasiBulan = 6;

  @override
  void initState() {
    super.initState();
    _currentRecord = widget.record;
    final defaultTarget = _currentRecord.jumlahPbbValue > 0
        ? _currentRecord.jumlahPbbValue
        : 50000;
    _tabungan = PbbTabunganHelper.extractTabungan(
      _currentRecord.catatan,
      defaultTarget: defaultTarget,
    );
    _nominalMutasiCtrl = TextEditingController();
    _catatanTabunganCtrl = TextEditingController(text: _tabungan.catatan);
  }

  @override
  void dispose() {
    _nominalMutasiCtrl.dispose();
    _catatanTabunganCtrl.dispose();
    super.dispose();
  }

  void _updateTabunganState(
    PbbTabunganModel newTabungan, {
    String? successMessage,
    String? errorMessage,
  }) {
    if (errorMessage != null) {
      if (mounted) {
        DhkpClipboardHelper.showFeedbackSnackBar(
          context,
          message: errorMessage,
          isError: true,
        );
      }
      return;
    }

    final cleanNote = PbbTabunganHelper.cleanCatatan(_currentRecord.catatan);
    final encoded = PbbTabunganHelper.encodeCatatanWithTabungan(
      cleanNote,
      newTabungan,
    );
    final updated = _currentRecord.copyWith(catatan: encoded);

    setState(() {
      _currentRecord = updated;
      _tabungan = newTabungan;
    });
    widget.onRecordUpdated(updated);

    if (successMessage != null && mounted) {
      DhkpClipboardHelper.showFeedbackSnackBar(
        context,
        message: successMessage,
      );
    }
  }

  void _tambahTabungan(int nominal, {String keterangan = ''}) {
    if (nominal <= 0) {
      _updateTabunganState(
        _tabungan,
        errorMessage: 'Masukkan nominal setoran yang valid (> 0)',
      );
      return;
    }
    final ket = keterangan.trim().isNotEmpty
        ? keterangan.trim()
        : 'Setoran tabungan cicilan';
    final mutasi = PbbTabunganMutasi(
      nominal: nominal,
      tanggal: DhkpNumericInputParser.formatNow(),
      keterangan: ket,
    );
    final updatedTabungan = _tabungan.setor(nominal, mutasi: mutasi);
    _nominalMutasiCtrl.clear();
    _updateTabunganState(
      updatedTabungan,
      successMessage:
          'Berhasil setor ${formatRupiah(nominal)} ke celengan warga!',
    );
  }

  void _kurangTabungan(
    int nominal, {
    bool tarikSemua = false,
    String keterangan = '',
  }) {
    final nominalTarik = tarikSemua ? _tabungan.saldo : nominal;
    if (nominalTarik <= 0) {
      _updateTabunganState(
        _tabungan,
        errorMessage: 'Saldo tabungan saat ini Rp 0',
      );
      return;
    }
    if (nominalTarik > _tabungan.saldo) {
      _updateTabunganState(
        _tabungan,
        errorMessage:
            'Saldo tabungan tidak mencukupi (Tersedia: ${formatRupiah(_tabungan.saldo)})',
      );
      return;
    }
    final ket = keterangan.trim().isNotEmpty
        ? keterangan.trim()
        : (tarikSemua
              ? 'Tarik seluruh sisa tabungan'
              : 'Penarikan tabungan warga');
    final mutasi = PbbTabunganMutasi(
      nominal: -nominalTarik,
      tanggal: DhkpNumericInputParser.formatNow(),
      keterangan: ket,
    );
    final updatedTabungan = _tabungan.tarik(nominalTarik, mutasi: mutasi);
    _nominalMutasiCtrl.clear();
    _updateTabunganState(
      updatedTabungan,
      successMessage:
          'Berhasil menarik ${formatRupiah(nominalTarik)} dari tabungan!',
    );
  }

  void _simpanCatatanTabunganSaja() {
    final updatedTabungan = _tabungan.copyWith(
      catatan: _catatanTabunganCtrl.text.trim(),
    );
    _updateTabunganState(
      updatedTabungan,
      successMessage: 'Catatan tabungan cicilan berhasil disimpan!',
    );
  }

  void _pilihAlokasiKelebihan(PbbKelebihanAlokasi alokasi) {
    _updateTabunganState(
      _tabungan.copyWith(kelebihanAlokasi: alokasi),
      successMessage: 'Alokasi kelebihan dicatat: ${alokasi.label}',
    );
  }

  void _simpanTandaTanganWp(List<List<int>> strokes) {
    final updated = _tabungan.copyWith(
      tandaTanganStrokes: strokes,
      tandaTanganWaktu: DhkpNumericInputParser.formatNow(),
    );
    _updateTabunganState(
      updated,
      successMessage: 'Tanda tangan digital WP berhasil disimpan!',
    );
  }

  void _hapusTandaTanganWp() {
    if (_tabungan.hasTandaTangan) {
      _updateTabunganState(
        _tabungan.copyWith(clearTandaTangan: true),
        successMessage: 'Tanda tangan digital WP dihapus.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pokok = widget.pokokPbb > 0
        ? widget.pokokPbb
        : widget.record.jumlahPbbValue;
    final cicilanResult = PbbCalculatorHelper.calculateCicilan(
      totalTagihan: _tabungan.target > 0 ? _tabungan.target : pokok,
      frekuensi: _cicilanFrekuensi,
      durasiBulan: _cicilanDurasiBulan,
    );

    final isLunas = _tabungan.isLunas;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildCelenganHeaderCard(isDark: isDark, pokok: pokok),
        const SizedBox(height: 14),
        _buildPayActionButton(isLunas),
        const SizedBox(height: 16),
        if (_tabungan.hasKelebihan) ...[
          _KelebihanAlokasiCard(
            tabungan: _tabungan,
            isDark: isDark,
            onSelectAlokasi: _pilihAlokasiKelebihan,
          ),
          const SizedBox(height: 16),
        ],
        _buildMutasiInputSection(isDark),
        const SizedBox(height: 18),
        _buildCatatanKhususCard(isDark),
        const SizedBox(height: 16),
        _buildRiwayatMutasiTile(isDark),
        const SizedBox(height: 12),
        _buildSimulasiCicilanTile(isDark, cicilanResult),
        const SizedBox(height: 16),
        _WpSignaturePad(
          savedStrokes: _tabungan.tandaTanganStrokes,
          savedTimestamp: _tabungan.tandaTanganWaktu,
          hasSavedSignature: _tabungan.hasTandaTangan,
          onSave: _simpanTandaTanganWp,
          onClear: _hapusTandaTanganWp,
          onEmptySaveAttempt: () => _updateTabunganState(
            _tabungan,
            errorMessage: 'Silakan buat tanda tangan WP pada area kanvas terlebih dahulu.',
          ),
        ),
        const SizedBox(height: 16),
        DhkpCopyShareBar(
          buildText: () => PbbTabunganHelper.formatWhatsAppTabungan(
            nop: widget.record.formattedNop,
            namaWp: widget.record.namaWajibPajak,
            tabungan: _tabungan,
          ),
          copyButtonLabel: 'Salin Rincian Tabungan',
          clipboardLabel: 'Bukti Tabungan PBB',
          shareTitle: 'Tabungan PBB Warga',
          shareTooltip: 'Bagikan ke WhatsApp',
        ),
      ],
    );
  }

  Widget _buildCelenganHeaderCard({required bool isDark, required int pokok}) {
    final isLunas = _tabungan.isLunas;
    final progressFraction = (_tabungan.persentase / 100).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isLunas
              ? (isDark
                    ? [const Color(0xFF1B4332), const Color(0xFF081C15)]
                    : [const Color(0xFFE8F5E9), const Color(0xFFC8E6C9)])
              : (isDark
                    ? [const Color(0xFF3E1F2A), const Color(0xFF1F1218)]
                    : [const Color(0xFFFCE4EC), const Color(0xFFF8BBD0)]),
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isLunas
              ? Colors.green.shade600
              : (isDark ? Colors.pink.shade700 : Colors.pink.shade300),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: (isLunas ? Colors.green : Colors.pink).withValues(
              alpha: isDark ? 0.2 : 0.15,
            ),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isLunas ? Colors.green.shade700 : Colors.pink.shade600,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isLunas ? Icons.check_circle_rounded : Icons.savings_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CELENGAN / TABUNGAN PBB WARGA',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                        color: isLunas
                            ? (isDark
                                  ? Colors.green.shade300
                                  : Colors.green.shade900)
                            : (isDark
                                  ? Colors.pink.shade200
                                  : Colors.pink.shade900),
                      ),
                    ),
                    Text(
                      _tabungan.hasKelebihan
                          ? 'Lunas + lebih ${formatRupiah(_tabungan.kelebihanSaldo)} — tentukan alokasi sisa'
                          : (isLunas
                                ? 'Alhamdulillah! Saldo Tabungan Sudah Lunas'
                                : 'Kumpulkan cicilan warga hingga cukup untuk bayar PBB'),
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
              if (_tabungan.target != pokok && pokok > 0)
                IconButton(
                  tooltip:
                      'Samakan target dengan tagihan pokok (${formatRupiah(pokok)})',
                  icon: const Icon(Icons.sync_rounded, size: 20),
                  onPressed: () {
                    final updated = _tabungan.copyWith(
                      target: pokok,
                      clearKelebihanAlokasi: _tabungan.saldo <= pokok,
                    );
                    _updateTabunganState(
                      updated,
                      successMessage:
                          'Target disesuaikan ke ${formatRupiah(pokok)}',
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Target Tagihan:',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? Colors.grey.shade300
                            : Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatRupiah(_tabungan.target),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                height: 32,
                width: 1,
                color: isDark ? Colors.white24 : Colors.black26,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Saldo Terkumpul:',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? Colors.grey.shade300
                            : Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatRupiah(_tabungan.saldo),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isLunas
                            ? (isDark
                                  ? Colors.green.shade400
                                  : Colors.green.shade800)
                            : (isDark
                                  ? Colors.pink.shade300
                                  : Colors.pink.shade800),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progressFraction,
              minHeight: 10,
              backgroundColor: isDark ? Colors.black38 : Colors.black12,
              valueColor: AlwaysStoppedAnimation<Color>(
                isLunas ? Colors.green.shade600 : Colors.pink.shade500,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  _tabungan.hasKelebihan
                      ? 'LUNAS + LEBIH ${formatRupiah(_tabungan.kelebihanSaldo)}'
                      : (isLunas
                            ? 'LUNAS (100%)'
                            : 'Kurang: ${formatRupiah(_tabungan.sisaKekurangan)}'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isLunas
                        ? (isDark
                              ? Colors.green.shade300
                              : Colors.green.shade800)
                        : (isDark
                              ? Colors.orange.shade300
                              : Colors.orange.shade900),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: _tabungan.hasKelebihan
                    ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
                    : EdgeInsets.zero,
                decoration: _tabungan.hasKelebihan
                    ? BoxDecoration(
                        color: isDark
                            ? Colors.teal.shade800
                            : Colors.teal.shade100,
                        borderRadius: BorderRadius.circular(6),
                      )
                    : null,
                child: Text(
                  '${_tabungan.persentase.toStringAsFixed(1)}%',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _tabungan.hasKelebihan
                        ? (isDark ? Colors.teal.shade200 : Colors.teal.shade900)
                        : (isDark ? Colors.white70 : Colors.black87),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPayActionButton(bool isLunas) {
    void openTagihan() {
      Navigator.pop(context);
      widget.onCekTagihan?.call();
    }

    if (isLunas) {
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.green.shade600.withValues(alpha: 0.55),
              blurRadius: 14,
              spreadRadius: 2,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green.shade700,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Colors.white70, width: 1.5),
            ),
            elevation: 4,
          ),
          icon: const Icon(
            Icons.verified_rounded,
            size: 22,
            color: Colors.white,
          ),
          label: const Text(
            'BAYAR PBB SEKARANG (CEK TAGIHAN)',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              letterSpacing: 0.5,
            ),
          ),
          onPressed: openTagihan,
        ),
      );
    }

    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: const Icon(Icons.open_in_new_rounded, size: 18),
      label: const Text('Buka Cek Tagihan PBB'),
      onPressed: openTagihan,
    );
  }

  Widget _buildMutasiInputSection(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Kelola Setoran & Penarikan Tabungan:',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 12,
            color: isDark ? Colors.white70 : Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _nominalMutasiCtrl,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Nominal Tabungan (Rp)',
            hintText: 'Contoh: 25000',
            prefixText: 'Rp ',
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: IconButton(
              icon: const Icon(Icons.clear, size: 18),
              onPressed: () => _nominalMutasiCtrl.clear(),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final (label, delta) in _quickNominalChips)
              ActionChip(
                visualDensity: VisualDensity.compact,
                label: Text(label),
                onPressed: () {
                  final current = DhkpNumericInputParser.parseInt(
                    _nominalMutasiCtrl,
                  );
                  _nominalMutasiCtrl.text = (current + delta).toString();
                },
              ),
            if (_tabungan.sisaKekurangan > 0)
              ActionChip(
                visualDensity: VisualDensity.compact,
                backgroundColor: isDark
                    ? Colors.teal.shade900
                    : Colors.teal.shade50,
                label: Text(
                  'Paskan Target (${formatRupiah(_tabungan.sisaKekurangan)})',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.teal.shade200 : Colors.teal.shade900,
                  ),
                ),
                onPressed: () {
                  _nominalMutasiCtrl.text = _tabungan.sisaKekurangan.toString();
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text('Setor (+)'),
                onPressed: () => _tambahTabungan(
                  DhkpNumericInputParser.parseInt(_nominalMutasiCtrl),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.orange.shade800,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.remove_circle_outline, size: 18),
                label: const Text('Tarik (-)'),
                onPressed: () => _kurangTabungan(
                  DhkpNumericInputParser.parseInt(_nominalMutasiCtrl),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Tarik Seluruh Sisa Tabungan',
              style: IconButton.styleFrom(
                backgroundColor: isDark
                    ? Colors.red.shade900.withValues(alpha: 0.5)
                    : Colors.red.shade50,
                foregroundColor: Colors.red.shade700,
              ),
              icon: const Icon(Icons.money_off_rounded, size: 18),
              onPressed: _tabungan.saldo > 0
                  ? () => _kurangTabungan(0, tarikSemua: true)
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCatatanKhususCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E242B) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.edit_note_rounded, size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Catatan Khusus Tabungan / Cicilan:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.save_rounded, size: 16),
                label: const Text('Simpan'),
                onPressed: _simpanCatatanTabunganSaja,
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _catatanTabunganCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText:
                  'Misal: Titip tiap panen / Target sebelum jatuh tempo...',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRiwayatMutasiTile(bool isDark) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      leading: const Icon(Icons.history_rounded, size: 20),
      title: Text(
        'Riwayat Transaksi Tabungan (${_tabungan.riwayat.length})',
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
      ),
      children: [
        if (_tabungan.riwayat.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Belum ada riwayat transaksi setoran/penarikan tabungan.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                fontStyle: FontStyle.italic,
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _tabungan.riwayat.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final item =
                  _tabungan.riwayat[_tabungan.riwayat.length - 1 - index];
              final isSetor = item.nominal > 0;
              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 2,
                ),
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: isSetor
                      ? Colors.green.shade100
                      : Colors.red.shade100,
                  child: Icon(
                    isSetor ? Icons.arrow_downward : Icons.arrow_upward,
                    size: 14,
                    color: isSetor
                        ? Colors.green.shade900
                        : Colors.red.shade900,
                  ),
                ),
                title: Text(
                  item.keterangan.isNotEmpty
                      ? item.keterangan
                      : (isSetor ? 'Setoran Tabungan' : 'Penarikan Dana'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  item.tanggal,
                  style: const TextStyle(fontSize: 10),
                ),
                trailing: Text(
                  '${isSetor ? '+' : ''}${formatRupiah(item.nominal)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isSetor
                        ? (isDark
                              ? Colors.green.shade400
                              : Colors.green.shade800)
                        : (isDark ? Colors.red.shade400 : Colors.red.shade800),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildSimulasiCicilanTile(
    bool isDark,
    PbbCicilanResult cicilanResult,
  ) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      leading: const Icon(Icons.calculate_outlined, size: 20),
      title: const Text(
        'Simulasi Skema Cicilan (Rekomendasi)',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _cicilanFrekuensi,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Frekuensi Setoran',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'Mingguan',
                    child: Text('Mingguan (4x/bln)'),
                  ),
                  DropdownMenuItem(
                    value: 'Bulanan',
                    child: Text('Bulanan (1x/bln)'),
                  ),
                  DropdownMenuItem(
                    value: 'Harian',
                    child: Text('Harian (30x/bln)'),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _cicilanFrekuensi = val);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _cicilanDurasiBulan,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Jangka Waktu',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: const [1, 2, 3, 4, 6, 8, 10, 12]
                    .map(
                      (m) =>
                          DropdownMenuItem(value: m, child: Text('$m Bulan')),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _cicilanDurasiBulan = val);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF162A28) : const Color(0xFFE0F2F1),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.teal.shade300),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Estimasi per ${_cicilanFrekuensi.toLowerCase()}:',
                      style: const TextStyle(fontSize: 11),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatRupiah(cicilanResult.nominalPerSetoran),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? Colors.teal.shade300
                            : Colors.teal.shade900,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${cicilanResult.jumlahKaliSetoran}x setoran\n($_cicilanDurasiBulan bulan)',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _KelebihanAlokasiCard extends StatelessWidget {
  final PbbTabunganModel tabungan;
  final bool isDark;
  final ValueChanged<PbbKelebihanAlokasi> onSelectAlokasi;

  const _KelebihanAlokasiCard({
    required this.tabungan,
    required this.isDark,
    required this.onSelectAlokasi,
  });

  @override
  Widget build(BuildContext context) {
    final selected = tabungan.kelebihanAlokasi;
    return Container(
      key: const Key('kelebihan_alokasi_card'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF132A2E) : const Color(0xFFE0F2F1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.teal.shade600 : Colors.teal.shade300,
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.account_balance_wallet_outlined,
                size: 18,
                color: isDark ? Colors.teal.shade200 : Colors.teal.shade800,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Alokasi Sisa / Kembalian (${formatRupiah(tabungan.kelebihanSaldo)})',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: isDark ? Colors.teal.shade100 : Colors.teal.shade900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Setoran mencapai ${tabungan.persentase.toStringAsFixed(1)}% dari target. Tandai peruntukan dana lebih:',
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: PbbKelebihanAlokasi.values.map((opt) {
              final isSelected = selected == opt;
              final icon = opt == PbbKelebihanAlokasi.kembalianKeWp
                  ? Icons.assignment_return_outlined
                  : Icons.volunteer_activism_outlined;
              return ChoiceChip(
                selected: isSelected,
                avatar: Icon(
                  icon,
                  size: 16,
                  color: isSelected
                      ? Colors.white
                      : (isDark ? Colors.teal.shade200 : Colors.teal.shade800),
                ),
                label: Text(opt.label),
                selectedColor: Colors.teal.shade700,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isSelected
                      ? Colors.white
                      : (isDark ? Colors.white : Colors.black87),
                ),
                onSelected: (_) => onSelectAlokasi(opt),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Text(
            selected != null ? 'Tercatat: ${selected.label}' : 'Belum dipilih — silakan pilih Dikembalikan ke WP atau Tip Petugas.',
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected != null
                  ? FontWeight.w600
                  : FontWeight.normal,
              color: selected != null
                  ? (isDark ? Colors.green.shade300 : Colors.teal.shade900)
                  : (isDark ? Colors.amber.shade200 : Colors.orange.shade900),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// KOMPONEN TERENKAPSULASI: KANVAS TANDA TANGAN DIGITAL WP
// ============================================================================

class _WpSignaturePad extends StatefulWidget {
  final List<List<int>> savedStrokes;
  final String savedTimestamp;
  final bool hasSavedSignature;
  final ValueChanged<List<List<int>>> onSave;
  final VoidCallback onClear;
  final VoidCallback onEmptySaveAttempt;

  const _WpSignaturePad({
    required this.savedStrokes,
    required this.savedTimestamp,
    required this.hasSavedSignature,
    required this.onSave,
    required this.onClear,
    required this.onEmptySaveAttempt,
  });

  @override
  State<_WpSignaturePad> createState() => _WpSignaturePadState();
}

class _WpSignaturePadState extends State<_WpSignaturePad> {
  late List<List<int>> _draftStrokes;
  List<int>? _activeStroke;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _draftStrokes = widget.savedStrokes.map((s) => List<int>.from(s)).toList();
  }

  List<int> _toNormalizedPoint(Offset localPos, Size canvasSize) {
    final nx = ((localPos.dx / canvasSize.width) * 1000).round().clamp(0, 1000);
    final ny = ((localPos.dy / canvasSize.height) * 1000).round().clamp(
      0,
      1000,
    );
    return [nx, ny];
  }

  void _startStroke(Offset localPos, Size canvasSize) {
    if (canvasSize.width <= 0 || canvasSize.height <= 0) return;
    final pt = _toNormalizedPoint(localPos, canvasSize);
    setState(() {
      _activeStroke = pt;
      _dirty = true;
    });
  }

  void _appendStroke(Offset localPos, Size canvasSize) {
    final active = _activeStroke;
    if (active == null || canvasSize.width <= 0 || canvasSize.height <= 0) {
      return;
    }
    final pt = _toNormalizedPoint(localPos, canvasSize);
    if (active.length >= 2) {
      final prevX = active[active.length - 2];
      final prevY = active[active.length - 1];
      if ((pt[0] - prevX).abs() < 6 && (pt[1] - prevY).abs() < 6) return;
    }
    setState(() {
      active.add(pt[0]);
      active.add(pt[1]);
    });
  }

  void _endStroke() {
    final active = _activeStroke;
    if (active == null) return;
    setState(() {
      if (active.length >= 2) {
        _draftStrokes.add(active);
      }
      _activeStroke = null;
    });
  }

  void _handleSave() {
    if (_draftStrokes.isEmpty) {
      widget.onEmptySaveAttempt();
      return;
    }
    final cleanStrokes = _draftStrokes
        .where((s) => s.length >= 2)
        .map((s) => List<int>.from(s))
        .toList();
    setState(() => _dirty = false);
    widget.onSave(cleanStrokes);
  }

  void _handleClear() {
    setState(() {
      _draftStrokes.clear();
      _activeStroke = null;
      _dirty = false;
    });
    widget.onClear();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasAnyStrokes = _draftStrokes.isNotEmpty || _activeStroke != null;
    final canSave =
        _draftStrokes.isNotEmpty && (_dirty || !widget.hasSavedSignature);

    final String statusLabel;
    final Color statusBg;
    final Color statusFg;
    if (widget.hasSavedSignature && !_dirty) {
      statusLabel = widget.savedTimestamp.isNotEmpty
          ? 'Tersimpan • ${widget.savedTimestamp}'
          : 'Tersimpan';
      statusBg = isDark ? Colors.green.shade900 : Colors.green.shade100;
      statusFg = isDark ? Colors.green.shade200 : Colors.green.shade900;
    } else if (_dirty) {
      statusLabel = 'Belum disimpan';
      statusBg = isDark ? Colors.amber.shade900 : Colors.amber.shade100;
      statusFg = isDark ? Colors.amber.shade200 : Colors.amber.shade900;
    } else {
      statusLabel = 'Belum ada TTD';
      statusBg = isDark ? Colors.white12 : Colors.black12;
      statusFg = isDark ? Colors.white70 : Colors.black54;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E242B) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.draw_rounded, size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Tanda Tangan Digital WP',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: statusFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Bukti persetujuan cicilan & serah terima dana dengan wajib pajak.',
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            height: 130,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: widget.hasSavedSignature && !_dirty
                    ? Colors.green.shade500
                    : Colors.blueGrey.shade300,
                width: 1.2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: LayoutBuilder(
                builder: (ctx, constraints) {
                  final canvasSize = Size(constraints.maxWidth, 130);
                  return RawGestureDetector(
                    behavior: HitTestBehavior.opaque,
                    gestures: <Type, GestureRecognizerFactory>{
                      EagerGestureRecognizer:
                          GestureRecognizerFactoryWithHandlers<
                            EagerGestureRecognizer
                          >(EagerGestureRecognizer.new, (_) {}),
                    },
                    child: Listener(
                      key: const Key('ttd_wp_canvas'),
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) =>
                          _startStroke(e.localPosition, canvasSize),
                      onPointerMove: (e) =>
                          _appendStroke(e.localPosition, canvasSize),
                      onPointerUp: (_) => _endStroke(),
                      onPointerCancel: (_) => _endStroke(),
                      child: Stack(
                        children: [
                          CustomPaint(
                            size: canvasSize,
                            painter: _TandaTanganWpPainter(
                              strokes: _draftStrokes,
                              activeStroke: _activeStroke,
                            ),
                          ),
                          if (!hasAnyStrokes)
                            Center(
                              child: IgnorePointer(
                                child: Text(
                                  'Goreskan tanda tangan WP di area ini',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade400,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('btn_hapus_ttd_wp'),
                  onPressed: (hasAnyStrokes || widget.hasSavedSignature)
                      ? _handleClear
                      : null,
                  icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                  label: const Text('Hapus TTD'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('btn_simpan_ttd_wp'),
                  onPressed: canSave ? _handleSave : null,
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Simpan TTD'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// CustomPainter untuk menggambar tanda tangan digital WP dari koordinat ternormalisasi (0..1000).
class _TandaTanganWpPainter extends CustomPainter {
  final List<List<int>> strokes;
  final List<int>? activeStroke;

  const _TandaTanganWpPainter({
    required this.strokes,
    required this.activeStroke,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final baselinePaint = Paint()
      ..color = Colors.grey.shade300
      ..strokeWidth = 1.0;
    final baselineY = size.height * 0.80;
    canvas.drawLine(
      Offset(14, baselineY),
      Offset(size.width - 14, baselineY),
      baselinePaint,
    );

    final inkPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.fill;

    final allStrokes = <List<int>>[...strokes, ?activeStroke];

    for (final pts in allStrokes) {
      if (pts.length < 2) continue;
      if (pts.length == 2) {
        final x = (pts[0] / 1000.0) * size.width;
        final y = (pts[1] / 1000.0) * size.height;
        canvas.drawCircle(Offset(x, y), 1.8, dotPaint);
        continue;
      }

      final path = Path();
      final x0 = (pts[0] / 1000.0) * size.width;
      final y0 = (pts[1] / 1000.0) * size.height;
      path.moveTo(x0, y0);

      for (int i = 2; i < pts.length - 1; i += 2) {
        final prevX = (pts[i - 2] / 1000.0) * size.width;
        final prevY = (pts[i - 1] / 1000.0) * size.height;
        final currX = (pts[i] / 1000.0) * size.width;
        final currY = (pts[i + 1] / 1000.0) * size.height;
        final midX = (prevX + currX) / 2;
        final midY = (prevY + currY) / 2;
        path.quadraticBezierTo(prevX, prevY, midX, midY);
      }

      final lastX = (pts[pts.length - 2] / 1000.0) * size.width;
      final lastY = (pts[pts.length - 1] / 1000.0) * size.height;
      path.lineTo(lastX, lastY);

      canvas.drawPath(path, inkPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TandaTanganWpPainter oldDelegate) => true;
}

// ============================================================================
// TAB 3 & STANDALONE: PANEL KALKULATOR AJB TERPADU
// ============================================================================

/// Panel kalkulator AJB & simulasi NJOP yang digunakan bersama oleh
/// Tab 3 [showNopKalkulatorDialog] dan dialog mandiri [showStandaloneAjbDialog].
class DhkpAjbCalculatorPanel extends StatefulWidget {
  final double initialLuas;
  final int initialNjop;
  final String? nop;
  final String? namaWp;
  final bool showNjopPresets;

  const DhkpAjbCalculatorPanel({
    super.key,
    this.initialLuas = 100.0,
    this.initialNjop = 100000,
    this.nop,
    this.namaWp,
    this.showNjopPresets = false,
  });

  @override
  State<DhkpAjbCalculatorPanel> createState() => _DhkpAjbCalculatorPanelState();
}

class _DhkpAjbCalculatorPanelState
    extends DhkpKeepAliveTabState<DhkpAjbCalculatorPanel> {
  static const List<int> _njopPresets = [
    50000,
    100000,
    200000,
    500000,
    1000000,
  ];

  late final TextEditingController _luasTanahCtrl;
  late final TextEditingController _njopPerM2Ctrl;

  @override
  void initState() {
    super.initState();
    _luasTanahCtrl = TextEditingController(
      text: widget.initialLuas.toStringAsFixed(0),
    );
    _njopPerM2Ctrl = TextEditingController(text: widget.initialNjop.toString());
  }

  @override
  void dispose() {
    _luasTanahCtrl.dispose();
    _njopPerM2Ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final luas = DhkpNumericInputParser.parseDouble(_luasTanahCtrl, 100);
    final njop = DhkpNumericInputParser.parseInt(_njopPerM2Ctrl, 100000);
    final ajbResult = PbbCalculatorHelper.calculateAjb(
      luas: luas,
      njopPerM2: njop,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _luasTanahCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Luas Tanah (m²)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _njopPerM2Ctrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'NJOP Tanah / m² (Rp)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          if (widget.showNjopPresets) ...[
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _njopPresets.map((nominal) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(formatRupiah(nominal)),
                      onPressed: () => setState(
                        () => _njopPerM2Ctrl.text = nominal.toString(),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          SizedBox(height: widget.showNjopPresets ? 16 : 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E2638) : const Color(0xFFE8EAF6),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.indigo.shade400),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DhkpCalculatorSummaryRow(
                  label: 'Total Nilai Transaksi / NJOP:',
                  value: formatRupiah(ajbResult.totalNilai),
                  valueFontSize: 13,
                ),
                const Divider(height: 16),
                DhkpCalculatorSummaryRow(
                  label: 'PPh (2.5%):',
                  value: formatRupiah(ajbResult.pph),
                ),
                const SizedBox(height: 4),
                DhkpCalculatorSummaryRow(
                  label: 'PPN (2.5%):',
                  value: formatRupiah(ajbResult.ppn),
                ),
                const SizedBox(height: 4),
                DhkpCalculatorSummaryRow(
                  label: ajbResult.kenaBphtb
                      ? 'BPHTB (5% - Transaksi >= 80 Jt):'
                      : 'BPHTB (Bebas / < 80 Jt):',
                  value: formatRupiah(ajbResult.bphtb),
                  labelColor: ajbResult.kenaBphtb
                      ? Colors.indigo
                      : Colors.grey.shade600,
                  valueColor: ajbResult.kenaBphtb
                      ? Colors.indigo
                      : Colors.grey.shade600,
                ),
                const Divider(height: 16),
                DhkpCalculatorSummaryRow(
                  label: 'TOTAL ESTIMASI PAJAK AJB:',
                  value: formatRupiah(ajbResult.totalBiayaPajak),
                  labelFontWeight: FontWeight.bold,
                  valueFontSize: 16,
                  valueFontWeight: FontWeight.w900,
                  valueColor: isDark
                      ? Colors.indigo.shade200
                      : Colors.indigo.shade900,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          DhkpCopyShareBar(
            buildText: () => PbbCalculatorHelper.formatWhatsAppAjb(
              nop: widget.nop,
              namaWp: widget.namaWp,
              ajbResult: ajbResult,
            ),
            copyButtonLabel: 'Salin Rincian AJB',
            clipboardLabel: 'Rincian Biaya AJB',
            shareTitle: 'Estimasi AJB & Pajak',
          ),
        ],
      ),
    );
  }
}
