import 'package:material_ui/material_ui.dart';

import '../blok_record.dart';
import '../dusun_data.dart';
import '../nop_helper.dart'
    show lookupMandeKelurahanName, nopKecamatan, nopKelurahan;
import 'dhkp_grafik_tab_spec.dart';

/// Mode tampilan blok pada tab Tren saat melihat Semua Blok (mencegah 41 garis tumpang-tindih).
enum DhkpAllBlokTrendMode {
  top5('Top 5 Tertinggi'),
  bottom5('5 Terendah'),
  custom('Pilih Blok');

  final String label;
  const DhkpAllBlokTrendMode(this.label);
}

/// Satu seri garis tren bulanan (Jan–Des) untuk grafik tunggal maupun multi-perbandingan.
class DhkpTrendSeries {
  final String id;
  final String label;
  final List<int> monthlyNominal;
  final List<int> monthlyCounts;
  final int totalNominal;
  final int totalCount;
  final Color color;
  final bool isPrimary;
  final bool isDashed;

  const DhkpTrendSeries({
    required this.id,
    required this.label,
    required this.monthlyNominal,
    required this.monthlyCounts,
    required this.totalNominal,
    required this.totalCount,
    required this.color,
    this.isPrimary = false,
    this.isDashed = false,
  });
}

/// Membangun [MaterialColor] tonal monokromatis dari warna tema pengguna
/// agar seluruh tab, kartu, batang grafik, dan aksen tetap seragam tanpa warna acak.
MaterialColor buildThemeMaterialColor(Color seed) {
  Color tint(double factor) => Color.lerp(seed, Colors.white, factor)!;
  Color shade(double factor) => Color.lerp(seed, Colors.black, factor)!;
  return MaterialColor(seed.toARGB32(), <int, Color>{
    50: tint(0.90),
    100: tint(0.76),
    200: tint(0.58),
    300: tint(0.38),
    400: tint(0.18),
    500: seed,
    600: shade(0.12),
    700: shade(0.24),
    800: shade(0.36),
    900: shade(0.48),
  });
}

/// Membangun palet gradasi harmonis dari [ColorScheme] tema pengguna
/// untuk diagram lingkaran dan multi-seri (tanpa warna pelangi acak).
List<Color> buildThemeSlicePalette(ColorScheme scheme) {
  final p = buildThemeMaterialColor(scheme.primary);
  final s = buildThemeMaterialColor(scheme.secondary);
  final t = buildThemeMaterialColor(scheme.tertiary);
  return <Color>[
    p.shade600,
    p.shade400,
    s.shade600,
    p.shade800,
    t.shade500,
    s.shade400,
    p.shade300,
    t.shade700,
    s.shade800,
    p.shade700,
    t.shade300,
    s.shade300,
  ];
}

/// 5 Tab Kategori Data Grafik Utama:
/// 1. Jumlah Persentase (Default)
/// 2. Jumlah Pendapatan
/// 3. Belum Bayar
/// 4. Sudah Bayar
/// 5. Tren Pembayaran tiap bulan Jan-Des
enum DhkpGrafikTab {
  persentase(
    'Jumlah Persentase',
    'Persentase',
    Icons.pie_chart_rounded,
    Colors.green,
  ),
  pendapatan(
    'Jumlah Pendapatan',
    'Pendapatan',
    Icons.account_balance_wallet_rounded,
    Colors.teal,
  ),
  belumBayar(
    'Belum Bayar',
    'Belum Bayar',
    Icons.pending_actions_rounded,
    Colors.orange,
  ),
  sudahBayar('Sudah Bayar', 'Sudah Bayar', Icons.task_alt_rounded, Colors.blue),
  trenBulanan(
    'Tren Pembayaran',
    'Tren Jan - Des',
    Icons.insights_rounded,
    Colors.purple,
  );

  final String label;
  final String shortLabel;
  final IconData icon;
  final MaterialColor accentColor;
  const DhkpGrafikTab(this.label, this.shortLabel, this.icon, this.accentColor);
}

/// Mode tampilan diagram grafik (Default: Diagram Batang)
enum ChartStyle {
  batang('Batang', Icons.bar_chart_rounded),
  bar('Mendatar', Icons.align_horizontal_left_rounded),
  pie('Lingkaran', Icons.pie_chart_outline_rounded),
  semua('Semua', Icons.dashboard_customize_rounded);

  final String label;
  final IconData icon;
  const ChartStyle(this.label, this.icon);
}

/// Mode pengurutan data pada grafik & tabel
enum GrafikSortMode {
  wilayah('Urut Kode', Icons.sort_by_alpha_rounded),
  tertinggi('Tertinggi ↓', Icons.trending_down_rounded),
  terendah('Terendah ↑', Icons.trending_up_rounded);

  final String label;
  final IconData icon;
  const GrafikSortMode(this.label, this.icon);

  /// Membandingkan dua nilai metrik sesuai arah pengurutan mode ini.
  int compareValues(double a, double b) => switch (this) {
    GrafikSortMode.wilayah => 0,
    GrafikSortMode.tertinggi => b.compareTo(a),
    GrafikSortMode.terendah => a.compareTo(b),
  };
}

String formatShortRupiah(int value) {
  if (value >= 1000000000) {
    return '${(value / 1000000000).toStringAsFixed(1)} M';
  } else if (value >= 1000000) {
    return '${(value / 1000000).toStringAsFixed(1)} Jt';
  } else if (value >= 1000) {
    return '${(value / 1000).toStringAsFixed(0)} Rb';
  }
  return '$value';
}

DateTime? parsePaymentDate(String? raw) =>
    DhkpGrafikAnalytics.parsePaymentDate(raw);

