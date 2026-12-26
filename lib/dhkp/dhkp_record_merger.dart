import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as legacy_crypto;

import '../blok_record.dart';
import '../dusun_data.dart';
import '../nop_helper.dart';
import 'dhkp_crypto.dart';

/// Logika domain untuk sidik jari DHKP, validasi kompatibilitas arsip cadangan,
/// rekonstruksi baris dari `manifest['changes']`/foto, dan penggabungan delta.
class DhkpRecordMerger {
  const DhkpRecordMerger._();

  static String digitsOnly(String value) =>
      value.replaceAll(RegExp(r'[^0-9]'), '');

  static String normalizeBlok(String blok) => digitsOnly(blok).padLeft(3, '0');

  /// Menghitung sidik jari (SHA-256 fingerprint) langsung dari daftar NOP di dalam berkas DHKP.
  /// Murni dihitung dari isi berkas DHKP (bukan ID perangkat/HP), sehingga tetap cocok 100%
  /// saat berpindah HP selama berkas DHKP dasarnya sama, dan otomatis menolak jika berkas DHKP berbeda.
  static String computeDhkpFingerprint(Iterable<BlokRecord> records) {
    final sortedNops =
        records
            .map((r) => digitsOnly(r.nop))
            .where((n) => n.length == 18)
            .toSet()
            .toList()
          ..sort();
    if (sortedNops.isEmpty) return '';
    return legacy_crypto.sha256
        .convert(utf8.encode(sortedNops.join('\n')))
        .toString();
  }

  /// Memeriksa apakah satu baris DHKP memiliki perubahan dari petugas
  /// (status bayar lunas, tanggal bayar, catatan, gambar dokumentasi, target pemda, blacklist, atau bermasalah).
  static bool isChangedRecord(BlokRecord r) =>
      r.isPaid ||
      r.catatan.trim().isNotEmpty ||
      r.hasPhoto ||
      r.isTargetPemda ||
      r.isBlacklist ||
      r.isBermasalah;

  /// Mengambil daftar baris DHKP yang mengalami perubahan saja.
  static List<BlokRecord> extractChangedRecords(Iterable<BlokRecord> records) =>
      records.where(isChangedRecord).toList();

  /// Memvalidasi kecocokan sidik jari arsip cadangan terhadap DHKP dasar lokal,
  /// termasuk kecocokan dua arah antara Master Desa dan Split per Kedusunan.
  static void validateArchiveCompatibility({
    required bool isDatReport,
    required bool requireBaseDhkp,
    required bool isDeltaArchive,
    required List<BlokRecord> existingRecords,
    required Map<String, dynamic>? manifest,
  }) {
    if (isDatReport) {
      // Laporan .dat diizinkan untuk mencocokkan data yang ada maupun menambahkan
      // NOP baru ke Buku Catatan tanpa ditolak sebagai "Data tidak sesuai".
      return;
    }

    if (!requireBaseDhkp && !isDeltaArchive) return;

    if (requireBaseDhkp && existingRecords.isEmpty) {
      throw const DhkpBackupValidationException(
        'Berkas DHKP dasar belum dimuat. Muat berkas DHKP terlebih dahulu sebelum menggunakan berkas cadangan perubahan.',
      );
    }

    if (existingRecords.isEmpty || manifest == null) return;

    final backupFingerprint =
        (manifest['dhkpFingerprint'] as String?)?.trim() ?? '';
    final masterFingerprint =
        (manifest['masterDhkpFingerprint'] as String?)?.trim() ?? '';
    final localFingerprint = computeDhkpFingerprint(existingRecords);

    if (backupFingerprint.isEmpty || localFingerprint.isEmpty) return;

    var isCompatible =
        localFingerprint == backupFingerprint ||
        (masterFingerprint.isNotEmpty &&
            localFingerprint == masterFingerprint);

    // 1. Jika perangkat memegang Master Desa dan cadangan berasal dari salah satu Dusun
    if (!isCompatible && manifest['scope'] is Map) {
      final backupScope = DusunScope.fromJson(
        Map<String, dynamic>.from(manifest['scope'] as Map),
      );
      if (backupScope.allowedBloks.isNotEmpty) {
        final allowedSet = backupScope.allowedBloks.map(normalizeBlok).toSet();
        final scopedExisting = existingRecords
            .where((r) => allowedSet.contains(normalizeBlok(r.blok)))
            .toList();
        if (scopedExisting.isNotEmpty &&
            computeDhkpFingerprint(scopedExisting) == backupFingerprint) {
          isCompatible = true;
        }
      }
    }

    // 2. Jika perangkat memegang salah satu Split Dusun dan cadangan memuat peta dusunFingerprints
    if (!isCompatible && manifest['dusunFingerprints'] is Map) {
      final fpMap = manifest['dusunFingerprints'] as Map;
      for (final val in fpMap.values) {
        if (val?.toString().trim() == localFingerprint) {
          isCompatible = true;
          break;
        }
      }
    }

    if (!isCompatible) {
      throw const DhkpBackupValidationException(
        'Berkas cadangan ditolak: Data perubahan ini berasal dari berkas DHKP yang berbeda dengan data DHKP di aplikasi.',
      );
    }
  }

