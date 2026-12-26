import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../base_table_exporter.dart';
import '../tagihan_result.dart' show formatRupiah;
import '../unity_lerp_widgets.dart' show unityLerp;
import 'dhkp_chart_widgets.dart';
import 'dhkp_grafik_analytics.dart';
import 'dhkp_grafik_controller.dart';

/// Deskriptor bagian grafik yang digunakan saat mencetak/mengekspor tab aktif.
class DhkpPrintDescriptor {
  final String sectionKey;
  final String title;
  final String subtitle;

  const DhkpPrintDescriptor({
    required this.sectionKey,
    required this.title,
    required this.subtitle,
  });
}

/// Metadata kartu lipat untuk satu bagian visualisasi di dalam tab grafik.
class DhkpSectionCardMeta {
  final String sectionKey;
  final IconData icon;
  final String title;
  final String subtitle;
  final String badgeText;

  const DhkpSectionCardMeta({
    required this.sectionKey,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badgeText,
  });
}

/// Skema 4 kolom untuk tabel rincian interaktif di dalam setiap tab grafik.
class DhkpDetailTableSchema {
  final String col1;
  final String col2;
  final String col3;
  final String col4;
  final String Function(DhkpGroupInfo) col2Val;
  final String Function(DhkpGroupInfo) col3Val;
  final String Function(DhkpGroupInfo) col4Val;

  const DhkpDetailTableSchema({
    required this.col1,
    required this.col2,
    required this.col3,
    required this.col4,
    required this.col2Val,
    required this.col3Val,
    required this.col4Val,
  });
}

typedef DhkpSectionCardBuilder =
    Widget Function({
      required String sectionKey,
      required IconData icon,
      required String title,
      required String subtitle,
      required String badgeText,
      required MaterialColor accentColor,
      required bool isDark,
      required List<DhkpGroupInfo> groups,
      required Widget child,
    });

/// Konteks data & state render yang disuplai oleh `DhkpGrafikView` ke
/// Template Method [DhkpGrafikTabSpec.buildSection].
class DhkpTabRenderContext {
  final DhkpResolvedScope scope;
  final List<DhkpGroupInfo> groups;
  final String selectedTahun;
  final ChartStyle selectedStyle;
  final GrafikSortMode sortMode;
  final bool fitColumnBars;
  final bool seDesaMode;
  final int? drillDownDusun;
  final bool isDark;
  final MaterialColor themeAccent;
  final List<Color> themeSlicePalette;
  final String? selectedItemLabel;
  final double animationValue;
  final ValueChanged<String?> onSelectLabel;
  final DhkpSectionCardBuilder buildCard;

  final int sudahBayarCount;
  final int sudahBayarNominal;
  final int belumBayarNominal;
  final int totalNominalTarget;
  final double lunasNominalPct;

  final List<DhkpTrendSeries> trendSeries;
  final String? activeCompareYear;
  final bool isCapturingExport;
  final Widget? trendHeaderFilter;
  final Widget? trendFooterTrailing;

  const DhkpTabRenderContext({
    required this.scope,
    required this.groups,
    required this.selectedTahun,
    required this.selectedStyle,
    required this.sortMode,
    required this.fitColumnBars,
    required this.seDesaMode,
    required this.drillDownDusun,
    required this.isDark,
    required this.themeAccent,
    required this.themeSlicePalette,
    required this.selectedItemLabel,
    required this.animationValue,
    required this.onSelectLabel,
    required this.buildCard,
    required this.sudahBayarCount,
    required this.sudahBayarNominal,
    required this.belumBayarNominal,
    required this.totalNominalTarget,
    required this.lunasNominalPct,
    this.trendSeries = const [],
    this.activeCompareYear,
    this.isCapturingExport = false,
    this.trendHeaderFilter,
    this.trendFooterTrailing,
  });
}

/// Spesifikasi polimorfik untuk setiap tab Grafik DHKP (5 kategori utama).
///
/// Menggabungkan:
/// 1. Template Method [buildSection], [buildHorizontalBarChart], [buildPieChart],
///    dan [buildDetailTable] untuk menyatukan seluruh rendering kartu grafik & tabel.
/// 2. [resolvePrintDescriptor] untuk menyederhanakan alur cetak `printCurrentSelection`.
/// 3. [buildHighlightStats] untuk menyusun 3 kartu KPI ringkasan per tab.
/// 4. [buildPdfTable] untuk menyusun header & baris tabel ekspor PDF tanpa kondisional tab.
abstract class DhkpGrafikTabSpec {
  const DhkpGrafikTabSpec();

  static const PersentaseTabSpec persentase = PersentaseTabSpec();
  static const PendapatanTabSpec pendapatan = PendapatanTabSpec();
  static const BelumBayarTabSpec belumBayar = BelumBayarTabSpec();
  static const SudahBayarTabSpec sudahBayar = SudahBayarTabSpec();
  static const TrenBulananTabSpec trenBulanan = TrenBulananTabSpec();

  static DhkpGrafikTabSpec of(DhkpGrafikTab tab) => switch (tab) {
    DhkpGrafikTab.persentase => persentase,
    DhkpGrafikTab.pendapatan => pendapatan,
    DhkpGrafikTab.belumBayar => belumBayar,
    DhkpGrafikTab.sudahBayar => sudahBayar,
    DhkpGrafikTab.trenBulanan => trenBulanan,
  };

  DhkpGrafikTab get tab;

  bool get isMonthlySeriesTab => false;
  bool get supportsFitColumnBars => true;
  bool get supportsSortControl => true;
  bool get useSemanticPercentageColor => false;
  bool get showHorizontalRankNumber => true;

  IconData get primaryCardIcon => Icons.bar_chart_rounded;
  IconData get pieCardIcon => Icons.pie_chart_outline_rounded;

  IconData styleChipIcon(ChartStyle style) => style.icon;
  String styleChipLabel(ChartStyle style) => style.label;

  double sortValueFor(DhkpGroupInfo group);

  double maxMetricValue(List<DhkpGroupInfo> groups) =>
      groups.map(sortValueFor).fold(0.0, math.max);

  String formatMetricLabel(DhkpGroupInfo group);
  String formatAnimatedMetricLabel(DhkpGroupInfo group, double t);
  String barSubRight(DhkpGroupInfo group);
  Color barColor2(MaterialColor accent) => accent.shade700;

  List<DhkpGroupInfo> pieGroups(DhkpTabRenderContext ctx) => ctx.groups;
  double pieTotalValue(DhkpTabRenderContext ctx) => 0.0;
  String pieCenterLabel(DhkpTabRenderContext ctx) => '';
  String pieAnimatedCenterLabel(DhkpTabRenderContext ctx, double t) => '';
  String get pieCenterSub => '';

