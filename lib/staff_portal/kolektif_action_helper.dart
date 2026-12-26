import 'package:material_ui/material_ui.dart';

import '../user_friendly_error.dart';
import 'staff_portal_models.dart';

/// Helper UI bersama untuk alur konfirmasi, eksekusi mutasi server, dan dialog
/// umpan balik pada modul Pembayaran Kolektif & Kelola Anggota.
class KolektifActionHelper {
  const KolektifActionHelper._();

  static void showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Menampilkan dialog informasi satu tombol ("Tutup").
  static Future<void> showInfoDialog(
    BuildContext context, {
    required String title,
    required String message,
  }) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  /// Menampilkan dialog konfirmasi dua tombol ("Batal" / [actionLabel]).
  /// Mendukung baik teks tunggal [message] maupun ringkasan berstruktur
  /// ([warning] + pasangan kunci-nilai [details]).
  static Future<bool?> showConfirmDialog(
    BuildContext context, {
    required String title,
    String? message,
    String? warning,
    Map<String, String>? details,
    required String actionLabel,
    Color? actionColor,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: warning != null || (details != null && details.isNotEmpty)
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (warning != null)
                      Text(
                        warning,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    if (warning != null &&
                        details != null &&
                        details.isNotEmpty)
                      const SizedBox(height: 16),
                    if (details != null)
                      for (final entry in details.entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 116,
                                child: Text(
                                  entry.key,
                                  style: const TextStyle(color: Colors.grey),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  entry.value.isEmpty ? '-' : entry.value,
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                )
              : Text(message ?? ''),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: actionColor == null
                ? null
                : FilledButton.styleFrom(backgroundColor: actionColor),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }

  /// Menjalankan pola konfirmasi -> eksekusi mutasi -> penanganan error
  /// jaringan tak pasti -> umpan balik sukses/gagal.
  ///
  /// Mengembalikan `null` apabila pengguna membatalkan konfirmasi.
  static Future<KolektifActionResult?> confirmAndExecute(
    BuildContext context, {
    required String confirmTitle,
    String? confirmMessage,
    String? confirmWarning,
    Map<String, String>? confirmDetails,
    required String actionLabel,
    Color? actionColor,
    required Future<KolektifActionResult> Function() action,
    required String failureTitle,
    String fallbackFailureMessage = 'Server menolak tanpa keterangan.',
    String networkUncertainMessage =
        'Koneksi terputus saat menunggu jawaban sistem, jadi hasilnya belum pasti. '
        'Periksa dulu daftar di bawah sebelum mencoba lagi.',
    bool markUnrecognizedOnError = false,
    String? Function(KolektifActionResult result)? successSnackMessage,
    ValueChanged<bool>? onBusyChanged,
    VoidCallback? onSuccess,
  }) async {
    final confirmed = await showConfirmDialog(
      context,
      title: confirmTitle,
      message: confirmMessage,
      warning: confirmWarning,
      details: confirmDetails,
      actionLabel: actionLabel,
      actionColor: actionColor,
    );
    if (confirmed != true || !context.mounted) return null;

    onBusyChanged?.call(true);
    KolektifActionResult hasil;
    try {
      hasil = await action();
    } catch (e) {
      // Request sudah telanjur dikirim — tidak boleh dilaporkan sebagai
      // "gagal" mutlak karena server bisa saja sudah memprosesnya.
      hasil = KolektifActionResult(
        success: false,
        message: '$networkUncertainMessage\n\n${friendlyErrorMessage(e)}',
        responsDikenali: !markUnrecognizedOnError,
      );
    } finally {
      if (context.mounted) onBusyChanged?.call(false);
    }

    if (!context.mounted) return hasil;
    if (hasil.success) {
      onSuccess?.call();
      final snackText = successSnackMessage?.call(hasil);
      if (snackText != null && snackText.isNotEmpty) {
        showSnack(context, snackText);
      }
    } else {
      showInfoDialog(
        context,
        title: failureTitle,
        message: hasil.message ?? fallbackFailureMessage,
      );
    }
    return hasil;
  }
}