  /// Merekonstruksi [BlokRecord] dari `manifest['changes']` apabila arsip tidak memuat `data.csv`.
  static List<BlokRecord> recordsFromManifestChanges({
    required List<dynamic> changesList,
    required List<BlokRecord> existingRecords,
    required String currentYear,
  }) {
    final existingByNop = <String, BlokRecord>{
      for (final r in existingRecords) digitsOnly(r.nop): r,
    };
    final existingByBlokNomor = <String, BlokRecord>{
      for (final r in existingRecords)
        '${normalizeBlok(r.blok)}_${digitsOnly(r.wilayah).padLeft(4, '0')}': r,
    };

    final records = <BlokRecord>[];
    for (final item in changesList) {
      if (item is! Map) continue;
      final rawBlok = digitsOnly((item['blok'] ?? '').toString());
      final rawNomor = digitsOnly((item['nomor'] ?? '').toString());
      final rawNop = digitsOnly((item['nop'] ?? '').toString());

      BlokRecord? baseRecord;
      if (rawBlok.isNotEmpty && rawNomor.isNotEmpty) {
        final key = '${rawBlok.padLeft(3, '0')}_${rawNomor.padLeft(4, '0')}';
        baseRecord = existingByBlokNomor[key];
      }
      if (baseRecord == null && rawNop.length == 18) {
        baseRecord = existingByNop[rawNop];
      }

      if (baseRecord != null) {
        final tglStr = (item['tanggalBayar'] ?? baseRecord.tanggalBayar)
            .toString()
            .trim();
        final rawSt = (item['statusBayar'] ?? baseRecord.statusBayar)
            .toString()
            .trim();
        final effectiveSt = (tglStr.isNotEmpty && tglStr != '0')
            ? 'Sudah Bayar'
            : (rawSt.isNotEmpty ? rawSt : 'Belum Bayar');
        records.add(
          baseRecord.copyWith(
            tahunBayar: (item['tahunBayar'] ?? baseRecord.tahunBayar)
                .toString(),
            tanggalBayar: tglStr,
            statusBayar: effectiveSt,
            namaFoto: item['namaFoto']?.toString() ?? baseRecord.namaFoto,
            isTargetPemda: item['isTargetPemda'] is bool
                ? item['isTargetPemda'] as bool
                : baseRecord.isTargetPemda,
            catatan: (item['catatan'] ?? baseRecord.catatan).toString(),
          ),
        );
        continue;
      }

      var resolvedNop = rawNop;
      if (resolvedNop.length != 18 &&
          rawBlok.isNotEmpty &&
          rawNomor.isNotEmpty &&
          existingRecords.isNotEmpty) {
        final sampleNop = digitsOnly(existingRecords.first.nop);
        if (sampleNop.length == 18) {
          final prefix = sampleNop.substring(0, 10);
          final suffix = sampleNop.substring(17);
          resolvedNop =
              '$prefix${rawBlok.padLeft(3, '0')}${rawNomor.padLeft(4, '0')}$suffix';
        }
      }
      if (resolvedNop.length != 18) continue;

      records.add(
        BlokRecord(
          namaWajibPajak:
              (item['namaWajibPajak'] ??
                      'WP ${nopBlok(resolvedNop)}/${nopWilayah(resolvedNop)}')
                  .toString(),
          nop: resolvedNop,
          tahunBayar: (item['tahunBayar'] ?? currentYear).toString(),
          tanggalBayar: (item['tanggalBayar'] ?? '').toString(),
          jumlahPbb: (item['jumlahPbb'] ?? '').toString(),
          statusBayar: (item['statusBayar'] ?? 'Belum Bayar').toString(),
          namaFoto: item['namaFoto']?.toString(),
          isTargetPemda: item['isTargetPemda'] == true,
          catatan: (item['catatan'] ?? '').toString(),
        ),
      );
    }
    return records;
  }

