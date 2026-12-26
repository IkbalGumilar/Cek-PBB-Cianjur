import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'batch_check_manager.dart';
import 'pbb/batch_check_widgets.dart';
import 'pbb_client.dart';
import 'result_screen.dart';
import 'tax_record.dart';
import 'ui/app_design_system.dart';

class BatchCheckScreen extends StatefulWidget {
  static const String routeName = 'BatchCheckScreen';

  final List<TaxRecord> records;
  final String tahun;
  final PbbClient? client;
  final Duration pacingDelay;
  final int cooldownBatchSize;
  final Duration cooldownDuration;
  final bool autoStart;

  /// Jika true, NOP yang terdeteksi sudah bayar juga diunduh berkas STTS-nya.
  final bool downloadStts;

  /// Folder khusus untuk menampung seluruh berkas STTS dan berkas informasi blok (.txt).
  final Directory? sttsTargetDirectory;

  /// Nomor blok yang sedang diperiksa (misalnya "001" atau "1").
  final String? sttsBlokNumber;

  /// Label cakupan pengecekan (mis. "Blok 001" atau "Seluruh Blok • Dusun 1").
  final String? scopeTitle;

  /// Jika true, layar menempel ke sesi [BatchCheckManager.instance] yang
  /// sedang berjalan di latar belakang tanpa memulai ulang proses.
  final bool attachActive;

  const BatchCheckScreen({
    super.key,
    required this.records,
    required this.tahun,
    this.client,
    this.pacingDelay = const Duration(milliseconds: 750),
    this.cooldownBatchSize = 50,
    this.cooldownDuration = const Duration(seconds: 3),
    this.autoStart = true,
    this.downloadStts = false,
    this.sttsTargetDirectory,
    this.sttsBlokNumber,
    this.scopeTitle,
    this.attachActive = false,
  });

  /// Membuka kembali layar progres pengecekan massal yang sedang disembunyikan.
  factory BatchCheckScreen.attachActive({Key? key}) {
    final mgr = BatchCheckManager.instance;
    return BatchCheckScreen(
      key: key,
      records: mgr.records,
      tahun: mgr.tahun,
      autoStart: false,
      downloadStts: mgr.downloadStts,
      sttsTargetDirectory: mgr.sttsDirectory,
      sttsBlokNumber: mgr.sttsBlokNumber,
      scopeTitle: mgr.scopeTitle,
      attachActive: true,
    );
  }

  @override
  State<BatchCheckScreen> createState() => _BatchCheckScreenState();
}