  DhkpPrintDescriptor get primaryChartDescriptor;
  DhkpPrintDescriptor get horizontalBarDescriptor;
  DhkpPrintDescriptor get pieChartDescriptor;
  DhkpPrintDescriptor get tableDescriptor;

  String primaryCardBadge(DhkpTabRenderContext ctx);
  String horizontalBarCardBadge(DhkpTabRenderContext ctx) => ctx.sortMode.label;
  String pieCardBadge(DhkpTabRenderContext ctx);
  String tableCardBadge(DhkpTabRenderContext ctx) =>
      '${ctx.groups.length} Baris';

  DhkpDetailTableSchema tableSchema(DhkpTabRenderContext ctx);

  DhkpPrintDescriptor resolvePrintDescriptor(ChartStyle style) =>
      switch (style) {
        ChartStyle.bar => horizontalBarDescriptor,
        ChartStyle.pie => pieChartDescriptor,
        ChartStyle.batang || ChartStyle.semua => primaryChartDescriptor,
      };

  DhkpSectionCardMeta resolvePrimaryCardMeta(DhkpTabRenderContext ctx) =>
      DhkpSectionCardMeta(
        sectionKey: primaryChartDescriptor.sectionKey,
        icon: primaryCardIcon,
        title: primaryChartDescriptor.title,
        subtitle: primaryChartDescriptor.subtitle,
        badgeText: primaryCardBadge(ctx),
      );

  DhkpSectionCardMeta resolveHorizontalBarCardMeta(DhkpTabRenderContext ctx) =>
      DhkpSectionCardMeta(
        sectionKey: horizontalBarDescriptor.sectionKey,
        icon: Icons.align_horizontal_left_rounded,
        title: horizontalBarDescriptor.title,
        subtitle: horizontalBarDescriptor.subtitle,
        badgeText: horizontalBarCardBadge(ctx),
      );

  DhkpSectionCardMeta resolvePieCardMeta(DhkpTabRenderContext ctx) =>
      DhkpSectionCardMeta(
        sectionKey: pieChartDescriptor.sectionKey,
        icon: pieCardIcon,
        title: pieChartDescriptor.title,
        subtitle: pieChartDescriptor.subtitle,
        badgeText: pieCardBadge(ctx),
      );

  DhkpSectionCardMeta resolveTableCardMeta(DhkpTabRenderContext ctx) =>
      DhkpSectionCardMeta(
        sectionKey: tableDescriptor.sectionKey,
        icon: Icons.table_chart_rounded,
        title: tableDescriptor.title,
        subtitle: tableDescriptor.subtitle,
        badgeText: tableCardBadge(ctx),
      );

  /// Template Method utama untuk merender seluruh bagian grafik dan tabel tab aktif.
  Widget buildSection(DhkpTabRenderContext ctx) {
    if (ctx.groups.isEmpty && !isMonthlySeriesTab) {
      return buildDhkpEmptyCard();
    }

    final showBatang =
        ctx.selectedStyle == ChartStyle.batang ||
        ctx.selectedStyle == ChartStyle.semua;
    final showBar =
        ctx.selectedStyle == ChartStyle.bar ||
        ctx.selectedStyle == ChartStyle.semua;
    final showPie =
        ctx.selectedStyle == ChartStyle.pie ||
        ctx.selectedStyle == ChartStyle.semua;

    Widget buildWrappedCard(DhkpSectionCardMeta meta, Widget child) =>
        ctx.buildCard(
          sectionKey: meta.sectionKey,
          icon: meta.icon,
          title: meta.title,
          subtitle: meta.subtitle,
          badgeText: meta.badgeText,
          accentColor: ctx.themeAccent,
          isDark: ctx.isDark,
          groups: ctx.groups,
          child: child,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showBatang) ...[
          buildWrappedCard(resolvePrimaryCardMeta(ctx), buildPrimaryChart(ctx)),
          const SizedBox(height: 12),
        ],
        if (showBar) ...[
          buildWrappedCard(
            resolveHorizontalBarCardMeta(ctx),
            buildHorizontalBarChart(ctx),
          ),
          const SizedBox(height: 12),
        ],
        if (showPie) ...[
          buildWrappedCard(resolvePieCardMeta(ctx), buildPieChart(ctx)),
          const SizedBox(height: 12),
        ],
        buildWrappedCard(resolveTableCardMeta(ctx), buildDetailTable(ctx)),
      ],
    );
  }

  Widget buildPrimaryChart(DhkpTabRenderContext ctx);

  Widget buildHorizontalBarChart(DhkpTabRenderContext ctx) =>
      renderDhkpHorizontalBars(
        groups: ctx.groups,
        valueExtractor: sortValueFor,
        maxVal: maxMetricValue(ctx.groups),
        labelRight: formatMetricLabel,
        animatedLabelRightBuilder: formatAnimatedMetricLabel,
        subRight: barSubRight,
        color1: ctx.themeAccent.shade400,
        color2: barColor2(ctx.themeAccent),
        isDark: ctx.isDark,
        selectedItemLabel: ctx.selectedItemLabel,
        animationValue: ctx.animationValue,
        sortMode: ctx.sortMode,
        onSelectLabel: ctx.onSelectLabel,
        useSemanticPercentageColor: useSemanticPercentageColor,
        showRankNumber: showHorizontalRankNumber,
      );

  Widget buildPieChart(DhkpTabRenderContext ctx) => renderDhkpPieChart(
    slices: DhkpGrafikAnalytics.makeSlices(
      pieGroups(ctx),
      sortValueFor,
      pieTotalValue(ctx),
      palette: ctx.themeSlicePalette,
    ),
    centerLabel: pieCenterLabel(ctx),
    animatedCenterLabelBuilder: (t) => pieAnimatedCenterLabel(ctx, t),
    centerSub: pieCenterSub,
    centerColor: ctx.themeAccent,
    isDark: ctx.isDark,
    selectedItemLabel: ctx.selectedItemLabel,
    animationValue: ctx.animationValue,
    onSelectLabel: ctx.onSelectLabel,
  );

  Widget buildDetailTable(DhkpTabRenderContext ctx) {
    final schema = tableSchema(ctx);
    return buildDhkpDetailTableContent(
      groups: ctx.groups,
      col1: schema.col1,
      col2: schema.col2,
      col3: schema.col3,
      col4: schema.col4,
      col2Val: schema.col2Val,
      col3Val: schema.col3Val,
      col4Val: schema.col4Val,
      isDark: ctx.isDark,
      selectedItemLabel: ctx.selectedItemLabel,
      accentColor: ctx.themeAccent,
      onSelectLabel: ctx.onSelectLabel,
    );
  }

  /// Menyusun 3 kartu ringkasan KPI spesifik tab ini.
  List<DhkpStatItem> buildHighlightStats(DhkpHighlightStatsContext ctx);

  /// Menyusun header & baris tabel PDF untuk ekspor bagian grafik tab ini.
  SimpleExportableTable buildPdfTable(List<DhkpGroupInfo> groups) {
    const rawHeaders = [
      'Wilayah',
      'Objek Lunas',
      'Sudah Bayar',
      'Belum Bayar',
      'Persentase',
    ];
    return SimpleExportableTable(
      headers: rawHeaders.map(BaseTableExporter.cleanPdfText).toList(),
      rows: [
        for (final g in groups)
          [
            BaseTableExporter.cleanPdfText(g.label),
            '${g.lunasNop}/${g.totalNop}',
            formatRupiah(g.lunasNominal),
            formatRupiah(g.belumBayarNominal),
            '${g.lunasPct.toStringAsFixed(1)}%',
          ],
      ],
    );
  }
}