class DhkpGroupInfo {
  final String label;
  final int totalNop;
  final int lunasNop;
  final int belumBayarNop;
  final int lunasNominal;
  final int belumBayarNominal;
  final int totalNominal;
  final double lunasPct;
  final double lunasNopPct;

  const DhkpGroupInfo({
    required this.label,
    required this.totalNop,
    required this.lunasNop,
    required this.belumBayarNop,
    required this.lunasNominal,
    required this.belumBayarNominal,
    required this.totalNominal,
    required this.lunasPct,
    required this.lunasNopPct,
  });
}

class DhkpPieSliceInfo {
  final String label;
  final double nominal;
  final double ratio;
  final Color color;

  const DhkpPieSliceInfo({
    required this.label,
    required this.nominal,
    required this.ratio,
    required this.color,
  });
}

class DhkpStatItem {
  final String label;
  final String value;
  final String sub;
  final MaterialColor color;
  final IconData icon;
  final List<double>? sparklinePoints;
  final String? deltaText;
  final bool? deltaIsFavorable;
  final double? gaugeRatio;
  final double? numericValue;
  final String Function(double animatedValue)? animatedValueBuilder;

  const DhkpStatItem({
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
    required this.icon,
    this.sparklinePoints,
    this.deltaText,
    this.deltaIsFavorable,
    this.gaugeRatio,
    this.numericValue,
    this.animatedValueBuilder,
  });
}

class DhkpGaugeSummary {
  final String scopeTitle;
  final String tahun;
  final double achievedPct;
  final double objPct;
  final int paidNominal;
  final int targetNominal;
  final int paidCount;
  final int totalCount;
  final String? prevYear;
  final String? deltaText;
  final bool deltaIsFavorable;
  final MaterialColor accentColor;

  const DhkpGaugeSummary({
    required this.scopeTitle,
    required this.tahun,
    required this.achievedPct,
    required this.objPct,
    required this.paidNominal,
    required this.targetNominal,
    required this.paidCount,
    required this.totalCount,
    this.prevYear,
    this.deltaText,
    this.deltaIsFavorable = true,
    this.accentColor = Colors.green,
  });
}

/// Ringkasan agregat 1 periode tahunan untuk kebutuhan komparasi YoY.
class DhkpPeriodSummary {
  final int totalNop;
  final int paidCount;
  final int unpaidCount;
  final int paidNominal;
  final int unpaidNominal;
  final int targetNominal;
  final double lunasNominalPct;
  final double lunasNopPct;
  final int datedCount;

  const DhkpPeriodSummary({
    required this.totalNop,
    required this.paidCount,
    required this.unpaidCount,
    required this.paidNominal,
    required this.unpaidNominal,
    required this.targetNominal,
    required this.lunasNominalPct,
    required this.lunasNopPct,
    required this.datedCount,
  });
}

/// Konteks metrik pra-hitung yang dikirim oleh [DhkpGrafikAnalytics.buildHighlightStats]
/// ke [DhkpGrafikTabSpec.buildHighlightStats].
class DhkpHighlightStatsContext {
  final int totalNop;
  final int sudahBayarCount;
  final int belumBayarCount;
  final int sudahBayarNominal;
  final int belumBayarNominal;
  final int totalNominalTarget;
  final double lunasNominalPct;
  final double lunasNopPct;
  final MaterialColor primaryTone;
  final MaterialColor secondaryTone;
  final MaterialColor tertiaryTone;
  final List<int> monthlyNominal;
  final List<int> monthlyCounts;
  final int datedCount;
  final DhkpPeriodSummary? previousPeriod;
  final String? previousYearLabel;
  final List<double>? paidNominalSpark;
  final List<double>? paidCountSpark;
  final List<double>? monthlyVelocitySpark;
  final List<double>? monthlyCountVelocitySpark;
  final List<double>? groupTargets;
  final List<double>? groupUnpaidNominal;
  final List<double>? groupUnpaidCount;
  final List<double>? groupPct;
  final List<double>? groupNopPct;

  const DhkpHighlightStatsContext({
    required this.totalNop,
    required this.sudahBayarCount,
    required this.belumBayarCount,
    required this.sudahBayarNominal,
    required this.belumBayarNominal,
    required this.totalNominalTarget,
    required this.lunasNominalPct,
    required this.lunasNopPct,
    required this.primaryTone,
    required this.secondaryTone,
    required this.tertiaryTone,
    required this.monthlyNominal,
    required this.monthlyCounts,
    required this.datedCount,
    required this.previousPeriod,
    required this.previousYearLabel,
    required this.paidNominalSpark,
    required this.paidCountSpark,
    required this.monthlyVelocitySpark,
    required this.monthlyCountVelocitySpark,
    required this.groupTargets,
    required this.groupUnpaidNominal,
    required this.groupUnpaidCount,
    required this.groupPct,
    required this.groupNopPct,
  });

  ({String text, bool isFavorable})? computeDelta({
    required double current,
    required double? previous,
    bool isPercentagePoint = false,
    bool favorableWhenHigher = true,
  }) => DhkpGrafikAnalytics.computePeriodDelta(
    current: current,
    previous: previous,
    prevYear: previousYearLabel,
    isPercentagePoint: isPercentagePoint,
    favorableWhenHigher: favorableWhenHigher,
  );

  List<double>? validSparkline(List<double> raw) =>
      DhkpGrafikAnalytics.validSparkline(raw);
}

/// Kontrak strategi pengelompokan daftar [BlokRecord] menjadi kelompok [DhkpGroupInfo].
abstract interface class DhkpGroupingStrategy {
  List<DhkpGroupInfo> group(List<BlokRecord> records);
}

/// Menggabungkan seluruh record ke dalam 1 entitas tunggal (Se-Desa / Se-Kedusunan / Se-Kecamatan).
class SingleEntityGrouping implements DhkpGroupingStrategy {
  final String label;

