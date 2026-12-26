import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../blok_data_store.dart';
import '../blok_record.dart';
import '../blok_report_exporter.dart';
import '../dkhp_package_helper.dart';
import '../download_helper.dart';
import '../dusun_data.dart';
import '../native_file_helper.dart';
import '../operator_mode_store.dart';
import '../user_friendly_error.dart';
import 'blok_catatan_models.dart';

/// Kontrak strategi pengiriman berkas laporan DHKP (Unduh lokal / Bagikan).
abstract interface class DhkpReportDeliveryStrategy {
  String get dialogTitle;
  String get actionButtonLabel;
  IconData get actionIcon;
  String get emptyDataMessage;
  String get errorPrefix;

  String buildBusyMessage(BlokExportFormat format);

  /// Mengirimkan berkas hasil ekspor dan mengembalikan pesan notifikasi
  /// opsional untuk ditampilkan di SnackBar.
  Future<String?> deliver(Uint8List bytes, String fileName);
}

/// Strategi penyimpanan berkas laporan DHKP ke penyimpanan perangkat.
final class DownloadDhkpReportStrategy implements DhkpReportDeliveryStrategy {
  const DownloadDhkpReportStrategy();

  @override
  String get dialogTitle => 'Unduh Laporan DHKP';

  @override
  String get actionButtonLabel => 'Unduh Berkas';

  @override
  IconData get actionIcon => Icons.download_rounded;

  @override
  String get emptyDataMessage => 'Belum ada data untuk diunduh.';

  @override
  String get errorPrefix => 'Gagal membuat laporan';

  @override
  String buildBusyMessage(BlokExportFormat format) =>
      'Menyusun berkas ${format.label}...';

  @override
  Future<String?> deliver(Uint8List bytes, String fileName) async {
    final location = await DownloadHelper.saveBytes(bytes, fileName);
    if (location == null) return null;
    return 'Laporan tersimpan: ${friendlyFileName(location)}';
  }
}

/// Strategi berbagi berkas laporan DHKP melalui share sheet sistem.
final class ShareDhkpReportStrategy implements DhkpReportDeliveryStrategy {
  const ShareDhkpReportStrategy();

  @override
  String get dialogTitle => 'Bagikan Laporan DHKP';

  @override
  String get actionButtonLabel => 'Bagikan Berkas';

  @override
  IconData get actionIcon => Icons.share_rounded;

  @override
  String get emptyDataMessage => 'Belum ada data untuk dibagikan.';

  @override
  String get errorPrefix => 'Gagal membagikan laporan';

  @override
  String buildBusyMessage(BlokExportFormat format) =>
      'Menyiapkan berkas ${format.label} untuk dibagikan...';

  @override
  Future<String?> deliver(Uint8List bytes, String fileName) async {
    await NativeFileHelper.shareBytes(
      bytes: bytes,
      fileName: fileName,
      mimeType: DownloadHelper.mimeTypeFor(fileName),
    );
    return null;
  }
}

/// Potongan halaman tabel DHKP yang telah divalidasi batas indeksnya.
class BlokCatatanPageSlice {
  final List<BlokRecord> records;
  final int startIndex;
  final int endIndex;
  final int totalRecords;
  final int safePage;
  final int totalPages;
  final int rowsPerPage;

  const BlokCatatanPageSlice({
    required this.records,
    required this.startIndex,
    required this.endIndex,
    required this.totalRecords,
    required this.safePage,
    required this.totalPages,
    required this.rowsPerPage,
  });
}

/// Controller terenkapsulasi untuk layar Buku Catatan Blok (`BlokCatatanScreen`).
///
/// Menyatukan state cakupan wilayah/blok/tahun, pipeline penyaringan & metrik
/// tunggal ([_recomputeFilteredState]), paginasi, multi-filter kategori,
/// serta cache direktori foto STTS.
class BlokCatatanController extends ChangeNotifier {
  bool _disposed = false;
  bool _loading = true;
  bool _busy = false;
  String _busyMessage = 'Memuat data DHKP...';
  IconData _busyIcon = Icons.sync_rounded;
  bool _isOperator = false;

