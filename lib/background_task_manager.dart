import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'batch_notification_service.dart';
import 'progress_checkpoint_store.dart';

/// Kontrak polimorfik untuk tugas latar belakang yang dapat ditampilkan pada
/// floating bubble overlay.
abstract interface class FloatingTaskSource implements Listenable {
  Key get bubbleKey;
  bool get shouldShowBubble;
  bool get isPaused;
  bool get isCompleted;
  double get progressRatio;
  Color get activeColor;
  Color get activeProgressColor;
  IconData get activeIcon;
  bool get spinWhileActive;

  void onBubbleTap(BuildContext context);
  void dismiss();
}

/// Kelas dasar abstrak untuk pengelola tugas latar belakang yang berbagi
/// langganan aksi notifikasi, jendela jeda 24 jam, dan pelacakan sesi (`runId`).
abstract class BackgroundTaskManager extends ChangeNotifier
    implements FloatingTaskSource {
  BackgroundTaskManager() {
    _actionSubscription = BatchNotificationService.actionStream.listen(
      _handleNotificationAction,
    );
  }

  StreamSubscription<String>? _actionSubscription;

  int _runId = 0;
  String _scopeKey = '';
  bool _isPaused = false;
  bool _isCompleted = false;
  bool _isDismissed = false;
  DateTime? _pausedAt;

  @override
  bool get isPaused => _isPaused;

  @override
  bool get isCompleted => _isCompleted;

  bool get isDismissed => _isDismissed;

  @override
  bool get spinWhileActive => false;

  @protected
  int get currentRunId => _runId;

  @protected
  int beginNewRun() => ++_runId;

  @protected
  bool isCurrentRun(int runId) => runId == _runId;

  @protected
  String get scopeKey => _scopeKey;

  @protected
  DateTime? get pausedAt => _pausedAt;

  @protected
  void setScopeKey(String value) => _scopeKey = value;

  @protected
  void setPaused(bool value) => _isPaused = value;

  @protected
  void setCompleted(bool value) => _isCompleted = value;

  @protected
  void setDismissed(bool value) => _isDismissed = value;

  @protected
  void markPausedAt([DateTime? now]) => _pausedAt = now ?? DateTime.now();

  @protected
  void clearPausedAt() => _pausedAt = null;

  @protected
  int checkpointTimestampMs([DateTime? override]) =>
      (override ?? _pausedAt ?? DateTime.now()).toUtc().millisecondsSinceEpoch;

  /// Mengembalikan `true` apabila durasi jeda telah mencapai/melampaui 24 jam.
  @protected
  bool isPauseWindowExpired({DateTime? now}) {
    final pausedMs = _pausedAt?.toUtc().millisecondsSinceEpoch ?? 0;
    return pausedMs > 0 &&
        !ProgressCheckpointStore.isWithinResumeWindow(pausedMs, now: now);
  }

  @protected
  void resetBaseLifecycle({bool bumpRunId = true}) {
    if (bumpRunId) _runId++;
    _scopeKey = '';
    _isPaused = false;
    _isCompleted = false;
    _isDismissed = false;
    _pausedAt = null;
  }

  @protected
  void notifyListenersSafely() {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => notifyListeners());
    } else {
      notifyListeners();
    }
  }

  @protected
  bool get canHandleNotificationActions;

  @protected
  void onNotificationPause();

  @protected
  void onNotificationResume();

  @protected
  void onNotificationCancel();

  @protected
  void onNotificationHide();

  void _handleNotificationAction(String action) {
    if (!canHandleNotificationActions) return;
    switch (action) {
      case 'pause':
        onNotificationPause();
      case 'resume':
        onNotificationResume();
      case 'cancel':
        onNotificationCancel();
      case 'hide':
        onNotificationHide();
    }
  }

  @override
  void dispose() {
    _actionSubscription?.cancel();
    super.dispose();
  }
}
