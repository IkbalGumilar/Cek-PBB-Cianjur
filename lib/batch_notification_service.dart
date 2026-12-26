import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';

import 'batch_check_manager.dart';
import 'batch_check_screen.dart';
import 'blok_catatan_screen.dart';
import 'monitoring/staff_dhkp_sync_dialog.dart';
import 'monitoring/staff_dhkp_sync_manager.dart';
import 'monitoring/staff_dhkp_sync_service.dart';
import 'result_screen.dart';
import 'tax_record.dart';

/// Global navigator key agar notifikasi dapat membuka halaman hasil (ResultScreen)
/// langsung saat diketuk oleh pengguna dari notification drawer sistem.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

/// Abstraksi IPC Foreground Service platform agar komunikasi [MethodChannel]
/// terenkapsulasi rapi dari logika notifikasi.
abstract interface class _ForegroundServiceBridge {
  void setActionHandler(void Function(String action) onAction);
  Future<void> start({
    required String title,
    required String content,
    required int progress,
    required int max,
    bool isPaused = false,
  });
  Future<void> update({
    required String title,
    required String content,
    required int progress,
    required int max,
    bool? isPaused,
  });
  Future<void> stop();
  Future<bool> isRunning();
}

class _AndroidForegroundServiceBridge implements _ForegroundServiceBridge {
  const _AndroidForegroundServiceBridge();

  static const MethodChannel _channel = MethodChannel(
    'id.cianjur.cekpbb.cek_pbb_app/batch_foreground_service',
  );

  @override
  void setActionHandler(void Function(String action) onAction) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onAction' && call.arguments is String) {
        onAction(call.arguments as String);
      }
    });
  }

  Future<void> _invoke(
    String method,
    String label, [
    Map<String, Object?>? args,
  ]) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod(method, args);
    } catch (e) {
      debugPrint('Gagal $label: $e');
    }
  }

  @override
  Future<void> start({
    required String title,
    required String content,
    required int progress,
    required int max,
    bool isPaused = false,
  }) => _invoke('startService', 'startForegroundService', {
    'title': title,
    'content': content,
    'progress': progress,
    'max': max,
    'isPaused': isPaused,
  });

  @override
  Future<void> update({
    required String title,
    required String content,
    required int progress,
    required int max,
    bool? isPaused,
  }) => _invoke('updateService', 'updateForegroundService', {
    'title': title,
    'content': content,
    'progress': progress,
    'max': max,
    'isPaused': ?isPaused,
  });

  @override
  Future<void> stop() => _invoke('stopService', 'stopForegroundService');

  @override
  Future<bool> isRunning() async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>('isRunning')) ?? false;
    } catch (_) {
      return false;
    }
  }
}

class _ProgressNotificationSpec {
  final String title;
  final String summary;
  final int current;
  final int total;
  final bool isPaused;
  final String channelDescription;
  final Color color;
  final String payload;
  final bool requireActiveForegroundService;

  const _ProgressNotificationSpec({
    required this.title,
    required this.summary,
    required this.current,
    required this.total,
    required this.isPaused,
    required this.channelDescription,
    required this.color,
    required this.payload,
    this.requireActiveForegroundService = false,
  });

  String get percentText =>
      total > 0 ? ((current / total) * 100).toStringAsFixed(0) : '0';
  int get maxProgress => total > 0 ? total : 100;
  String get content => '$percentText% • $summary';
}

class _TerminalNotificationSpec {
  final String title;
  final String body;
  final String channelDescription;
  final Color color;
  final String subText;
  final String payload;

  const _TerminalNotificationSpec({
    required this.title,
    required this.body,
    required this.channelDescription,
    required this.color,
    required this.subText,
    required this.payload,
  });
}

class BatchNotificationService {
  BatchNotificationService._(this._foregroundBridge);

  static final BatchNotificationService instance = BatchNotificationService._(
    const _AndroidForegroundServiceBridge(),
  );

  static final StreamController<String> _actionController =
      StreamController<String>.broadcast();

  /// Aliran aksi dari tombol notifikasi interaktif (pause, resume, hide, cancel)
  static Stream<String> get actionStream => _actionController.stream;

