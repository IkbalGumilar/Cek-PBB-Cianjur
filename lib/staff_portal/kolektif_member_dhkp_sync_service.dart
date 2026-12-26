import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../blok_data_store.dart';
import '../blok_record.dart';
import '../nop_helper.dart';
import 'staff_portal_models.dart';

/// Layanan sinkronisasi satu kali (one-time) anggota grup Pembayaran Kolektif
/// yang sudah berstatus lunas (`isPaid`) ke database DHKP lokal ([BlokDataStore]).
///
/// Grup berstatus Draft (`0`), Siap Dibayar (`1`), atau Kedaluwarsa (`99`)
/// selalu dilewati agar data DHKP lokal tidak pernah tertimpa status lunas
/// secara keliru.
class KolektifMemberDhkpSyncService {
  static const String syncedGroupsPrefKey =
      'kelola_anggota_auto_synced_groups_v1';
  static final Set<String> _syncedGroupIdsMemory = <String>{};

  final BlokDataStore _store;

  KolektifMemberDhkpSyncService({BlokDataStore? store})
    : _store = store ?? BlokDataStore.instance;

  @visibleForTesting
  static void resetForTesting() {
    _syncedGroupIdsMemory.clear();
  }

  /// Menyinkronkan seluruh anggota [result] milik grup lunas [group] ke DHKP
  /// lokal paling banyak 1 kali per grup. Mengembalikan jumlah baris yang
  /// di-upsert (0 jika dilewati, sudah pernah disinkronkan, atau gagal).
  Future<int> syncPaidGroupMembersOnce({
    required KolektifGroup group,
    required KolektifMemberListResult result,
  }) async {
    if (!group.isPaid) return 0;
    if (result.errorMessage != null || result.members.isEmpty) return 0;

    final groupKey = group.id.trim().isNotEmpty
        ? group.id.trim()
        : group.namaGroup.trim();
    if (groupKey.isEmpty) return 0;

    if (_syncedGroupIdsMemory.contains(groupKey)) {
      return 0;
    }

    SharedPreferences? prefs;
    var syncedList = const <String>[];
    try {
      prefs = await SharedPreferences.getInstance();
      syncedList = prefs.getStringList(syncedGroupsPrefKey) ?? const <String>[];
      if (syncedList.contains(groupKey)) {
        _syncedGroupIdsMemory.add(groupKey);
        return 0;
      }
    } catch (_) {
      // Tetap lanjutkan dengan penanda di memori jika SharedPreferences gagal.
    }

    // Tandai langsung agar pembukaan ke-2 tidak pernah menjalankan sistem ini lagi.
    _syncedGroupIdsMemory.add(groupKey);
    if (prefs != null) {
      try {
        await prefs.setStringList(
          syncedGroupsPrefKey,
          <String>{...syncedList, groupKey}.toList(),
        );
      } catch (_) {}
    }

    try {
      final allRecords = await _store.loadAll();
      final keyToExisting = <String, BlokRecord>{
        for (final r in allRecords) r.uniqueKey: r,
      };
      final nopToTemplate = <String, BlokRecord>{
        for (final r in allRecords) r.nop: r,
      };

      final now = DateTime.now();
      final nowStr = _formatTimestamp(now);
      final toUpsert = <String, BlokRecord>{};

      for (final member in result.members) {
        final cleanNop = member.nop.replaceAll(RegExp(r'[^0-9]'), '');
        if (cleanNop.length != 18) continue;

        final tahun = member.tahunPajak.trim().isNotEmpty
            ? member.tahunPajak.trim()
            : '${now.year}';
        final key = '$cleanNop|$tahun';
        final existing = toUpsert[key] ?? keyToExisting[key];
        final template = existing ?? nopToTemplate[cleanNop];

        toUpsert[key] = _buildPaidRecord(
          cleanNop: cleanNop,
          tahun: tahun,
          nowStr: nowStr,
          member: member,
          group: group,
          existing: existing,
          template: template,
        );
      }

      if (toUpsert.isNotEmpty) {
        await _store.upsertAll(toUpsert.values);
        return toUpsert.length;
      }
    } catch (e) {
      debugPrint('Gagal sinkron otomatis anggota kolektif ke DHKP: $e');
    }
    return 0;
  }

