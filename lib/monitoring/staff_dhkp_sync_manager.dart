import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../background_task_manager.dart';
import '../batch_notification_service.dart';
import '../blok_catatan_screen.dart';
import '../progress_checkpoint_store.dart';
import '../staff_portal_client.dart';
import '../user_friendly_error.dart';
import 'staff_dhkp_sync_dialog.dart';
import 'staff_dhkp_sync_service.dart';

/// Konfigurasi imutabel untuk satu sesi sinkronisasi DHKP Portal Staf.
class StaffSyncRequest {
  final StaffPortalClient client;
  final String tahun;
  final List<String> bloks;
  final String kelurahan;
  final String kecamatan;
  final String blokLabel;
  final StaffSyncMode mode;
  final String? tglBayarAwal;
  final String? tglBayarAkhir;

  const StaffSyncRequest({
    required this.client,
    required this.tahun,
    required this.bloks,
    required this.kelurahan,
    required this.kecamatan,
    required this.blokLabel,
    this.mode = StaffSyncMode.paidOnly,
    this.tglBayarAwal,
    this.tglBayarAkhir,
  });

  String get scopeKey => ProgressCheckpointStore.buildStaffSyncScopeKey(
    tahun: tahun,
    kecamatan: kecamatan,
    kelurahan: kelurahan,
    modeName: mode.name,
    bloks: bloks,
  );
}

/// Pengelola status siklus hidup sinkronisasi DHKP dari Portal Staf.
class StaffDhkpSyncManager extends BackgroundTaskManager {
  static final StaffDhkpSyncManager instance = StaffDhkpSyncManager._();
  StaffDhkpSyncManager._();

  bool _isSyncing = false;
  bool _isSheetOpen = false;
  bool _isCancelled = false;
  StaffDhkpSyncProgress? _progress;
  StaffDhkpSyncOutcome? _outcome;
  StaffSyncRequest? _activeRequest;
  int _nextPageBb = 1;
  int _nextPageSb = 1;
  bool _bbCompleted = false;

  bool get isSyncing => _isSyncing;
  bool get isSheetOpen => _isSheetOpen;
  bool get isCancelled => _isCancelled;
  StaffDhkpSyncProgress? get progress => _progress;
  StaffDhkpSyncOutcome? get outcome => _outcome;
  StaffSyncRequest? get activeRequest => _activeRequest;

  StaffPortalClient? get client => _activeRequest?.client;
  String? get tahun => _activeRequest?.tahun;
  List<String> get bloks => _activeRequest?.bloks ?? const [];
  String? get kelurahan => _activeRequest?.kelurahan;
  String? get kecamatan => _activeRequest?.kecamatan;
  String? get blokLabel => _activeRequest?.blokLabel;
  StaffSyncMode get mode => _activeRequest?.mode ?? StaffSyncMode.paidOnly;

  @override
  Key get bubbleKey => const ValueKey('staff_sync_floating_bubble');
  @override
  double get progressRatio => _progress?.ratio ?? 0.0;
  @override
  Color get activeColor => const Color(0xFF00796B);
  @override
  Color get activeProgressColor => Colors.tealAccent;
  @override
  IconData get activeIcon => Icons.sync_rounded;
  @override
  bool get spinWhileActive => true;

  @override
  bool get shouldShowBubble =>
      (_isSyncing || (isCompleted && !isDismissed && _outcome != null)) &&
      !_isSheetOpen;

  @override
  void onBubbleTap(BuildContext context) {
    if (isCompleted && _outcome != null) {
      BatchNotificationService.instance.openDhkpWithSyncReport(_outcome);
    } else {
      openSheet(rootNavigatorKey.currentContext ?? context);
    }
  }

  @override
  bool get canHandleNotificationActions => _isSyncing;
  @override
  void onNotificationPause() {
    if (!isPaused && !isCompleted) togglePause();
  }

  @override
  void onNotificationResume() {
    if (isPaused && !isCompleted) togglePause();
  }

  @override
  void onNotificationCancel() {
    if (!isCompleted) cancelSync();
  }

  @override
  void onNotificationHide() => hideSheet();

  void _resetPagination() {
    _nextPageBb = 1;
    _nextPageSb = 1;
    _bbCompleted = false;
  }

  void _persistCurrentCheckpoint() {
    if (scopeKey.isEmpty) return;
    unawaited(
      ProgressCheckpointStore.instance.saveStaffSyncCheckpoint(
        StaffSyncCheckpoint(
          scopeKey: scopeKey,
          nextPageBb: _nextPageBb,
          nextPageSb: _nextPageSb,
          bbCompleted: _bbCompleted,
          savedAtMs: checkpointTimestampMs(),
        ),
      ),
    );
  }

  /// Memulai proses sinkronisasi DHKP dan langsung menampilkan sheet progres.
  void startSync({
    required BuildContext context,
    required StaffPortalClient client,
    required String tahun,
    required List<String> bloks,
    required String kelurahan,
    required String kecamatan,
    required String blokLabel,
    StaffSyncMode mode = StaffSyncMode.paidOnly,
    String? tglBayarAwal,
    String? tglBayarAkhir,
  }) {
    final runId = beginNewRun();
    resetBaseLifecycle(bumpRunId: false);

    final request = StaffSyncRequest(
      client: client,
      tahun: tahun,
      bloks: bloks,
      kelurahan: kelurahan,
      kecamatan: kecamatan,
      blokLabel: blokLabel,
      mode: mode,
      tglBayarAwal: tglBayarAwal,
      tglBayarAkhir: tglBayarAkhir,
    );
    _activeRequest = request;
    setScopeKey(request.scopeKey);

    _isSyncing = true;
    _isCancelled = false;
    _resetPagination();
    _progress = null;
    _outcome = null;
    notifyListeners();

    openSheet(context);
    unawaited(_executeSync(runId));
  }