  const SingleEntityGrouping({this.label = 'Se-Desa'});

  @override
  List<DhkpGroupInfo> group(List<BlokRecord> records) {
    if (records.isEmpty) return const [];
    return [DhkpGrafikAnalytics.summarizeGroup(label, records)];
  }
}

/// Mengelompokkan record berdasarkan kode 3-digit kelurahan/desa pada NOP.
class DesaGrouping implements DhkpGroupingStrategy {
  const DesaGrouping();

  @override
  List<DhkpGroupInfo> group(List<BlokRecord> records) {
    final desaMap = <String, List<BlokRecord>>{};
    for (final r in records) {
      final d = r.nop.replaceAll(DhkpGrafikAnalytics._nonDigitRegex, '');
      final kel = d.length == 18 ? nopKelurahan(d) : '000';
      desaMap.putIfAbsent(kel, () => []).add(r);
    }
    final sortedKels = desaMap.keys.toList()..sort();
    return [
      for (final kel in sortedKels)
        DhkpGrafikAnalytics.summarizeGroup(
          DhkpGrafikAnalytics.formatDesaLabel(kel),
          desaMap[kel]!,
        ),
    ];
  }
}

/// Mengelompokkan record berdasarkan pemetaan dusun aktif pada [dusunList].
class DusunGrouping implements DhkpGroupingStrategy {
  const DusunGrouping();

  @override
  List<DhkpGroupInfo> group(List<BlokRecord> records) {
    final list = <DhkpGroupInfo>[];
    for (final dusun in dusunList) {
      final dBloks = dusun.bloks.toSet();
      final dRecs = records.where((r) => dBloks.contains(r.blok)).toList();
      if (dRecs.isEmpty) continue;
      list.add(
        DhkpGrafikAnalytics.summarizeGroup('Dusun ${dusun.number}', dRecs),
      );
    }
    return list;
  }
}

/// Mengelompokkan record berdasarkan kode blok NOP secara terurut menaik.
class BlokGrouping implements DhkpGroupingStrategy {
  const BlokGrouping();

  @override
  List<DhkpGroupInfo> group(List<BlokRecord> records) {
    final blokMap = <String, List<BlokRecord>>{};
    for (final r in records) {
      blokMap.putIfAbsent(r.blok, () => []).add(r);
    }
    final sortedBlokKeys = blokMap.keys.toList()..sort();
    return [
      for (final b in sortedBlokKeys)
        DhkpGrafikAnalytics.summarizeGroup(
          'Blok ${int.tryParse(b) ?? b}',
          blokMap[b]!,
        ),
    ];
  }
}

typedef _MonthlyBucketEntry<K> = ({
  K key,
  String id,
  String label,
  List<int> nominal,
  List<int> counts,
  int totalNominal,
  int totalCount,
});

class DhkpGrafikAnalytics {
  const DhkpGrafikAnalytics._();

  static final RegExp _nonDigitRegex = RegExp(r'[^0-9]');

  static DateTime? parsePaymentDate(String? raw) {
    if (raw == null) return null;
    final s = raw.trim();
    if (s.isEmpty || RegExp(r'^\d{4}$').hasMatch(s) || s == '-' || s == '0') {
      return null;
    }
    try {
      if (s.length > 4) {
        return DateTime.parse(s);
      }
    } catch (_) {}
    final dmy = RegExp(
      r'^(\d{1,2})[-\/](\d{1,2})[-\/](\d{4})(?:\s+(\d{1,2}):(\d{1,2})(?::(\d{1,2}))?)?',
    ).firstMatch(s);
    if (dmy != null) {
      final d = int.tryParse(dmy.group(1)!);
      final m = int.tryParse(dmy.group(2)!);
      final y = int.tryParse(dmy.group(3)!);
      final hour = int.tryParse(dmy.group(4) ?? '') ?? 0;
      final minute = int.tryParse(dmy.group(5) ?? '') ?? 0;
      final second = int.tryParse(dmy.group(6) ?? '') ?? 0;
      if (d != null && m != null && y != null) {
        return DateTime(y, m, d, hour, minute, second);
      }
    }
    return null;
  }

  /// Membandingkan dua [BlokRecord] berdasarkan tanggal bayar (catatan bertanggal
  /// selalu didahulukan sebelum yang kosong, lalu tie-break dengan NOP).
  static int comparePaymentDate(
    BlokRecord a,
    BlokRecord b, {
    bool descending = false,
  }) {
    final dtA = parsePaymentDate(a.tanggalBayar);
    final dtB = parsePaymentDate(b.tanggalBayar);
    if (dtA != null && dtB != null) {
      final cmp = descending ? dtB.compareTo(dtA) : dtA.compareTo(dtB);
      if (cmp != 0) return cmp;
    } else if (dtA != null) {
      return -1;
    } else if (dtB != null) {
      return 1;
    }
    return a.nop.compareTo(b.nop);
  }

  static const monthNames = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Ags',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static const fullMonthNames = <String>[
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  /// Format tanggal bayar beserta jam bayar untuk rincian bulanan.
  /// Contoh: "15 Juli 2026, 14:23:05 WIB" atau "15 Juli 2026" jika tanpa jam.
  static String formatTanggalJamBayar(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '-';
    final dt = parsePaymentDate(raw);
    if (dt == null) return raw;
    final d = dt.day.toString().padLeft(2, '0');
    final monthName = (dt.month >= 1 && dt.month <= 12)
        ? fullMonthNames[dt.month - 1]
        : '${dt.month}';
    final y = dt.year;
    final hasTime = raw.contains(':');
    if (hasTime) {
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      final s = dt.second.toString().padLeft(2, '0');
      return '$d $monthName $y, $h:$m:$s WIB';
    }
    return '$d $monthName $y';
  }

