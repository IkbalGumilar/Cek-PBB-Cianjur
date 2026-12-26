import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../batch_check_manager.dart';
import '../native_file_helper.dart';
import '../nop_helper.dart';
import '../tax_record.dart';
import '../ui/app_design_system.dart';
import '../unity_lerp_widgets.dart';

/// Deskriptor visual bertipe untuk setiap baris [TaxRecord] pada layar cek massal.
class BatchRecordVisualState {
  final Color color;
  final IconData icon;
  final String label;
  final String stateKey;

  const BatchRecordVisualState({
    required this.color,
    required this.icon,
    required this.label,
    required this.stateKey,
  });

  factory BatchRecordVisualState.fromRecord(
    TaxRecord record, {
    required bool isCurrent,
    Color? primaryColor,
    Color? fallbackColor,
  }) {
    if (isCurrent) {
      return BatchRecordVisualState(
        color: primaryColor ?? const Color(0xFF1565C0),
        icon: Icons.autorenew_rounded,
        label: 'Memeriksa...',
        stateKey: 'checking',
      );
    }
    if (!record.isChecked) {
      return BatchRecordVisualState(
        color: Colors.blueGrey.shade500,
        icon: Icons.hourglass_empty_rounded,
        label: 'Belum Dicek',
        stateKey: 'pending',
      );
    }
    final status = record.status.toLowerCase();
    if (record.isPaid || status.contains('sudah') || status.contains('lunas')) {
      return BatchRecordVisualState(
        color: Colors.green.shade700,
        icon: Icons.check_circle_rounded,
        label: 'Sudah Bayar',
        stateKey: 'paid',
      );
    }
    if (status.contains('belum')) {
      return BatchRecordVisualState(
        color: Colors.deepOrange.shade600,
        icon: Icons.cancel_rounded,
        label: 'Belum Bayar',
        stateKey: 'unpaid',
      );
    }
    if (status.contains('blacklist')) {
      return BatchRecordVisualState(
        color: Colors.deepPurple.shade600,
        icon: Icons.block_rounded,
        label: record.status,
        stateKey: 'blacklist',
      );
    }
    if (status.contains('lewat')) {
      return BatchRecordVisualState(
        color: Colors.grey.shade600,
        icon: Icons.skip_next_rounded,
        label: 'Dilewati',
        stateKey: 'skipped',
      );
    }
    if (status.contains('gagal') || status.contains('error')) {
      return BatchRecordVisualState(
        color: Colors.red.shade700,
        icon: Icons.error_rounded,
        label: 'Gagal Cek',
        stateKey: 'error',
      );
    }
    return BatchRecordVisualState(
      color: fallbackColor ?? Colors.blueGrey,
      icon: Icons.help_outline_rounded,
      label: record.status,
      stateKey: 'other',
    );
  }
}

/// Header progres, lencana hitung status, dan pintasan folder STTS.
class BatchProgressHeader extends StatelessWidget {
  final BatchCheckManager manager;