/// Kelas abstrak perantara untuk 4 tab berbasis perbandingan wilayah yang
/// merender diagram batang tegak melalui Template Method [buildPrimaryChart].
abstract class _WilayahMetricTabSpec extends DhkpGrafikTabSpec {
  const _WilayahMetricTabSpec();

  String primarySubLabel(DhkpGroupInfo group);
  Color primaryBarColor2(MaterialColor accent) => accent.shade700;

  @override
  Widget buildPrimaryChart(DhkpTabRenderContext ctx) => renderDhkpColumnBars(
    groups: ctx.groups,
    valueExtractor: sortValueFor,
    maxVal: maxMetricValue(ctx.groups),
    topLabelExtractor: formatMetricLabel,
    animatedTopLabelBuilder: formatAnimatedMetricLabel,
    subLabelExtractor: primarySubLabel,
    color1: ctx.themeAccent.shade400,
    color2: primaryBarColor2(ctx.themeAccent),
    isDark: ctx.isDark,
    selectedItemLabel: ctx.selectedItemLabel,
    animationValue: ctx.animationValue,
    onSelectLabel: ctx.onSelectLabel,
    fitScreen: ctx.fitColumnBars,
  );
}

class PersentaseTabSpec extends _WilayahMetricTabSpec {
  const PersentaseTabSpec();

  @override
  DhkpGrafikTab get tab => DhkpGrafikTab.persentase;

  @override
  bool get useSemanticPercentageColor => true;

  @override
  IconData get pieCardIcon => Icons.donut_large_rounded;

  @override
  double sortValueFor(DhkpGroupInfo group) => group.lunasPct;

  @override
  double maxMetricValue(List<DhkpGroupInfo> groups) => 100.0;

  @override
  String formatMetricLabel(DhkpGroupInfo g) =>
      '${g.lunasPct.toStringAsFixed(1)}%';

  @override
  String formatAnimatedMetricLabel(DhkpGroupInfo g, double t) =>
      '${unityLerp(0.0, g.lunasPct, t).toStringAsFixed(1)}%';

  @override
  String primarySubLabel(DhkpGroupInfo g) => '${g.lunasNop}/${g.totalNop}';

  @override
  String barSubRight(DhkpGroupInfo g) => '${g.lunasNop}/${g.totalNop} objek';

  @override
  DhkpPrintDescriptor get primaryChartDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'batang',
    title: 'Diagram Batang: Capaian Persentase (%)',
    subtitle: 'Skala capaian 0% sampai 100% per wilayah',
  );

  @override
  DhkpPrintDescriptor get horizontalBarDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'bar',
    title: 'Diagram Mendatar: Capaian Persentase Wilayah',
    subtitle: 'Tingkat pencapaian pembayaran terhadap target 100%',
  );

  @override
  DhkpPrintDescriptor get pieChartDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'pie',
    title: 'Diagram Lingkaran: Sudah Tercapai vs Sisa Target',
    subtitle: 'Perbandingan persentase lunas dan sisa yang belum masuk',
  );

  @override
  DhkpPrintDescriptor get tableDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'tabel',
    title: 'Tabel Rincian Persentase per Wilayah',
    subtitle: 'Perbandingan jumlah objek lunas dan persentase capaian',
  );

  @override
  String primaryCardBadge(DhkpTabRenderContext ctx) =>
      'Rata-rata ${ctx.lunasNominalPct.toStringAsFixed(1)}%';

  @override
  String pieCardBadge(DhkpTabRenderContext ctx) =>
      '${ctx.lunasNominalPct.toStringAsFixed(1)}% Lunas';

  @override
  Widget buildPieChart(DhkpTabRenderContext ctx) => renderDhkpDonutTwoSlice(
    achievedPct: ctx.lunasNominalPct,
    achievedLabel: 'Sudah Lunas',
    remainingLabel: 'Sisa Target',
    achievedColor: ctx.themeAccent.shade600,
    remainingColor: Colors.grey.shade400,
    centerLabel: '${ctx.lunasNominalPct.toStringAsFixed(1)}%',
    animatedCenterLabelBuilder: (animatedPct) =>
        '${animatedPct.toStringAsFixed(1)}%',
    centerSub: 'TERCAPAI',
    isDark: ctx.isDark,
    selectedItemLabel: ctx.selectedItemLabel,
    animationValue: ctx.animationValue,
    onSelectLabel: ctx.onSelectLabel,
  );

  @override
  DhkpDetailTableSchema tableSchema(DhkpTabRenderContext ctx) =>
      DhkpDetailTableSchema(
        col1: 'Wilayah',
        col2: 'Total Objek',
        col3: 'Objek Lunas',
        col4: '% Capaian',
        col2Val: (g) => '${g.totalNop}',
        col3Val: (g) => '${g.lunasNop}',
        col4Val: (g) => '${g.lunasPct.toStringAsFixed(1)}%',
      );

  @override
  List<DhkpStatItem> buildHighlightStats(DhkpHighlightStatsContext ctx) {
    final prev = ctx.previousPeriod;
    final dPct = ctx.computeDelta(
      current: ctx.lunasNominalPct,
      previous: prev?.lunasNominalPct,
      isPercentagePoint: true,
    );
    final dNopPct = ctx.computeDelta(
      current: ctx.lunasNopPct,
      previous: prev?.lunasNopPct,
      isPercentagePoint: true,
    );
    final remPct = (100 - ctx.lunasNominalPct).clamp(0.0, 100.0);
    final prevRemPct = prev != null
        ? (100 - prev.lunasNominalPct).clamp(0.0, 100.0)
        : null;
    final dRemPct = ctx.computeDelta(
      current: remPct,
      previous: prevRemPct,
      isPercentagePoint: true,
      favorableWhenHigher: false,
    );
    return [
      DhkpStatItem(
        label: 'Capaian Uang (%)',
        value: '${ctx.lunasNominalPct.toStringAsFixed(1)}%',
        sub: 'Dari total nilai target',
        color: ctx.primaryTone,
        icon: Icons.percent_rounded,
        sparklinePoints:
            ctx.paidNominalSpark ??
            ctx.validSparkline(ctx.groupPct ?? const []),
        deltaText: dPct?.text,
        deltaIsFavorable: dPct?.isFavorable,
        gaugeRatio: (ctx.lunasNominalPct / 100).clamp(0.0, 1.0),
        numericValue: ctx.lunasNominalPct,
        animatedValueBuilder: (v) => '${v.toStringAsFixed(1)}%',
      ),
      DhkpStatItem(
        label: 'Capaian Objek Pajak',
        value: '${ctx.lunasNopPct.toStringAsFixed(1)}%',
        sub: '${ctx.sudahBayarCount} dari ${ctx.totalNop} objek',
        color: ctx.primaryTone,
        icon: Icons.check_circle_outline_rounded,
        sparklinePoints:
            ctx.paidCountSpark ??
            ctx.validSparkline(ctx.groupNopPct ?? const []),
        deltaText: dNopPct?.text,
        deltaIsFavorable: dNopPct?.isFavorable,
        gaugeRatio: (ctx.lunasNopPct / 100).clamp(0.0, 1.0),
        numericValue: ctx.lunasNopPct,
        animatedValueBuilder: (v) => '${v.toStringAsFixed(1)}%',
      ),
      DhkpStatItem(
        label: 'Sisa Belum Tercapai',
        value: '${remPct.toStringAsFixed(1)}%',
        sub: 'Perlu ditagih',
        color: ctx.tertiaryTone,
        icon: Icons.timelapse_rounded,
        sparklinePoints: ctx.validSparkline(
          (ctx.groupPct ?? const [])
              .map((p) => (100 - p).clamp(0.0, 100.0))
              .toList(),
        ),
        deltaText: dRemPct?.text,
        deltaIsFavorable: dRemPct?.isFavorable,
        numericValue: remPct,
        animatedValueBuilder: (v) => '${v.toStringAsFixed(1)}%',
      ),
    ];
  }
}

