import 'dart:async';

import 'package:flutter/foundation.dart';

import '../batch_notification_service.dart';
import '../blok_data_store.dart';
import '../blok_record.dart';
import '../currency_format.dart';
import '../dusun_data.dart';
import '../nop_helper.dart';
import '../staff_portal_client.dart';
import '../user_friendly_error.dart';
import 'staff_dhkp_generate_service.dart' show StaffDhkpGenerateService;
import 'staff_paginated_table_fetcher.dart';
import 'staff_table_row_parser.dart';

export 'staff_table_row_parser.dart' show ParsedStaffRow;

/// Pilihan mode sinkronisasi DHKP dari Portal Staf
enum StaffSyncMode {
  paidOnly('Hanya Pelunasan (Sudah Bayar Saja) ⚡ Cepat & Rekomendasi'),
  full('Keseluruhan DHKP (Termasuk Belum Bayar) 🐢 Lambat');

  final String label;
  const StaffSyncMode(this.label);
}

/// Pilihan rentang waktu tanggal pelunasan untuk sinkronisasi cepat
enum StaffSyncDatePreset {
  allYear('Sepanjang Tahun Ini (01 Jan s/d Hari Ini)'),
  last7Days('7 Hari Terakhir (⚡ Kilat / Harian)'),
  last30Days('30 Hari Terakhir (1 Bulan)'),
  thisMonth('Bulan Ini (Awal Bulan s/d Hari Ini)'),
  custom('Pilih Tanggal Kustom...');

  final String label;
  const StaffSyncDatePreset(this.label);

  /// Menghitung rentang tanggal `(start, end)` dalam format `YYYY-MM-DD`.
  ({String start, String end}) resolveDateRange(
    String tahun, {
    DateTime? customStart,
    DateTime? customEnd,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final start = switch (this) {
      StaffSyncDatePreset.allYear => '$tahun-01-01',
      StaffSyncDatePreset.last7Days => fmt(
        ref.subtract(const Duration(days: 7)),
      ),
      StaffSyncDatePreset.last30Days => fmt(
        ref.subtract(const Duration(days: 30)),
      ),
      StaffSyncDatePreset.thisMonth =>
        '$tahun-${ref.month.toString().padLeft(2, '0')}-01',
      StaffSyncDatePreset.custom =>
        customStart != null ? fmt(customStart) : '$tahun-01-01',
    };

    final end = (this == StaffSyncDatePreset.custom && customEnd != null)
        ? fmt(customEnd)
        : fmt(ref);

    return (start: start, end: end);
  }
}

/// Ringkasan hasil akhir proses sinkronisasi DHKP dari Portal Staf
class StaffDhkpSyncOutcome {
  final String blokLabel;
  final String tahun;
  final int totalCheckedRows;
  final int updatedPaidCount;
  final int newSpptCount;
  final int alreadyPaidCount;
  final List<String> updatedNops;
  final List<String> newNops;
  final List<BlokRecord> updatedRecords;
  final List<BlokRecord> newRecords;
  final String? errorMessage;
  final bool isCancelled;

  const StaffDhkpSyncOutcome({
    required this.blokLabel,
    required this.tahun,
    this.totalCheckedRows = 0,
    this.updatedPaidCount = 0,
    this.newSpptCount = 0,
    this.alreadyPaidCount = 0,
    this.updatedNops = const [],
    this.newNops = const [],
    this.updatedRecords = const [],
    this.newRecords = const [],
    this.errorMessage,
    this.isCancelled = false,
  });

  bool get isSuccess => errorMessage == null && !isCancelled;
}

/// Status kemajuan terkini saat sinkronisasi sedang berjalan
class StaffDhkpSyncProgress {
  final int currentBlokIndex;
  final int totalBloks;
  final String currentBlok;
  final int totalCheckedRows;
  final int updatedPaidCount;
  final int newSpptCount;
  final String statusMessage;

