import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../background_task_manager.dart';
import '../batch_check_manager.dart';
import 'staff_dhkp_sync_manager.dart';

/// Floating Bubble Overlay terpadu (seperti chat head) yang melayang di atas
/// layar saat proses Sinkronisasi DHKP atau Cek Massal disembunyikan oleh
/// pengguna agar aplikasi tetap dapat dipakai sambil proses berjalan di latar
/// belakang.
class StaffSyncBubbleOverlay extends StatelessWidget {
  final List<FloatingTaskSource>? sources;

  const StaffSyncBubbleOverlay({super.key, this.sources});

  static const double _baseBottomOffset = 70.0;
  static const double _verticalSpacing = 96.0;

  List<FloatingTaskSource> get _effectiveSources =>
      sources ?? [StaffDhkpSyncManager.instance, BatchCheckManager.instance];

  @override
  Widget build(BuildContext context) {
    final effectiveSources = _effectiveSources;
    return AnimatedBuilder(
      animation: Listenable.merge(effectiveSources),
      builder: (context, _) {
        final visibleSources = [
          for (final source in effectiveSources)
            if (source.shouldShowBubble) source,
        ];

        if (visibleSources.isEmpty) {
          return const SizedBox.shrink();
        }

        return Stack(
          children: [
            for (int i = 0; i < visibleSources.length; i++)
              _DraggableTaskBubble(
                key: visibleSources[i].bubbleKey,
                source: visibleSources[i],
                initialBottomOffset: _baseBottomOffset + (i * _verticalSpacing),
              ),
          ],
        );
      },
    );
  }
}

/// Widget gelembung mengambang tunggal yang dapat digeser (drag) & menempel ke
/// tepi layar, dipakai bersama secara polimorfik oleh seluruh [FloatingTaskSource].
class _DraggableTaskBubble extends StatefulWidget {
  final FloatingTaskSource source;
  final double initialBottomOffset;

  const _DraggableTaskBubble({
    super.key,
    required this.source,
    required this.initialBottomOffset,
  });

  @override
  State<_DraggableTaskBubble> createState() => _DraggableTaskBubbleState();
}

class _DraggableTaskBubbleState extends State<_DraggableTaskBubble>
    with TickerProviderStateMixin {
  Offset? _offset;
  late final AnimationController _spinController;
  late final AnimationController _snapController;
  Animation<Offset>? _snapAnimation;
  Timer? _autoDismissTimer;

  static const double _bubbleSize = 58.0;
  static const double _badgeHeight = 20.0;
  static const double _totalHeight = _bubbleSize + _badgeHeight + 4.0;
  static const double _margin = 12.0;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _syncLifecycleEffects();
  }

  @override
  void didUpdateWidget(covariant _DraggableTaskBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncLifecycleEffects();
  }

  void _syncLifecycleEffects() {
    final source = widget.source;
    final shouldSpin =
        source.spinWhileActive && !source.isPaused && !source.isCompleted;
    if (shouldSpin) {
      if (!_spinController.isAnimating) {
        _spinController.repeat();
      }
    } else if (_spinController.isAnimating) {
      _spinController.stop();
    }

    if (source.isCompleted) {
      if (_autoDismissTimer == null || !_autoDismissTimer!.isActive) {
        _autoDismissTimer = Timer(const Duration(seconds: 4), () {
          if (mounted && widget.source.isCompleted) {
            widget.source.dismiss();
          }
        });
      }
    } else {
      _autoDismissTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _spinController.dispose();
    _snapController.dispose();
    super.dispose();
  }

  double _maxX(Size size) =>
      (size.width - _bubbleSize - _margin).clamp(_margin, double.infinity);

  Offset _clampOffset(Offset raw, Size size, EdgeInsets padding) {
    final minY = padding.top + _margin;
    final maxY = (size.height - padding.bottom - _totalHeight - _margin).clamp(
      minY,
      double.infinity,
    );
    return Offset(raw.dx.clamp(_margin, _maxX(size)), raw.dy.clamp(minY, maxY));
  }

  void _snapToEdge(Size size, EdgeInsets padding) {
    if (_offset == null) return;
    final targetX = (_offset!.dx < size.width / 2) ? _margin : _maxX(size);
    final targetOffset = Offset(targetX, _offset!.dy);

    _snapAnimation =
        Tween<Offset>(begin: _offset, end: targetOffset).animate(
          CurvedAnimation(parent: _snapController, curve: Curves.easeOutCubic),
        )..addListener(() {
          if (mounted) {
            setState(() => _offset = _snapAnimation!.value);
          }
        });

    _snapController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    final size = MediaQuery.of(context).size;
    final padding = MediaQuery.of(context).padding;

    if (_offset == null) {
      final initX = size.width - _bubbleSize - _margin;
      final initY =
          size.height -
          padding.bottom -
          _totalHeight -
          widget.initialBottomOffset;
      _offset = _clampOffset(Offset(initX, initY), size, padding);
    } else {
      _offset = _clampOffset(_offset!, size, padding);
    }

    final isCompleted = source.isCompleted;
    final isPaused = source.isPaused;
    final ratio = source.progressRatio;
    final percent = (ratio * 100).toInt();

    final Color bubbleColor = isCompleted
        ? const Color(0xFF2E7D32)
        : (isPaused ? const Color(0xFFE65100) : source.activeColor);
    final Color progressColor = isCompleted
        ? Colors.white
        : (isPaused ? Colors.amberAccent : source.activeProgressColor);

    return Positioned(
      left: _offset!.dx,
      top: _offset!.dy,
      child: GestureDetector(
        onPanStart: (_) => _snapController.stop(),
        onPanUpdate: (details) {
          setState(() {
            _offset = _clampOffset(_offset! + details.delta, size, padding);
          });
        },
        onPanEnd: (_) => _snapToEdge(size, padding),
        onTap: () {
          _autoDismissTimer?.cancel();
          source.onBubbleTap(context);
        },
        child: Material(
          type: MaterialType.transparency,
          child: SizedBox(
            width: _bubbleSize,
            height: _totalHeight,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                Container(
                  width: _bubbleSize,
                  height: _bubbleSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: bubbleColor,
                    boxShadow: [
                      BoxShadow(
                        color: bubbleColor.withValues(alpha: 0.4),
                        blurRadius: 10,
                        spreadRadius: 2,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.all(3.0),
                          child: CircularProgressIndicator(
                            value: isCompleted
                                ? 1.0
                                : (ratio > 0 ? ratio : null),
                            strokeWidth: 3.5,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              progressColor,
                            ),
                            backgroundColor: Colors.white24,
                          ),
                        ),
                      ),
                      if (isCompleted)
                        const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 28,
                        )
                      else if (isPaused)
                        const Icon(
                          Icons.pause_rounded,
                          color: Colors.white,
                          size: 26,
                        )
                      else if (source.spinWhileActive)
                        RotationTransition(
                          turns: _spinController,
                          child: Icon(
                            source.activeIcon,
                            color: Colors.white,
                            size: 26,
                          ),
                        )
                      else
                        Icon(
                          source.activeIcon,
                          color: Colors.white,
                          size: 25,
                        ),
                    ],
                  ),
                ),
                Positioned(
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 4,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Text(
                      isCompleted
                          ? 'Selesai'
                          : (isPaused
                                ? 'Jeda'
                                : (percent >= 100 ? '99%' : '$percent%')),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ),
                if (isCompleted)
                  Positioned(
                    top: -2,
                    right: -2,
                    child: GestureDetector(
                      onTap: source.dismiss,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.2),
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 12,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
