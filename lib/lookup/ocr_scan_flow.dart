import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Hasil eksekusi alur pilih sumber gambar dan pemindaian OCR.
class OcrScanOutcome<T> {
  final bool cancelled;
  final T? data;

  const OcrScanOutcome._({required this.cancelled, this.data});

  const OcrScanOutcome.cancelled() : this._(cancelled: true);

  const OcrScanOutcome.completed(T? data) : this._(cancelled: false, data: data);
}

/// Alur generik pemindaian dokumen/foto OCR yang menyatukan dialog sumber gambar
/// (`Kamera` / `Galeri`) dan dialog pemilih kandidat berbasis `RadioGroup<T>`
/// bagi seluruh layanan (NOP, Plat Kendaraan, NIK, dan Impor Massal).
class OcrScanFlow {
  OcrScanFlow._();

  /// Menampilkan dialog pilihan sumber foto (Kamera atau Galeri).
  static Future<ImageSource?> pickImageSource(
    BuildContext context, {
    required String title,
  }) {
    return showDialog<ImageSource>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, ImageSource.camera),
            child: const ListTile(
              leading: Icon(Icons.camera_alt_outlined),
              title: Text('Kamera'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, ImageSource.gallery),
            child: const ListTile(
              leading: Icon(Icons.photo_library_outlined),
              title: Text('Galeri'),
            ),
          ),
        ],
      ),
    );
  }

  /// Menampilkan dialog pemilih kandidat generik berbasis `RadioGroup<T>`.
  ///
  /// Jika hanya ada 1 kandidat, langsung mengembalikan kandidat tersebut tanpa dialog.
  static Future<T?> pickCandidate<T>(
    BuildContext context, {
    required List<T> candidates,
    required String title,
    required String message,
    required String Function(T item, int index) labelBuilder,
    String confirmLabel = 'Lanjutkan',
    TextStyle? itemTextStyle,
  }) async {
    if (candidates.isEmpty) return null;
    if (candidates.length == 1) return candidates.first;

    return showDialog<T>(
      context: context,
      builder: (dialogContext) {
        T? selected;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(title),
            content: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message),
                  const SizedBox(height: 12),
                  Container(
                    height: 220,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Theme.of(context).dividerColor,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: RadioGroup<T>(
                      groupValue: selected,
                      onChanged: (value) =>
                          setDialogState(() => selected = value),
                      child: ListView.builder(
                        itemCount: candidates.length,
                        itemBuilder: (context, index) {
                          final item = candidates[index];
                          return RadioListTile<T>(
                            value: item,
                            title: Text(
                              labelBuilder(item, index),
                              style: itemTextStyle,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: selected == null
                    ? null
                    : () => Navigator.pop(dialogContext, selected),
                child: Text(confirmLabel),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Strategi generik: memilih sumber gambar lalu menjalankan [scan] secara aman
  /// dengan hook `onStart` dan `onFinish` yang selalu dijalankan dalam `finally`.
  static Future<OcrScanOutcome<T>> pickAndScan<T>({
    required BuildContext context,
    required String sourceDialogTitle,
    required Future<T?> Function(ImageSource source) scan,
    VoidCallback? onStart,
    VoidCallback? onFinish,
  }) async {
    final source = await pickImageSource(context, title: sourceDialogTitle);
    if (source == null || !context.mounted) {
      return OcrScanOutcome<T>.cancelled();
    }

    onStart?.call();
    try {
      final result = await scan(source);
      return OcrScanOutcome<T>.completed(result);
    } finally {
      onFinish?.call();
    }
  }
}
