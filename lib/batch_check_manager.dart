import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'background_task_manager.dart';
import 'batch_notification_service.dart';
import 'batch_stts_archive_writer.dart';
import 'blok_batch_check_tracker.dart';
import 'blok_data_store.dart';
import 'currency_format.dart';
import 'pbb_client.dart';
import 'progress_checkpoint_store.dart';
import 'tax_record.dart';

/// Pengelola siklus hidup tunggal (single source of truth) untuk proses
/// Pengecekan Status Bayar Massal (`BatchCheckScreen`) agar dapat berjalan di
/// latar belakang sembari pengguna tetap memakai menu lain di aplikasi.
class BatchCheckManager extends BackgroundTaskManager {
  static final BatchCheckManager instance = BatchCheckManager._();

  BatchCheckManager._();

  List<TaxRecord> _records = const [];
  String _tahun = '${DateTime.now().year}';
  PbbClient? _client;
  Duration _pacingDelay = const Duration(milliseconds: 750);
  int _cooldownBatchSize = 50;
  Duration _cooldownDuration = const Duration(seconds: 3);
  BatchSttsArchiveWriter _sttsWriter = BatchSttsArchiveWriter.disabled();
  String? _scopeTitle;

  int _currentIndex = 0;
  bool _isRunning = false;
  bool _isCooldown = false;
  bool _isScreenOpen = false;
  bool _cancelledNotified = false;
  String _statusMessage = 'Menyiapkan pengecekan...';

  /// Callback opsional ketika pengguna mengetuk tombol "Sembunyikan" dari
  /// notifikasi sistem saat layar `BatchCheckScreen` sedang terbuka.
  VoidCallback? onHideScreenRequested;

  /// Callback opsional untuk menyegarkan layar DHKP jika sedang terbuka.
  VoidCallback? onDataUpdated;

  List<TaxRecord> get records => _records;
  String get tahun => _tahun;
  bool get downloadStts => _sttsWriter.enabled;
  Directory? get sttsDirectory => _sttsWriter.directory;
  String? get sttsBlokNumber => _sttsWriter.blokNumber;
  String? get scopeTitle => _scopeTitle;
  int get currentIndex => _currentIndex;
  bool get isRunning => _isRunning;
  bool get isCooldown => _isCooldown;
  bool get isScreenOpen => _isScreenOpen;
  String get statusMessage => _statusMessage;
  int get sessionId => currentRunId;

  bool get isActiveSession => _isRunning || isPaused;

  TaxRecord? get currentRecord =>
      _currentIndex >= 0 && _currentIndex < _records.length
      ? _records[_currentIndex]
      : null;

  int get totalCount => _records.length;

  int get sudahBayarCount => _records.where((r) => r.isPaid).length;

  int get belumBayarCount => _records
      .where(
        (r) =>
            r.isChecked &&
            !r.isPaid &&
            !r.status.contains('Blacklist') &&
            r.status != 'Dilewati' &&
            !r.status.contains('Gagal'),
      )
      .length;

  int get blacklistCount =>
      _records.where((r) => r.status.contains('Blacklist')).length;

  int get gagalCount =>
      _records.where((r) => r.status.contains('Gagal')).length;

  int get dilewatiCount =>
      _records.where((r) => r.status == 'Dilewati').length;

  int get sisaCount => (totalCount - _currentIndex).clamp(0, totalCount);

  int get sttsDownloadedCount =>
      _records.where((r) => r.buktiBayarDownloaded == true).length;

  @override
  Key get bubbleKey => const ValueKey('batch_check_floating_bubble');

  @override
  double get progressRatio =>
      totalCount == 0 ? 0.0 : (_currentIndex / totalCount).clamp(0.0, 1.0);

  @override
  Color get activeColor => const Color(0xFF1565C0);

  @override
  Color get activeProgressColor => Colors.lightBlueAccent;

  @override
  IconData get activeIcon => Icons.fact_check_rounded;

  /// Gelembung mengambang tampil ketika pengecekan massal sedang berjalan,
  /// dijeda, atau baru selesai — sementara layar `BatchCheckScreen` sedang
  /// disembunyikan oleh pengguna.
  @override
  bool get shouldShowBubble =>
      (_isRunning ||
          isPaused ||
          (isCompleted && !isDismissed && _records.isNotEmpty)) &&
      !_isScreenOpen;

  @override
  void onBubbleTap(BuildContext context) {
    if (isCompleted) {
      BatchNotificationService.instance.openDhkpWithBatchResult(_records);
    } else {
      BatchNotificationService.instance.openActiveBatchCheck();
    }
  }

  void setScreenOpen(bool open) {
    if (_isScreenOpen == open) return;
    _isScreenOpen = open;
    notifyListenersSafely();
  }