  static String _formatTimestamp(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
      '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')} '
      '${dt.hour.toString().padLeft(2, '0')}:'
      '${dt.minute.toString().padLeft(2, '0')}:'
      '${dt.second.toString().padLeft(2, '0')}';

  static BlokRecord _buildPaidRecord({
    required String cleanNop,
    required String tahun,
    required String nowStr,
    required KolektifMember member,
    required KolektifGroup group,
    required BlokRecord? existing,
    required BlokRecord? template,
  }) {
    final pokokVal = parseAngkaServer(member.pokok);
    final String resolvedPbb;
    if (pokokVal > 0) {
      resolvedPbb = cleanNominalRupiah(pokokVal);
    } else if (existing != null && existing.jumlahPbbValue > 0) {
      resolvedPbb = existing.jumlahPbb;
    } else {
      resolvedPbb = 'Rp 0';
    }

    final hasExistingPaidDate =
        existing != null &&
        existing.isPaid &&
        existing.tanggalBayar.trim().isNotEmpty &&
        existing.tanggalBayar.trim() != '-' &&
        existing.tanggalBayar.trim() != '0';
    final effTgl = hasExistingPaidDate ? existing.tanggalBayar : nowStr;

    final hasExistingPaidNote =
        existing != null &&
        existing.isPaid &&
        existing.catatan.trim().toLowerCase().startsWith('sudah bayar');
    final String catatanBayar;
    if (hasExistingPaidNote) {
      catatanBayar = existing.catatan;
    } else if (pokokVal == 0 &&
        (existing == null || existing.jumlahPbbValue == 0)) {
      catatanBayar = 'Sudah bayar (Ketetapan Rp 0 / Nihil)';
    } else {
      catatanBayar = formatCatatanSudahBayar(effTgl, tahun);
    }

    final isTp = pokokVal > 2000000 || (existing?.isTargetPemda ?? false);

    if (existing != null) {
      return existing.copyWith(
        statusBayar: 'Sudah Bayar',
        tanggalBayar: effTgl,
        jumlahPbb: resolvedPbb,
        namaWajibPajak: member.namaWp.trim().isNotEmpty
            ? member.namaWp.trim()
            : existing.namaWajibPajak,
        kecamatan: member.kecamatan.trim().isNotEmpty
            ? member.kecamatan.trim()
            : existing.kecamatan,
        kelurahan: member.kelurahan.trim().isNotEmpty
            ? member.kelurahan.trim()
            : existing.kelurahan,
        isTargetPemda: isTp,
        catatan: catatanBayar,
      );
    }

    return BlokRecord(
      nop: cleanNop,
      namaWajibPajak: member.namaWp.trim().isNotEmpty
          ? member.namaWp.trim()
          : (template?.namaWajibPajak ??
                'WP ${nopBlok(cleanNop)}/${nopWilayah(cleanNop)}'),
      tahunBayar: tahun,
      tanggalBayar: effTgl,
      jumlahPbb: resolvedPbb,
      statusBayar: 'Sudah Bayar',
      isTargetPemda: isTp,
      catatan: catatanBayar,
      luasBumi: template?.luasBumi ?? '',
      luasBangunan: template?.luasBangunan ?? '',
      njopBumi: template?.njopBumi ?? '',
      njopBangunan: template?.njopBangunan ?? '',
      kecamatan: member.kecamatan.trim().isNotEmpty
          ? member.kecamatan.trim()
          : (template?.kecamatan ?? ''),
      kelurahan: member.kelurahan.trim().isNotEmpty
          ? member.kelurahan.trim()
          : (template?.kelurahan ??
                (group.kelurahan.trim().isNotEmpty
                    ? group.kelurahan.trim()
                    : '')),
      alamatObjek: template?.alamatObjek ?? '',
      alamatWp: template?.alamatWp ?? '',
      rtObjek: template?.rtObjek ?? '',
    );
  }
}