  Future<void> _executeSync(int runId, {bool forceFresh = false}) async {
    final request = _activeRequest;
    if (request == null) return;

    int initialPageBb = 1;
    int initialPageSb = 1;
    bool skipBelumBayar = false;

    if (!forceFresh && scopeKey.isNotEmpty) {
      final saved = await ProgressCheckpointStore.instance
          .loadValidStaffSyncCheckpoint(scopeKey);
      if (!isCurrentRun(runId)) return;
      if (saved != null) {
        initialPageBb = saved.nextPageBb < 1 ? 1 : saved.nextPageBb;
        initialPageSb = saved.nextPageSb < 1 ? 1 : saved.nextPageSb;
        skipBelumBayar = saved.bbCompleted;
        _nextPageBb = initialPageBb;
        _nextPageSb = initialPageSb;
        _bbCompleted = skipBelumBayar;
      }
    }

    try {
      final res = await StaffDhkpSyncService.instance.syncBloks(
        client: request.client,
        tahun: request.tahun,
        bloks: request.bloks,
        kelurahanCode: request.kelurahan,
        kecamatanCode: request.kecamatan,
        mode: request.mode,
        tglBayarAwal: request.tglBayarAwal,
        tglBayarAkhir: request.tglBayarAkhir,
        initialPageBb: initialPageBb,
        initialPageSb: initialPageSb,
        skipBelumBayar: skipBelumBayar,
        onPageCheckpoint: (nextBb, nextSb, bbDone) {
          if (!isCurrentRun(runId)) return;
          _nextPageBb = nextBb;
          _nextPageSb = nextSb;
          _bbCompleted = bbDone;
          _persistCurrentCheckpoint();
        },
        onProgress: (p) {
          if (!isCurrentRun(runId)) return;
          _progress = p;
          notifyListeners();
        },
        shouldCancel: () => _isCancelled || !isCurrentRun(runId),
        isPaused: () => isPaused,
      );

      if (!isCurrentRun(runId)) return;
      _outcome = res;
      if (res.isSuccess || res.isCancelled) {
        await ProgressCheckpointStore.instance.clearStaffSyncCheckpoint();
      }
    } catch (e) {
      if (!isCurrentRun(runId)) return;
      _outcome = StaffDhkpSyncOutcome(
        blokLabel: request.blokLabel,
        tahun: request.tahun,
        errorMessage: friendlyErrorMessage(
          e,
          fallback: 'Gagal menyinkronkan data DHKP. Silakan coba lagi.',
        ),
      );
    } finally {
      if (isCurrentRun(runId)) {
        _isSyncing = false;
        setCompleted(true);
        clearPausedAt();
        notifyListeners();
        BlokCatatanScreen.refreshIfOpen();
      }
    }
  }

  void openSheet([BuildContext? context]) {
    if (_isSheetOpen) return;
    final ctx = context ?? rootNavigatorKey.currentContext;
    if (ctx == null) return;

    _isSheetOpen = true;
    notifyListeners();

    showStaffDhkpSyncRunningSheetModal(ctx).whenComplete(() {
      _isSheetOpen = false;
      notifyListeners();
    });
  }

  void hideSheet([BuildContext? context]) {
    if (!_isSheetOpen) return;
    final ctx = context ?? rootNavigatorKey.currentContext;
    if (ctx != null && Navigator.of(ctx).canPop()) {
      Navigator.of(ctx).pop();
    }
    _isSheetOpen = false;
    notifyListeners();
  }

  /// Menjeda atau melanjutkan proses sinkronisasi; jeda `>= 24 jam` mulai ulang.
  void togglePause({DateTime? now}) {
    if (isCompleted) return;
    if (!isPaused) {
      setPaused(true);
      markPausedAt(now);
      _persistCurrentCheckpoint();
      notifyListeners();
      return;
    }

    if (isPauseWindowExpired(now: now)) {
      final runId = beginNewRun();
      setPaused(false);
      _isCancelled = false;
      clearPausedAt();
      _resetPagination();
      _progress = null;
      unawaited(ProgressCheckpointStore.instance.clearStaffSyncCheckpoint());
      notifyListeners();
      unawaited(_executeSync(runId, forceFresh: true));
      return;
    }

    setPaused(false);
    clearPausedAt();
    notifyListeners();
  }

  void cancelSync() {
    if (isCompleted) return;
    _isCancelled = true;
    clearPausedAt();
    unawaited(ProgressCheckpointStore.instance.clearStaffSyncCheckpoint());
    notifyListeners();
  }

  @override
  void dismiss() {
    setDismissed(true);
    _isSyncing = false;
    setCompleted(false);
    _progress = null;
    notifyListeners();
  }

  @visibleForTesting
  void reset() {
    resetStaffDhkpSyncReportDialogForTesting();
    resetBaseLifecycle();
    _isSyncing = false;
    _isSheetOpen = false;
    _isCancelled = false;
    _progress = null;
    _outcome = null;
    _activeRequest = null;
    _resetPagination();
    notifyListeners();
  }
}