  const StaffDhkpSyncProgress({
    required this.currentBlokIndex,
    required this.totalBloks,
    required this.currentBlok,
    required this.totalCheckedRows,
    required this.updatedPaidCount,
    required this.newSpptCount,
    required this.statusMessage,
  });

  double get ratio =>
      totalBloks > 0 ? (currentBlokIndex / totalBloks).clamp(0.0, 1.0) : 0.0;
}

/// Service untuk mengeksekusi sinkronisasi data bayar & SPPT baru
/// langsung dari tabel web Portal Staf ke database DHKP lokal.
class StaffDhkpSyncService {
  const StaffDhkpSyncService._();
  static const StaffDhkpSyncService instance = StaffDhkpSyncService._();

  /// Hasil sinkronisasi DHKP terakhir untuk laporan popup atau notifikasi klik
  static StaffDhkpSyncOutcome? lastOutcome;

  /// Facade tipis ke [StaffTableRowParser.parseRow] demi kompatibilitas publik.
  static ParsedStaffRow? parseRow(
    List<String> cells,
    List<String> headers, {
    String? defaultTahun,
  }) => StaffTableRowParser.parseRow(cells, headers, defaultTahun: defaultTahun);

  /// Facade tipis ke [StaffTableRowParser.normalizePaymentDate] demi kompatibilitas publik.
  static String normalizePaymentDate(String raw, {String? defaultTahun}) =>
      StaffTableRowParser.normalizePaymentDate(raw, defaultTahun: defaultTahun);