class PendapatanTabSpec extends _WilayahMetricTabSpec {
  const PendapatanTabSpec();

  @override
  DhkpGrafikTab get tab => DhkpGrafikTab.pendapatan;

  @override
  double sortValueFor(DhkpGroupInfo group) => group.lunasNominal.toDouble();

  @override
  String formatMetricLabel(DhkpGroupInfo g) =>
      'Rp ${formatShortRupiah(g.lunasNominal)}';

  @override
  String formatAnimatedMetricLabel(DhkpGroupInfo g, double t) =>
      'Rp ${formatShortRupiah(unityLerp(0.0, g.lunasNominal.toDouble(), t).round())}';

  @override
  String primarySubLabel(DhkpGroupInfo g) =>
      '${g.lunasPct.toStringAsFixed(0)}%';

  @override
  Color primaryBarColor2(MaterialColor accent) => accent.shade800;

  @override
  String barSubRight(DhkpGroupInfo g) =>
      '${g.lunasPct.toStringAsFixed(1)}% dari target';

  @override
  double pieTotalValue(DhkpTabRenderContext ctx) =>
      ctx.sudahBayarNominal.toDouble();

  @override
  String pieCenterLabel(DhkpTabRenderContext ctx) =>
      'Rp ${formatShortRupiah(ctx.sudahBayarNominal)}';

  @override
  String pieAnimatedCenterLabel(DhkpTabRenderContext ctx, double t) =>
      'Rp ${formatShortRupiah(unityLerp(0.0, ctx.sudahBayarNominal.toDouble(), t).round())}';

  @override
  String get pieCenterSub => 'TERKUMPUL';

  @override
  DhkpPrintDescriptor get primaryChartDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'batang',
    title: 'Diagram Batang: Pendapatan Masuk (Rp)',
    subtitle: 'Ketuk batang untuk melihat rincian wilayah',
  );

  @override
  DhkpPrintDescriptor get horizontalBarDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'bar',
    title: 'Diagram Mendatar: Peringkat Pendapatan (Rp)',
    subtitle: 'Perbandingan uang masuk antar wilayah',
  );

  @override
  DhkpPrintDescriptor get pieChartDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'pie',
    title: 'Diagram Lingkaran: Porsi Pendapatan Masuk',
    subtitle: 'Perbandingan sumbangan penerimaan tiap wilayah',
  );

  @override
  DhkpPrintDescriptor get tableDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'tabel',
    title: 'Tabel Rincian Pendapatan per Wilayah',
    subtitle: 'Daftar angka target dan uang yang sudah masuk',
  );

  @override
  String primaryCardBadge(DhkpTabRenderContext ctx) =>
      '${ctx.groups.length} Wilayah';

  @override
  String pieCardBadge(DhkpTabRenderContext ctx) =>
      'Total Rp ${formatShortRupiah(ctx.sudahBayarNominal)}';

  @override
  DhkpDetailTableSchema tableSchema(DhkpTabRenderContext ctx) =>
      DhkpDetailTableSchema(
        col1: 'Wilayah',
        col2: 'Target (Rp)',
        col3: 'Pendapatan (Rp)',
        col4: '% Capaian',
        col2Val: (g) => formatShortRupiah(g.totalNominal),
        col3Val: (g) => formatShortRupiah(g.lunasNominal),
        col4Val: (g) => '${g.lunasPct.toStringAsFixed(1)}%',
      );

  @override
  List<DhkpStatItem> buildHighlightStats(DhkpHighlightStatsContext ctx) {
    final prev = ctx.previousPeriod;
    final dPaid = ctx.computeDelta(
      current: ctx.sudahBayarNominal.toDouble(),
      previous: prev?.paidNominal.toDouble(),
    );
    final dTarget = ctx.computeDelta(
      current: ctx.totalNominalTarget.toDouble(),
      previous: prev?.targetNominal.toDouble(),
    );
    final dUnpaid = ctx.computeDelta(
      current: ctx.belumBayarNominal.toDouble(),
      previous: prev?.unpaidNominal.toDouble(),
      favorableWhenHigher: false,
    );
    return [
      DhkpStatItem(
        label: 'Pendapatan Masuk',
        value: formatRupiah(ctx.sudahBayarNominal),
        sub: 'Uang pajak terkumpul',
        color: ctx.primaryTone,
        icon: Icons.account_balance_wallet_rounded,
        sparklinePoints: ctx.paidNominalSpark,
        deltaText: dPaid?.text,
        deltaIsFavorable: dPaid?.isFavorable,
        numericValue: ctx.sudahBayarNominal.toDouble(),
        animatedValueBuilder: (v) => formatRupiah(v.round()),
      ),
      DhkpStatItem(
        label: 'Total Target',
        value: 'Rp ${formatShortRupiah(ctx.totalNominalTarget)}',
        sub: 'Ketetapan pokok wilayah',
        color: ctx.secondaryTone,
        icon: Icons.flag_rounded,
        sparklinePoints: ctx.validSparkline(ctx.groupTargets ?? const []),
        deltaText: dTarget?.text,
        deltaIsFavorable: dTarget?.isFavorable,
        numericValue: ctx.totalNominalTarget.toDouble(),
        animatedValueBuilder: (v) => 'Rp ${formatShortRupiah(v.round())}',
      ),
      DhkpStatItem(
        label: 'Belum Masuk',
        value: 'Rp ${formatShortRupiah(ctx.belumBayarNominal)}',
        sub: 'Selisih dari target',
        color: ctx.tertiaryTone,
        icon: Icons.hourglass_bottom_rounded,
        sparklinePoints: ctx.validSparkline(ctx.groupUnpaidNominal ?? const []),
        deltaText: dUnpaid?.text,
        deltaIsFavorable: dUnpaid?.isFavorable,
        numericValue: ctx.belumBayarNominal.toDouble(),
        animatedValueBuilder: (v) => 'Rp ${formatShortRupiah(v.round())}',
      ),
    ];
  }
}

