import '../base_preferences_store.dart';
import '../blok_record.dart';
import '../dusun_data.dart';
import '../nop_helper.dart'
    show
        lookupKecamatanName,
        lookupKelurahanName,
        nopKecamatan,
        nopKelurahan;
import 'blok_catatan_models.dart' show semuaBlokValue;
import 'dhkp_grafik_analytics.dart';

/// Snapshot preferensi tampilan Grafik DHKP yang dimuat dari penyimpanan lokal.
class DhkpGrafikPreferences {
  final DhkpGrafikTab? activeTab;
  final ChartStyle? selectedStyle;
  final GrafikSortMode? sortMode;
  final bool? seDesaMode;
  final Set<String>? collapsedSections;
  final bool? fitColumnBars;

  const DhkpGrafikPreferences({
    this.activeTab,
    this.selectedStyle,
    this.sortMode,
    this.seDesaMode,
    this.collapsedSections,
    this.fitColumnBars,
  });
}

/// Penyimpanan preferensi tampilan Grafik DHKP berbasis [BasePreferencesStore].
///
/// Mengenkapsulasi 6 kunci preferensi grafik (tab aktif, gaya diagram, urutan,
/// mode Se-Desa, kartu terlipat, dan mode Pas Layar/Geser) agar widget UI tidak
/// mengakses [SharedPreferences] secara langsung.
class DhkpGrafikPreferencesStore extends BasePreferencesStore {
  DhkpGrafikPreferencesStore._();
  static final DhkpGrafikPreferencesStore instance =
      DhkpGrafikPreferencesStore._();

  static const prefKeyTab = 'dhkp_grafik_active_tab';
  static const prefKeyStyle = 'dhkp_grafik_chart_style';
  static const prefKeySort = 'dhkp_grafik_sort_mode';
  static const prefKeySeDesa = 'dhkp_grafik_se_desa_mode';
  static const prefKeyCollapsed = 'dhkp_grafik_collapsed_sections';
  static const prefKeyFitColumnBars = 'dhkp_grafik_fit_column_bars';