  List<String> _allBloks = const [];
  List<String> _bloks = const [];
  Set<String> _whitelist = const {};
  String? _selectedBlok;
  String _selectedTahun = '${DateTime.now().year}';
  int? _selectedWilayah;

  Set<DhkpKategoriFilter> _activeKategoris = Set<DhkpKategoriFilter>.from(
    DhkpKategoriFilter.specificValues,
  );
  BlokSortBy _sortBy = BlokSortBy.blokWilayah;

  List<BlokRecord> _records = const [];
  List<BlokRecord> _rawScopeRecords = const [];
  List<BlokRecord> _rawMultiYearRecords = const [];
  List<BlokRecord> _allScopeRecords = const [];
  List<BlokRecord> _grafikScopeRecords = const [];
  DhkpSummaryMetrics _summaryMetrics = const DhkpSummaryMetrics();

  bool _tampilkanGrafik = false;
  int _rowsPerPage = 50;
  int _currentPage = 0;
  String _searchQuery = '';
  Set<String> _cachedPhotoFileNames = const {};
  Directory? _photosDir;

  bool get loading => _loading;
  bool get busy => _busy;
  String get busyMessage => _busyMessage;
  IconData get busyIcon => _busyIcon;
  bool get isOperator => _isOperator;
  List<String> get allBloks => _allBloks;
  List<String> get bloks => _bloks;
  Set<String> get whitelist => _whitelist;
  String? get selectedBlok => _selectedBlok;
  String get selectedTahun => _selectedTahun;
  int? get selectedWilayah => _selectedWilayah;
  Set<DhkpKategoriFilter> get activeKategoris => _activeKategoris;
  BlokSortBy get sortBy => _sortBy;
  List<BlokRecord> get records => _records;
  List<BlokRecord> get allScopeRecords => _allScopeRecords;
  List<BlokRecord> get grafikScopeRecords => _grafikScopeRecords;
  DhkpSummaryMetrics get summaryMetrics => _summaryMetrics;
  bool get tampilkanGrafik => _tampilkanGrafik;
  int get rowsPerPage => _rowsPerPage;
  int get currentPage => _currentPage;
  String get searchQuery => _searchQuery;

  bool get sembunyikanNihil =>
      !_activeKategoris.contains(DhkpKategoriFilter.nihil);

  bool get isSemuaKategoriActive =>
      _activeKategoris.containsAll(DhkpKategoriFilter.specificValues);

  DhkpKategoriFilter? get kategoriFilter => isSemuaKategoriActive
      ? DhkpKategoriFilter.semua
      : (_activeKategoris.length == 1 ? _activeKategoris.first : null);

  String get activeKategoriSummaryLabel {
    if (isSemuaKategoriActive) return DhkpKategoriFilter.semua.label;
    if (_activeKategoris.isEmpty) return 'Tidak Ada (0)';
    final ordered = DhkpKategoriFilter.specificValues
        .where(_activeKategoris.contains)
        .map((k) => k.label)
        .toList();
    if (ordered.length <= 2) return ordered.join(', ');
    return '${ordered.length} Kategori';
  }

  bool get isInitialLoadingView => _loading || (_busy && _allBloks.isEmpty);

  bool get isEmptyState =>
      _allBloks.isEmpty || (!_isOperator && _bloks.isEmpty);

  bool get hasAnyData => _records.isNotEmpty || _allScopeRecords.isNotEmpty;

  /// Aturan FLAG_SECURE: aktif di tampilan tabel ketika data sudah termuat,
  /// nonaktif pada tampilan grafik atau saat belum ada data.
  bool get shouldSecureScreen => !_tampilkanGrafik && hasAnyData;

  List<BlokRecord> get effectiveGrafikRecords {
    if (_grafikScopeRecords.isNotEmpty) return _grafikScopeRecords;
    if (_allScopeRecords.isNotEmpty) return _allScopeRecords;
    return _records;
  }