class BelumBayarTabSpec extends _WilayahMetricTabSpec {
  const BelumBayarTabSpec();

  @override
  DhkpGrafikTab get tab => DhkpGrafikTab.belumBayar;

  @override
  double sortValueFor(DhkpGroupInfo group) =>
      group.belumBayarNominal.toDouble();

  @override
  String formatMetricLabel(DhkpGroupInfo g) =>
      'Rp ${formatShortRupiah(g.belumBayarNominal)}';

  @override
  String formatAnimatedMetricLabel(DhkpGroupInfo g, double t) =>
      'Rp ${formatShortRupiah(unityLerp(0.0, g.belumBayarNominal.toDouble(), t).round())}';

  @override
  String primarySubLabel(DhkpGroupInfo g) => '${g.belumBayarNop} objek';

  @override
  String barSubRight(DhkpGroupInfo g) => '${g.belumBayarNop} objek belum lunas';

  @override
  Color barColor2(MaterialColor accent) => accent.shade600;

  @override
  double pieTotalValue(DhkpTabRenderContext ctx) =>
      ctx.belumBayarNominal.toDouble();

  @override
  String pieCenterLabel(DhkpTabRenderContext ctx) =>
      'Rp ${formatShortRupiah(ctx.belumBayarNominal)}';

  @override
  String pieAnimatedCenterLabel(DhkpTabRenderContext ctx, double t) =>
      'Rp ${formatShortRupiah(unityLerp(0.0, ctx.belumBayarNominal.toDouble(), t).round())}';

  @override
  String get pieCenterSub => 'BELUM BAYAR';

  @override
  DhkpPrintDescriptor get primaryChartDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'batang',
    title: 'Diagram Batang: Tagihan Belum Bayar (Rp)',
    subtitle: 'Jumlah tagihan yang masih perlu ditagih per wilayah',
  );

  @override
  DhkpPrintDescriptor get horizontalBarDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'bar',
    title: 'Diagram Mendatar: Urutan Belum Bayar per Wilayah',
    subtitle: 'Wilayah dengan sisa tagihan belum lunas terbesar',
  );

  @override
  DhkpPrintDescriptor get pieChartDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'pie',
    title: 'Diagram Lingkaran: Sebaran Belum Bayar',
    subtitle: 'Perbandingan sisa tagihan antar wilayah',
  );

  @override
  DhkpPrintDescriptor get tableDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'tabel',
    title: 'Tabel Rincian Belum Bayar per Wilayah',
    subtitle: 'Daftar jumlah objek dan nilai rupiah yang belum lunas',
  );

  @override
  String primaryCardBadge(DhkpTabRenderContext ctx) =>
      '${ctx.groups.length} Wilayah';

  @override
  String pieCardBadge(DhkpTabRenderContext ctx) =>
      'Total Rp ${formatShortRupiah(ctx.belumBayarNominal)}';

  @override
  DhkpDetailTableSchema tableSchema(DhkpTabRenderContext ctx) =>
      DhkpDetailTableSchema(
        col1: 'Wilayah',
        col2: 'Objek Belum',
        col3: 'Belum Bayar (Rp)',
        col4: '% Porsi',
        col2Val: (g) => '${g.belumBayarNop}',
        col3Val: (g) => formatShortRupiah(g.belumBayarNominal),
        col4Val: (g) => ctx.belumBayarNominal > 0
            ? '${(g.belumBayarNominal / ctx.belumBayarNominal * 100).toStringAsFixed(1)}%'
            : '0%',
      );

  @override
  List<DhkpStatItem> buildHighlightStats(DhkpHighlightStatsContext ctx) {
    final prev = ctx.previousPeriod;
    final dUnpaid = ctx.computeDelta(
      current: ctx.belumBayarNominal.toDouble(),
      previous: prev?.unpaidNominal.toDouble(),
      favorableWhenHigher: false,
    );
    final dUnpaidCount = ctx.computeDelta(
      current: ctx.belumBayarCount.toDouble(),
      previous: prev?.unpaidCount.toDouble(),
      favorableWhenHigher: false,
    );
    final unpaidPct = (100 - ctx.lunasNominalPct).clamp(0.0, 100.0);
    final prevUnpaidPct = prev != null
        ? (100 - prev.lunasNominalPct).clamp(0.0, 100.0)
        : null;
    final dUnpaidPct = ctx.computeDelta(
      current: unpaidPct,
      previous: prevUnpaidPct,
      isPercentagePoint: true,
      favorableWhenHigher: false,
    );
    return [
      DhkpStatItem(
        label: 'Tagihan Belum Bayar',
        value: formatRupiah(ctx.belumBayarNominal),
        sub: 'Total belum lunas',
        color: ctx.tertiaryTone,
        icon: Icons.pending_actions_rounded,
        sparklinePoints: ctx.validSparkline(ctx.groupUnpaidNominal ?? const []),
        deltaText: dUnpaid?.text,
        deltaIsFavorable: dUnpaid?.isFavorable,
        numericValue: ctx.belumBayarNominal.toDouble(),
        animatedValueBuilder: (v) => formatRupiah(v.round()),
      ),
      DhkpStatItem(
        label: 'Objek Belum Lunas',
        value: '${ctx.belumBayarCount} Objek',
        sub: 'Wajib pajak belum bayar',
        color: ctx.secondaryTone,
        icon: Icons.person_search_rounded,
        sparklinePoints: ctx.validSparkline(ctx.groupUnpaidCount ?? const []),
        deltaText: dUnpaidCount?.text,
        deltaIsFavorable: dUnpaidCount?.isFavorable,
        numericValue: ctx.belumBayarCount.toDouble(),
        animatedValueBuilder: (v) => '${v.round()} Objek',
      ),
      DhkpStatItem(
        label: 'Persentase Belum Bayar',
        value: '${unpaidPct.toStringAsFixed(1)}%',
        sub: 'Dari total target wilayah',
        color: Colors.red,
        icon: Icons.pie_chart_rounded,
        sparklinePoints: ctx.validSparkline(
          (ctx.groupPct ?? const [])
              .map((p) => (100 - p).clamp(0.0, 100.0))
              .toList(),
        ),
        deltaText: dUnpaidPct?.text,
        deltaIsFavorable: dUnpaidPct?.isFavorable,
        numericValue: unpaidPct,
        animatedValueBuilder: (v) => '${v.toStringAsFixed(1)}%',
      ),
    ];
  }
}