  /// Ambil daftar objek pajak yang sudah lunas pada bulan tertentu [monthIndex] (1..12),
  /// diurutkan default dari waktu pembayaran terlama ke terbaru (awal ke akhir bulan).
  /// Parameter opsional [tahun] memastikan hanya transaksi pembayaran di tahun tersebut yang diambil.
  static List<BlokRecord> getPaidRecordsForMonth(
    List<BlokRecord> records,
    int monthIndex, {
    String? tahun,
  }) {
    final filtered = <BlokRecord>[];
    for (final r in records) {
      if (r.isPaid && r.tanggalBayar.isNotEmpty) {
        final dt = parsePaymentDate(r.tanggalBayar);
        if (dt != null && dt.month == monthIndex) {
          if (tahun != null &&
              tahun.isNotEmpty &&
              dt.year.toString() != tahun) {
            continue;
          }
          if (r.tahunBayar.isNotEmpty && dt.year.toString() != r.tahunBayar) {
            continue;
          }
          filtered.add(r);
        }
      }
    }
    filtered.sort(comparePaymentDate);
    return filtered;
  }

  static ({
    List<int> nominal,
    List<int> counts,
    int totalNominal,
    int totalCount,
  })
  _aggregateMonthly(List<BlokRecord> records, {String? tahun}) {
    final monthlyNominal = List<int>.filled(12, 0);
    final monthlyCount = List<int>.filled(12, 0);

    for (final r in records) {
      if (r.isPaid && r.tanggalBayar.isNotEmpty) {
        final dt = parsePaymentDate(r.tanggalBayar);
        if (dt != null && dt.month >= 1 && dt.month <= 12) {
          if (tahun != null &&
              tahun.isNotEmpty &&
              dt.year.toString() != tahun) {
            continue;
          }
          if (r.tahunBayar.isNotEmpty && dt.year.toString() != r.tahunBayar) {
            continue;
          }
          monthlyNominal[dt.month - 1] += r.jumlahPbbValue;
          monthlyCount[dt.month - 1]++;
        }
      }
    }

    final totalNominal = monthlyNominal.fold<int>(0, (sum, v) => sum + v);
    final totalCount = monthlyCount.fold<int>(0, (sum, v) => sum + v);
    return (
      nominal: monthlyNominal,
      counts: monthlyCount,
      totalNominal: totalNominal,
      totalCount: totalCount,
    );
  }

  /// Menghitung ringkasan [DhkpGroupInfo] dari sekumpulan [BlokRecord].
  static DhkpGroupInfo summarizeGroup(
    String label,
    List<BlokRecord> groupRecs,
  ) {
    final lunasRecs = groupRecs.where((r) => r.isPaid).toList();
    final belumRecs = groupRecs.where((r) => !r.isPaid).toList();

    final lunasNominal = lunasRecs.fold<int>(
      0,
      (sum, r) => sum + r.jumlahPbbValue,
    );
    final belumNominal = belumRecs.fold<int>(
      0,
      (sum, r) => sum + r.jumlahPbbValue,
    );
    final totalNominal = groupRecs.fold<int>(
      0,
      (sum, r) => sum + r.jumlahPbbValue,
    );

    final lunasNopPct = groupRecs.isNotEmpty
        ? (lunasRecs.length / groupRecs.length * 100)
        : 0.0;
    final lunasPct = (totalNominal > 0 && belumNominal > 0)
        ? (lunasNominal / totalNominal * 100)
        : (belumRecs.isEmpty
              ? (groupRecs.isNotEmpty ? 100.0 : 0.0)
              : lunasNopPct);

    return DhkpGroupInfo(
      label: label,
      totalNop: groupRecs.length,
      lunasNop: lunasRecs.length,
      belumBayarNop: belumRecs.length,
      lunasNominal: lunasNominal,
      belumBayarNominal: belumNominal,
      totalNominal: totalNominal,
      lunasPct: lunasPct,
      lunasNopPct: lunasNopPct,
    );
  }

  static List<Color> trendSeriesPalette({required bool isDark}) => isDark
      ? const [
          Color(0xFFA78BFA),
          Color(0xFF38BDF8),
          Color(0xFF34D399),
          Color(0xFFFBBF24),
          Color(0xFFF472B6),
          Color(0xFF818CF8),
          Color(0xFF2DD4BF),
          Color(0xFFFB923C),
          Color(0xFF60A5FA),
          Color(0xFFA3E635),
          Color(0xFFC084FC),
          Color(0xFFFB7185),
        ]
      : const [
          Color(0xFF7C3AED),
          Color(0xFF0284C7),
          Color(0xFF059669),
          Color(0xFFD97706),
          Color(0xFFDB2777),
          Color(0xFF4F46E5),
          Color(0xFF0D9488),
          Color(0xFFEA580C),
          Color(0xFF2563EB),
          Color(0xFF65A30D),
          Color(0xFF9333EA),
          Color(0xFFE11D48),
        ];