  /// Fallback rekonstruksi [BlokRecord] dari berkas foto bernama NOP 18 digit
  /// bila arsip tidak memiliki CSV maupun `manifest['changes']`.
  static List<BlokRecord> recordsFromPhotoFiles(
    List<ArchiveFile> photoFiles, {
    required String currentYear,
  }) {
    final records = <BlokRecord>[];
    for (final p in photoFiles) {
      final baseName = p.name.split('/').last;
      final digits = digitsOnly(baseName);
      if (digits.length == 18) {
        records.add(
          BlokRecord(
            namaWajibPajak:
                'WP Blok ${nopBlok(digits)} No ${nopWilayah(digits)}',
            nop: digits,
            tahunBayar: currentYear,
            tanggalBayar: '',
            jumlahPbb: '',
            statusBayar: 'Belum Bayar',
            namaFoto: baseName,
          ),
        );
      }
    }
    return records;
  }

  /// Menggabungkan daftar baris masuk [incomingRecords] terhadap [existingRecords] lokal.
  static List<BlokRecord> mergeWithExisting({
    required List<BlokRecord> incomingRecords,
    required List<BlokRecord> existingRecords,
    required bool isDeltaOrDat,
  }) {
    final existingByKey = <String, BlokRecord>{
      for (final r in existingRecords) '${digitsOnly(r.nop)}|${r.tahunBayar}': r,
    };
    final existingByNopLatest = <String, BlokRecord>{
      for (final r in existingRecords) digitsOnly(r.nop): r,
    };

    final merged = <BlokRecord>[];
    for (final r in incomingRecords) {
      final cleanNop = digitsOnly(r.nop);
      final exactBase = existingByKey['$cleanNop|${r.tahunBayar}'];
      final anyBase = existingByNopLatest[cleanNop];

      if (exactBase != null && isDeltaOrDat) {
        merged.add(mergeDeltaWithBase(r, exactBase));
      } else if (anyBase != null && isDeltaOrDat) {
        merged.add(
          anyBase.copyWith(
            tahunBayar: r.tahunBayar,
            jumlahPbb: r.jumlahPbb.isNotEmpty ? r.jumlahPbb : anyBase.jumlahPbb,
            statusBayar: r.statusBayar,
            tanggalBayar: r.tanggalBayar,
            catatan: r.catatan,
            namaFoto: r.namaFoto,
            isTargetPemda: r.isTargetPemda,
          ),
        );
      } else if (exactBase != null) {
        // Saat memuat berkas DHKP dasar baru, pertahankan catatan/foto lokal jika di arsip kosong
        merged.add(
          r.copyWith(
            catatan: r.catatan.isNotEmpty ? r.catatan : exactBase.catatan,
            namaFoto: (r.namaFoto != null && r.namaFoto!.isNotEmpty)
                ? r.namaFoto
                : exactBase.namaFoto,
          ),
        );
      } else {
        merged.add(r);
      }
    }
    return merged;
  }