class SudahBayarTabSpec extends _WilayahMetricTabSpec {
  const SudahBayarTabSpec();

  @override
  DhkpGrafikTab get tab => DhkpGrafikTab.sudahBayar;

  @override
  double sortValueFor(DhkpGroupInfo group) => group.lunasNop.toDouble();

  @override
  String formatMetricLabel(DhkpGroupInfo g) => '${g.lunasNop} objek';

  @override
  String formatAnimatedMetricLabel(DhkpGroupInfo g, double t) =>
      '${unityLerp(0.0, g.lunasNop.toDouble(), t).round()} objek';

  @override
  String primarySubLabel(DhkpGroupInfo g) =>
      'Rp ${formatShortRupiah(g.lunasNominal)}';

  @override
  Color primaryBarColor2(MaterialColor accent) => accent.shade800;

  @override
  String barSubRight(DhkpGroupInfo g) =>
      'Rp ${formatShortRupiah(g.lunasNominal)}';

  @override
  double pieTotalValue(DhkpTabRenderContext ctx) =>
      ctx.sudahBayarCount.toDouble();

  @override
  String pieCenterLabel(DhkpTabRenderContext ctx) => '${ctx.sudahBayarCount}';

  @override
  String pieAnimatedCenterLabel(DhkpTabRenderContext ctx, double t) =>
      '${unityLerp(0.0, ctx.sudahBayarCount.toDouble(), t).round()}';

  @override
  String get pieCenterSub => 'OBJEK LUNAS';

  @override
  DhkpPrintDescriptor get primaryChartDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'batang',
    title: 'Diagram Batang: Jumlah Objek Sudah Bayar',
    subtitle: 'Banyaknya objek pajak yang sudah lunas per wilayah',
  );

  @override
  DhkpPrintDescriptor get horizontalBarDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'bar',
    title: 'Diagram Mendatar: Urutan Objek Lunas',
    subtitle: 'Urutan wilayah berdasarkan jumlah warga yang sudah bayar',
  );

  @override
  DhkpPrintDescriptor get pieChartDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'pie',
    title: 'Diagram Lingkaran: Sebaran Objek Lunas',
    subtitle: 'Perbandingan jumlah wajib pajak yang telah membayar',
  );

  @override
  DhkpPrintDescriptor get tableDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'tabel',
    title: 'Tabel Rincian Sudah Bayar per Wilayah',
    subtitle: 'Rekapitulasi jumlah objek lunas dan uang terkumpul',
  );

  @override
  String primaryCardBadge(DhkpTabRenderContext ctx) =>
      'Total ${ctx.sudahBayarCount} Objek';

  @override
  String pieCardBadge(DhkpTabRenderContext ctx) =>
      '${ctx.sudahBayarCount} Objek';

  @override
  DhkpDetailTableSchema tableSchema(DhkpTabRenderContext ctx) =>
      DhkpDetailTableSchema(
        col1: 'Wilayah',
        col2: 'Total Objek',
        col3: 'Objek Lunas',
        col4: 'Uang Masuk',
        col2Val: (g) => '${g.totalNop}',
        col3Val: (g) => '${g.lunasNop}',
        col4Val: (g) => 'Rp ${formatShortRupiah(g.lunasNominal)}',
      );

  @override
  List<DhkpStatItem> buildHighlightStats(DhkpHighlightStatsContext ctx) {
    final prev = ctx.previousPeriod;
    final avgNom = ctx.sudahBayarCount > 0
        ? (ctx.sudahBayarNominal ~/ ctx.sudahBayarCount)
        : 0;
    final prevAvgNom = (prev != null && prev.paidCount > 0)
        ? (prev.paidNominal / prev.paidCount)
        : null;
    final dPaid = ctx.computeDelta(
      current: ctx.sudahBayarNominal.toDouble(),
      previous: prev?.paidNominal.toDouble(),
    );
    final dPaidCount = ctx.computeDelta(
      current: ctx.sudahBayarCount.toDouble(),
      previous: prev?.paidCount.toDouble(),
    );
    final dAvg = ctx.computeDelta(
      current: avgNom.toDouble(),
      previous: prevAvgNom,
    );
    return [
      DhkpStatItem(
        label: 'Total Sudah Bayar',
        value: formatRupiah(ctx.sudahBayarNominal),
        sub: 'Uang sudah lunas',
        color: ctx.primaryTone,
        icon: Icons.task_alt_rounded,
        sparklinePoints: ctx.paidNominalSpark,
        deltaText: dPaid?.text,
        deltaIsFavorable: dPaid?.isFavorable,
        numericValue: ctx.sudahBayarNominal.toDouble(),
        animatedValueBuilder: (v) => formatRupiah(v.round()),
      ),
      DhkpStatItem(
        label: 'Jumlah Objek Lunas',
        value: '${ctx.sudahBayarCount} Objek',
        sub: 'Wajib pajak sudah bayar',
        color: ctx.primaryTone,
        icon: Icons.receipt_rounded,
        sparklinePoints: ctx.paidCountSpark,
        deltaText: dPaidCount?.text,
        deltaIsFavorable: dPaidCount?.isFavorable,
        numericValue: ctx.sudahBayarCount.toDouble(),
        animatedValueBuilder: (v) => '${v.round()} Objek',
      ),
      DhkpStatItem(
        label: 'Rata-rata Pembayaran',
        value: 'Rp ${formatShortRupiah(avgNom)}',
        sub: 'Nilai rata-rata per objek',
        color: ctx.secondaryTone,
        icon: Icons.calculate_rounded,
        sparklinePoints: ctx.monthlyVelocitySpark,
        deltaText: dAvg?.text,
        deltaIsFavorable: dAvg?.isFavorable,
        numericValue: avgNom.toDouble(),
        animatedValueBuilder: (v) => 'Rp ${formatShortRupiah(v.round())}',
      ),
    ];
  }
}