  const BatchProgressHeader({super.key, required this.manager});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final progressVal = manager.progressRatio;
    final percentText = '${(progressVal * 100).toStringAsFixed(0)}%';
    final sttsDir = manager.sttsDirectory;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: LerpAnimatedProgress(
                  value: progressVal,
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  percentText,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _BatchCounterBadge(
                label: 'Sudah',
                count: manager.sudahBayarCount,
                color: Colors.green.shade700,
                icon: Icons.check_circle_rounded,
              ),
              _BatchCounterBadge(
                label: 'Belum',
                count: manager.belumBayarCount,
                color: Colors.deepOrange.shade600,
                icon: Icons.cancel_rounded,
              ),
              if (manager.downloadStts)
                _BatchCounterBadge(
                  label: 'STTS',
                  count: manager.sttsDownloadedCount,
                  color: Colors.teal.shade700,
                  icon: Icons.receipt_long_rounded,
                ),
              if (manager.blacklistCount > 0)
                _BatchCounterBadge(
                  label: 'Blacklist',
                  count: manager.blacklistCount,
                  color: Colors.deepPurple,
                  icon: Icons.block_rounded,
                ),
              if (manager.gagalCount > 0)
                _BatchCounterBadge(
                  label: 'Gagal',
                  count: manager.gagalCount,
                  color: Colors.red.shade700,
                  icon: Icons.error_rounded,
                ),
              if (manager.dilewatiCount > 0)
                _BatchCounterBadge(
                  label: 'Lewat',
                  count: manager.dilewatiCount,
                  color: Colors.grey.shade600,
                  icon: Icons.skip_next_rounded,
                ),
              _BatchCounterBadge(
                label: 'Antrean',
                count: manager.sisaCount,
                color: Colors.blueGrey.shade600,
                icon: Icons.hourglass_empty_rounded,
              ),
            ],
          ),
          if (manager.downloadStts && sttsDir != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.teal.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.teal.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.folder_outlined,
                    size: 16,
                    color: Colors.teal,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'STTS: ${sttsDir.path.split(Platform.pathSeparator).last}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.teal,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  InkWell(
                    onTap: () =>
                        NativeFileHelper.showInFileManager(sttsDir.path),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        'Buka Folder',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.teal,
                          fontWeight: FontWeight.bold,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BatchCounterBadge extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final IconData? icon;

  const _BatchCounterBadge({
    required this.label,
    required this.count,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          LerpAnimatedCounter(
            value: count,
            formatter: (v) => '$label: ${v.round()}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu status NOP aktif beserta kontrol Jeda/Lanjutkan, Lewati, Sembunyikan,
/// dan Hentikan & Lihat Hasil secara terpadu.
class BatchActiveControlCard extends StatelessWidget {
  final BatchCheckManager manager;
  final Animation<double> spinAnimation;
  final VoidCallback onHideToBackground;
  final VoidCallback onStopAndViewResult;
  final VoidCallback onOpenResultScreen;

  const BatchActiveControlCard({
    super.key,
    required this.manager,
    required this.spinAnimation,
    required this.onHideToBackground,
    required this.onStopAndViewResult,
    required this.onOpenResultScreen,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final current = manager.currentRecord;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: AnimatedContainer(
        duration: AppMotion.resolve(context, const Duration(milliseconds: 240)),
        decoration: BoxDecoration(
          color: manager.isCompleted
              ? Colors.green.withValues(alpha: isDark ? 0.14 : 0.08)
              : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: manager.isRunning
                ? scheme.primary.withValues(alpha: 0.45)
                : (manager.isCompleted
                      ? Colors.green.withValues(alpha: 0.45)
                      : scheme.outlineVariant.withValues(alpha: 0.5)),
            width: manager.isRunning ? 1.3 : 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _buildLeadingStatusIcon(scheme),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      manager.statusMessage,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: manager.isCooldown
                            ? Colors.cyan.shade700
                            : scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (current != null) ...[
                const Divider(height: 16),
                AnimatedSwitcher(
                  duration: AppMotion.resolve(
                    context,
                    const Duration(milliseconds: 200),
                  ),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.12),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: Row(
                    key: ValueKey(current.nop),
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              current.nop,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.0,
                                  ),
                            ),
                            if (current.namaWajibPajak != null &&
                                current.namaWajibPajak!.isNotEmpty)
                              Text(
                                current.namaWajibPajak!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                          ],
                        ),
                      ),
                      if (nopBlok(current.nop).isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Blok ${nopBlok(current.nop)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _buildControlsRow(scheme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeadingStatusIcon(ColorScheme scheme) {
    if (manager.isCooldown) {
      return const Icon(
        Icons.hourglass_top_rounded,
        size: 18,
        color: Colors.cyan,
      );
    }
    if (manager.isRunning) {
      return RotationTransition(
        turns: spinAnimation,
        child: Icon(Icons.autorenew_rounded, size: 20, color: scheme.primary),
      );
    }
    if (manager.isPaused) {
      return const Icon(
        Icons.pause_circle_filled_rounded,
        size: 20,
        color: Colors.orange,
      );
    }
    if (manager.isCompleted) {
      return const Icon(
        Icons.check_circle_rounded,
        size: 20,
        color: Colors.green,
      );
    }
    return const Icon(
      Icons.hourglass_empty_rounded,
      size: 18,
      color: Colors.blueGrey,
    );
  }

  Widget _buildHideControl({required bool compact}) {
    const key = ValueKey('batch_hide_action_btn');
    if (compact) {
      return IconButton.outlined(
        key: key,
        tooltip: 'Sembunyikan',
        onPressed: onHideToBackground,
        icon: const Icon(Icons.visibility_off_outlined, size: 18),
      );
    }
    return Expanded(
      child: OutlinedButton.icon(
        key: key,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        onPressed: onHideToBackground,
        icon: const Icon(Icons.visibility_off_outlined, size: 18),
        label: const Text(
          'Sembunyikan',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _buildStopControl(ColorScheme scheme) {
    return IconButton.outlined(
      tooltip: 'Hentikan & Lihat Hasil',
      color: scheme.error,
      style: IconButton.styleFrom(
        side: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
      ),
      onPressed: onStopAndViewResult,
      icon: const Icon(Icons.stop_circle_outlined, size: 20),
    );
  }

  Widget _buildControlsRow(ColorScheme scheme) {
    if (manager.isCompleted) {
      return Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: onOpenResultScreen,
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: const Text(
                'Buka Hasil Pengecekan',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      );
    }

    if (manager.isRunning) {
      return Row(
        children: [
          Expanded(
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: manager.pause,
              icon: const Icon(Icons.pause_rounded, size: 18),
              label: const Text(
                'Jeda',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _buildHideControl(compact: false),
          const SizedBox(width: 8),
          _buildStopControl(scheme),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            onPressed: manager.resume,
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: const Text(
              'Lanjutkan',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          onPressed: manager.skipCurrent,
          child: const Text('Lewati'),
        ),
        const SizedBox(width: 8),
        _buildHideControl(compact: true),
        const SizedBox(width: 4),
        _buildStopControl(scheme),
      ],
    );
  }
}

/// Baris daftar NOP pada `BatchCheckScreen` dengan tinggi tetap untuk auto-scroll terpusat.
class BatchRecordTile extends StatelessWidget {
  final TaxRecord record;
  final bool isCurrent;
  final Animation<double> spinAnimation;

  const BatchRecordTile({
    super.key,
    required this.record,
    required this.isCurrent,
    required this.spinAnimation,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final visual = BatchRecordVisualState.fromRecord(
      record,
      isCurrent: isCurrent,
      primaryColor: scheme.primary,
      fallbackColor: scheme.outline,
    );

    final subtitleParts = <String>[
      if (record.namaWajibPajak != null &&
          record.namaWajibPajak!.trim().isNotEmpty)
        record.namaWajibPajak!.trim(),
      if (record.tanggalBayar != null && record.tanggalBayar!.trim().isNotEmpty)
        'Bayar: ${record.tanggalBayar}',
      if (record.buktiBayarDownloaded != null)
        record.buktiBayarDownloaded! ? 'STTS tersimpan' : 'STTS belum terbit',
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: AnimatedContainer(
        duration: AppMotion.resolve(context, const Duration(milliseconds: 220)),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isCurrent
              ? scheme.primaryContainer.withValues(alpha: isDark ? 0.42 : 0.36)
              : (record.isChecked && record.isPaid
                    ? Colors.green.withValues(alpha: isDark ? 0.08 : 0.04)
                    : scheme.surfaceContainerLowest),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isCurrent
                ? scheme.primary
                : scheme.outlineVariant.withValues(alpha: 0.35),
            width: isCurrent ? 1.8 : 1,
          ),
          boxShadow: isCurrent
              ? [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.16),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            AnimatedSwitcher(
              duration: AppMotion.resolve(
                context,
                const Duration(milliseconds: 240),
              ),
              transitionBuilder: (child, anim) => ScaleTransition(
                scale: anim,
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: Container(
                key: ValueKey(visual.stateKey),
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: visual.color.withValues(alpha: isCurrent ? 0.2 : 0.14),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: isCurrent
                      ? RotationTransition(
                          turns: spinAnimation,
                          child: Icon(
                            visual.icon,
                            color: visual.color,
                            size: 20,
                          ),
                        )
                      : Icon(visual.icon, color: visual.color, size: 20),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    record.nop,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                      fontSize: 13,
                      letterSpacing: 0.2,
                    ),
                  ),
                  if (subtitleParts.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: record.isPaid
                            ? (isDark
                                  ? Colors.green.shade300
                                  : Colors.green.shade800)
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: AppMotion.resolve(
                context,
                const Duration(milliseconds: 220),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: visual.color.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: visual.color.withValues(alpha: 0.35)),
              ),
              child: Text(
                visual.label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: visual.color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
