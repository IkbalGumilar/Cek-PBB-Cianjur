import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../document_preview_screen.dart';
import '../nop_helper.dart';
import '../pbb_client.dart';
import '../qris_result.dart';
import '../qris_view_screen.dart';
import '../tagihan_result.dart';
import '../ui/app_design_system.dart';
import '../user_friendly_error.dart';
import '../va_result.dart';
import '../va_view_screen.dart';

/// Menampilkan dialog indikator proses non-dismissible selama [task] berjalan,
/// lalu menampilkan dialog kesalahan seragam jika terjadi kegagalan.
Future<T?> runWithBlockingProgress<T>(
  BuildContext context, {
  required Future<T> Function() task,
  String fallbackError = 'Terjadi kesalahan. Silakan coba lagi.',
  String? Function(Object error)? customErrorMapper,
}) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );
  try {
    final result = await task();
    if (!context.mounted) return null;
    Navigator.pop(context);
    return result;
  } catch (e) {
    if (!context.mounted) return null;
    Navigator.pop(context);
    final message =
        customErrorMapper?.call(e) ??
        friendlyErrorMessage(e, fallback: fallbackError);
    await _showFailureDialog(context, message);
    return null;
  }
}

Future<void> _showFailureDialog(BuildContext context, String message) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Gagal'),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

/// Kontrak polimorfik saluran pembayaran PBB (QRIS, Virtual Account, dsb.).
abstract interface class PbbPaymentChannel {
  String get buttonLabel;
  String get confirmationTitle;
  String get confirmationTerms;
  String get fallbackErrorMessage;

  bool isAvailableFor(TagihanYearRow row);
  String? unavailableMessageFor(TagihanYearRow row);
  String? mapKnownError(Object error);

  Future<Widget> createPaymentScreen({
    required PbbClient client,
    required String nop,
    required TagihanYearRow row,
  });
}

/// Implementasi saluran pembayaran QRIS PBB Kabupaten Cianjur.
class QrisPaymentChannel implements PbbPaymentChannel {
  const QrisPaymentChannel();

  @override
  String get buttonLabel => 'Bayar QRIS';

  @override
  String get confirmationTitle => 'PEMBAYARAN QRIS PBB KABUPATEN CIANJUR';

  @override
  String get confirmationTerms =>
      '1. Pembayaran QRIS berlaku selama 1 jam\n'
      '2. Pembayaran dapat dilakukan melalui penyedia pembayaran QRIS\n'
      '3. Jika Setuju, dalam 1 jam kedepan pembayaran hanya dapat dilakukan melalui QRIS\n'
      '4. QRIS tersebut hanya berlaku untuk 1 x pembayaran';

  @override
  String get fallbackErrorMessage =>
      'Gagal membuat kode QRIS. Silakan coba lagi.';

  @override
  bool isAvailableFor(TagihanYearRow row) => true;

  @override
  String? unavailableMessageFor(TagihanYearRow row) => null;

  @override
  String? mapKnownError(Object error) =>
      error is QrisGenerationError ? error.message : null;

  @override
  Future<Widget> createPaymentScreen({
    required PbbClient client,
    required String nop,
    required TagihanYearRow row,
  }) async {
    final qris = await client.generateQrisPbb(nop: nop, tahun: row.tahun);
    return QrisViewScreen(result: qris, nop: nop, tahun: row.tahun);
  }
}

/// Implementasi saluran pembayaran Virtual Account Bank BJB.
class VaPaymentChannel implements PbbPaymentChannel {
  const VaPaymentChannel();

  @override
  String get buttonLabel => 'Bayar VA';

  @override
  String get confirmationTitle => 'PEMBAYARAN VIRTUAL ACCOUNT BANK BJB';

  @override
  String get confirmationTerms =>
      '1. Pembayaran VA berlaku selama 1 jam\n'
      '2. Pembayaran dapat dilakukan melalui penyedia pembayaran VA\n'
      '3. Jika Setuju, dalam 1 jam kedepan pembayaran hanya dapat dilakukan melalui VA\n'
      '4. VA tersebut hanya berlaku untuk 1 x pembayaran';

  @override
  String get fallbackErrorMessage =>
      'Gagal membuat Virtual Account. Silakan coba lagi.';

  @override
  bool isAvailableFor(TagihanYearRow row) => row.paymentCodeVa != null;