  String resolveScopeTitle({String allDesaLabel = 'Semua Blok'}) {
    if (_selectedBlok == null || _selectedBlok == semuaBlokValue) {
      return _selectedWilayah != null
          ? 'Dusun $_selectedWilayah'
          : allDesaLabel;
    }
    return 'Blok $_selectedBlok';
  }

  BlokCatatanPageSlice get currentPageSlice {
    final totalRecords = _records.length;
    final totalPages = _rowsPerPage > 0
        ? (totalRecords == 0 ? 1 : ((totalRecords - 1) ~/ _rowsPerPage) + 1)
        : 1;
    final safePage = _currentPage.clamp(0, totalPages > 0 ? totalPages - 1 : 0);
    final startIndex = _rowsPerPage > 0 ? safePage * _rowsPerPage : 0;
    final endIndex = _rowsPerPage > 0
        ? ((safePage + 1) * _rowsPerPage > totalRecords
              ? totalRecords
              : (safePage + 1) * _rowsPerPage)
        : totalRecords;
    final pagedRecords = totalRecords == 0
        ? const <BlokRecord>[]
        : _records.sublist(startIndex, endIndex);

    return BlokCatatanPageSlice(
      records: pagedRecords,
      startIndex: startIndex,
      endIndex: endIndex,
      totalRecords: totalRecords,
      safePage: safePage,
      totalPages: totalPages,
      rowsPerPage: _rowsPerPage,
    );
  }

  File? findCachedPhotoSync(BlokRecord record) {
    final dir = _photosDir;
    if (dir == null || _cachedPhotoFileNames.isEmpty) return null;
    return DhkpPackageHelper.findPhotoForNopSync(
      record.nop,
      customFileName: record.namaFoto,
      photosDir: dir,
      cachedNames: _cachedPhotoFileNames,
    );
  }

  List<String> resolveAvailableBloksForBatchCheck() {
    final List<String> availableBloks;
    if (DusunData.instance.isDusunLocked &&
        DusunData.instance.lockedDusunNumber != null) {
      final d = dusunByNumber(DusunData.instance.lockedDusunNumber!);
      final bloks = d?.bloks ?? DusunData.instance.scope.allowedBloks;
      availableBloks = bloks.where(_allBloks.contains).toList();
    } else if (_selectedWilayah != null) {
      final d = dusunByNumber(_selectedWilayah!);
      final bloks = d?.bloks ?? _bloks;
      availableBloks = bloks.where(_allBloks.contains).toList();
    } else {
      availableBloks = List<String>.from(_allBloks);
    }

    availableBloks.sort(
      (a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0),
    );
    return availableBloks;
  }

  void setBusy(bool busy, {String? message, IconData? icon}) {
    _busy = busy;
    if (message != null) _busyMessage = message;
    if (icon != null) _busyIcon = icon;
    _notifySafely();
  }

  void setBusyMessage(String message) {
    _busyMessage = message;
    _notifySafely();
  }

  Future<void> loadInitial() async {
    final isOperator = await OperatorModeStore.instance.isEnabled();
    final allBloks = await BlokDataStore.instance.blokList();
    if (_disposed) return;

    if (DusunData.instance.isDusunLocked &&
        DusunData.instance.lockedDusunNumber != null) {
      final lockedNum = DusunData.instance.lockedDusunNumber!;
      final d = dusunByNumber(lockedNum);
      final whitelist =
          d?.bloks.toSet() ?? DusunData.instance.scope.allowedBloks.toSet();
      _isOperator = false;
      _allBloks = allBloks.where(whitelist.contains).toList();
      _bloks = _allBloks;
      _whitelist = whitelist;
      _selectedWilayah = lockedNum;
    } else {
      _isOperator = isOperator;
      _allBloks = allBloks;
      _bloks = allBloks;
      _whitelist = allBloks.toSet();
      _selectedWilayah = null;
    }
    _selectedBlok = semuaBlokValue;
    _selectedTahun = '${DateTime.now().year}';

    if (_selectedBlok != null) {
      await loadRecords();
    }
    if (_disposed) return;
    _loading = false;
    _notifySafely();
  }