  /// Eksekusi sinkronisasi data bayar dari Portal Staf ke DHKP lokal.
  /// Bekerja bertahap per halaman secara ramah server (dilengkapi retry otomatis, jeda adaptif & wake lock).
  Future<StaffDhkpSyncOutcome> syncBloks({
    required StaffPortalClient client,
    required String tahun,
    required List<String> bloks,
    required String kelurahanCode,
    required String kecamatanCode,
    StaffSyncMode mode = StaffSyncMode.paidOnly,
    String? tglBayarAwal,
    String? tglBayarAkhir,
    String? tglCutoff,
    String bukuMin = '',
    String bukuMax = '',
    Duration pacingDelay = const Duration(milliseconds: 350),
    Duration retryBaseDelay = const Duration(milliseconds: 1200),
    int maxRetriesPerPage = 3,
    int maxPages = 1000,
    void Function(StaffDhkpSyncProgress progress)? onProgress,
    bool Function()? shouldCancel,
    bool Function()? isPaused,
    int initialPageBb = 1,
    int initialPageSb = 1,
    bool skipBelumBayar = false,
    void Function(int nextPageBb, int nextPageSb, bool bbCompleted)?
    onPageCheckpoint,
  }) async {
    final todayIso = DateTime.now().toIso8601String().substring(0, 10);
    final effectiveTglAwal = (tglBayarAwal != null && tglBayarAwal.isNotEmpty)
        ? tglBayarAwal
        : '$tahun-01-01';
    final effectiveTglAkhir =
        (tglBayarAkhir != null && tglBayarAkhir.isNotEmpty)
        ? tglBayarAkhir
        : todayIso;
    final effectiveCutoff = (tglCutoff != null && tglCutoff.isNotEmpty)
        ? tglCutoff
        : todayIso;

    // Normalisasi kode wilayah V-Tax lewat resolver terpusat agar konsisten untuk akun Bapenda/Kecamatan/Desa
    final resolvedWilayah = StaffDhkpGenerateService.resolveWilayahParameters(
      kelurahanCode: kelurahanCode,
      kecamatanCode: kecamatanCode,
      desaName: '',
      kecamatanName: '',
      clientKelurahanCode: client.activeKelurahanCode,
      clientKecamatanCode: client.activeKecamatanCode,
    );
    final effKecCode = resolvedWilayah.vtaxKecCode;
    final effKelCode = resolvedWilayah.vtaxKelCode;
    final effKecName = activeKecamatanName.isNotEmpty
        ? activeKecamatanName
        : resolvedWilayah.kecName;
    final effDesaName = activeDesaName.isNotEmpty
        ? activeDesaName
        : resolvedWilayah.desaName;

    final totalBloks = bloks.length;
    final blokSummaryLabel = totalBloks == 1
        ? 'Blok ${bloks.first}'
        : '$totalBloks Blok';

    // 1. Notifikasi awal (Android Foreground Service & 1 notif awal di Desktop)
    await BatchNotificationService.instance.showStarted(
      title: 'Sinkronisasi DHKP Dimulai ($blokSummaryLabel)',
      content: 'Menghubungkan ke Portal Petugas Bapenda ($totalBloks blok)...',
      total: totalBloks,
    );

    var totalCheckedRows = 0;
    var updatedPaidCount = 0;
    var newSpptCount = 0;
    var alreadyPaidCount = 0;
    final updatedNops = <String>[];
    final newNops = <String>[];
    final updatedRecords = <BlokRecord>[];
    final newRecords = <BlokRecord>[];
    final recordsToUpsertMap = <String, BlokRecord>{};

    try {
      if (shouldCancel?.call() ?? false) {
        await BatchNotificationService.instance.showStaffSyncCancelled(
          currentBlok: 0,
          totalBloks: totalBloks,
          updatedPaidCount: 0,
          newSpptCount: 0,
          blokLabel: blokSummaryLabel,
        );
        return StaffDhkpSyncOutcome(
          blokLabel: blokSummaryLabel,
          tahun: tahun,
          isCancelled: true,
        );
      }

      // 2. Baca data DHKP lokal sekali di awal untuk pencocokan cepat
      final existingAll = await BlokDataStore.instance.loadAll();
      final keyToExisting = <String, BlokRecord>{};
      final nopToPriorPbb = <String, String>{};
      final existingBloksSet = <String>{};
      for (final r in existingAll) {
        keyToExisting[r.uniqueKey] = r;
        final rb = r.blok.replaceAll(RegExp(r'[^0-9]'), '').padLeft(3, '0');
        if (rb.isNotEmpty && rb != '000') existingBloksSet.add(rb);
        if (r.jumlahPbbValue > 0) {
          nopToPriorPbb[r.nop] = r.jumlahPbb;
        }
      }

      final targetBlokSet = bloks
          .map((b) => b.replaceAll(RegExp(r'[^0-9]'), '').padLeft(3, '0'))
          .where((b) => b.isNotEmpty && b != '000')
          .toSet();

      final dusunScope = DusunData.instance.scope;
      final dusunAllowedSet = dusunScope.isDusunScope
          ? dusunScope.allowedBloks
                .map((b) => b.replaceAll(RegExp(r'[^0-9]'), '').padLeft(3, '0'))
                .where((b) => b.isNotEmpty && b != '000')
                .toSet()
          : <String>{};

      final isFullVillageSelection =
          dusunAllowedSet.isEmpty &&
          (targetBlokSet.isEmpty ||
              (existingBloksSet.isNotEmpty &&
                  targetBlokSet.length >= existingBloksSet.length &&
                  targetBlokSet.containsAll(existingBloksSet)));

      bool isBlokAllowed(String blok3) {
        if (dusunAllowedSet.isNotEmpty && !dusunAllowedSet.contains(blok3)) {
          return false;
        }
        if (!isFullVillageSelection &&
            targetBlokSet.isNotEmpty &&
            !targetBlokSet.contains(blok3)) {
          return false;
        }
        return true;
      }

      // -------------------------------------------------------------
      // PENGAMBILAN DATA (BERURUTAN & RAMAH SERVER UNTUK BB & SB)
      // -------------------------------------------------------------
      var pageBb = 0;
      var estimatedTotalPagesBb = 1;
      var checkedBb = 0;
      var bbRows = const <ParsedStaffRow>[];
      String? bbErrorMessage;

      var pageSb = 0;
      var estimatedTotalPagesSb = 1;
      var checkedSb = 0;
      var sbRows = const <ParsedStaffRow>[];
      String? sbErrorMessage;

      void notifyProgress(String currentStatus) {
        final totalPages = (mode == StaffSyncMode.full)
            ? (estimatedTotalPagesBb + estimatedTotalPagesSb)
            : estimatedTotalPagesSb;
        final currentPage = (mode == StaffSyncMode.full)
            ? (pageBb + pageSb)
            : pageSb;
        final currentChecked = checkedBb + checkedSb;

        final statusMsg = (mode == StaffSyncMode.full)
            ? 'Menyinkronkan: BB Hal $pageBb/$estimatedTotalPagesBb • SB Hal $pageSb/$estimatedTotalPagesSb ($currentChecked baris diperiksa)...'
            : 'Menyinkronkan: Sudah Bayar Hal $pageSb/$estimatedTotalPagesSb ($currentChecked baris diperiksa)...';

        onProgress?.call(
          StaffDhkpSyncProgress(
            currentBlokIndex: currentPage,
            totalBloks: totalPages,
            currentBlok: '$blokSummaryLabel ($statusMsg)',
            totalCheckedRows: currentChecked,
            updatedPaidCount: updatedPaidCount,
            newSpptCount: newSpptCount,
            statusMessage: currentStatus.isNotEmpty ? currentStatus : statusMsg,
          ),
        );

        BatchNotificationService.instance.showStaffSyncProgress(
          currentBlok: currentPage,
          totalBloks: totalPages,
          currentBlokName: '$blokSummaryLabel ($statusMsg)',
          updatedPaid: updatedPaidCount,
          newSppt: newSpptCount,
          isPaused: isPaused?.call() ?? false,
        );
      }

      final fetcher = StaffPaginatedTableFetcher(
        config: StaffPaginatedFetchConfig(
          pacingDelay: pacingDelay,
          retryBaseDelay: retryBaseDelay,
          maxRetriesPerPage: maxRetriesPerPage,
          maxPages: maxPages,
          slowResponsePenalty: const Duration(milliseconds: 500),
        ),
      );

      if (mode == StaffSyncMode.full) {
        if (skipBelumBayar) {
          pageBb = initialPageBb > 1 ? initialPageBb - 1 : 0;
        } else {
          final bbRes = await fetcher.fetchAll(
            label: 'Belum Bayar',
            initialPage: initialPageBb,
            defaultTahun: tahun,
            shouldCancel: shouldCancel,
            isPaused: isPaused,
            onStatus: notifyProgress,
            onPageStart: (page) {
              pageBb = page;
              notifyProgress('Memuat data Belum Bayar (Halaman $page)...');
            },
            onPageParsed: (p) {
              estimatedTotalPagesBb = p.estimatedTotalPages;
              checkedBb = p.totalRawRows;
              notifyProgress(
                'Memuat data Belum Bayar: Hal ${p.currentPage} dari $estimatedTotalPagesBb...',
              );
            },
            onCheckpoint: (nextPage, completed) =>
                onPageCheckpoint?.call(nextPage, initialPageSb, completed),
            fetchPage: (page) => client.fetchBelumBayar(
              tglCutoff: effectiveCutoff,
              tahunAwal: tahun,
              tahunAkhir: tahun,
              bukuMin: bukuMin,
              bukuMax: bukuMax,
              nop: '',
              kelurahan: effKelCode,
              kecamatan: effKecCode,
              page: page,
            ),
          );
          bbRows = bbRes.rows;
          checkedBb = bbRes.totalRawRows;
          bbErrorMessage = bbRes.interruptedErrorMessage;
        }
      }

      if (!(shouldCancel?.call() ?? false)) {
        final sbRes = await fetcher.fetchAll(
          label: 'Sudah Bayar',
          initialPage: initialPageSb,
          defaultTahun: tahun,
          shouldCancel: shouldCancel,
          isPaused: isPaused,
          onStatus: notifyProgress,
          onPageStart: (page) {
            pageSb = page;
            notifyProgress('Memuat data Sudah Bayar (Halaman $page)...');
          },
          onPageParsed: (p) {
            estimatedTotalPagesSb = p.estimatedTotalPages;
            checkedSb = p.totalRawRows;
            notifyProgress(
              'Memuat data Sudah Bayar: Hal ${p.currentPage} dari $estimatedTotalPagesSb...',
            );
          },
          onCheckpoint: (nextPage, completed) {
            if (!completed) {
              onPageCheckpoint?.call(pageBb + 1, nextPage, true);
            }
          },
          fetchPage: (page) => client.fetchSudahBayar(
            tglBayarAwal: effectiveTglAwal,
            tglBayarAkhir: effectiveTglAkhir,
            tahunAwal: tahun,
            tahunAkhir: tahun,
            bukuMin: bukuMin,
            bukuMax: bukuMax,
            nop: '',
            kelurahan: effKelCode,
            kecamatan: effKecCode,
            page: page,
          ),
        );
        sbRows = sbRes.rows;
        checkedSb = sbRes.totalRawRows;
        sbErrorMessage = sbRes.interruptedErrorMessage;
      }

      totalCheckedRows = checkedBb + checkedSb;

      if (shouldCancel?.call() ?? false) {
        await BatchNotificationService.instance.showStaffSyncCancelled(
          currentBlok: pageBb + pageSb,
          totalBloks: estimatedTotalPagesBb + estimatedTotalPagesSb,
          updatedPaidCount: updatedPaidCount,
          newSpptCount: newSpptCount,
          blokLabel: blokSummaryLabel,
        );
        return StaffDhkpSyncOutcome(
          blokLabel: blokSummaryLabel,
          tahun: tahun,
          totalCheckedRows: totalCheckedRows,
          updatedPaidCount: updatedPaidCount,
          newSpptCount: newSpptCount,
          alreadyPaidCount: alreadyPaidCount,
          updatedNops: updatedNops,
          newNops: newNops,
          isCancelled: true,
        );
      }

      final fatalError = _resolveFatalFetchError(
        mode: mode,
        bbErrorMessage: bbErrorMessage,
        bbRowsEmpty: bbRows.isEmpty,
        sbErrorMessage: sbErrorMessage,
        sbRowsEmpty: sbRows.isEmpty,
      );
      if (fatalError != null) {
        return StaffDhkpSyncOutcome(
          blokLabel: blokSummaryLabel,
          tahun: tahun,
          errorMessage: fatalError,
        );
      }

      // -------------------------------------------------------------
      // PENGOLAHAN DATA KE MEMORI LOKAL SECARA MENYELURUH
      // -------------------------------------------------------------

      // 1. TAHAP BELUM BAYAR: perbarui metadata NOP lokal yang belum lunas; abaikan NOP tak dikenal.
      for (final parsed in bbRows) {
        if (!isBlokAllowed(nopBlok(parsed.nop))) continue;

        final rowTahun = parsed.tahun.isNotEmpty ? parsed.tahun : tahun;
        final key = '${parsed.nop}|$rowTahun';
        final existing = keyToExisting[key];

        if (existing != null && !existing.isPaid) {
          final (:resolvedPbb, :effectivePbbVal) = _resolveNominal(
            parsedRaw: parsed.jumlahPbb,
            existing: existing,
            priorPbb: nopToPriorPbb[parsed.nop] ?? '',
            useCleanFormat: false,
          );
          final updated = parsed.enrichRecord(
            existing,
            kecamatan: effKecName,
            kelurahan: effDesaName,
            jumlahPbb: resolvedPbb,
            isTargetPemda: effectivePbbVal >= 2000000 || existing.isTargetPemda,
          );
          keyToExisting[key] = updated;
          recordsToUpsertMap[key] = updated;
        }
      }

      // 2. TAHAP SUDAH BAYAR: tandai lunas + perkaya metadata + catat NOP baru terbit yang lunas.
      for (final parsed in sbRows) {
        if (!isBlokAllowed(nopBlok(parsed.nop))) continue;

        final rowTahun = parsed.tahun.isNotEmpty ? parsed.tahun : tahun;
        final key = '${parsed.nop}|$rowTahun';
        final existing = keyToExisting[key];
        final parsedPbbVal = parseNominalRupiah(parsed.jumlahPbb);
        final priorPbb = nopToPriorPbb[parsed.nop] ?? '';

        if (existing != null) {
          final (:resolvedPbb, :effectivePbbVal) = _resolveNominal(
            parsedRaw: parsed.jumlahPbb,
            existing: existing,
            priorPbb: priorPbb,
            useCleanFormat: true,
          );
          final effTgl = parsed.tanggalBayar.isNotEmpty
              ? parsed.tanggalBayar
              : existing.tanggalBayar;
          final catatanBayar =
              (existing.catatan.isNotEmpty &&
                  !existing.catatan.startsWith('Sudah bayar') &&
                  !existing.catatan.startsWith('SPPT Baru'))
              ? existing.catatan
              : formatCatatanSudahBayar(effTgl, rowTahun);

          if (!existing.isPaid) {
            final updated = parsed.enrichRecord(
              existing,
              statusBayar: 'Sudah Bayar',
              tanggalBayar: effTgl,
              jumlahPbb: resolvedPbb,
              kecamatan: effKecName,
              kelurahan: effDesaName,
              isTargetPemda:
                  effectivePbbVal >= 2000000 || existing.isTargetPemda,
              catatan: catatanBayar,
            );
            keyToExisting[key] = updated;
            recordsToUpsertMap[key] = updated;
            updatedPaidCount++;
            updatedNops.add(parsed.nop);
            updatedRecords.add(updated);
          } else {
            alreadyPaidCount++;
            final enriched = parsed.enrichRecord(
              existing,
              tanggalBayar: existing.tanggalBayar.isNotEmpty
                  ? existing.tanggalBayar
                  : effTgl,
              jumlahPbb: resolvedPbb,
              kecamatan: effKecName,
              kelurahan: effDesaName,
              isTargetPemda:
                  effectivePbbVal >= 2000000 || existing.isTargetPemda,
            );
            if (enriched != existing) {
              keyToExisting[key] = enriched;
              recordsToUpsertMap[key] = enriched;
            }
          }
        } else {
          final finalPbb = parsedPbbVal > 0
              ? cleanNominalRupiah(parsedPbbVal)
              : (priorPbb.isNotEmpty
                    ? cleanNominalRupiah(priorPbb)
                    : cleanNominalRupiah(parsed.jumlahPbb));

          final newRecord = parsed.toBlokRecord(
            tahunBayar: rowTahun,
            statusBayar: 'Sudah Bayar',
            jumlahPbb: finalPbb,
            kecamatan: effKecName,
            kelurahan: effDesaName,
            fallbackNamaWp: 'WP Baru (Bapenda)',
            isTargetPemda: parsedPbbVal >= 2000000,
            catatan: 'SPPT Baru terdeteksi dari Portal Petugas',
          );
          keyToExisting[key] = newRecord;
          recordsToUpsertMap[key] = newRecord;
          newSpptCount++;
          newNops.add(parsed.nop);
          newRecords.add(newRecord);
        }
      }

      // 3. Simpan seluruh pembaruan sekaligus ke database lokal
      if (recordsToUpsertMap.isNotEmpty) {
        await BlokDataStore.instance.upsertAll(
          recordsToUpsertMap.values.toList(),
        );
      }

      // 4. Kirim notifikasi selesai (Android & Desktop)
      await BatchNotificationService.instance.showStaffSyncCompleted(
        updatedPaidCount: updatedPaidCount,
        newSpptCount: newSpptCount,
        totalChecked: totalCheckedRows,
        blokLabel: blokSummaryLabel,
      );

      final outcome = StaffDhkpSyncOutcome(
        blokLabel: blokSummaryLabel,
        tahun: tahun,
        totalCheckedRows: totalCheckedRows,
        updatedPaidCount: updatedPaidCount,
        newSpptCount: newSpptCount,
        alreadyPaidCount: alreadyPaidCount,
        updatedNops: updatedNops,
        newNops: newNops,
        updatedRecords: updatedRecords,
        newRecords: newRecords,
      );
      lastOutcome = outcome;
      return outcome;
    } catch (e, stack) {
      debugPrint('Error syncBloks StaffDhkpSyncService: $e\n$stack');
      await BatchNotificationService.instance.stopForegroundService();
      final errOutcome = StaffDhkpSyncOutcome(
        blokLabel: blokSummaryLabel,
        tahun: tahun,
        totalCheckedRows: totalCheckedRows,
        updatedPaidCount: updatedPaidCount,
        newSpptCount: newSpptCount,
        alreadyPaidCount: alreadyPaidCount,
        updatedNops: updatedNops,
        newNops: newNops,
        updatedRecords: updatedRecords,
        newRecords: newRecords,
        errorMessage: friendlyErrorMessage(
          e,
          fallback: 'Gagal menyinkronkan data DHKP. Silakan coba lagi.',
        ),
      );
      lastOutcome = errOutcome;
      return errOutcome;
    }
  }