  Future<DhkpGrafikPreferences?> load() async {
    try {
      final prefs = await getPrefs();
      return DhkpGrafikPreferences(
        activeTab: _enumByName(DhkpGrafikTab.values, prefs.getString(prefKeyTab)),
        selectedStyle: _enumByName(
          ChartStyle.values,
          prefs.getString(prefKeyStyle),
        ),
        sortMode: _enumByName(
          GrafikSortMode.values,
          prefs.getString(prefKeySort),
        ),
        seDesaMode: prefs.getBool(prefKeySeDesa),
        collapsedSections: prefs.getStringList(prefKeyCollapsed)?.toSet(),
        fitColumnBars: prefs.getBool(prefKeyFitColumnBars),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> save({
    required DhkpGrafikTab activeTab,
    required ChartStyle selectedStyle,
    required GrafikSortMode sortMode,
    required bool seDesaMode,
    required Set<String> collapsedSections,
    required bool fitColumnBars,
  }) async {
    try {
      final prefs = await getPrefs();
      await prefs.setString(prefKeyTab, activeTab.name);
      await prefs.setString(prefKeyStyle, selectedStyle.name);
      await prefs.setString(prefKeySort, sortMode.name);
      await prefs.setBool(prefKeySeDesa, seDesaMode);
      await prefs.setStringList(prefKeyCollapsed, collapsedSections.toList());
      await prefs.setBool(prefKeyFitColumnBars, fitColumnBars);
    } catch (_) {}
  }

  static T? _enumByName<T extends Enum>(List<T> values, String? name) {
    if (name == null) return null;
    for (final v in values) {
      if (v.name == name) return v;
    }
    return null;
  }
}

/// Hasil resolusi cakupan wilayah & tahun aktif untuk Grafik DHKP.
class DhkpResolvedScope {
  final List<BlokRecord> murniRecords;
  final List<BlokRecord> entityRecordsAcrossYears;
  final List<BlokRecord> allScopedRecordsAcrossYears;
  final bool hasMultiDusun;
  final List<int> uniqueDusuns;
  final List<String> availableYears;
  final String primaryKecamatanCode;
  final bool hasMultipleKecamatans;
  final List<String> desaCodes;
  final bool hasMultiDesa;
  final String? effectiveDesaCode;
  final bool isKedusunanScope;
  final int? activeKedusunanNumber;

  const DhkpResolvedScope({
    required this.murniRecords,
    required this.entityRecordsAcrossYears,
    required this.allScopedRecordsAcrossYears,
    required this.hasMultiDusun,
    required this.uniqueDusuns,
    required this.availableYears,
    required this.primaryKecamatanCode,
    required this.hasMultipleKecamatans,
    required this.desaCodes,
    required this.hasMultiDesa,
    required this.effectiveDesaCode,
    this.isKedusunanScope = false,
    this.activeKedusunanNumber,
  });

  bool get isKecamatanAggregate => hasMultiDesa && effectiveDesaCode == null;
}

/// Hasil evaluasi penerapan perbandingan tahun pada [DhkpGrafikScopeController].
enum DhkpCompareYearResult { applied, noChange, insufficientYears }

/// Pengontrol domain cakupan wilayah, memoization data, validasi pembanding tahun,
/// serta resolusi seri tren bulanan untuk Grafik DHKP.
class DhkpGrafikScopeController {
  static const int maxCustomDesas = 5;
  static final RegExp _nonDigitRegex = RegExp(r'[^0-9]');

  bool seDesaMode = false;
  int? drillDownDusun;
  String? selectedDesaCode;
  String? compareYear;
  final Set<String> customCompareDesas = {};
  late String selectedTahun;

  // Cache memoization cakupan untuk mencegah komputasi ulang di setiap frame animasi (60 FPS)
  List<BlokRecord>? _cachedScopeRecords;
  int _cachedScopeRecordsLen = -1;
  int? _cachedScopeWilayah;
  String? _cachedScopeDesaCode;
  int? _cachedScopeDrillDusun;
  String? _cachedScopeTahun;
  bool? _cachedScopeDusunLocked;
  DhkpResolvedScope? _cachedScope;

  // Cache memoization hasil pengelompokan wilayah
  List<BlokRecord>? _cachedGroupInputRecords;
  bool? _cachedGroupHasMultiDusun;
  String? _cachedGroupDesaCode;
  int? _cachedGroupDrillDusun;
  bool? _cachedGroupSeDesa;
  List<DhkpGroupInfo>? _cachedUnsortedGroups;
  GrafikSortMode? _cachedSortedMode;
  DhkpGrafikTab? _cachedSortedTab;
  List<DhkpGroupInfo>? _cachedSortedGroups;

  static bool isSpecificBlok(String? selectedBlok) {
    final sb = selectedBlok?.trim();
    if (sb == null || sb.isEmpty) return false;
    return sb != semuaBlokValue && sb != 'Semua' && sb != 'Semua Blok';
  }

  static String formatBlokLabel(String blok) =>
      'Blok ${int.tryParse(blok) ?? blok}';

  static String formatKecamatanLabel(String kecCode) {
    if (kecCode.isEmpty) return 'Se-Kecamatan';
    final raw = lookupKecamatanName(kecCode).trim();
    if (raw.isEmpty) return 'Kec. $kecCode';
    final clean = raw.toLowerCase().startsWith('kec')
        ? raw.replaceFirst(RegExp(r'^kecamatan\s*', caseSensitive: false), '')
        : raw;
    final words = clean
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
    return words.isEmpty ? 'Kec. $kecCode' : 'Kec. $words';
  }

  /// Inisialisasi tahun aktif dan pembatasan cakupan kedusunan saat layar dibuat.
  void initialize({
    required List<BlokRecord> records,
    required String? widgetSelectedTahun,
    required int? selectedWilayah,
  }) {
    final availableYears = _extractSortedYears(records);
    selectedTahun =
        widgetSelectedTahun ??
        (availableYears.isNotEmpty
            ? availableYears.first
            : '${DateTime.now().year}');
    if (selectedWilayah != null || DusunData.instance.isDusunLocked) {
      drillDownDusun = null;
      seDesaMode = false;
    }
  }

  /// Menyelaraskan state cakupan dan tahun pembanding ketika properti widget berubah.
  /// Mengembalikan `(shouldAnimate, resetSelectedLabel, updatedSelectedLabel)`.
  ({bool shouldAnimate, bool updateSelectedLabel, String? newSelectedLabel})
  syncOnWidgetUpdate({
    required List<BlokRecord> oldRecords,
    required List<BlokRecord> newRecords,
    required String? oldSelectedTahun,
    required String? newSelectedTahun,
    required String? oldSelectedBlok,
    required String? newSelectedBlok,
    required int? oldSelectedWilayah,
    required int? newSelectedWilayah,
  }) {
    var shouldAnimate = false;
    var updateSelectedLabel = false;
    String? newSelectedLabel;

    if (oldSelectedTahun != newSelectedTahun && newSelectedTahun != null) {
      selectedTahun = newSelectedTahun;
      updateSelectedLabel = true;
      newSelectedLabel = null;
      shouldAnimate = true;
    } else {
      final availableYears = newRecords
          .map((r) => r.tahunBayar)
          .where((y) => y.isNotEmpty)
          .toSet();
      if (availableYears.isNotEmpty &&
          !availableYears.contains(selectedTahun)) {
        selectedTahun =
            (availableYears.toList()..sort((a, b) => b.compareTo(a))).first;
        updateSelectedLabel = true;
        newSelectedLabel = null;
        shouldAnimate = true;
      }
    }

    if (oldRecords != newRecords ||
        oldSelectedBlok != newSelectedBlok ||
        oldSelectedWilayah != newSelectedWilayah) {
      if (oldSelectedWilayah != newSelectedWilayah) {
        drillDownDusun = null;
        seDesaMode = false;
      }
      if (oldSelectedBlok != newSelectedBlok) {
        updateSelectedLabel = true;
        newSelectedLabel = isSpecificBlok(newSelectedBlok)
            ? formatBlokLabel(newSelectedBlok!)
            : null;
      } else if (oldRecords != newRecords) {
        updateSelectedLabel = true;
        newSelectedLabel = null;
        customCompareDesas.clear();
      }
      shouldAnimate = true;
    }

    if (compareYear != null) {
      final currentYears = _extractSortedYears(newRecords);
      if (currentYears.length <= 1 || !currentYears.contains(compareYear)) {
        compareYear = null;
      } else if (compareYear == selectedTahun) {
        compareYear = suggestDefaultCompareYear(currentYears);
      }
    }

    return (
      shouldAnimate: shouldAnimate,
      updateSelectedLabel: updateSelectedLabel,
      newSelectedLabel: newSelectedLabel,
    );
  }

  /// Menyelesaikan konteks cakupan wilayah dan mememoisasi hasilnya per kombinasi state.
  DhkpResolvedScope resolveScope({
    required List<BlokRecord> records,
    required int? selectedWilayah,
    required String? widgetSelectedTahun,
  }) {
    final isLocked = DusunData.instance.isDusunLocked;
    if (_cachedScope != null &&
        identical(_cachedScopeRecords, records) &&
        _cachedScopeRecordsLen == records.length &&
        _cachedScopeWilayah == selectedWilayah &&
        _cachedScopeDesaCode == selectedDesaCode &&
        _cachedScopeDrillDusun == drillDownDusun &&
        _cachedScopeTahun == selectedTahun &&
        _cachedScopeDusunLocked == isLocked) {
      return _cachedScope!;
    }

    final allMurni = records.where((r) => !r.isTargetPemda).toList();

    final kecSet = <String>{};
    for (final r in allMurni) {
      final d = r.nop.replaceAll(_nonDigitRegex, '');
      if (d.length == 18) kecSet.add(nopKecamatan(d));
    }
    final primaryKecCode = DhkpGrafikAnalytics.resolvePrimaryKecamatanCode(
      allMurni,
    );
    final hasMultipleKecamatans = kecSet.length > 1;

    // Antisipasi data lintas kecamatan: batasi tampilan grafik ke 1 kecamatan utama saja.
    final scopedKecRecords = primaryKecCode.isEmpty
        ? allMurni
        : allMurni.where((r) {
            final d = r.nop.replaceAll(_nonDigitRegex, '');
            return d.length != 18 || nopKecamatan(d) == primaryKecCode;
          }).toList();

    final desaCodes = DhkpGrafikAnalytics.resolveDesaCodesInKecamatan(
      scopedKecRecords,
      primaryKecCode,
    );
    final hasMultiDesa = desaCodes.length > 1;
    final effectiveDesaCode =
        (hasMultiDesa &&
            selectedDesaCode != null &&
            desaCodes.contains(selectedDesaCode))
        ? selectedDesaCode
        : null;

    var entityAcrossYears = scopedKecRecords;
    if (effectiveDesaCode != null) {
      entityAcrossYears = entityAcrossYears.where((r) {
        final d = r.nop.replaceAll(_nonDigitRegex, '');
        return d.length == 18 && nopKelurahan(d) == effectiveDesaCode;
      }).toList();
    }

    if (!hasMultiDesa && selectedWilayah != null) {
      final dObj = dusunByNumber(selectedWilayah);
      final dBloks = dObj?.bloks.toSet() ?? <String>{};
      if (dBloks.isNotEmpty) {
        entityAcrossYears = entityAcrossYears
            .where((r) => dBloks.contains(r.blok))
            .toList();
      }
    }

    final uniqueDusuns = <int>{};
    for (final r in entityAcrossYears) {
      for (final d in dusunList) {
        if (d.bloks.contains(r.blok)) {
          uniqueDusuns.add(d.number);
          break;
        }
      }
    }
    final hasMultiDusun = uniqueDusuns.length > 1;
    final isKedusunanScope =
        !hasMultiDesa &&
        (isLocked ||
            selectedWilayah != null ||
            (!hasMultiDusun && uniqueDusuns.length == 1));
    final activeKedusunanNumber = isKedusunanScope
        ? (isLocked
              ? DusunData.instance.lockedDusunNumber
              : (selectedWilayah ??
                    (uniqueDusuns.length == 1 ? uniqueDusuns.first : null)))
        : null;

    if (!hasMultiDesa || effectiveDesaCode != null) {
      if (!isKedusunanScope && hasMultiDusun && drillDownDusun != null) {
        final dObj = dusunByNumber(drillDownDusun!);
        final dBloks = dObj?.bloks.toSet() ?? <String>{};
        entityAcrossYears = entityAcrossYears
            .where((r) => dBloks.contains(r.blok))
            .toList();
      }
    }

    final availableYears = _extractSortedYears(scopedKecRecords);
    if (availableYears.isNotEmpty && !availableYears.contains(selectedTahun)) {
      selectedTahun =
          (widgetSelectedTahun != null &&
              availableYears.contains(widgetSelectedTahun))
          ? widgetSelectedTahun
          : availableYears.first;
    }

    var murniRecords = entityAcrossYears;
    if (availableYears.isNotEmpty) {
      murniRecords = murniRecords
          .where((r) => r.tahunBayar == selectedTahun)
          .toList();
    }

    final resolved = DhkpResolvedScope(
      murniRecords: murniRecords,
      entityRecordsAcrossYears: entityAcrossYears,
      allScopedRecordsAcrossYears: scopedKecRecords,
      hasMultiDusun: isKedusunanScope ? false : hasMultiDusun,
      uniqueDusuns: uniqueDusuns.toList()..sort(),
      availableYears: availableYears,
      primaryKecamatanCode: primaryKecCode,
      hasMultipleKecamatans: hasMultipleKecamatans,
      desaCodes: desaCodes,
      hasMultiDesa: hasMultiDesa,
      effectiveDesaCode: effectiveDesaCode,
      isKedusunanScope: isKedusunanScope,
      activeKedusunanNumber: activeKedusunanNumber,
    );

    _cachedScopeRecords = records;
    _cachedScopeRecordsLen = records.length;
    _cachedScopeWilayah = selectedWilayah;
    _cachedScopeDesaCode = selectedDesaCode;
    _cachedScopeDrillDusun = drillDownDusun;
    _cachedScopeTahun = selectedTahun;
    _cachedScopeDusunLocked = isLocked;
    _cachedScope = resolved;
    return resolved;
  }

  /// Mengelompokkan data wilayah untuk [scope] dengan memoization per tab & urutan.
  List<DhkpGroupInfo> groupData({
    required DhkpResolvedScope scope,
    required List<BlokRecord> records,
    required int? selectedWilayah,
    required DhkpGrafikTab activeTab,
    required GrafikSortMode sortMode,
    double Function(DhkpGroupInfo)? sortValueFn,
    bool applySort = true,
  }) {
    final hasMultiDusun = scope.hasMultiDusun;
    final baseMatch =
        identical(_cachedGroupInputRecords, records) &&
        _cachedGroupHasMultiDusun == hasMultiDusun &&
        _cachedGroupDesaCode == selectedDesaCode &&
        _cachedGroupDrillDusun == drillDownDusun &&
        _cachedGroupSeDesa == seDesaMode;

    if (!applySort && baseMatch && _cachedUnsortedGroups != null) {
      return _cachedUnsortedGroups!;
    }
    if (applySort &&
        baseMatch &&
        _cachedSortedGroups != null &&
        _cachedSortedMode == sortMode &&
        _cachedSortedTab == activeTab) {
      return _cachedSortedGroups!;
    }

    final primaryKec = scope.primaryKecamatanCode;
    final desaCodes = scope.desaCodes;
    final effectiveDesa = scope.effectiveDesaCode;
    final isKecLevel = desaCodes.length > 1 && effectiveDesa == null;
    final isKedusunanScope =
        desaCodes.length <= 1 &&
        (DusunData.instance.isDusunLocked ||
            selectedWilayah != null ||
            !hasMultiDusun);
    final groupByDusun =
        hasMultiDusun &&
        !isKedusunanScope &&
        drillDownDusun == null &&
        !seDesaMode;

    final List<DhkpGroupInfo> computed;
    if (isKecLevel) {
      computed = DhkpGrafikAnalytics.groupData(
        records,
        hasMultiDusun: hasMultiDusun,
        groupByDusun: groupByDusun,
        drillDownDusun: null,
        sortMode: sortMode,
        sortValueFn: sortValueFn,
        applySort: applySort,
        seDesaMode: seDesaMode,
        groupByDesa: !seDesaMode,
        singleEntityLabel: formatKecamatanLabel(primaryKec),
      );
    } else {
      final singleLabel = effectiveDesa != null
          ? DhkpGrafikAnalytics.formatDesaLabel(effectiveDesa)
          : (isKedusunanScope ? 'Se-Kedusunan' : 'Se-Desa');

      computed = DhkpGrafikAnalytics.groupData(
        records,
        hasMultiDusun: isKedusunanScope ? false : hasMultiDusun,
        groupByDusun: groupByDusun,
        drillDownDusun: isKedusunanScope ? null : drillDownDusun,
        sortMode: sortMode,
        sortValueFn: sortValueFn,
        applySort: applySort,
        seDesaMode: isKedusunanScope
            ? seDesaMode
            : (seDesaMode && drillDownDusun == null),
        singleEntityLabel: singleLabel,
      );
    }

    if (!baseMatch) {
      _cachedGroupInputRecords = records;
      _cachedGroupHasMultiDusun = hasMultiDusun;
      _cachedGroupDesaCode = selectedDesaCode;
      _cachedGroupDrillDusun = drillDownDusun;
      _cachedGroupSeDesa = seDesaMode;
      _cachedUnsortedGroups = null;
      _cachedSortedGroups = null;
    }
    if (!applySort) {
      _cachedUnsortedGroups = computed;
    } else {
      _cachedSortedMode = sortMode;
      _cachedSortedTab = activeTab;
      _cachedSortedGroups = computed;
    }
    return computed;
  }

  String formatGaugeScopeTitle(
    DhkpResolvedScope scope,
    List<BlokRecord> murniRecords,
    int distinctBlokCount,
  ) {
    if (scope.isKecamatanAggregate) {
      return formatKecamatanLabel(scope.primaryKecamatanCode);
    }
    final kelCode =
        scope.effectiveDesaCode ??
        (scope.desaCodes.length == 1 ? scope.desaCodes.first : null);
    var base = 'Realisasi DHKP';
    if (kelCode != null) {
      final raw = lookupKelurahanName(
        kelCode,
        kecamatanCode: scope.primaryKecamatanCode,
      ).trim();
      if (raw.isNotEmpty) {
        base = raw.startsWith('Desa ') || raw.startsWith('Kel')
            ? raw
            : 'Desa ${raw[0].toUpperCase()}${raw.substring(1).toLowerCase()}';
      }
    }
    if (scope.isKedusunanScope) {
      final dusunNum = scope.activeKedusunanNumber;
      final kedusunanTitle = dusunNum != null
          ? '$base • Dusun $dusunNum'
          : '$base • Kedusunan';
      if (distinctBlokCount == 1 && murniRecords.isNotEmpty) {
        return '$kedusunanTitle • ${formatBlokLabel(murniRecords.first.blok)}';
      }
      return kedusunanTitle;
    }
    if (drillDownDusun != null) {
      return '$base • Dusun $drillDownDusun';
    }
    if (distinctBlokCount == 1 && murniRecords.isNotEmpty) {
      return '$base • ${formatBlokLabel(murniRecords.first.blok)}';
    }
    return base;
  }

  ({String? label, List<BlokRecord>? records}) resolvePreviousYearData(
    DhkpResolvedScope scope,
  ) {
    if (scope.availableYears.length <= 1 || selectedTahun.isEmpty) {
      return (label: null, records: null);
    }
    final activeIdx = scope.availableYears.indexOf(selectedTahun);
    if (activeIdx < 0 || activeIdx + 1 >= scope.availableYears.length) {
      return (label: null, records: null);
    }
    final prevLabel = scope.availableYears[activeIdx + 1];
    final prevRecords = scope.entityRecordsAcrossYears
        .where((r) => r.tahunBayar == prevLabel)
        .toList();
    return (label: prevLabel, records: prevRecords);
  }

  bool canCompareYearsForScope(
    DhkpResolvedScope ctx, {
    required bool isSpecificBlokFiltered,
  }) {
    if (ctx.availableYears.length <= 1) return false;
    if (ctx.isKecamatanAggregate) return seDesaMode;
    if (ctx.isKedusunanScope) return seDesaMode || isSpecificBlokFiltered;
    if (drillDownDusun != null) return true;
    if (seDesaMode) return true;
    final distinctBloks = ctx.entityRecordsAcrossYears
        .map((r) => r.blok)
        .toSet();
    return !ctx.hasMultiDusun && distinctBloks.length <= 1;
  }

  String? resolveValidCompareYear(List<String> availableYears) {
    final target = compareYear;
    if (target == null ||
        target == selectedTahun ||
        !availableYears.contains(target)) {
      return null;
    }
    return target;
  }

  String? suggestDefaultCompareYear(List<String> availableYears) {
    final candidates = availableYears
        .where((y) => y != selectedTahun)
        .toList();
    if (candidates.isEmpty) return null;
    final selectedInt = int.tryParse(selectedTahun);
    for (final y in candidates) {
      final yInt = int.tryParse(y);
      if (selectedInt != null && yInt != null) {
        if (yInt < selectedInt) return y;
      } else if (y.compareTo(selectedTahun) < 0) {
        return y;
      }
    }
    return candidates.last;
  }

  DhkpCompareYearResult applyCompareYear(
    String? year, {
    required DhkpResolvedScope scope,
    required bool isSpecificBlokFiltered,
  }) {
    if (year == null) {
      if (compareYear == null) return DhkpCompareYearResult.noChange;
      compareYear = null;
      return DhkpCompareYearResult.applied;
    }

    if (scope.availableYears.length <= 1) {
      return DhkpCompareYearResult.insufficientYears;
    }

    final validTarget = year == selectedTahun
        ? suggestDefaultCompareYear(scope.availableYears)
        : (scope.availableYears.contains(year) ? year : null);
    if (validTarget == null) return DhkpCompareYearResult.noChange;

    final canCompare = canCompareYearsForScope(
      scope,
      isSpecificBlokFiltered: isSpecificBlokFiltered,
    );
    if (!canCompare) {
      drillDownDusun = null;
      seDesaMode = true;
    }
    compareYear = validTarget;
    return DhkpCompareYearResult.applied;
  }

  List<DhkpTrendSeries> buildTrendSeriesForScope(
    DhkpResolvedScope ctx, {
    required bool isDark,
    required bool isSpecificBlokFiltered,
  }) {
    final canCompare = canCompareYearsForScope(
      ctx,
      isSpecificBlokFiltered: isSpecificBlokFiltered,
    );
    final activeCompareYear = canCompare
        ? resolveValidCompareYear(ctx.availableYears)
        : null;
    if (activeCompareYear != null) {
      return DhkpGrafikAnalytics.buildYearComparisonSeries(
        entityRecords: ctx.entityRecordsAcrossYears,
        primaryYear: selectedTahun,
        compareYears: [selectedTahun, activeCompareYear],
        isDark: isDark,
        maxYears: 2,
      );
    }

    if (ctx.isKecamatanAggregate) {
      if (seDesaMode) {
        final label = formatKecamatanLabel(ctx.primaryKecamatanCode);
        return _buildSingleEntitySeries(
          ctx,
          id: 'kec:$label',
          label: label,
          isDark: isDark,
        );
      }
      return DhkpGrafikAnalytics.buildDesaMonthlySeries(
        records: ctx.murniRecords,
        tahun: selectedTahun,
        isDark: isDark,
        customDesas: customCompareDesas,
        maxDesas: maxCustomDesas,
      );
    }

    if (drillDownDusun != null && ctx.hasMultiDusun) {
      return DhkpGrafikAnalytics.buildBlokMonthlySeries(
        records: ctx.murniRecords,
        tahun: selectedTahun,
        isDark: isDark,
        dusunNumber: drillDownDusun,
      );
    }

    if (seDesaMode) {
      final label = ctx.effectiveDesaCode != null
          ? DhkpGrafikAnalytics.formatDesaLabel(ctx.effectiveDesaCode!)
          : (ctx.isKedusunanScope
                ? 'Se-Kedusunan ($selectedTahun)'
                : 'Se-Desa ($selectedTahun)');
      return _buildSingleEntitySeries(
        ctx,
        id: 'desa:$label',
        label: label,
        isDark: isDark,
      );
    }

    if (ctx.hasMultiDusun) {
      return DhkpGrafikAnalytics.buildMultiDusunMonthlySeries(
        records: ctx.murniRecords,
        tahun: selectedTahun,
        isDark: isDark,
      );
    }

    return DhkpGrafikAnalytics.buildBlokMonthlySeries(
      records: ctx.murniRecords,
      tahun: selectedTahun,
      isDark: isDark,
      dusunNumber:
          ctx.activeKedusunanNumber ??
          (ctx.uniqueDusuns.length == 1 ? ctx.uniqueDusuns.first : null),
    );
  }

  List<DhkpTrendSeries> _buildSingleEntitySeries(
    DhkpResolvedScope ctx, {
    required String id,
    required String label,
    required bool isDark,
  }) {
    final single = DhkpGrafikAnalytics.buildYearComparisonSeries(
      entityRecords: ctx.entityRecordsAcrossYears,
      primaryYear: selectedTahun,
      compareYears: [selectedTahun],
      isDark: isDark,
      maxYears: 1,
    );
    if (single.isEmpty) return single;
    final s = single.first;
    return [
      DhkpTrendSeries(
        id: id,
        label: label,
        monthlyNominal: s.monthlyNominal,
        monthlyCounts: s.monthlyCounts,
        totalNominal: s.totalNominal,
        totalCount: s.totalCount,
        color: s.color,
        isPrimary: true,
        isDashed: false,
      ),
    ];
  }

  static List<String> _extractSortedYears(List<BlokRecord> records) =>
      records
          .map((r) => r.tahunBayar)
          .where((y) => y.isNotEmpty)
          .toSet()
          .toList()
        ..sort((a, b) => b.compareTo(a));
}