  Future<void> loadRecords({
    bool setBusy = false,
    String? busyMessage,
    IconData? busyIcon,
    bool refreshPhotos = false,
  }) async {
    final blok = _selectedBlok;
    if (blok == null) return;

    if (setBusy) {
      _busy = true;
      _busyMessage = busyMessage ?? 'Memuat Data DHKP...';
      _busyIcon = busyIcon ?? Icons.sync_rounded;
      _notifySafely();
    }

    final photosDir = _photosDir ?? await DhkpPackageHelper.photosDirectory();
    final photoNames = (refreshPhotos || _cachedPhotoFileNames.isEmpty)
        ? await DhkpPackageHelper.refreshPhotoNamesCache()
        : _cachedPhotoFileNames;

    final allScope = blok == semuaBlokValue
        ? await BlokDataStore.instance.byWhitelist(
            _whitelist,
            tahun: _selectedTahun,
            sortBy: _sortBy,
          )
        : await BlokDataStore.instance.byBlok(
            blok,
            tahun: _selectedTahun,
            sortBy: _sortBy,
          );

    final allScopeMultiYear = blok == semuaBlokValue
        ? await BlokDataStore.instance.byWhitelist(_whitelist, sortBy: _sortBy)
        : await BlokDataStore.instance.byBlok(blok, sortBy: _sortBy);

    if (_disposed) return;
    _photosDir = photosDir;
    _cachedPhotoFileNames = photoNames;
    _rawScopeRecords = allScope;
    _rawMultiYearRecords = allScopeMultiYear;
    _recomputeFilteredState(resetPage: false);
    _busy = false;
    _notifySafely();
  }

  /// Pipeline tunggal 4-tahap untuk menyaring data & menghitung metrik ringkasan
  /// dari [_rawScopeRecords] dan [_rawMultiYearRecords] tanpa I/O disk.
  void _recomputeFilteredState({required bool resetPage}) {
    final filteredScope = DhkpSummaryMetrics.filterOutNihil(
      _rawScopeRecords,
      excludeNihil: sembunyikanNihil,
    );
    final filteredGrafikScope = DhkpSummaryMetrics.filterOutNihil(
      _rawMultiYearRecords,
      excludeNihil: sembunyikanNihil,
    );
    final metrics = DhkpSummaryMetrics.compute(filteredScope);
    final kategoriFiltered = DhkpSummaryMetrics.filterByKategoris(
      _rawScopeRecords,
      _activeKategoris,
    );
    final searchedRecords = DhkpSummaryMetrics.filterBySearch(
      kategoriFiltered,
      _searchQuery,
    );

    _allScopeRecords = filteredScope;
    _grafikScopeRecords = filteredGrafikScope;
    _summaryMetrics = metrics;
    _records = searchedRecords;

    if (resetPage) {
      _currentPage = 0;
    } else {
      final maxPage = _rowsPerPage > 0
          ? (searchedRecords.isEmpty
                ? 0
                : ((searchedRecords.length - 1) ~/ _rowsPerPage))
          : 0;
      if (_currentPage > maxPage) {
        _currentPage = 0;
      }
    }
  }

  Future<void> selectWilayah(int? wilayah) async {
    if (wilayah == null) {
      _selectedWilayah = null;
      _whitelist = _allBloks.toSet();
      _bloks = _allBloks;
      _selectedBlok = semuaBlokValue;
      _notifySafely();
      await loadRecords(
        setBusy: true,
        busyMessage: 'Memuat data seluruh wilayah desa...',
        busyIcon: Icons.map_outlined,
      );
      return;
    }

    final whitelist = dusunByNumber(wilayah)?.bloks.toSet() ?? {};
    _selectedWilayah = wilayah;
    _whitelist = whitelist;
    _bloks = _allBloks.where(whitelist.contains).toList();
    _selectedBlok = semuaBlokValue;
    _notifySafely();
    await loadRecords(
      setBusy: true,
      busyMessage: 'Memuat data wilayah Dusun $wilayah...',
      busyIcon: Icons.map_outlined,
    );
  }