class TrenBulananTabSpec extends DhkpGrafikTabSpec {
  const TrenBulananTabSpec();

  @override
  DhkpGrafikTab get tab => DhkpGrafikTab.trenBulanan;

  @override
  bool get isMonthlySeriesTab => true;

  @override
  bool get supportsFitColumnBars => false;

  @override
  bool get supportsSortControl => false;

  @override
  bool get showHorizontalRankNumber => false;

  @override
  IconData get primaryCardIcon => Icons.show_chart_rounded;

  @override
  IconData styleChipIcon(ChartStyle style) =>
      style == ChartStyle.batang ? Icons.show_chart_rounded : style.icon;

  @override
  String styleChipLabel(ChartStyle style) =>
      style == ChartStyle.batang ? 'Garis Tren' : style.label;

  @override
  double sortValueFor(DhkpGroupInfo group) => group.lunasNominal.toDouble();

  @override
  String formatMetricLabel(DhkpGroupInfo g) =>
      'Rp ${formatShortRupiah(g.lunasNominal)}';

  @override
  String formatAnimatedMetricLabel(DhkpGroupInfo g, double t) =>
      'Rp ${formatShortRupiah(unityLerp(0.0, g.lunasNominal.toDouble(), t).round())}';

  @override
  String barSubRight(DhkpGroupInfo g) =>
      '${g.lunasNop} objek (${g.lunasPct.toStringAsFixed(1)}%)';

  @override
  List<DhkpGroupInfo> pieGroups(DhkpTabRenderContext ctx) =>
      ctx.groups.where((g) => g.lunasNominal > 0).toList();

  int _totalDatedNominal(DhkpTabRenderContext ctx) =>
      ctx.groups.fold<int>(0, (sum, g) => sum + g.lunasNominal);

  int _maxTrendVal(DhkpTabRenderContext ctx) {
    var maxVal = 0;
    for (final s in ctx.trendSeries) {
      for (final v in s.monthlyNominal) {
        if (v > maxVal) maxVal = v;
      }
    }
    return maxVal == 0
        ? ctx.groups.fold<int>(0, (m, g) => math.max(m, g.lunasNominal))
        : maxVal;
  }

  @override
  double pieTotalValue(DhkpTabRenderContext ctx) =>
      _totalDatedNominal(ctx).toDouble();

  @override
  String pieCenterLabel(DhkpTabRenderContext ctx) =>
      'Rp ${formatShortRupiah(_totalDatedNominal(ctx))}';

  @override
  String pieAnimatedCenterLabel(DhkpTabRenderContext ctx, double t) =>
      'Rp ${formatShortRupiah(unityLerp(0.0, _totalDatedNominal(ctx).toDouble(), t).round())}';

  @override
  String get pieCenterSub => 'TOTAL BULANAN';