  @override
  bool get canHandleNotificationActions => isActiveSession;

  @override
  void onNotificationPause() {
    if (_isRunning && !isPaused) pause();
  }

  @override
  void onNotificationResume() {
    if (isPaused) resume();
  }

  @override
  void onNotificationCancel() => cancel();

  @override
  void onNotificationHide() {
    if (_isScreenOpen) onHideScreenRequested?.call();
  }

  /// Memulai sesi pengecekan massal baru di latar belakang.
  Future<void> startBatch({
    required List<TaxRecord> records,
    required String tahun,
    PbbClient? client,
    Duration pacingDelay = const Duration(milliseconds: 750),
    int cooldownBatchSize = 50,
    Duration cooldownDuration = const Duration(seconds: 3),
    bool downloadStts = false,
    Directory? sttsTargetDirectory,
    String? sttsBlokNumber,
    String? scopeTitle,
    bool autoStart = true,
  }) async {
    final activeSession = beginNewRun();
    resetBaseLifecycle(bumpRunId: false);

    _records = records;
    _tahun = tahun;
    _client = client ?? PbbClient();
    _pacingDelay = pacingDelay;
    _cooldownBatchSize = cooldownBatchSize;
    _cooldownDuration = cooldownDuration;
    _scopeTitle = scopeTitle;
    _sttsWriter = BatchSttsArchiveWriter(
      enabled: downloadStts,
      tahun: tahun,
      initialDirectory: sttsTargetDirectory,
      blokNumber: sttsBlokNumber,
      scopeTitle: scopeTitle,
    );
    setScopeKey(
      records.isEmpty
          ? ''
          : ProgressCheckpointStore.buildBatchScopeKey(
              tahun: tahun,
              scopeTitle: scopeTitle,
              blokNumber: sttsBlokNumber,
              totalCount: records.length,
              firstNop: records.first.nop,
              lastNop: records.last.nop,
            ),
    );

    _currentIndex = 0;
    _isRunning = false;
    _isCooldown = false;
    _cancelledNotified = false;
    _statusMessage = 'Menyiapkan pengecekan...';

    if (scopeKey.isNotEmpty) {
      final saved = await ProgressCheckpointStore.instance
          .loadValidBatchCheckpoint(scopeKey);
      if (!isCurrentRun(activeSession)) return;
      if (saved != null &&
          saved.currentIndex > 0 &&
          saved.currentIndex < _records.length) {
        _currentIndex = saved.currentIndex;
        for (int i = 0; i < _currentIndex; i++) {
          if (!_records[i].isChecked) {
            _records[i].status = 'Dilewati';
          }
        }
        _statusMessage =
            'Melanjutkan pengecekan dari nomor ${_currentIndex + 1}/${_records.length}...';
      }
    }

    notifyListeners();

    if (autoStart && _records.isNotEmpty) {
      unawaited(_runLoop(activeSession));
    }
  }

  void _persistBatchCheckpoint({DateTime? savedAt}) {
    if (scopeKey.isEmpty || _records.isEmpty || isCompleted) return;
    unawaited(
      ProgressCheckpointStore.instance.saveBatchCheckpoint(
        BatchCheckCheckpoint(
          scopeKey: scopeKey,
          currentIndex: _currentIndex,
          totalCount: _records.length,
          savedAtMs: checkpointTimestampMs(savedAt),
        ),
      ),
    );
  }

  void _resetRecordsForFreshRun() {
    for (final r in _records) {
      r.status = 'Menunggu';
      r.buktiBayarDownloaded = null;
    }
    _currentIndex = 0;
  }

  void _applyCheckResult(TaxRecord record, PbbResult result) {
    record.status = result.status;
    record.rawText = result.rawText;
    if (result.namaWajibPajak != null &&
        result.namaWajibPajak!.trim().isNotEmpty) {
      record.namaWajibPajak = result.namaWajibPajak;
    }
    if (result.tanggalBayar != null && result.tanggalBayar!.trim().isNotEmpty) {
      record.tanggalBayar = result.tanggalBayar;
    }
    if (result.nomorStan != null && result.nomorStan!.trim().isNotEmpty) {
      record.nomorStan = result.nomorStan;
    }
    if (result.jumlahPbb != null && result.jumlahPbb!.trim().isNotEmpty) {
      record.jumlahPbb = cleanNominalRupiah(result.jumlahPbb);
    }
  }