  final _ForegroundServiceBridge _foregroundBridge;
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;
  List<TaxRecord>? _activeRecords;
  String? _lastHandledPayload;
  DateTime? _lastHandledAt;

  static const int _notificationId = 1001;
  static const String _progressChannelId = 'batch_check_progress_channel';
  static const String _progressChannelName = 'Proses Pengecekan Massal';
  static const String _completeChannelId = 'batch_check_complete_channel';
  static const String _completeChannelName = 'Hasil Pengecekan Massal';

  /// Inisialisasi awal notifikasi lokal
  Future<void> init() async {
    if (_isInitialized) return;
    _foregroundBridge.setActionHandler(_actionController.add);

    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/launcher_icon'),
      iOS: darwinSettings,
      macOS: darwinSettings,
      linux: LinuxInitializationSettings(defaultActionName: 'Buka Aplikasi'),
      windows: WindowsInitializationSettings(
        appName: 'Cek PBB Cianjur',
        appUserModelId: 'IkbalGumilar.CekPBBCianjur.App.1',
        guid: '9B7E3E5D-4921-4F25-9B21-8848CBE1A964',
      ),
    );

    try {
      await _notifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );

      final launchDetails = await _notifications
          .getNotificationAppLaunchDetails();
      final launchResponse = launchDetails?.didNotificationLaunchApp == true
          ? launchDetails!.notificationResponse
          : null;
      if (launchResponse != null) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _onNotificationTapped(launchResponse),
        );
      }
    } catch (e) {
      debugPrint('Gagal inisialisasi flutter_local_notifications: $e');
    }

    _isInitialized = true;

    for (final day in [7, 14, 28]) {
      try {
        await _notifications.cancel(id: 7000 + day);
      } catch (_) {}
    }
  }

  /// Meminta izin notifikasi runtime (Android 13+ / Tiramisu ke atas)
  Future<bool> requestPermission() async {
    try {
      if (Platform.isAndroid) {
        final android = _notifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        if (android != null) {
          return (await android.requestNotificationsPermission()) ?? false;
        }
      }
    } catch (e) {
      debugPrint('Gagal meminta izin notifikasi: $e');
    }
    return true;
  }

  /// Simpan referensi data pengecekan saat ini untuk navigasi saat notifikasi diketuk
  void setActiveRecords(List<TaxRecord> records) => _activeRecords = records;

  Future<void> startForegroundService({
    required String title,
    required String content,
    required int progress,
    required int max,
    bool isPaused = false,
  }) => _foregroundBridge.start(
    title: title,
    content: content,
    progress: progress,
    max: max,
    isPaused: isPaused,
  );

  Future<void> updateForegroundService({
    required String title,
    required String content,
    required int progress,
    required int max,
    bool? isPaused,
  }) => _foregroundBridge.update(
    title: title,
    content: content,
    progress: progress,
    max: max,
    isPaused: isPaused,
  );

  Future<void> stopForegroundService() => _foregroundBridge.stop();

  Future<bool> isForegroundServiceRunning() => _foregroundBridge.isRunning();

  /// Notifikasi awal saat proses pengecekan massal atau sinkronisasi dimulai.
  Future<void> showStarted({
    required String title,
    required String content,
    required int total,
  }) async {
    if (Platform.isAndroid) {
      await startForegroundService(
        title: title,
        content: content,
        progress: 0,
        max: total,
      );
      return;
    }

    if (!_isInitialized) return;
    try {
      await _notifications.show(
        id: _notificationId,
        title: title,
        body: content,
        notificationDetails: const NotificationDetails(
          linux: LinuxNotificationDetails(
            urgency: LinuxNotificationUrgency.low,
          ),
        ),
        payload: 'batch_in_progress',
      );
    } catch (e) {
      debugPrint('Error showStarted notification: $e');
    }
  }

  String _formatBatchSummary(
    int lunasCount,
    int belumCount,
    int blacklistCount,
    int gagalCount,
  ) => [
    'Lunas: $lunasCount',
    'Belum: $belumCount',
    if (blacklistCount > 0) 'Blacklist: $blacklistCount',
    if (gagalCount > 0) 'Gagal: $gagalCount',
  ].join(', ');

  Future<void> _showProgressNotification(_ProgressNotificationSpec spec) async {
    if (Platform.isAndroid) {
      final canUpdate =
          !spec.requireActiveForegroundService ||
          await isForegroundServiceRunning();
      if (canUpdate) {
        await updateForegroundService(
          title: spec.title,
          content: spec.content,
          progress: spec.current,
          max: spec.maxProgress,
          isPaused: spec.isPaused,
        );
        return;
      }
    }

    if (Platform.isLinux || Platform.isWindows || !_isInitialized) return;

    try {
      await _notifications.show(
        id: _notificationId,
        title: spec.title,
        body: spec.content,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _progressChannelId,
            _progressChannelName,
            channelDescription: spec.channelDescription,
            importance: Importance.low,
            priority: Priority.low,
            showProgress: true,
            maxProgress: spec.maxProgress,
            progress: spec.current,
            ongoing: true,
            autoCancel: false,
            onlyAlertOnce: true,
            subText: '${spec.percentText}%',
            color: spec.color,
          ),
        ),
        payload: spec.payload,
      );
    } catch (e) {
      debugPrint('Error ${spec.payload} notification: $e');
    }
  }

  Future<void> _showTerminalNotification(_TerminalNotificationSpec spec) async {
    await stopForegroundService();
    if (!_isInitialized) return;
    try {
      await _notifications.cancel(id: _notificationId);
      await _notifications.show(
        id: _notificationId,
        title: spec.title,
        body: spec.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _completeChannelId,
            _completeChannelName,
            channelDescription: spec.channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            ongoing: false,
            autoCancel: true,
            color: spec.color,
            subText: spec.subText,
          ),
          linux: const LinuxNotificationDetails(
            urgency: LinuxNotificationUrgency.normal,
          ),
        ),
        payload: spec.payload,
      );
    } catch (e) {
      debugPrint('Error ${spec.payload} notification: $e');
    }
  }

  /// Menampilkan / memperbarui progress notifikasi berjalan (ongoing)
  Future<void> showProgress({
    required int current,
    required int total,
    required String currentNop,
    required int lunasCount,
    required int belumCount,
    bool isPaused = false,
  }) => _showProgressNotification(
    _ProgressNotificationSpec(
      title: 'Mengecek $current dari $total. NOP: $currentNop',
      summary: 'Lunas: $lunasCount, Belum: $belumCount',
      current: current,
      total: total,
      isPaused: isPaused,
      channelDescription:
          'Menampilkan progress pengecekan massal PBB yang sedang berlangsung',
      color: const Color(0xFF1565C0),
      payload: 'batch_in_progress',
    ),
  );

  /// Menampilkan notifikasi selesai yang MENGGANTIKAN notifikasi progress (ID sama 1001)
  Future<void> showCompleted({
    required int total,
    required int lunasCount,
    required int belumCount,
    required int blacklistCount,
    required int gagalCount,
  }) => _showTerminalNotification(
    _TerminalNotificationSpec(
      title: '✅ Pengecekan PBB Selesai ($total NOP)',
      body:
          '${_formatBatchSummary(lunasCount, belumCount, blacklistCount, gagalCount)}. Ketuk untuk melihat laporan hasil lengkap.',
      channelDescription:
          'Notifikasi penyelesaian pengecekan massal PBB di latar belakang',
      color: const Color(0xFF2E7D32),
      subText: 'Selesai',
      payload: 'show_batch_result',
    ),
  );

  /// Menampilkan notifikasi bahwa proses dibatalkan (MENGGANTIKAN notifikasi progress, ID sama 1001)
  Future<void> showCancelled({
    required int current,
    required int total,
    required int lunasCount,
    required int belumCount,
    int blacklistCount = 0,
    int gagalCount = 0,
  }) => _showTerminalNotification(
    _TerminalNotificationSpec(
      title: '⚠️ Pengecekan PBB Dibatalkan ($current/$total NOP)',
      body:
          '${_formatBatchSummary(lunasCount, belumCount, blacklistCount, gagalCount)}. Ketuk untuk melihat hasil yang sempat diperiksa.',
      channelDescription:
          'Notifikasi ketika pengecekan massal PBB dihentikan oleh pengguna',
      color: const Color(0xFFE65100),
      subText: 'Dibatalkan',
      payload: 'show_batch_result',
    ),
  );

  /// Notifikasi progres sinkronisasi DHKP dari Portal Staf di latar belakang
  Future<void> showStaffSyncProgress({
    required int currentBlok,
    required int totalBloks,
    required String currentBlokName,
    required int updatedPaid,
    required int newSppt,
    bool isPaused = false,
  }) => _showProgressNotification(
    _ProgressNotificationSpec(
      title: 'Mengecek Blok $currentBlok dari $totalBloks. $currentBlokName',
      summary: '$updatedPaid Lunas Baru, $newSppt SPPT Baru',
      current: currentBlok,
      total: totalBloks,
      isPaused: isPaused,
      channelDescription:
          'Menampilkan progress sinkronisasi DHKP yang sedang berlangsung',
      color: const Color(0xFF00796B),
      payload: 'staff_sync_in_progress',
      requireActiveForegroundService: true,
    ),
  );

  /// Notifikasi penyelesaian sinkronisasi DHKP dari Portal Staf
  Future<void> showStaffSyncCompleted({
    required int updatedPaidCount,
    required int newSpptCount,
    required int totalChecked,
    String? blokLabel,
  }) => _showTerminalNotification(
    _TerminalNotificationSpec(
      title: '✅ Sinkronisasi Portal Petugas Selesai (${blokLabel ?? "DHKP"})',
      body:
          '$updatedPaidCount NOP diperbarui Lunas, $newSpptCount SPPT Baru terdeteksi ($totalChecked baris diperiksa).',
      channelDescription:
          'Notifikasi penyelesaian sinkronisasi portal staf PBB di latar belakang',
      color: const Color(0xFF2E7D32),
      subText: 'Sinkronisasi Selesai',
      payload: 'staff_sync_completed',
    ),
  );

  /// Notifikasi pembatalan sinkronisasi DHKP dari Portal Staf
  Future<void> showStaffSyncCancelled({
    required int currentBlok,
    required int totalBloks,
    required int updatedPaidCount,
    required int newSpptCount,
    String? blokLabel,
  }) => _showTerminalNotification(
    _TerminalNotificationSpec(
      title: '⚠️ Sinkronisasi DHKP Dibatalkan (${blokLabel ?? "DHKP"})',
      body:
          'Dihentikan pada blok $currentBlok/$totalBloks. $updatedPaidCount Lunas diperbarui, $newSpptCount SPPT Baru.',
      channelDescription: 'Notifikasi pembatalan sinkronisasi portal staf PBB',
      color: const Color(0xFFE65100),
      subText: 'Dibatalkan',
      payload: 'staff_sync_cancelled',
    ),
  );

  /// Hapus notifikasi pengecekan jika diperlukan
  Future<void> cancel() async {
    await stopForegroundService();
    if (!_isInitialized) return;
    try {
      await _notifications.cancel(id: _notificationId);
    } catch (e) {
      debugPrint('Error canceling notification: $e');
    }
  }

  @visibleForTesting
  void resetTapDeduplication() {
    _lastHandledPayload = null;
    _lastHandledAt = null;
  }

  @visibleForTesting
  void onNotificationTapped(NotificationResponse response) =>
      _onNotificationTapped(response);

  void _onNotificationTapped(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;

    final now = DateTime.now();
    if (_lastHandledPayload == payload &&
        _lastHandledAt != null &&
        now.difference(_lastHandledAt!) < const Duration(milliseconds: 1000)) {
      return;
    }
    _lastHandledPayload = payload;
    _lastHandledAt = now;

    switch (payload) {
      case 'show_batch_result':
        openDhkpWithBatchResult();
      case 'batch_in_progress':
        openActiveBatchCheck();
      case 'staff_sync_completed':
      case 'staff_sync_cancelled':
        openDhkpWithSyncReport();
      case 'staff_sync_in_progress':
        openActiveStaffSync();
    }
  }

  /// Membuka kembali layar Cek Massal yang sedang berjalan di latar belakang.
  void openActiveBatchCheck() {
    if (BatchCheckManager.instance.isScreenOpen) return;
    final nav = rootNavigatorKey.currentState;
    if (nav == null || BatchCheckManager.instance.records.isEmpty) return;
    nav.push(
      MaterialPageRoute(
        settings: const RouteSettings(name: BatchCheckScreen.routeName),
        builder: (_) => BatchCheckScreen.attachActive(),
      ),
    );
  }

  /// Membuka kembali lembaran progres Sinkronisasi DHKP yang sedang berjalan.
  void openActiveStaffSync() {
    final nav = rootNavigatorKey.currentState;
    final context = nav?.overlay?.context ?? rootNavigatorKey.currentContext;
    if (context == null) return;
    StaffDhkpSyncManager.instance.openSheet(context);
  }

  void _openDhkpAndPresent({
    required bool isPresentationAlreadyOpen,
    required void Function(NavigatorState nav) presentOnOpenDhkp,
    required WidgetBuilder buildDhkpScreen,
    void Function(NavigatorState nav)? beforePushDhkp,
  }) {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) return;

    if (isPresentationAlreadyOpen) {
      BlokCatatanScreen.refreshIfOpen();
      return;
    }

    if (BlokCatatanScreen.isCurrentlyOpen) {
      nav.popUntil(
        (route) =>
            route.settings.name == BlokCatatanScreen.routeName || route.isFirst,
      );
      BlokCatatanScreen.refreshIfOpen();
      presentOnOpenDhkp(nav);
      return;
    }

    beforePushDhkp?.call(nav);
    nav.push(
      MaterialPageRoute(
        settings: const RouteSettings(name: BlokCatatanScreen.routeName),
        builder: buildDhkpScreen,
      ),
    );
  }

  /// Mengarahkan pengguna ke halaman DHKP ([BlokCatatanScreen]) dan menampilkan
  /// rincian hasil Cek Massal tepat SATU kali tanpa duplikasi widget.
  void openDhkpWithBatchResult([List<TaxRecord>? overrideRecords]) {
    final records =
        overrideRecords ??
        (BatchCheckManager.instance.records.isNotEmpty
            ? BatchCheckManager.instance.records
            : _activeRecords);
    BatchCheckManager.instance.dismiss();

    _openDhkpAndPresent(
      isPresentationAlreadyOpen: ResultScreen.isCurrentlyOpen,
      presentOnOpenDhkp: (nav) {
        if (records != null &&
            records.isNotEmpty &&
            !ResultScreen.isCurrentlyOpen) {
          nav.push(
            MaterialPageRoute(
              settings: const RouteSettings(name: ResultScreen.routeName),
              builder: (_) => ResultScreen(records: records),
            ),
          );
        }
      },
      beforePushDhkp: (nav) {
        if (BatchCheckManager.instance.isScreenOpen) {
          nav.popUntil(
            (route) =>
                route.settings.name != BatchCheckScreen.routeName ||
                route.isFirst,
          );
        }
      },
      buildDhkpScreen: (_) =>
          BlokCatatanScreen(initialBatchResultRecords: records),
    );
  }

  /// Mengarahkan pengguna ke halaman DHKP ([BlokCatatanScreen]) dan menampilkan
  /// laporan rincian hasil Sinkronisasi tepat SATU kali tanpa duplikasi dialog.
  void openDhkpWithSyncReport([StaffDhkpSyncOutcome? overrideOutcome]) {
    final outcome =
        overrideOutcome ??
        StaffDhkpSyncService.lastOutcome ??
        StaffDhkpSyncManager.instance.outcome;
    if (StaffDhkpSyncManager.instance.isSheetOpen) {
      StaffDhkpSyncManager.instance.hideSheet();
    }
    StaffDhkpSyncManager.instance.dismiss();

    _openDhkpAndPresent(
      isPresentationAlreadyOpen: isStaffDhkpSyncReportDialogOpen,
      presentOnOpenDhkp: (nav) {
        final context = nav.overlay?.context ?? rootNavigatorKey.currentContext;
        if (context != null &&
            outcome != null &&
            !isStaffDhkpSyncReportDialogOpen) {
          showStaffDhkpSyncReportDialog(context, outcome);
        }
      },
      buildDhkpScreen: (_) =>
          BlokCatatanScreen(initialSyncReportOutcome: outcome),
    );
  }
}