  @override
  DhkpPrintDescriptor get primaryChartDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'batang',
    title: 'Grafik Garis Tren Pembayaran Bulanan',
    subtitle:
        'Pergerakan penerimaan kas dari awal hingga akhir tahun (Jan - Des)',
  );

  @override
  DhkpPrintDescriptor get horizontalBarDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'bar',
    title: 'Diagram Mendatar: Rincian Bulanan (Jan - Des)',
    subtitle: 'Daftar penerimaan kas dari awal hingga akhir tahun',
  );

  @override
  DhkpPrintDescriptor get pieChartDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'pie',
    title: 'Diagram Lingkaran: Porsi Penerimaan per Bulan',
    subtitle: 'Kontribusi tiap bulan terhadap total penerimaan tahunan',
  );

  @override
  DhkpPrintDescriptor get tableDescriptor => const DhkpPrintDescriptor(
    sectionKey: 'tabel',
    title: 'Tabel Rincian Penerimaan Bulanan (Jan - Des)',
    subtitle: 'Rekapitulasi jumlah pembayaran dan nilai rupiah per bulan',
  );

  @override
  String primaryCardBadge(DhkpTabRenderContext ctx) => 'Jan - Des';

  @override
  String horizontalBarCardBadge(DhkpTabRenderContext ctx) => '12 Bulan';

  @override
  String pieCardBadge(DhkpTabRenderContext ctx) =>
      'Rp ${formatShortRupiah(_totalDatedNominal(ctx))}';

  @override
  String tableCardBadge(DhkpTabRenderContext ctx) => '12 Bulan';

  @override
  DhkpSectionCardMeta resolvePrimaryCardMeta(DhkpTabRenderContext ctx) {
    final scope = ctx.scope;
    final activeCompareYear = ctx.activeCompareYear;
    final selectedTahun = ctx.selectedTahun;
    final distinctBlokCount = scope.murniRecords
        .map((r) => r.blok)
        .toSet()
        .length;

    final (title, subtitle, badge) = () {
      if (activeCompareYear != null) {
        final entityName = ctx.drillDownDusun != null
            ? 'Total Dusun ${ctx.drillDownDusun}'
            : (scope.isKecamatanAggregate
                  ? DhkpGrafikScopeController.formatKecamatanLabel(
                      scope.primaryKecamatanCode,
                    )
                  : (scope.effectiveDesaCode != null
                        ? DhkpGrafikAnalytics.formatDesaLabel(
                            scope.effectiveDesaCode!,
                          )
                        : (scope.isKedusunanScope
                              ? 'Se-Kedusunan'
                              : 'Se-Desa')));
        final primaryTotal = ctx.trendSeries.isNotEmpty
            ? ctx.trendSeries.first.totalNominal
            : 0;
        final compareTotal = ctx.trendSeries.length > 1
            ? ctx.trendSeries[1].totalNominal
            : 0;
        final deltaSuffix = compareTotal > 0
            ? () {
                final diffPct =
                    ((primaryTotal - compareTotal) / compareTotal) * 100.0;
                final sign = diffPct >= 0 ? '+' : '';
                return ' • Selisih: $sign${diffPct.toStringAsFixed(1)}%';
              }()
            : '';
        return (
          'Tren $selectedTahun vs $activeCompareYear ($entityName)',
          'Garis solid: $selectedTahun • Garis putus-putus: $activeCompareYear$deltaSuffix',
          '$selectedTahun vs $activeCompareYear',
        );
      }
      if (scope.isKecamatanAggregate && !ctx.seDesaMode) {
        return (
          'Grafik Tren Pembayaran Per Desa',
          scope.desaCodes.length > DhkpGrafikScopeController.maxCustomDesas
              ? 'Menampilkan maks. ${DhkpGrafikScopeController.maxCustomDesas} desa dalam ${DhkpGrafikScopeController.formatKecamatanLabel(scope.primaryKecamatanCode)}'
              : 'Perbandingan penerimaan bulanan antar desa dalam 1 kecamatan',
          '${ctx.trendSeries.length} Desa',
        );
      }
      if (ctx.drillDownDusun != null) {
        return (
          'Grafik Tren Pembayaran Dusun ${ctx.drillDownDusun} (Per Blok)',
          'Pergerakan bulanan tiap blok di Dusun ${ctx.drillDownDusun} — ketuk legend untuk fokus',
          '${ctx.trendSeries.length} Blok',
        );
      }
      if (!ctx.seDesaMode && scope.hasMultiDusun) {
        return (
          'Grafik Garis Tren per Dusun (Kadus)',
          'Perbandingan tren pembayaran Dusun 1–${scope.uniqueDusuns.length} (Jan - Des $selectedTahun)',
          '${ctx.trendSeries.length} Dusun',
        );
      }
      if (!ctx.seDesaMode && !scope.hasMultiDusun && distinctBlokCount > 1) {
        if (scope.uniqueDusuns.isNotEmpty) {
          final activeDusun = scope.uniqueDusuns.first;
          return (
            'Grafik Tren Pembayaran Dusun $activeDusun (Per Blok)',
            'Pergerakan bulanan tiap blok di Dusun $activeDusun — ketuk legend untuk fokus',
            '${ctx.trendSeries.length} Blok',
          );
        }
        return (
          'Grafik Garis Tren per Blok',
          'Perbandingan tren penerimaan tiap blok (Jan - Des $selectedTahun)',
          '${ctx.trendSeries.length} Blok',
        );
      }
      return (
        primaryChartDescriptor.title,
        primaryChartDescriptor.subtitle,
        'Jan - Des',
      );
    }();

    return DhkpSectionCardMeta(
      sectionKey: primaryChartDescriptor.sectionKey,
      icon: primaryCardIcon,
      title: title,
      subtitle: subtitle,
      badgeText: badge,
    );
  }

  @override
  Widget buildPrimaryChart(DhkpTabRenderContext ctx) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (ctx.trendHeaderFilter != null) ctx.trendHeaderFilter!,
      renderDhkpComboBarLineTrend(
        monthGroups: ctx.groups,
        maxMonthVal: _maxTrendVal(ctx),
        animationValue: ctx.animationValue,
        isDark: ctx.isDark,
        selectedItemLabel: ctx.selectedItemLabel,
        onSelectLabel: ctx.onSelectLabel,
        tahun: ctx.selectedTahun,
        forceCompleteAnimation: ctx.isCapturingExport,
        seriesList: ctx.trendSeries,
        footerTrailing: ctx.trendFooterTrailing,
      ),
    ],
  );

  @override
  DhkpDetailTableSchema tableSchema(DhkpTabRenderContext ctx) =>
      DhkpDetailTableSchema(
        col1: 'Bulan',
        col2: 'Objek Lunas',
        col3: 'Nominal (Rp)',
        col4: '% Porsi',
        col2Val: (g) => '${g.lunasNop}',
        col3Val: (g) => formatShortRupiah(g.lunasNominal),
        col4Val: (g) => '${g.lunasPct.toStringAsFixed(1)}%',
      );

  @override
  List<DhkpStatItem> buildHighlightStats(DhkpHighlightStatsContext ctx) {
    final prev = ctx.previousPeriod;
    var peakMonth = 0;
    var peakVal = 0;
    for (int i = 0; i < 12; i++) {
      if (ctx.monthlyNominal[i] > peakVal) {
        peakVal = ctx.monthlyNominal[i];
        peakMonth = i + 1;
      }
    }
    final peakName = peakMonth > 0
        ? '${DhkpGrafikAnalytics.monthNames[peakMonth - 1]} (Rp ${formatShortRupiah(peakVal)})'
        : '-';

    final dTotal = ctx.computeDelta(
      current: ctx.sudahBayarNominal.toDouble(),
      previous: prev?.paidNominal.toDouble(),
    );
    final dDated = ctx.computeDelta(
      current: ctx.datedCount.toDouble(),
      previous: prev?.datedCount.toDouble(),
    );

    return [
      DhkpStatItem(
        label: 'Bulan Tertinggi',
        value: peakName,
        sub: 'Penerimaan terbanyak',
        color: ctx.primaryTone,
        icon: Icons.trending_up_rounded,
        sparklinePoints: ctx.monthlyVelocitySpark,
        numericValue: peakMonth > 0 ? peakVal.toDouble() : null,
        animatedValueBuilder: peakMonth > 0
            ? (v) =>
                  '${DhkpGrafikAnalytics.monthNames[peakMonth - 1]} (Rp ${formatShortRupiah(v.round())})'
            : null,
      ),
      DhkpStatItem(
        label: 'Pembayaran Tercatat',
        value: '${ctx.datedCount} Objek',
        sub: 'Memiliki tanggal bayar',
        color: ctx.secondaryTone,
        icon: Icons.calendar_today_rounded,
        sparklinePoints: ctx.monthlyCountVelocitySpark,
        deltaText: dDated?.text,
        deltaIsFavorable: dDated?.isFavorable,
        numericValue: ctx.datedCount.toDouble(),
        animatedValueBuilder: (v) => '${v.round()} Objek',
      ),
      DhkpStatItem(
        label: 'Total Jan - Des',
        value: 'Rp ${formatShortRupiah(ctx.sudahBayarNominal)}',
        sub: 'Penerimaan tahun ini',
        color: ctx.primaryTone,
        icon: Icons.date_range_rounded,
        sparklinePoints: ctx.paidNominalSpark,
        deltaText: dTotal?.text,
        deltaIsFavorable: dTotal?.isFavorable,
        numericValue: ctx.sudahBayarNominal.toDouble(),
        animatedValueBuilder: (v) => 'Rp ${formatShortRupiah(v.round())}',
      ),
    ];
  }

  @override
  SimpleExportableTable buildPdfTable(List<DhkpGroupInfo> groups) {
    const rawHeaders = [
      'Bulan',
      'Objek Lunas',
      'Nominal Pembayaran',
      '% Porsi',
    ];
    return SimpleExportableTable(
      headers: rawHeaders.map(BaseTableExporter.cleanPdfText).toList(),
      rows: [
        for (final g in groups)
          [
            BaseTableExporter.cleanPdfText(g.label),
            '${g.lunasNop}',
            formatRupiah(g.lunasNominal),
            '${g.lunasPct.toStringAsFixed(1)}%',
          ],
      ],
    );
  }
}
