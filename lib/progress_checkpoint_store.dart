import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'base_preferences_store.dart';

/// Kelas dasar abstrak untuk checkpoint progres proses latar belakang dengan
/// aturan kedaluwarsa 24 jam.
abstract class ProgressCheckpoint {
  final String scopeKey;
  final int savedAtMs;

  const ProgressCheckpoint({required this.scopeKey, required this.savedAtMs});

  DateTime get savedAt =>
      DateTime.fromMillisecondsSinceEpoch(savedAtMs, isUtc: true);

  bool isValidForResume({DateTime? now}) =>
      ProgressCheckpointStore.isWithinResumeWindow(savedAtMs, now: now);

  /// Mengembalikan `true` bila checkpoint menyimpan progres yang layak dilanjutkan.
  bool get hasProgress;

  @protected
  Map<String, dynamic> toPayloadJson();

  Map<String, dynamic> toJson() => <String, dynamic>{
    'scopeKey': scopeKey,
    ...toPayloadJson(),
    'savedAtMs': savedAtMs,
  };

  @protected
  static int readInt(Map<String, dynamic> json, String key, [int fallback = 0]) =>
      (json[key] as num?)?.toInt() ?? fallback;
}

/// Checkpoint progres Cek Massal PBB dengan batas kedaluwarsa 24 jam.
class BatchCheckCheckpoint extends ProgressCheckpoint {
  final int currentIndex;
  final int totalCount;

  const BatchCheckCheckpoint({
    required super.scopeKey,
    required this.currentIndex,
    required this.totalCount,
    required super.savedAtMs,
  });

  @override
  bool get hasProgress => currentIndex > 0;

  @override
  Map<String, dynamic> toPayloadJson() => <String, dynamic>{
    'currentIndex': currentIndex,
    'totalCount': totalCount,
  };

  factory BatchCheckCheckpoint.fromJson(Map<String, dynamic> json) =>
      BatchCheckCheckpoint(
        scopeKey: (json['scopeKey'] as String?) ?? '',
        currentIndex: ProgressCheckpoint.readInt(json, 'currentIndex'),
        totalCount: ProgressCheckpoint.readInt(json, 'totalCount'),
        savedAtMs: ProgressCheckpoint.readInt(json, 'savedAtMs'),
      );
}

/// Checkpoint progres Sinkronisasi DHKP Portal Staf (berdasarkan halaman BB/SB)
/// dengan batas kedaluwarsa 24 jam.
class StaffSyncCheckpoint extends ProgressCheckpoint {
  final int nextPageBb;
  final int nextPageSb;
  final bool bbCompleted;

  const StaffSyncCheckpoint({
    required super.scopeKey,
    required this.nextPageBb,
    required this.nextPageSb,
    required this.bbCompleted,
    required super.savedAtMs,
  });

  @override
  bool get hasProgress => bbCompleted || nextPageBb > 1 || nextPageSb > 1;

  @override
  Map<String, dynamic> toPayloadJson() => <String, dynamic>{
    'nextPageBb': nextPageBb,
    'nextPageSb': nextPageSb,
    'bbCompleted': bbCompleted,
  };

  factory StaffSyncCheckpoint.fromJson(Map<String, dynamic> json) =>
      StaffSyncCheckpoint(
        scopeKey: (json['scopeKey'] as String?) ?? '',
        nextPageBb: ProgressCheckpoint.readInt(json, 'nextPageBb', 1),
        nextPageSb: ProgressCheckpoint.readInt(json, 'nextPageSb', 1),
        bbCompleted: (json['bbCompleted'] as bool?) ?? false,
        savedAtMs: ProgressCheckpoint.readInt(json, 'savedAtMs'),
      );
}

/// Penyimpanan persisten checkpoint progres untuk Cek Massal & Sinkronisasi DHKP.
///
/// Aturan batas waktu (24 jam): `< 24 jam` dilanjutkan, `>= 24 jam` kedaluwarsa
/// dan otomatis dihapus.
class ProgressCheckpointStore extends BasePreferencesStore {
  ProgressCheckpointStore._();
  static final instance = ProgressCheckpointStore._();