  @override
  String? unavailableMessageFor(TagihanYearRow row) =>
      'Pembayaran VA tidak tersedia untuk tahun ${row.tahun}.';

  @override
  String? mapKnownError(Object error) =>
      error is VaGenerationError ? error.message : null;

  @override
  Future<Widget> createPaymentScreen({
    required PbbClient client,
    required String nop,
    required TagihanYearRow row,
  }) async {
    final paymentCode = row.paymentCodeVa!;
    final va = await client.generateVaPbb(
      nop: nop,
      tahun: row.tahun,
      paymentCode: paymentCode,
    );
    return VaViewScreen(
      result: va,
      nop: nop,
      tahun: row.tahun,
      paymentCode: paymentCode,
    );
  }
}

class StatusBayarResultCard extends StatelessWidget {
  final PbbResult result;
  final String nop;
  final String tahun;
  final PbbClient client;

  const StatusBayarResultCard({
    super.key,
    required this.result,
    required this.nop,
    required this.tahun,
    required this.client,
  });

  bool get _isPaid => result.status.startsWith('Sudah Bayar');

  Future<void> _previewBuktiBayar(
    BuildContext context, {
    bool directPrint = false,
  }) async {
    final bytes = await runWithBlockingProgress<Uint8List>(
      context,
      task: () => client.fetchBuktiBayarPdf(nop: nop, tahun: tahun),
      fallbackError: 'Gagal memuat dokumen bukti bayar. Silakan coba lagi.',
    );
    if (bytes == null || !context.mounted) return;

    final fileName =
        'Bukti Bayar (${result.namaWajibPajak ?? nop}) No. (${nopBlok(nop)}) (${nopWilayah(nop)}) ($tahun).pdf';
    if (directPrint) {
      await DocumentPreviewScreen.printOrPreview(
        context,
        pdfBytes: bytes,
        fileName: fileName,
      );
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              DocumentPreviewScreen(pdfBytes: bytes, fileName: fileName),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _isPaid
        ? AppSemanticColors.successContainer(context)
        : AppSemanticColors.warningContainer(context);
    final fgColor = _isPaid
        ? AppSemanticColors.onSuccessContainer(context)
        : AppSemanticColors.onWarningContainer(context);
    final borderColor = _isPaid
        ? AppSemanticColors.successBorder(context)
        : AppSemanticColors.warningBorder(context);

    return Card(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              _isPaid
                  ? Icons.check_circle_rounded
                  : Icons.pending_actions_rounded,
              color: fgColor,
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                result.status,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: fgColor,
                ),
              ),
            ),
            if (_isPaid) ...[
              IconButton(
                onPressed: () => _previewBuktiBayar(context, directPrint: true),
                icon: Icon(Icons.print_outlined, color: fgColor),
                tooltip: 'Cetak Bukti Bayar',
              ),
              IconButton(
                onPressed: () => _previewBuktiBayar(context),
                icon: Icon(Icons.visibility, color: fgColor),
                tooltip: 'Detail',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class TagihanResultCard extends StatelessWidget {
  static const PbbPaymentChannel _qrisChannel = QrisPaymentChannel();
  static const PbbPaymentChannel _vaChannel = VaPaymentChannel();

  final TagihanResult result;
  final String nop;
  final PbbClient client;
  final void Function(String blok, String wilayah, String tahun)?
  onOpenStatusBayar;

  const TagihanResultCard({
    super.key,
    required this.result,
    required this.nop,
    required this.client,
    this.onOpenStatusBayar,
  });

  Future<void> _payWithChannel(
    BuildContext context, {
    required PbbPaymentChannel channel,
    required TagihanYearRow row,
  }) async {
    if (!channel.isAvailableFor(row)) {
      final unavailable = channel.unavailableMessageFor(row);
      if (unavailable != null) {
        await _showFailureDialog(context, unavailable);
      }
      return;
    }

    final agreed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(channel.confirmationTitle, textAlign: TextAlign.center),
        content: Text(channel.confirmationTerms),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Setuju'),
          ),
        ],
      ),
    );
    if (agreed != true || !context.mounted) return;

