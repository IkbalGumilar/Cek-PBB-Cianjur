import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../document_preview_screen.dart';
import '../download_helper.dart';
import '../native_file_helper.dart';
import '../user_friendly_error.dart';

/// Payload berkas hasil ekspor DHKP yang siap dikirimkan oleh
/// implementasi [DhkpFileDeliveryStrategy].
class DhkpFileDeliveryRequest {
  final Uint8List bytes;
  final String fileName;
  final String mimeType;
  final String? subfolder;
  final String savedMessagePrefix;
  final bool offerOpenAction;

  const DhkpFileDeliveryRequest({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
    this.subfolder,
    this.savedMessagePrefix = 'Berkas disimpan',
    this.offerOpenAction = false,
  });
}

/// Kontrak strategi pengiriman berkas DHKP (Unduh / Bagikan / Pratinjau Cetak).
abstract interface class DhkpFileDeliveryStrategy {
  Future<void> deliver(BuildContext context, DhkpFileDeliveryRequest request);
}

/// Strategi penyimpanan berkas ke penyimpanan pengguna (dialog Save As / folder dokumen)
/// disertai notifikasi [SnackBar] dengan tombol buka folder opsional.
class DownloadDeliveryStrategy implements DhkpFileDeliveryStrategy {
  const DownloadDeliveryStrategy();

  @override
  Future<void> deliver(
    BuildContext context,
    DhkpFileDeliveryRequest request,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final savedPath = await DownloadHelper.saveBytes(
      request.bytes,
      request.fileName,
      subfolder: request.subfolder,
    );
    if (savedPath == null) return;

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '${request.savedMessagePrefix}: ${friendlyFileName(savedPath)}',
        ),
        action: request.offerOpenAction
            ? SnackBarAction(
                label: 'Buka',
                onPressed: () => NativeFileHelper.showInFileManager(savedPath),
              )
            : null,
      ),
    );
  }
}

/// Strategi berbagi berkas: membuka Android Share Sheet pada perangkat seluler,
/// atau menyimpan otomatis lalu membuka lokasi berkas di file manager pada desktop.
class ShareOrRevealDeliveryStrategy implements DhkpFileDeliveryStrategy {
  const ShareOrRevealDeliveryStrategy();

  @override
  Future<void> deliver(
    BuildContext context,
    DhkpFileDeliveryRequest request,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    if (Platform.isAndroid) {
      await NativeFileHelper.shareBytes(
        bytes: request.bytes,
        fileName: request.fileName,
        mimeType: request.mimeType,
      );
      return;
    }

    final savedPath = await DownloadHelper.saveBytes(
      request.bytes,
      request.fileName,
      subfolder: request.subfolder,
      useSaveAs: false,
    );
    if (savedPath == null) return;
    await NativeFileHelper.showInFileManager(savedPath);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '${request.savedMessagePrefix}: ${friendlyFileName(savedPath)}',
        ),
      ),
    );
  }
}

/// Strategi cetak/pratinjau dokumen PDF melalui [DocumentPreviewScreen.printOrPreview].
class PrintPreviewDeliveryStrategy implements DhkpFileDeliveryStrategy {
  const PrintPreviewDeliveryStrategy();

  @override
  Future<void> deliver(
    BuildContext context,
    DhkpFileDeliveryRequest request,
  ) async {
    await DocumentPreviewScreen.printOrPreview(
      context,
      pdfBytes: request.bytes,
      fileName: request.fileName,
    );
  }
}