  Future<void> selectBlok(String? blok) async {
    if (blok == null) return;
    _selectedBlok = blok;
    _currentPage = 0;
    _notifySafely();
    await loadRecords(
      setBusy: true,
      busyMessage: blok == semuaBlokValue
          ? 'Memuat data semua blok...'
          : 'Memuat data Blok ${int.tryParse(blok) ?? blok}...',
      busyIcon: Icons.grid_view_rounded,
    );
  }

  Future<void> selectTahun(String tahun) async {
    _selectedTahun = tahun;
    _currentPage = 0;
    _notifySafely();
    await loadRecords(
      setBusy: true,
      busyMessage: 'Memuat data tahun pajak $tahun...',
      busyIcon: Icons.calendar_month_outlined,
    );
  }

  Future<void> selectSort(BlokSortBy? sortBy) async {
    if (sortBy == null) return;
    _sortBy = sortBy;
    _currentPage = 0;
    _notifySafely();
    await loadRecords(
      setBusy: true,
      busyMessage: 'Mengurutkan data: ${sortBy.label}...',
      busyIcon: Icons.sort_rounded,
    );
  }

  void toggleKategori(DhkpKategoriFilter? kategori, {bool onlyThis = false}) {
    if (kategori == null) return;
    if (onlyThis && kategori != DhkpKategoriFilter.semua) {
      _activeKategoris = <DhkpKategoriFilter>{kategori};
    } else if (kategori == DhkpKategoriFilter.semua) {
      _activeKategoris = isSemuaKategoriActive
          ? <DhkpKategoriFilter>{}
          : Set<DhkpKategoriFilter>.from(DhkpKategoriFilter.specificValues);
    } else {
      final next = Set<DhkpKategoriFilter>.from(_activeKategoris);
      if (next.contains(kategori)) {
        next.remove(kategori);
      } else {
        next.add(kategori);
      }
      _activeKategoris = next;
    }
    _recomputeFilteredState(resetPage: true);
    _notifySafely();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    _recomputeFilteredState(resetPage: true);
    _notifySafely();
  }

  void setPage(int page) {
    _currentPage = page;
    _notifySafely();
  }

  void setRowsPerPage(int rows) {
    _rowsPerPage = rows;
    _currentPage = 0;
    _notifySafely();
  }

  void toggleGrafikMode() {
    _tampilkanGrafik = !_tampilkanGrafik;
    _notifySafely();
  }

  /// Data lingkup saat ini (mengikuti pilihan Blok & Tahun di layar atau [blokOverride]),
  /// selalu terurut blok+wilayah menaik agar berkas ekspor/cetak selalu baku urutannya.
  Future<List<BlokRecord>> loadScopedRecordsForExport({
    String? blokOverride,
    bool? excludeNihilOverride,
  }) async {
    final blok = blokOverride ?? _selectedBlok;
    final rawRecords = (blok == null || blok == semuaBlokValue)
        ? (_whitelist.isNotEmpty
              ? await BlokDataStore.instance.byWhitelist(
                  _whitelist,
                  tahun: _selectedTahun,
                )
              : await BlokDataStore.instance.forReport(tahun: _selectedTahun))
        : await BlokDataStore.instance.byBlok(blok, tahun: _selectedTahun);

    final records = DhkpSummaryMetrics.filterOutNihil(
      rawRecords,
      excludeNihil: excludeNihilOverride ?? sembunyikanNihil,
    );
    return DhkpSummaryMetrics.filterByKategoris(records, _activeKategoris);
  }

  Future<void> upsertAndReload(
    BlokRecord record, {
    String? busyMessage,
    IconData? busyIcon,
    bool refreshPhotos = false,
  }) async {
    if (busyMessage != null) {
      setBusy(true, message: busyMessage, icon: busyIcon);
    }
    await BlokDataStore.instance.upsert(record);
    await loadRecords(refreshPhotos: refreshPhotos);
  }

  void _notifySafely() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