  static String? _resolveFatalFetchError({
    required StaffSyncMode mode,
    required String? bbErrorMessage,
    required bool bbRowsEmpty,
    required String? sbErrorMessage,
    required bool sbRowsEmpty,
  }) {
    final isSessionDead =
        (bbErrorMessage?.contains('kedaluwarsa') ?? false) ||
        (sbErrorMessage?.contains('kedaluwarsa') ?? false);
    if (isSessionDead) {
      return 'Sesi login ke Portal Petugas telah kedaluwarsa. Silakan masuk kembali melalui Menu Petugas sebelum melanjutkan sinkronisasi.';
    }

    if (mode == StaffSyncMode.paidOnly &&
        sbErrorMessage != null &&
        sbRowsEmpty) {
      return sbErrorMessage;
    }

    if (mode == StaffSyncMode.full) {
      if (bbErrorMessage != null &&
          bbRowsEmpty &&
          sbErrorMessage != null &&
          sbRowsEmpty) {
        return 'Belum Bayar: $bbErrorMessage; Sudah Bayar: $sbErrorMessage';
      }
      if (bbErrorMessage != null && bbRowsEmpty) {
        return 'Gagal memuat data Belum Bayar: $bbErrorMessage';
      }
      if (sbErrorMessage != null && sbRowsEmpty) {
        return 'Gagal memuat data Sudah Bayar: $sbErrorMessage';
      }
    }
    return null;
  }

  static ({String resolvedPbb, num effectivePbbVal}) _resolveNominal({
    required String parsedRaw,
    required BlokRecord existing,
    required String priorPbb,
    required bool useCleanFormat,
  }) {
    final parsedPbbVal = parseNominalRupiah(parsedRaw);
    final existingPbbVal = existing.jumlahPbbValue;
    var resolvedPbb = existing.jumlahPbb;
    num effectivePbbVal = existingPbbVal;

    if (parsedPbbVal > 0) {
      resolvedPbb = useCleanFormat
          ? cleanNominalRupiah(parsedPbbVal)
          : formatRupiah(parsedPbbVal);
      effectivePbbVal = parsedPbbVal;
    } else if (existingPbbVal > 0) {
      resolvedPbb = useCleanFormat
          ? cleanNominalRupiah(existing.jumlahPbb)
          : existing.jumlahPbb;
    } else if (priorPbb.isNotEmpty) {
      resolvedPbb = useCleanFormat
          ? cleanNominalRupiah(priorPbb)
          : formatRupiah(priorPbb);
      effectivePbbVal = parseNominalRupiah(priorPbb);
    }

    return (resolvedPbb: resolvedPbb, effectivePbbVal: effectivePbbVal);
  }
}