    final screen = await runWithBlockingProgress<Widget>(
      context,
      task: () => channel.createPaymentScreen(
        client: client,
        nop: nop,
        row: row,
      ),
      fallbackError: channel.fallbackErrorMessage,
      customErrorMapper: channel.mapKnownError,
    );
    if (screen == null || !context.mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  Future<void> _previewTagihan(BuildContext context) async {
    final bytes = await runWithBlockingProgress<Uint8List>(
      context,
      task: () => client.fetchTagihanPdf(nop: nop),
      fallbackError: 'Gagal memuat dokumen tagihan. Silakan coba lagi.',
    );
    if (bytes == null || !context.mounted) return;

    final fileName =
        'Tagihan PBB (${result.namaWajibPajak}) No. (${nopBlok(nop)}) (${nopWilayah(nop)}).pdf';
    await DocumentPreviewScreen.printOrPreview(
      context,
      pdfBytes: bytes,
      fileName: fileName,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (result.serverMessage != null) {
      final fgColor = AppSemanticColors.onWarningContainer(context);
      return Card(
        color: AppSemanticColors.warningContainer(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppSemanticColors.warningBorder(context)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: fgColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      result.serverMessage!,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: fgColor,
                      ),
                    ),
                  ),
                ],
              ),
              if (result.inactiveUntilYear != null && onOpenStatusBayar != null)
                TextButton(
                  onPressed: () => onOpenStatusBayar!(
                    nopBlok(nop),
                    nopWilayah(nop),
                    result.inactiveUntilYear!,
                  ),
                  child: Text(
                    'Cek status bayar tahun ${result.inactiveUntilYear}',
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (result.notFound) {
      final fgColor = AppSemanticColors.onSuccessContainer(context);
      return Card(
        color: AppSemanticColors.successContainer(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppSemanticColors.successBorder(context)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.check_circle_rounded, color: fgColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Data Tidak Ditemukan (tidak ada tunggakan tercatat)',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: fgColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (result.namaWajibPajak.isNotEmpty)
                  Expanded(
                    child: Text(
                      result.namaWajibPajak,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: () => _previewTagihan(context),
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('Cetak PDF'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            AppHorizontalTableScroll(
              child: DataTable(
                // VA hanya lewat aplikasi bank di HP (butuh channel native
                // Android) — di Windows/Linux pembayaran cuma lewat QRIS.
                columns: [
                  const DataColumn(label: Text('Tahun')),
                  const DataColumn(label: Text('PBB')),
                  const DataColumn(label: Text('Denda')),
                  const DataColumn(label: Text('Kurang Bayar')),
                  const DataColumn(label: Text('Status')),
                  const DataColumn(label: Text('QRIS')),
                  if (Platform.isAndroid) const DataColumn(label: Text('VA')),
                ],
                rows: result.rows
                    .map(
                      (r) => DataRow(
                        cells: [
                          DataCell(
                            Text(
                              r.tahun,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          DataCell(Text(formatRupiah(r.pbb))),
                          DataCell(Text(formatRupiah(r.denda))),
                          DataCell(
                            Text(
                              formatRupiah(r.kurangBayar),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          DataCell(
                            r.statusBayar.isEmpty
                                ? const Text('-')
                                : AppStatusBadge(
                                    label: r.statusBayar,
                                    tone:
                                        r.statusBayar.toLowerCase().contains(
                                          'sudah',
                                        )
                                        ? AppBadgeTone.success
                                        : AppBadgeTone.warning,
                                    compact: true,
                                  ),
                          ),
                          DataCell(
                            FilledButton(
                              onPressed: () => _payWithChannel(
                                context,
                                channel: _qrisChannel,
                                row: r,
                              ),
                              child: Text(_qrisChannel.buttonLabel),
                            ),
                          ),
                          if (Platform.isAndroid)
                            DataCell(
                              !_vaChannel.isAvailableFor(r)
                                  ? const Text('-')
                                  : FilledButton(
                                      onPressed: () => _payWithChannel(
                                        context,
                                        channel: _vaChannel,
                                        row: r,
                                      ),
                                      child: Text(_vaChannel.buttonLabel),
                                    ),
                            ),
                        ],
                      ),
                    )
                    .toList(),
              ),
            ),
            const Divider(),
            Text(
              'Total Kurang Bayar: ${result.totalKurangBayar.isEmpty ? '-' : formatRupiah(result.totalKurangBayar)}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}
