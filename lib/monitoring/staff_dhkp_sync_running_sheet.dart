import 'package:material_ui/material_ui.dart';

import '../batch_notification_service.dart';
import '../user_friendly_error.dart';
import 'staff_dhkp_sync_manager.dart';
import 'staff_dhkp_sync_widgets.dart';

/// Menampilkan modal lembaran progres sinkronisasi DHKP berjalan.
Future<void> showStaffDhkpSyncRunningSheetModal(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => const _StaffDhkpSyncRunningSheet(),
  );
}

class _StaffDhkpSyncRunningSheet extends StatelessWidget {
  const _StaffDhkpSyncRunningSheet();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: StaffDhkpSyncManager.instance,
      builder: (context, _) {
        final mgr = StaffDhkpSyncManager.instance;
        final isDark = Theme.of(context).brightness == Brightness.dark;

        final isCompleted = mgr.isCompleted;
        final isPaused = mgr.isPaused;
        final progress = mgr.progress;
        final outcome = mgr.outcome;

        final isCancelled =
            isCompleted && ((outcome?.isCancelled ?? false) || mgr.isCancelled);
        final rawError = outcome?.errorMessage?.trim();
        final hasError =
            isCompleted &&
            !isCancelled &&
            rawError != null &&
            rawError.isNotEmpty;
        final isSuccess = isCompleted && !isCancelled && !hasError;

        final progressRatio = progress?.ratio ?? 0.0;
        final currentBlok = progress?.currentBlok ?? 'Memulai...';
        final updatedPaid =
            outcome?.updatedPaidCount ?? progress?.updatedPaidCount ?? 0;
        final newSppt = outcome?.newSpptCount ?? progress?.newSpptCount ?? 0;
        final checked =
            outcome?.totalCheckedRows ?? progress?.totalCheckedRows ?? 0;

        final (
          headerBgColor,
          headerIcon,
          headerIconColor,
          headerTitle,
        ) = !isCompleted
            ? (
                Colors.teal.shade50,
                Icons.sync_rounded,
                Colors.teal.shade700,
                'Menyinkronkan ke DHKP...',
              )
            : isCancelled
            ? (
                Colors.amber.shade50,
                Icons.cancel_outlined,
                Colors.amber.shade800,
                'Sinkronisasi Dibatalkan',
              )
            : hasError
            ? (
                Colors.red.shade50,
                Icons.error_outline_rounded,
                Colors.red.shade700,
                'Sinkronisasi Gagal',
              )
            : (
                Colors.green.shade50,
                Icons.check_circle_outline_rounded,
                Colors.green.shade700,
                'Sinkronisasi Selesai!',
              );

        final friendlyErr = hasError
            ? friendlyErrorMessage(
                rawError,
                fallback:
                    'Sinkronisasi belum dapat diselesaikan. Periksa koneksi Anda lalu coba lagi.',
              )
            : null;
        final hasReportData = isSuccess || updatedPaid > 0 || newSppt > 0;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (mgr.isCompleted) {
              mgr.hideSheet(context);
              mgr.dismiss();
            } else {
              mgr.hideSheet(context);
            }
          },
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: headerBgColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          headerIcon,
                          color: headerIconColor,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              headerTitle,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '${mgr.blokLabel ?? "DHKP"} • Tahun ${mgr.tahun ?? ""}',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? Colors.grey.shade400
                                    : Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  if (!isCompleted) ...[
                    LinearProgressIndicator(
                      value: progressRatio.clamp(0.0, 1.0),
                      backgroundColor: isDark
                          ? Colors.white12
                          : Colors.grey.shade200,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Colors.teal.shade600,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      minHeight: 8,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            currentBlok,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${(progressRatio * 100).toInt()}%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.teal.shade700,
                          ),
                        ),
                      ],
                    ),
                  ] else if (isCancelled) ...[
                    SyncStatusBanner(
                      icon: Icons.info_outline_rounded,
                      iconColor: Colors.amber.shade800,
                      backgroundColor: Colors.amber.shade50,
                      borderColor: Colors.amber.shade300,
                      textColor: Colors.amber.shade900,
                      message:
                          'Sinkronisasi dihentikan sebelum selesai. Data DHKP lokal yang belum diproses tidak diubah.',
                    ),
                  ] else if (hasError) ...[
                    SyncStatusBanner(
                      icon: Icons.error_outline_rounded,
                      iconColor: Colors.red.shade700,
                      backgroundColor: Colors.red.shade50,
                      borderColor: Colors.red.shade200,
                      textColor: Colors.red.shade900,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      message: friendlyErr!,
                    ),
                  ] else ...[
                    SyncStatusBanner(
                      icon: Icons.verified_rounded,
                      iconColor: Colors.green.shade700,
                      backgroundColor: Colors.green.shade50,
                      borderColor: Colors.green.shade200,
                      textColor: Colors.green.shade900,
                      message:
                          'Total $updatedPaid NOP diperbarui menjadi Lunas dan $newSppt NOP baru terdeteksi. Seluruh grafik DHKP langsung otomatis diperbarui.',
                    ),
                  ],

                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: SyncMetricTile.card(
                          label: 'Lunas Baru',
                          value: '$updatedPaid NOP',
                          color: Colors.green,
                          icon: Icons.check_circle_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SyncMetricTile.card(
                          label: 'SPPT Baru Terbit',
                          value: '$newSppt NOP',
                          color: Colors.blue,
                          icon: Icons.fiber_new_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SyncMetricTile.card(
                          label: 'Diperiksa',
                          value: '$checked Baris',
                          color: Colors.purple,
                          icon: Icons.list_alt_rounded,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  if (!isCompleted) ...[
                    SyncStatusBanner(
                      icon: Icons.notifications_active_outlined,
                      iconColor: Colors.teal.shade700,
                      iconSize: 16,
                      iconSpacing: 8,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      borderRadius: 8,
                      backgroundColor: isDark
                          ? Colors.white10
                          : Colors.grey.shade100,
                      textColor: isDark
                          ? Colors.grey.shade300
                          : Colors.grey.shade700,
                      fontSize: 11,
                      fontWeight: FontWeight.normal,
                      message:
                          'Proses ini berjalan di latar belakang. Anda dapat meminimalkan aplikasi atau menutup panel ini.',
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () => mgr.togglePause(),
                            style: FilledButton.styleFrom(
                              backgroundColor: isPaused
                                  ? Colors.teal.shade100
                                  : null,
                            ),
                            icon: Icon(
                              isPaused
                                  ? Icons.play_arrow_rounded
                                  : Icons.pause_rounded,
                              size: 18,
                            ),
                            label: Text(isPaused ? 'Lanjutkan' : 'Jeda'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => mgr.hideSheet(context),
                            icon: const Icon(
                              Icons.visibility_off_outlined,
                              size: 18,
                            ),
                            label: const Text('Sembunyikan'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => mgr.cancelSync(),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red.shade700,
                            ),
                            icon: const Icon(Icons.stop_rounded, size: 18),
                            label: const Text('Batalkan'),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    Row(
                      children: [
                        if (hasReportData) ...[
                          Expanded(
                            flex: 3,
                            child: FilledButton.icon(
                              onPressed: () {
                                final out = mgr.outcome;
                                mgr.hideSheet(context);
                                if (out != null) {
                                  BatchNotificationService.instance
                                      .openDhkpWithSyncReport(out);
                                } else {
                                  mgr.dismiss();
                                }
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.teal.shade700,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                              icon: const Icon(
                                Icons.assignment_outlined,
                                size: 18,
                              ),
                              label: const Text('Lihat Laporan Rinci'),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          flex: 2,
                          child: OutlinedButton(
                            onPressed: () {
                              mgr.hideSheet(context);
                              mgr.dismiss();
                            },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: const Text('Tutup'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