class _BatchCheckScreenState extends State<BatchCheckScreen>
    with SingleTickerProviderStateMixin {
  static const double _rowExtent = 80.0;
  static const double _listVerticalPadding = 8.0;

  final ScrollController _scrollController = ScrollController();
  late final AnimationController _spinController;
  Timer? _completionNavTimer;
  int _lastScrolledIndex = -1;
  bool _navigatedToResult = false;
  int _trackedSessionId = -1;

  BatchCheckManager get _mgr => BatchCheckManager.instance;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();

    _mgr.setScreenOpen(true);
    _mgr.onHideScreenRequested = _hideToBackground;
    _mgr.addListener(_onManagerChanged);

    if (widget.attachActive) {
      _trackedSessionId = _mgr.sessionId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _scrollToCurrent(jump: true);
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          _mgr.startBatch(
            records: widget.records,
            tahun: widget.tahun,
            client: widget.client,
            pacingDelay: widget.pacingDelay,
            cooldownBatchSize: widget.cooldownBatchSize,
            cooldownDuration: widget.cooldownDuration,
            downloadStts: widget.downloadStts,
            sttsTargetDirectory: widget.sttsTargetDirectory,
            sttsBlokNumber: widget.sttsBlokNumber,
            scopeTitle: widget.scopeTitle,
            autoStart: widget.autoStart,
          ),
        );
        _trackedSessionId = _mgr.sessionId;
      });
    }
  }

  @override
  void dispose() {
    _completionNavTimer?.cancel();
    _mgr.removeListener(_onManagerChanged);
    if (_mgr.onHideScreenRequested == _hideToBackground) {
      _mgr.onHideScreenRequested = null;
    }
    _mgr.setScreenOpen(false);
    _spinController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onManagerChanged() {
    if (!mounted) return;

    if (_mgr.isRunning && !_mgr.isPaused) {
      if (!_spinController.isAnimating) {
        _spinController.repeat();
      }
    } else if (_spinController.isAnimating) {
      _spinController.stop();
    }

    if (_mgr.currentIndex != _lastScrolledIndex &&
        _mgr.currentIndex < _mgr.totalCount) {
      _lastScrolledIndex = _mgr.currentIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToCurrent();
      });
    }

    if (_mgr.isCompleted &&
        _mgr.isScreenOpen &&
        !_navigatedToResult &&
        _mgr.sessionId == _trackedSessionId) {
      _navigatedToResult = true;
      _completionNavTimer?.cancel();
      _completionNavTimer = Timer(const Duration(milliseconds: 550), () {
        if (mounted && _mgr.isCompleted && _mgr.isScreenOpen) {
          _openResultScreen(replace: true);
        }
      });
    }
  }

  /// Menggulir otomatis daftar NOP agar item yang sedang diperiksa selalu
  /// berada tepat di tengah layar (bukan tertinggal di atas/bawah).
  void _scrollToCurrent({bool jump = false}) {
    if (!_scrollController.hasClients || _mgr.totalCount == 0) return;
    final position = _scrollController.position;
    final viewport = position.viewportDimension;
    final activeIndex = _mgr.currentIndex.clamp(0, _mgr.totalCount - 1);
    final itemCenter = _listVerticalPadding + (activeIndex + 0.5) * _rowExtent;
    final targetOffset = (itemCenter - (viewport / 2)).clamp(
      0.0,
      position.maxScrollExtent,
    );

    final reducedMotion = AppMotion.isReducedMotion(context);
    if (jump || reducedMotion) {
      _scrollController.jumpTo(targetOffset);
    } else {
      _scrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _hideToBackground() {
    if (!mounted) return;
    _mgr.setScreenOpen(false);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _openResultScreen({bool replace = false}) {
    if (!mounted) return;
    _mgr.dismiss();
    if (ResultScreen.isCurrentlyOpen) {
      if (replace && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      return;
    }
    final route = MaterialPageRoute(
      settings: const RouteSettings(name: ResultScreen.routeName),
      builder: (_) => ResultScreen(records: _mgr.records),
    );
    if (replace) {
      Navigator.pushReplacement(context, route);
    } else {
      Navigator.push(context, route);
    }
  }

  void _stopAndViewResult() {
    _mgr.stopAndFinalize(notifyCancelled: false);
    _openResultScreen(replace: true);
  }

  Future<bool> _onWillPop() async {
    if (!_mgr.isActiveSession) return true;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Layar Cek Massal?'),
        content: const Text(
          'Anda dapat menyembunyikan layar ini agar pengecekan tetap berjalan di latar belakang sambil menggunakan fitur aplikasi lainnya, atau menghentikan proses sekarang.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'stay'),
            child: const Text('Tetap di Sini'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, 'stop'),
            child: const Text('Hentikan Proses'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, 'hide'),
            icon: const Icon(Icons.visibility_off_outlined, size: 18),
            label: const Text('Sembunyikan'),
          ),
        ],
      ),
    );
    if (choice == 'hide') {
      _mgr.setScreenOpen(false);
      return true;
    }
    if (choice == 'stop') {
      _mgr.cancel();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _mgr,
      builder: (context, _) {
        final records = _mgr.records;
        final total = _mgr.totalCount;
        final currentIdx = _mgr.currentIndex;
        final scheme = Theme.of(context).colorScheme;

        return PopScope(
          canPop: !_mgr.isActiveSession,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final shouldPop = await _onWillPop();
            if (shouldPop && context.mounted) {
              Navigator.pop(context);
            }
          },
          child: Scaffold(
            appBar: AppBar(
              title: Text(
                'Cek Massal (${currentIdx.clamp(0, total)}/$total)',
              ),
              actions: [
                if (currentIdx > 0 && !_mgr.isActiveSession)
                  TextButton.icon(
                    onPressed: () => _openResultScreen(replace: true),
                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                    label: const Text('Hasil'),
                  ),
              ],
            ),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    children: [
                      BatchProgressHeader(manager: _mgr),
                      BatchActiveControlCard(
                        manager: _mgr,
                        spinAnimation: _spinController,
                        onHideToBackground: _hideToBackground,
                        onStopAndViewResult: _stopAndViewResult,
                        onOpenResultScreen: () =>
                            _openResultScreen(replace: true),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                _mgr.scopeTitle != null &&
                                        _mgr.scopeTitle!.isNotEmpty
                                    ? '${_mgr.scopeTitle} ($total NOP)'
                                    : 'Daftar NOP ($total)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Tahun Pajak: ${_mgr.tahun}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: ListView.builder(
                          controller: _scrollController,
                          itemExtent: _rowExtent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: _listVerticalPadding,
                          ),
                          itemCount: records.length,
                          itemBuilder: (context, index) => BatchRecordTile(
                            record: records[index],
                            isCurrent: index == currentIdx && _mgr.isRunning,
                            spinAnimation: _spinController,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
