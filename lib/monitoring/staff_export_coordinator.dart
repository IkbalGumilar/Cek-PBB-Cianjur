import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../document_preview_screen.dart';
import '../download_helper.dart';
import '../native_file_helper.dart';
import '../staff_portal_client.dart';
import '../user_friendly_error.dart';
import 'monitoring_result_exporter.dart';

/// Koordinator ekspor terpadu untuk seluruh tabel & berkas Portal Petugas
/// (Monitoring Wilayah, Kelola Anggota Kolektif, dan Antrean Excel Server).
///
/// Menyatukan dialog pemilih format, pembangunan berkas (PDF/Excel/CSV),
/// penyimpanan dengan umpan balik SnackBar ("Buka Folder" / "Bagikan"),
/// berbagi lintas aplikasi, dan pratinjau cetak.
class StaffExportCoordinator {
  const StaffExportCoordinator._();

  static Future<MonitoringExportFormat?> pickFormat(
    BuildContext context, {
    required String title,
  }) {
    return showDialog<MonitoringExportFormat>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          for (final format in MonitoringExportFormat.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, format),
              child: Text(format.label),
            ),
        ],
      ),
    );
  }

  /// Simpan [bytes] sebagai [fileName] dan tampilkan SnackBar konfirmasi
  /// lengkap dengan aksi "Buka Folder" (desktop) atau opsional "Bagikan"
  /// (Android).
  static Future<String?> saveBytesWithFeedback(
    BuildContext context, {
    required Uint8List bytes,
    required String fileName,
    bool allowAndroidShareAction = false,
  }) async {
    final location = await DownloadHelper.saveBytes(bytes, fileName);
    if (!context.mounted || location == null) return null;

    SnackBarAction? action;
    if (isDesktopPlatform) {
      action = SnackBarAction(
        label: 'Buka Folder',
        onPressed: () => NativeFileHelper.showInFileManager(location),
      );
    } else if (allowAndroidShareAction && Platform.isAndroid) {
      action = SnackBarAction(
        label: 'Bagikan',
        onPressed: () => NativeFileHelper.shareBytes(
          bytes: bytes,
          fileName: fileName,
          mimeType: DownloadHelper.mimeTypeFor(fileName),
        ),
      );
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Tersimpan: ${friendlyFileName(location)}'),
        action: action,
      ),
    );
    return location;
  }

  /// Alur penuh Unduh Tabel: pilih format -> bangun bytes -> simpan -> SnackBar.
  static Future<void> downloadTable(
    BuildContext context, {
    required MonitoringTableResult table,
    required String title,
    String prefix = 'monitoring',
    ValueChanged<bool>? onBusyChanged,
  }) async {
    final format = await pickFormat(context, title: 'Unduh Sebagai');
    if (format == null || !context.mounted) return;
    onBusyChanged?.call(true);
    try {
      final bytes = await MonitoringResultExporter.build(format, table, title);
      final fileName = MonitoringResultExporter.fileName(
        format,
        title,
        prefix: prefix,
      );
      if (!context.mounted) return;
      await saveBytesWithFeedback(context, bytes: bytes, fileName: fileName);
    } catch (e) {
      if (!context.mounted) return;
      _showErrorSnack(
        context,
        e,
        fallback: 'Gagal mengunduh berkas. Silakan coba lagi.',
      );
    } finally {
      if (context.mounted) onBusyChanged?.call(false);
    }
  }

  /// Alur penuh Bagikan Tabel: pilih format -> bangun bytes -> share sheet.
  static Future<void> shareTable(
    BuildContext context, {
    required MonitoringTableResult table,
    required String title,
    String prefix = 'monitoring',
    ValueChanged<bool>? onBusyChanged,
  }) async {
    final format = await pickFormat(context, title: 'Bagikan Sebagai');
    if (format == null || !context.mounted) return;
    onBusyChanged?.call(true);
    try {
      final bytes = await MonitoringResultExporter.build(format, table, title);
      final fileName = MonitoringResultExporter.fileName(
        format,
        title,
        prefix: prefix,
      );
      await NativeFileHelper.shareBytes(
        bytes: bytes,
        fileName: fileName,
        mimeType: DownloadHelper.mimeTypeFor(fileName),
      );
    } catch (e) {
      if (!context.mounted) return;
      _showErrorSnack(
        context,
        e,
        fallback: 'Gagal membagikan berkas. Silakan coba lagi.',
      );
    } finally {
      if (context.mounted) onBusyChanged?.call(false);
    }
  }

  /// Alur penuh Cetak / Pratinjau PDF dari hasil tabel.
  static Future<void> printTablePdf(
    BuildContext context, {
    required MonitoringTableResult table,
    required String title,
    ValueChanged<bool>? onBusyChanged,
  }) async {
    onBusyChanged?.call(true);
    try {
      final bytes = await MonitoringResultExporter.build(
        MonitoringExportFormat.pdf,
        table,
        title,
      );
      if (!context.mounted) return;
      await DocumentPreviewScreen.printOrPreview(
        context,
        pdfBytes: bytes,
        fileName: '$title.pdf',
      );
    } catch (e) {
      if (!context.mounted) return;
      _showErrorSnack(
        context,
        e,
        fallback: 'Gagal menyiapkan cetakan. Silakan coba lagi.',
      );
    } finally {
      if (context.mounted) onBusyChanged?.call(false);
    }
  }

  static void _showErrorSnack(
    BuildContext context,
    Object error, {
    required String fallback,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(friendlyErrorMessage(error, fallback: fallback))),
    );
  }
}