  static const Duration maxResumeAge = Duration(hours: 24);
  static const String _batchCheckpointKey = 'batch_check_progress_checkpoint_v1';
  static const String _staffSyncCheckpointKey =
      'staff_dhkp_sync_progress_checkpoint_v1';

  /// Memeriksa apakah timestamp [savedAtMs] masih berada dalam rentang `< 24 jam`.
  static bool isWithinResumeWindow(int savedAtMs, {DateTime? now}) {
    if (savedAtMs <= 0) return false;
    final reference = (now ?? DateTime.now()).toUtc();
    final saved = DateTime.fromMillisecondsSinceEpoch(savedAtMs, isUtc: true);
    final elapsed = reference.difference(saved);
    return elapsed.isNegative || elapsed < maxResumeAge;
  }

  /// Menyusun kunci cakupan deterministik untuk Cek Massal.
  static String buildBatchScopeKey({
    required String tahun,
    required String? scopeTitle,
    required String? blokNumber,
    required int totalCount,
    required String firstNop,
    required String lastNop,
  }) {
    final label = (scopeTitle != null && scopeTitle.trim().isNotEmpty)
        ? scopeTitle.trim()
        : (blokNumber ?? 'custom');
    return '$tahun|$label|$totalCount|$firstNop|$lastNop';
  }

  /// Menyusun kunci cakupan deterministik untuk Sinkronisasi DHKP Portal Staf.
  static String buildStaffSyncScopeKey({
    required String tahun,
    required String kecamatan,
    required String kelurahan,
    required String modeName,
    required List<String> bloks,
  }) {
    final sortedBloks = List<String>.from(bloks)..sort();
    return '$tahun|$kecamatan|$kelurahan|$modeName|${sortedBloks.join(',')}';
  }

  Future<void> _saveCheckpoint(
    String storageKey,
    ProgressCheckpoint checkpoint,
  ) => setString(storageKey, jsonEncode(checkpoint.toJson()));

  Future<T?> _loadValidCheckpoint<T extends ProgressCheckpoint>(
    String storageKey,
    String scopeKey,
    T Function(Map<String, dynamic>) fromJson, {
    DateTime? now,
  }) async {
    final raw = await getString(storageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final cp = fromJson(Map<String, dynamic>.from(decoded));
      if (!cp.isValidForResume(now: now)) {
        await _clearCheckpoint(storageKey);
        return null;
      }
      return (cp.scopeKey == scopeKey && cp.hasProgress) ? cp : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _clearCheckpoint(String storageKey) => remove(storageKey);

  Future<void> saveBatchCheckpoint(BatchCheckCheckpoint checkpoint) =>
      _saveCheckpoint(_batchCheckpointKey, checkpoint);

  Future<BatchCheckCheckpoint?> loadValidBatchCheckpoint(
    String scopeKey, {
    DateTime? now,
  }) => _loadValidCheckpoint(
    _batchCheckpointKey,
    scopeKey,
    BatchCheckCheckpoint.fromJson,
    now: now,
  );

  Future<void> clearBatchCheckpoint() => _clearCheckpoint(_batchCheckpointKey);

  Future<void> saveStaffSyncCheckpoint(StaffSyncCheckpoint checkpoint) =>
      _saveCheckpoint(_staffSyncCheckpointKey, checkpoint);

  Future<StaffSyncCheckpoint?> loadValidStaffSyncCheckpoint(
    String scopeKey, {
    DateTime? now,
  }) => _loadValidCheckpoint(
    _staffSyncCheckpointKey,
    scopeKey,
    StaffSyncCheckpoint.fromJson,
    now: now,
  );

  Future<void> clearStaffSyncCheckpoint() =>
      _clearCheckpoint(_staffSyncCheckpointKey);

  @visibleForTesting
  Future<void> resetForTesting() async {
    await clearBatchCheckpoint();
    await clearStaffSyncCheckpoint();
    resetPrefsForTesting();
  }
}