  Future<(PbbResult?, Object?)> _checkNopWithRetry(
    PbbClient client,
    String nop,
    int activeSession,
  ) async {
    PbbResult? result;
    Object? lastError;
    for (int attempt = 0; attempt < 3; attempt++) {
      if (!_isRunning || isPaused || !isCurrentRun(activeSession)) break;
      try {
        result = await client.checkStatusViaDocument(nop, tahun: _tahun);
        return (result, null);
      } catch (e) {
        lastError = e;
        if (attempt < 2 &&
            _isRunning &&
            !isPaused &&
            isCurrentRun(activeSession)) {
          await Future<void>.delayed(const Duration(milliseconds: 1000));
        }
      }
    }
    return (result, lastError);
  }

  Future<void> _runCooldownIfNeeded(int activeSession) async {
    if (_cooldownBatchSize <= 0 ||
        _currentIndex <= 0 ||
        _currentIndex % _cooldownBatchSize != 0 ||
        _currentIndex >= _records.length ||
        !_isRunning ||
        isPaused ||
        !isCurrentRun(activeSession)) {
      return;
    }

    final totalSecs = _cooldownDuration.inSeconds;
    if (totalSecs > 0) {
      for (int s = totalSecs; s > 0; s--) {
        if (!_isRunning || isPaused || !isCurrentRun(activeSession)) break;
        _isCooldown = true;
        _statusMessage =
            'Istirahat sejenak $s detik agar pencarian tetap lancar...';
        notifyListeners();
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    } else if (_cooldownDuration > Duration.zero) {
      await Future<void>.delayed(_cooldownDuration);
    }

    if (isCurrentRun(activeSession)) {
      _isCooldown = false;
      notifyListeners();
      unawaited(_sttsWriter.writeBlockInfoReport(_records, isFinal: false));
    }
  }

  Future<void> _runLoop(int activeSession) async {
    if (_isRunning || !isCurrentRun(activeSession)) return;
    _isRunning = true;
    setPaused(false);
    notifyListeners();

    await _sttsWriter.ensureDirectory(_records);
    if (!isCurrentRun(activeSession) || !_isRunning) return;

    await _sttsWriter.writeBlockInfoReport(_records, isFinal: false);

    BatchNotificationService.instance.setActiveRecords(_records);
    await BatchNotificationService.instance.requestPermission();
    await BatchNotificationService.instance.showStarted(
      title: _scopeTitle != null && _scopeTitle!.isNotEmpty
          ? 'Cek Massal PBB • $_scopeTitle'
          : 'Pengecekan Massal PBB Dimulai',
      content: 'Sedang memeriksa ${_records.length} NOP...',
      total: _records.length,
    );

    final client = _client ?? PbbClient();

    while (_currentIndex < _records.length &&
        _isRunning &&
        isCurrentRun(activeSession)) {
      if (isPaused) break;

      final record = _records[_currentIndex];
      _statusMessage = 'Sedang memeriksa NOP ${record.nop}...';
      notifyListeners();

      if (_pacingDelay > Duration.zero) {
        await Future<void>.delayed(_pacingDelay);
      }
      if (!_isRunning || isPaused || !isCurrentRun(activeSession)) break;

      final (result, lastError) = await _checkNopWithRetry(
        client,
        record.nop,
        activeSession,
      );
      if (!isCurrentRun(activeSession) || !_isRunning || isPaused) break;

      if (result != null) {
        _applyCheckResult(record, result);
        if (record.isPaid) {
          await BlokDataStore.instance.updateStatusBayarFromCheck(
            nop: record.nop,
            tahun: _tahun,
            result: result,
          );
          if (_sttsWriter.enabled && isCurrentRun(activeSession)) {
            await _sttsWriter.downloadAndSaveForRecord(
              client: client,
              record: record,
              allRecords: _records,
              preloadedBytes: result.sttsPdfBytes,
            );
          }
        }
        await BlokBatchCheckTracker.instance.recordChecked(record.nop);
      } else {
        record.status = 'Gagal Cek';
        record.rawText = lastError?.toString() ?? 'Koneksi terputus';
        await BlokBatchCheckTracker.instance.recordChecked(record.nop);
        if (record.isPaid &&
            _sttsWriter.enabled &&
            isCurrentRun(activeSession)) {
          await _sttsWriter.downloadAndSaveForRecord(
            client: client,
            record: record,
            allRecords: _records,
          );
        }
      }

      if (!isCurrentRun(activeSession)) return;
      _currentIndex++;
      if (_currentIndex % 5 == 0) {
        _persistBatchCheckpoint();
      }
      notifyListeners();

      unawaited(
        BatchNotificationService.instance.showProgress(
          current: _currentIndex,
          total: _records.length,
          currentNop: record.nop,
          lunasCount: sudahBayarCount,
          belumCount: belumBayarCount,
        ),
      );

      await _runCooldownIfNeeded(activeSession);
    }

    if (!isCurrentRun(activeSession)) return;
    if (_currentIndex >= _records.length) {
      _isRunning = false;
      setPaused(false);
      _isCooldown = false;
      setCompleted(true);
      clearPausedAt();
      _statusMessage = 'Semua NOP selesai diperiksa.';
      unawaited(ProgressCheckpointStore.instance.clearBatchCheckpoint());
      await _sttsWriter.writeBlockInfoReport(_records, isFinal: true);
      try {
        HapticFeedback.mediumImpact();
      } catch (_) {}

      notifyListeners();
      onDataUpdated?.call();

      unawaited(
        BatchNotificationService.instance.showCompleted(
          total: _records.length,
          lunasCount: sudahBayarCount,
          belumCount: belumBayarCount,
          blacklistCount: blacklistCount,
          gagalCount: gagalCount,
        ),
      );
    } else {
      _isRunning = false;
      notifyListeners();
    }
  }

  void pause({DateTime? now}) {
    if (!_isRunning || isCompleted) return;
    setPaused(true);
    _isRunning = false;
    _isCooldown = false;
    markPausedAt(now);
    _statusMessage = 'Pengecekan dijeda (progres tersimpan selama 24 jam).';
    _persistBatchCheckpoint(savedAt: pausedAt);
    notifyListeners();

    unawaited(
      BatchNotificationService.instance.showProgress(
        current: _currentIndex,
        total: totalCount,
        currentNop: currentRecord?.nop ?? '-',
        lunasCount: sudahBayarCount,
        belumCount: belumBayarCount,
        isPaused: true,
      ),
    );
  }

  @visibleForTesting
  void markPausedForTesting(DateTime pausedAt) {
    setPaused(true);
    _isRunning = false;
    markPausedAt(pausedAt);
    _persistBatchCheckpoint(savedAt: pausedAt);
  }

  void resume({DateTime? now, bool autoStartLoop = true}) {
    if (isCompleted || _isRunning || _records.isEmpty) return;

    if (isPauseWindowExpired(now: now)) {
      _resetRecordsForFreshRun();
      _statusMessage =
          'Jeda melebihi 24 jam — memulai ulang pengecekan dari awal...';
      unawaited(ProgressCheckpointStore.instance.clearBatchCheckpoint());
    }

    clearPausedAt();
    setPaused(false);
    notifyListeners();

    if (autoStartLoop) {
      unawaited(_runLoop(currentRunId));
    }
  }

  void skipCurrent() {
    if (_currentIndex < _records.length) {
      _records[_currentIndex].status = 'Dilewati';
      _currentIndex++;
      _persistBatchCheckpoint();
      notifyListeners();
      if (_isRunning && !isPaused) {
        unawaited(_runLoop(currentRunId));
      }
    }
  }

  /// Menghentikan proses pengecekan (dipanggil saat user memilih "Hentikan").
  void stopAndFinalize({bool notifyCancelled = true}) {
    _isRunning = false;
    setPaused(false);
    _isCooldown = false;
    clearPausedAt();
    unawaited(_sttsWriter.writeBlockInfoReport(_records, isFinal: true));
    unawaited(BatchNotificationService.instance.stopForegroundService());
    if (notifyCancelled && !isCompleted && !_cancelledNotified) {
      _cancelledNotified = true;
      if (_currentIndex > 0) {
        unawaited(
          BatchNotificationService.instance.showCancelled(
            current: _currentIndex,
            total: totalCount,
            lunasCount: sudahBayarCount,
            belumCount: belumBayarCount,
            blacklistCount: blacklistCount,
            gagalCount: gagalCount,
          ),
        );
      } else {
        unawaited(BatchNotificationService.instance.cancel());
      }
    }
    onDataUpdated?.call();
    notifyListeners();
  }

  void cancel() {
    if (!isActiveSession) return;
    _statusMessage = 'Pengecekan dihentikan.';
    unawaited(ProgressCheckpointStore.instance.clearBatchCheckpoint());
    stopAndFinalize(notifyCancelled: true);
    setDismissed(true);
    notifyListeners();
  }

  @override
  void dismiss() {
    setDismissed(true);
    if (!_isRunning && !isPaused) {
      setCompleted(false);
    }
    notifyListeners();
  }

  @visibleForTesting
  void reset() {
    resetBaseLifecycle();
    _records = const [];
    _tahun = '${DateTime.now().year}';
    _client = null;
    _sttsWriter = BatchSttsArchiveWriter.disabled();
    _scopeTitle = null;
    _currentIndex = 0;
    _isRunning = false;
    _isCooldown = false;
    _isScreenOpen = false;
    _cancelledNotified = false;
    _statusMessage = 'Menyiapkan pengecekan...';
    onHideScreenRequested = null;
    onDataUpdated = null;
    notifyListeners();
  }
}