  /// Menentukan 1 kode kecamatan utama dari dataset (antisipasi skala kecamatan: batas 1 kecamatan).
  static String resolvePrimaryKecamatanCode(List<BlokRecord> records) {
    final counts = <String, int>{};
    for (final r in records) {
      final d = r.nop.replaceAll(_nonDigitRegex, '');
      if (d.length == 18) {
        final kec = nopKecamatan(d);
        counts[kec] = (counts[kec] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) return '';
    final sorted = counts.entries.toList()
      ..sort((a, b) {
        final cmp = b.value.compareTo(a.value);
        return cmp != 0 ? cmp : a.key.compareTo(b.key);
      });
    return sorted.first.key;
  }

  /// Mengambil daftar kode kelurahan/desa unik di dalam 1 kecamatan.
  static List<String> resolveDesaCodesInKecamatan(
    List<BlokRecord> records,
    String kecamatanCode,
  ) {
    final set = <String>{};
    for (final r in records) {
      final d = r.nop.replaceAll(_nonDigitRegex, '');
      if (d.length == 18 &&
          (kecamatanCode.isEmpty || nopKecamatan(d) == kecamatanCode)) {
        set.add(nopKelurahan(d));
      }
    }
    return set.toList()..sort();
  }

  /// Format nama desa dari kode 3 digit NOP.
  static String formatDesaLabel(String kelCode) {
    final raw = lookupMandeKelurahanName(kelCode);
    if (raw.startsWith('Desa ')) return raw;
    final lower = raw.toLowerCase();
    return 'Desa ${lower[0].toUpperCase()}${lower.substring(1)}';
  }

  static List<DhkpGroupInfo> buildMonthGroups(
    List<BlokRecord> records, {
    String? tahun,
  }) {
    final agg = _aggregateMonthly(records, tahun: tahun);
    final monthGroups = <DhkpGroupInfo>[];
    for (int i = 0; i < 12; i++) {
      final nom = agg.nominal[i];
      final cnt = agg.counts[i];
      final pct = agg.totalNominal > 0 ? (nom / agg.totalNominal * 100) : 0.0;
      monthGroups.add(
        DhkpGroupInfo(
          label: monthNames[i],
          totalNop: cnt,
          lunasNop: cnt,
          belumBayarNop: 0,
          lunasNominal: nom,
          belumBayarNominal: 0,
          totalNominal: nom,
          lunasPct: pct,
          lunasNopPct: agg.totalCount > 0 ? (cnt / agg.totalCount * 100) : 0.0,
        ),
      );
    }
    return monthGroups;
  }

  /// Helper generik pembangun daftar [DhkpTrendSeries] dari kumpulan bucket
  /// berkunci `<K>` agar agregasi bulanan & pewarnaan seri tidak terduplikasi.
  static List<DhkpTrendSeries> _buildMonthlySeriesFromBuckets<K>({
    required Iterable<MapEntry<K, List<BlokRecord>>> buckets,
    required String Function(K key) idBuilder,
    required String Function(K key) labelBuilder,
    required bool isDark,
    String? tahun,
    List<_MonthlyBucketEntry<K>> Function(List<_MonthlyBucketEntry<K>> entries)?
    selector,
  }) {
    final computed = <_MonthlyBucketEntry<K>>[
      for (final entry in buckets)
        () {
          final agg = _aggregateMonthly(entry.value, tahun: tahun);
          return (
            key: entry.key,
            id: idBuilder(entry.key),
            label: labelBuilder(entry.key),
            nominal: agg.nominal,
            counts: agg.counts,
            totalNominal: agg.totalNominal,
            totalCount: agg.totalCount,
          );
        }(),
    ];

    final selected = selector != null ? selector(computed) : computed;
    final palette = trendSeriesPalette(isDark: isDark);
    return [
      for (int i = 0; i < selected.length; i++)
        DhkpTrendSeries(
          id: selected[i].id,
          label: selected[i].label,
          monthlyNominal: selected[i].nominal,
          monthlyCounts: selected[i].counts,
          totalNominal: selected[i].totalNominal,
          totalCount: selected[i].totalCount,
          color: palette[i % palette.length],
        ),
    ];
  }

  /// Membangun seri perbandingan lintas tahun (maksimal [maxYears] = 5 tahun)
  /// khusus untuk 1 entitas tunggal (mis. Se-Desa, Se-Kecamatan, atau 1 Dusun/Kadus).
  static List<DhkpTrendSeries> buildYearComparisonSeries({
    required List<BlokRecord> entityRecords,
    required String primaryYear,
    required List<String> compareYears,
    required bool isDark,
    int maxYears = 5,
  }) {
    final orderedYears = <String>[primaryYear];
    final others = compareYears.where((y) => y != primaryYear).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    for (final y in others) {
      if (orderedYears.length >= maxYears) break;
      orderedYears.add(y);
    }

    final palette = trendSeriesPalette(isDark: isDark);
    final series = <DhkpTrendSeries>[];
    for (int i = 0; i < orderedYears.length; i++) {
      final year = orderedYears[i];
      final yearRecs = entityRecords.where((r) {
        if (r.tahunBayar.isNotEmpty) return r.tahunBayar == year;
        final dt = parsePaymentDate(r.tanggalBayar);
        return dt != null && dt.year.toString() == year;
      }).toList();
      final agg = _aggregateMonthly(yearRecs, tahun: year);
      series.add(
        DhkpTrendSeries(
          id: 'year:$year',
          label: year,
          monthlyNominal: agg.nominal,
          monthlyCounts: agg.counts,
          totalNominal: agg.totalNominal,
          totalCount: agg.totalCount,
          color: palette[i % palette.length],
          isPrimary: i == 0,
          isDashed: i > 0,
        ),
      );
    }
    return series;
  }

  /// Membangun seri garis tren per Dusun (Dusun 1–5) pada tahun aktif.
  static List<DhkpTrendSeries> buildMultiDusunMonthlySeries({
    required List<BlokRecord> records,
    String? tahun,
    required bool isDark,
  }) {
    final buckets = <MapEntry<int, List<BlokRecord>>>[];
    for (final dusun in dusunList) {
      final dBloks = dusun.bloks.toSet();
      final dRecs = records.where((r) => dBloks.contains(r.blok)).toList();
      if (dRecs.isEmpty) continue;
      buckets.add(MapEntry(dusun.number, dRecs));
    }
    return _buildMonthlySeriesFromBuckets<int>(
      buckets: buckets,
      idBuilder: (dusunNumber) => 'dusun:$dusunNumber',
      labelBuilder: (dusunNumber) => 'Dusun $dusunNumber',
      isDark: isDark,
      tahun: tahun,
    );
  }

  /// Membangun seri garis tren per Blok.
  /// Jika [dusunNumber] diisi, mengembalikan semua blok dalam dusun tersebut (maks ~12 di Dusun 3).
  /// Jika [dusunNumber] null (Semua Blok), menerapkan [mode] (Top 5 / 5 Terendah / Pilih Manual maks 6)
  /// untuk mencegah 41 garis menumpuk.
  static List<DhkpTrendSeries> buildBlokMonthlySeries({
    required List<BlokRecord> records,
    String? tahun,
    required bool isDark,
    int? dusunNumber,
    DhkpAllBlokTrendMode mode = DhkpAllBlokTrendMode.top5,
    Set<String> customBloks = const {},
    int maxCustomBloks = 6,
  }) {
    final allowedBloks = dusunNumber != null
        ? (dusunByNumber(dusunNumber)?.bloks.toSet() ?? <String>{})
        : null;

    final blokMap = <String, List<BlokRecord>>{};
    for (final r in records) {
      if (allowedBloks != null && !allowedBloks.contains(r.blok)) continue;
      blokMap.putIfAbsent(r.blok, () => []).add(r);
    }
    final sortedBloks = blokMap.keys.toList()..sort();

    return _buildMonthlySeriesFromBuckets<String>(
      buckets: [for (final b in sortedBloks) MapEntry(b, blokMap[b]!)],
      idBuilder: (b) => 'blok:$b',
      labelBuilder: (b) => 'Blok ${int.tryParse(b) ?? b}',
      isDark: isDark,
      tahun: tahun,
      selector: dusunNumber != null
          ? null
          : (computed) => switch (mode) {
              DhkpAllBlokTrendMode.top5 =>
                ([...computed]..sort((a, b) {
                      final cmp = b.totalNominal.compareTo(a.totalNominal);
                      if (cmp != 0) return cmp;
                      final cntCmp = b.totalCount.compareTo(a.totalCount);
                      return cntCmp != 0 ? cntCmp : a.key.compareTo(b.key);
                    }))
                    .take(5)
                    .toList(),
              DhkpAllBlokTrendMode.bottom5 =>
                ([...computed]..sort((a, b) {
                      final cmp = a.totalNominal.compareTo(b.totalNominal);
                      if (cmp != 0) return cmp;
                      final cntCmp = a.totalCount.compareTo(b.totalCount);
                      return cntCmp != 0 ? cntCmp : a.key.compareTo(b.key);
                    }))
                    .take(5)
                    .toList(),
              DhkpAllBlokTrendMode.custom => () {
                final chosen = computed
                    .where((e) => customBloks.contains(e.key))
                    .take(maxCustomBloks)
                    .toList();
                if (chosen.isNotEmpty) return chosen;
                return ([...computed]..sort(
                      (a, b) => b.totalNominal.compareTo(a.totalNominal),
                    ))
                    .take(5)
                    .toList();
              }(),
            },
    );
  }

  /// Membangun seri garis tren per Desa di dalam 1 Kecamatan (maks [maxDesas] = 5 desa).
  static List<DhkpTrendSeries> buildDesaMonthlySeries({
    required List<BlokRecord> records,
    String? tahun,
    required bool isDark,
    Set<String> customDesas = const {},
    int maxDesas = 5,
  }) {
    final desaMap = <String, List<BlokRecord>>{};
    for (final r in records) {
      final d = r.nop.replaceAll(_nonDigitRegex, '');
      final kel = d.length == 18 ? nopKelurahan(d) : '000';
      desaMap.putIfAbsent(kel, () => []).add(r);
    }

    return _buildMonthlySeriesFromBuckets<String>(
      buckets: desaMap.entries,
      idBuilder: (kel) => 'desa:$kel',
      labelBuilder: formatDesaLabel,
      isDark: isDark,
      tahun: tahun,
      selector: (computed) {
        if (customDesas.isNotEmpty) {
          final chosen = computed
              .where((e) => customDesas.contains(e.key))
              .take(maxDesas)
              .toList();
          if (chosen.isNotEmpty) return chosen;
        }
        return ([...computed]
              ..sort((a, b) => b.totalNominal.compareTo(a.totalNominal)))
            .take(maxDesas)
            .toList();
      },
    );
  }

  /// Memilih strategi pengelompokan ([DhkpGroupingStrategy]) yang sesuai dengan
  /// parameter cakupan aktif.
  static DhkpGroupingStrategy resolveGroupingStrategy({
    required bool hasMultiDusun,
    required bool groupByDusun,
    int? drillDownDusun,
    bool seDesaMode = false,
    bool groupByDesa = false,
    String singleEntityLabel = 'Se-Desa',
  }) {
    if (seDesaMode && drillDownDusun == null) {
      return SingleEntityGrouping(label: singleEntityLabel);
    }
    if (groupByDesa && drillDownDusun == null) {
      return const DesaGrouping();
    }
    if (hasMultiDusun && groupByDusun && drillDownDusun == null) {
      return const DusunGrouping();
    }
    return const BlokGrouping();
  }

  static List<DhkpGroupInfo> groupData(
    List<BlokRecord> records, {
    required bool hasMultiDusun,
    required bool groupByDusun,
    int? drillDownDusun,
    bool seDesaMode = false,
    bool groupByDesa = false,
    String singleEntityLabel = 'Se-Desa',
    GrafikSortMode sortMode = GrafikSortMode.wilayah,
    double Function(DhkpGroupInfo)? sortValueFn,
    bool applySort = true,
  }) {
    final strategy = resolveGroupingStrategy(
      hasMultiDusun: hasMultiDusun,
      groupByDusun: groupByDusun,
      drillDownDusun: drillDownDusun,
      seDesaMode: seDesaMode,
      groupByDesa: groupByDesa,
      singleEntityLabel: singleEntityLabel,
    );

    var list = List<DhkpGroupInfo>.of(strategy.group(records));
    if (list.isEmpty && strategy is DusunGrouping && records.isNotEmpty) {
      list = List<DhkpGroupInfo>.of(const BlokGrouping().group(records));
    }

    if (applySort &&
        sortValueFn != null &&
        sortMode != GrafikSortMode.wilayah) {
      list.sort(
        (a, b) => sortMode.compareValues(sortValueFn(a), sortValueFn(b)),
      );
    }

    return list;
  }

  static List<DhkpPieSliceInfo> makeSlices(
    List<DhkpGroupInfo> groups,
    double Function(DhkpGroupInfo) valFn,
    double totalVal, {
    List<Color>? palette,
  }) {
    final fallbackBase = buildThemeMaterialColor(const Color(0xFF2E7D32));
    final colors = (palette != null && palette.isNotEmpty)
        ? palette
        : <Color>[
            fallbackBase.shade700,
            fallbackBase.shade500,
            fallbackBase.shade300,
            fallbackBase.shade800,
            fallbackBase.shade400,
            fallbackBase.shade600,
            fallbackBase.shade200,
            fallbackBase.shade900,
          ];
    final slices = <DhkpPieSliceInfo>[];
    for (int i = 0; i < groups.length; i++) {
      final g = groups[i];
      final val = valFn(g);
      if (val <= 0) continue;
      final ratio = totalVal > 0 ? (val / totalVal) : 0.0;
      slices.add(
        DhkpPieSliceInfo(
          label: g.label,
          nominal: val,
          ratio: ratio,
          color: colors[i % colors.length],
        ),
      );
    }
    return slices;
  }

  static List<double>? validSparkline(List<double> raw) {
    if (raw.length < 2) return null;
    var hasNonZero = false;
    var hasVariance = false;
    final first = raw.first;
    for (final v in raw) {
      if (v > 0) hasNonZero = true;
      if ((v - first).abs() > 1e-6) hasVariance = true;
    }
    if (!hasNonZero || !hasVariance) return null;
    return raw;
  }

  static List<double>? _buildMonthlySparkline(
    List<int> monthlyBuckets, {
    required bool cumulative,
    List<double>? fallbackGroupValues,
  }) {
    var nonZeroCount = 0;
    var lastActive = -1;
    for (int i = 0; i < monthlyBuckets.length; i++) {
      if (monthlyBuckets[i] > 0) {
        nonZeroCount++;
        lastActive = i;
      }
    }
    if (nonZeroCount >= 2 && lastActive >= 1) {
      final pts = <double>[];
      var running = 0.0;
      for (int i = 0; i <= lastActive; i++) {
        final v = monthlyBuckets[i].toDouble();
        running = cumulative ? (running + v) : v;
        pts.add(running);
      }
      final valid = validSparkline(pts);
      if (valid != null) return valid;
    }
    if (fallbackGroupValues != null && fallbackGroupValues.length >= 2) {
      return validSparkline(fallbackGroupValues.take(12).toList());
    }
    return null;
  }

  static ({String text, bool isFavorable})? computePeriodDelta({
    required double current,
    required double? previous,
    required String? prevYear,
    bool isPercentagePoint = false,
    bool favorableWhenHigher = true,
  }) {
    if (previous == null || prevYear == null || prevYear.isEmpty) {
      return null;
    }
    if (isPercentagePoint) {
      final diff = current - previous;
      if (diff.abs() < 0.05) {
        return (text: '0.0% vs $prevYear', isFavorable: true);
      }
      final sign = diff > 0 ? '+' : '';
      return (
        text: '$sign${diff.toStringAsFixed(1)}% vs $prevYear',
        isFavorable: favorableWhenHigher ? diff >= 0 : diff <= 0,
      );
    }
    if (previous <= 0) return null;
    final pct = ((current - previous) / previous) * 100.0;
    final formatted = pct.abs() > 999
        ? '${pct >= 0 ? '>' : '<-'}999%'
        : pct.abs() >= 100
        ? '${pct > 0 ? '+' : ''}${pct.round()}%'
        : '${pct > 0 ? '+' : ''}${pct.toStringAsFixed(1)}%';
    return (
      text: '$formatted vs $prevYear',
      isFavorable: favorableWhenHigher ? pct >= 0 : pct <= 0,
    );
  }

  static DhkpPeriodSummary _summarizePeriod(
    List<BlokRecord> recs, {
    String? tahun,
  }) {
    var paidCount = 0;
    var unpaidCount = 0;
    var paidNominal = 0;
    var unpaidNominal = 0;
    var targetNominal = 0;
    for (final r in recs) {
      final val = r.jumlahPbbValue;
      targetNominal += val;
      if (r.isPaid) {
        paidCount++;
        paidNominal += val;
      } else {
        unpaidCount++;
        unpaidNominal += val;
      }
    }
    final totalNop = recs.length;
    final lunasNopPct = totalNop > 0 ? (paidCount / totalNop * 100) : 0.0;
    final lunasNominalPct = (targetNominal > 0 && unpaidNominal > 0)
        ? (paidNominal / targetNominal * 100)
        : (unpaidCount == 0 ? (totalNop > 0 ? 100.0 : 0.0) : lunasNopPct);
    final agg = _aggregateMonthly(recs, tahun: tahun);
    return DhkpPeriodSummary(
      totalNop: totalNop,
      paidCount: paidCount,
      unpaidCount: unpaidCount,
      paidNominal: paidNominal,
      unpaidNominal: unpaidNominal,
      targetNominal: targetNominal,
      lunasNominalPct: lunasNominalPct,
      lunasNopPct: lunasNopPct,
      datedCount: agg.totalCount,
    );
  }

  static DhkpGaugeSummary buildGaugeSummary({
    required String scopeTitle,
    required String tahun,
    required int paidNominal,
    required int targetNominal,
    required int paidCount,
    required int totalCount,
    required double achievedPct,
    required double objPct,
    MaterialColor accentColor = Colors.green,
    List<BlokRecord>? previousYearRecords,
    String? previousYearLabel,
  }) {
    String? deltaText;
    var deltaIsFavorable = true;
    if (previousYearRecords != null &&
        previousYearRecords.isNotEmpty &&
        previousYearLabel != null &&
        previousYearLabel.isNotEmpty) {
      final prev = _summarizePeriod(
        previousYearRecords,
        tahun: previousYearLabel,
      );
      final delta = computePeriodDelta(
        current: achievedPct,
        previous: prev.lunasNominalPct,
        prevYear: previousYearLabel,
        isPercentagePoint: true,
        favorableWhenHigher: true,
      );
      if (delta != null) {
        deltaText = delta.text;
        deltaIsFavorable = delta.isFavorable;
      }
    }

    return DhkpGaugeSummary(
      scopeTitle: scopeTitle,
      tahun: tahun,
      achievedPct: achievedPct.clamp(0.0, 100.0),
      objPct: objPct.clamp(0.0, 100.0),
      paidNominal: paidNominal,
      targetNominal: targetNominal,
      paidCount: paidCount,
      totalCount: totalCount,
      prevYear: previousYearLabel,
      deltaText: deltaText,
      deltaIsFavorable: deltaIsFavorable,
      accentColor: accentColor,
    );
  }

  static List<DhkpStatItem> buildHighlightStats({
    required DhkpGrafikTab activeTab,
    required int totalNop,
    required int sudahBayarCount,
    required int belumBayarCount,
    required int sudahBayarNominal,
    required int belumBayarNominal,
    required int totalNominalTarget,
    required double lunasNominalPct,
    required double lunasNopPct,
    required List<BlokRecord> records,
    String? tahun,
    List<BlokRecord>? previousYearRecords,
    String? previousYearLabel,
    List<DhkpGroupInfo>? groups,
    ColorScheme? colorScheme,
  }) {
    final primaryTone = buildThemeMaterialColor(
      colorScheme?.primary ?? const Color(0xFF2E7D32),
    );
    final secondaryTone = buildThemeMaterialColor(
      colorScheme?.secondary ?? primaryTone.shade700,
    );
    final tertiaryTone = buildThemeMaterialColor(
      colorScheme?.tertiary ?? primaryTone.shade400,
    );
    final agg = _aggregateMonthly(records, tahun: tahun);
    final prev =
        (previousYearRecords != null &&
            previousYearRecords.isNotEmpty &&
            previousYearLabel != null &&
            previousYearLabel.isNotEmpty)
        ? _summarizePeriod(previousYearRecords, tahun: previousYearLabel)
        : null;

    final groupTargets = groups?.map((g) => g.totalNominal.toDouble()).toList();
    final groupPaidNominal = groups
        ?.map((g) => g.lunasNominal.toDouble())
        .toList();
    final groupUnpaidNominal = groups
        ?.map((g) => g.belumBayarNominal.toDouble())
        .toList();
    final groupUnpaidCount = groups
        ?.map((g) => g.belumBayarNop.toDouble())
        .toList();
    final groupPct = groups?.map((g) => g.lunasPct).toList();
    final groupNopPct = groups?.map((g) => g.lunasNopPct).toList();
    final groupPaidCount = groups?.map((g) => g.lunasNop.toDouble()).toList();

    final ctx = DhkpHighlightStatsContext(
      totalNop: totalNop,
      sudahBayarCount: sudahBayarCount,
      belumBayarCount: belumBayarCount,
      sudahBayarNominal: sudahBayarNominal,
      belumBayarNominal: belumBayarNominal,
      totalNominalTarget: totalNominalTarget,
      lunasNominalPct: lunasNominalPct,
      lunasNopPct: lunasNopPct,
      primaryTone: primaryTone,
      secondaryTone: secondaryTone,
      tertiaryTone: tertiaryTone,
      monthlyNominal: agg.nominal,
      monthlyCounts: agg.counts,
      datedCount: agg.totalCount,
      previousPeriod: prev,
      previousYearLabel: previousYearLabel,
      paidNominalSpark: _buildMonthlySparkline(
        agg.nominal,
        cumulative: true,
        fallbackGroupValues: groupPaidNominal,
      ),
      paidCountSpark: _buildMonthlySparkline(
        agg.counts,
        cumulative: true,
        fallbackGroupValues: groupPaidCount,
      ),
      monthlyVelocitySpark: _buildMonthlySparkline(
        agg.nominal,
        cumulative: false,
        fallbackGroupValues: groupPaidNominal,
      ),
      monthlyCountVelocitySpark: _buildMonthlySparkline(
        agg.counts,
        cumulative: false,
        fallbackGroupValues: groupPaidCount,
      ),
      groupTargets: groupTargets,
      groupUnpaidNominal: groupUnpaidNominal,
      groupUnpaidCount: groupUnpaidCount,
      groupPct: groupPct,
      groupNopPct: groupNopPct,
    );

    return DhkpGrafikTabSpec.of(activeTab).buildHighlightStats(ctx);
  }
}