  /// Menggabungkan satu baris perubahan (delta / `.dat`) dengan baris dasar lokal [base].
  static BlokRecord mergeDeltaWithBase(BlokRecord r, BlokRecord base) {
    final sameYear = r.tahunBayar == base.tahunBayar;
    final effectiveTargetPemda = r.isTargetPemda || base.isTargetPemda;

    final resolvedTanggal = r.hasValidTanggalBayar
        ? r.tanggalBayar
        : (sameYear && base.hasValidTanggalBayar
              ? base.tanggalBayar
              : (r.tanggalBayar.isNotEmpty
                    ? r.tanggalBayar
                    : (sameYear ? base.tanggalBayar : '')));

    final String resolvedStatus;
    if (!effectiveTargetPemda &&
        (r.isBermasalah || (sameYear && base.isBermasalah && !r.isPaid))) {
      resolvedStatus = 'Bermasalah';
    } else if (r.isPaid || (sameYear && base.isPaid)) {
      resolvedStatus = 'Sudah Bayar';
    } else if (r.isBlacklist || (sameYear && base.isBlacklist)) {
      resolvedStatus = r.isBlacklist ? r.statusBayar : base.statusBayar;
    } else {
      resolvedStatus = r.statusBayar.isNotEmpty
          ? r.statusBayar
          : base.statusBayar;
    }

    final resolvedCatatan = _mergeCatatan(r.catatan, base.catatan, sameYear);

    return base.copyWith(
      tahunBayar: r.tahunBayar,
      statusBayar: resolvedStatus,
      tanggalBayar: resolvedTanggal,
      catatan: resolvedCatatan,
      namaFoto: (r.namaFoto != null && r.namaFoto!.isNotEmpty)
          ? r.namaFoto
          : (sameYear ? base.namaFoto : null),
      isTargetPemda: effectiveTargetPemda,
      namaWajibPajak:
          (r.namaWajibPajak.isNotEmpty && !r.namaWajibPajak.startsWith('WP '))
          ? r.namaWajibPajak
          : base.namaWajibPajak,
      alamatObjek: r.alamatObjek.isNotEmpty ? r.alamatObjek : base.alamatObjek,
      alamatWp: r.alamatWp.isNotEmpty ? r.alamatWp : base.alamatWp,
      rtObjek: r.rtObjek.isNotEmpty ? r.rtObjek : base.rtObjek,
      luasBumi: r.luasBumi.isNotEmpty ? r.luasBumi : base.luasBumi,
      luasBangunan: r.luasBangunan.isNotEmpty
          ? r.luasBangunan
          : base.luasBangunan,
      njopBumi: r.njopBumi.isNotEmpty ? r.njopBumi : base.njopBumi,
      njopBangunan: r.njopBangunan.isNotEmpty
          ? r.njopBangunan
          : base.njopBangunan,
      jumlahPbb: r.jumlahPbb.isNotEmpty ? r.jumlahPbb : base.jumlahPbb,
    );
  }

  static String _mergeCatatan(
    String incoming,
    String base,
    bool sameYear,
  ) {
    final inTrim = incoming.trim();
    final baseTrim = base.trim();
    if (!sameYear || baseTrim.isEmpty) return incoming;
    if (inTrim.isEmpty) return base;
    if (inTrim == baseTrim) return incoming;

    final inIsAutoPaid = inTrim.toLowerCase().startsWith('sudah bayar');
    final baseIsAutoPaid = baseTrim.toLowerCase().startsWith('sudah bayar');
    if (inIsAutoPaid && !baseIsAutoPaid) return base;
    return incoming;
  }
}
