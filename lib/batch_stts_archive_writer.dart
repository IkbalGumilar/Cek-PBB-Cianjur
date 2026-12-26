import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import 'app_storage.dart';
import 'currency_format.dart';
import 'download_helper.dart';
import 'nop_helper.dart';
import 'pbb_client.dart';
import 'tax_record.dart';

/// Pengelola pengarsipan berkas STTS (PDF) dan laporan rekapitulasi
/// `INFORMASI_BLOK_*.txt` untuk sesi Cek Massal PBB.
class BatchSttsArchiveWriter {
  static const List<String> _namaHariList = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  final bool enabled;
  final String tahun;
  final String? blokNumber;
  final String? scopeTitle;
  Directory? _directory;

  BatchSttsArchiveWriter({
    required this.enabled,
    required this.tahun,
    Directory? initialDirectory,
    this.blokNumber,
    this.scopeTitle,
  }) : _directory = initialDirectory;

  factory BatchSttsArchiveWriter.disabled({String? tahun}) =>
      BatchSttsArchiveWriter(
        enabled: false,
        tahun: tahun ?? '${DateTime.now().year}',
      );

  Directory? get directory => _directory;
  bool get canWriteInfoReport => enabled && _directory != null;

  static String safeFileName(String name) => name
      .replaceAll(RegExp(r'[\r\n\t\\/:*?"<>|]'), '-')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String _formatBlok(List<TaxRecord> records, String? blokNumber) {
    final blokStr =
        blokNumber ?? (records.isNotEmpty ? nopBlok(records.first.nop) : '000');
    final cleanBlok = blokStr.replaceAll(RegExp(r'[^0-9]'), '');
    return cleanBlok.isNotEmpty ? cleanBlok.padLeft(3, '0') : blokStr;
  }

  static String _pad2(int value) => value.toString().padLeft(2, '0');

  static String _formatDayDate(DateTime now) =>
      '${_namaHariList[now.weekday - 1]}, ${_pad2(now.day)}-${_pad2(now.month)}-${now.year}';

  static String _formatTime(DateTime now) =>
      '${_pad2(now.hour)}:${_pad2(now.minute)}:${_pad2(now.second)}';

  Future<Directory> _ensureDirExists(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Memastikan folder target penyimpanan STTS tersedia (via pemilih folder
  /// atau fallback ke direktori dokumen aplikasi).
  Future<Directory?> ensureDirectory(List<TaxRecord> records) async {
    if (!enabled || _directory != null) return _directory;

    final blokFormatted = _formatBlok(records, blokNumber);
    final folderLabel = scopeTitle != null && scopeTitle!.isNotEmpty
        ? safeFileName(scopeTitle!)
        : 'Blok $blokFormatted';
    final folderName = 'STTS $folderLabel - ${_formatDayDate(DateTime.now())}';

    try {
      final pickedPath = await FilePicker.getDirectoryPath(
        dialogTitle: 'Pilih Folder Penyimpanan Berkas STTS',
      );
      if (pickedPath != null && pickedPath.isNotEmpty) {
        _directory = await _ensureDirExists('$pickedPath/$folderName');
      }
    } catch (_) {}

    if (_directory == null) {
      try {
        final docsDir = await AppStorage.getDocumentsDirectory();
        _directory = await _ensureDirExists('${docsDir.path}/STTS/$folderName');
      } catch (_) {}
    }

    return _directory;
  }

  /// Mengunduh (jika belum tersedia) dan menyimpan berkas STTS PDF untuk satu NOP,
  /// lalu memperbarui berkas ringkasan blok bila direktori aktif.
  Future<void> downloadAndSaveForRecord({
    required PbbClient client,
    required TaxRecord record,
    required List<TaxRecord> allRecords,
    Uint8List? preloadedBytes,
  }) async {
    Uint8List? bytes = (preloadedBytes != null && preloadedBytes.isNotEmpty)
        ? preloadedBytes
        : null;
    if (bytes == null) {
      for (int attempt = 0; attempt < 3; attempt++) {
        try {
          bytes = await client.fetchSttsPdfIfIssued(
            nop: record.nop,
            tahun: tahun,
          );
          break;
        } catch (_) {
          if (attempt < 2) {
            await Future<void>.delayed(const Duration(milliseconds: 1000));
          }
        }
      }
    }

    if (bytes == null) {
      record.buktiBayarDownloaded = false;
      return;
    }

    try {
      final cleanNop = record.nop.replaceAll(RegExp(r'[^0-9]'), '');
      final nama = (record.namaWajibPajak ?? '').trim();
      final label = nama.isNotEmpty ? nama : cleanNop;
      final fileName = safeFileName(
        'STTS ($label) No. (${nopBlok(cleanNop)}) (${nopWilayah(cleanNop)}) ($tahun).pdf',
      );

      final dir = _directory;
      if (dir != null) {
        await File('${dir.path}/$fileName').writeAsBytes(bytes);
      } else {
        await DownloadHelper.saveBytes(
          bytes,
          fileName,
          subfolder: 'STTS',
          useSaveAs: false,
        );
      }
      record.buktiBayarDownloaded = true;
    } catch (_) {
      record.buktiBayarDownloaded = false;
    }

    await writeBlockInfoReport(allRecords, isFinal: false);
  }

  /// Menulis atau memperbarui laporan rekapitulasi teks (`INFORMASI_BLOK_*.txt`)
  /// di dalam folder arsip STTS.
  Future<void> writeBlockInfoReport(
    List<TaxRecord> records, {
    bool isFinal = false,
  }) async {
    final dir = _directory;
    if (!enabled || dir == null) return;

    try {
      final blokFormatted = _formatBlok(records, blokNumber);
      final isMultiBlok =
          records.map((r) => nopBlok(r.nop)).toSet().length > 1;
      final txtName = isMultiBlok && scopeTitle != null
          ? 'INFORMASI_${safeFileName(scopeTitle!).toUpperCase().replaceAll(' ', '_')}.txt'
          : 'INFORMASI_BLOK_$blokFormatted.txt';

      final sudahBayarList = records.where((r) => r.isPaid).toList();
      final belumBayarList = records
          .where((r) => !r.isPaid && r.isChecked)
          .toList();
      final gagalCount = records
          .where((r) => r.status.contains('Gagal'))
          .length;
      final downloadedCount = records
          .where((r) => r.buktiBayarDownloaded == true)
          .length;

      final totalNominalBayar = sudahBayarList.fold<int>(
        0,
        (sum, r) => sum + parseNominalRupiah(r.jumlahPbb),
      );
      final totalNominalBelum = belumBayarList.fold<int>(
        0,
        (sum, r) => sum + parseNominalRupiah(r.jumlahPbb),
      );

      final now = DateTime.now();
      const doubleLine =
          '================================================================================';
      const singleLine =
          '--------------------------------------------------------------------------------';
      final buf = StringBuffer()
        ..writeln(doubleLine)
        ..writeln('                    INFORMASI REKAPITULASI PENGECEKAN BLOK')
        ..writeln('                              KABUPATEN CIANJUR')
        ..writeln(doubleLine)
        ..writeln('Kecamatan         : $activeKecamatanName')
        ..writeln('Desa / Kelurahan  : $activeDesaName')
        ..writeln(
          'Nomor Blok        : ${isMultiBlok ? (scopeTitle ?? 'Seluruh Blok') : 'Blok $blokFormatted'}',
        )
        ..writeln('Tahun Pajak       : $tahun')
        ..writeln(
          'Waktu Pembuatan   : ${_formatDayDate(now)} ${_formatTime(now)}',
        )
        ..writeln(
          'Status Pengecekan : ${isFinal ? "Selesai" : "Sedang Berjalan / Sebagian"}',
        )
        ..writeln('Folder Berkas STTS: ${dir.path}')
        ..writeln(singleLine)
        ..writeln('RINGKASAN PEMERIKSAAN:')
        ..writeln(singleLine)
        ..writeln('Total Objek Pajak (NOP)  : ${records.length}')
        ..writeln('Sudah Bayar (Lunas)      : ${sudahBayarList.length}')
        ..writeln('Belum Bayar              : ${belumBayarList.length}')
        ..writeln('Gagal / Kendala Cek      : $gagalCount')
        ..writeln('Berkas STTS Terunduh     : $downloadedCount berkas PDF')
        ..writeln(
          'Total Nominal Terbayar   : Rp ${formatRibuan(totalNominalBayar)}',
        );

      if (totalNominalBelum > 0) {
        buf.writeln(
          'Total Nominal Belum Bayar: Rp ${formatRibuan(totalNominalBelum)}',
        );
      }

      buf
        ..writeln(singleLine)
        ..writeln('DAFTAR RINCIAN OBJEK PAJAK (NOP):')
        ..writeln(singleLine)
        ..writeln(
          'No. | NOP                  | Nama Wajib Pajak             | Status Bayar | Nominal PBB   | Tanggal Bayar | No. STAN         | File STTS',
        )
        ..writeln(
          '----+----------------------+------------------------------+--------------+---------------+---------------+------------------+------------------',
        );

      for (int i = 0; i < records.length; i++) {
        final r = records[i];
        final no = (i + 1).toString().padRight(3);
        final nop = r.nop.padRight(20);
        final nama = (r.namaWajibPajak ?? '-').trim();
        final namaTrunc =
            (nama.length > 28 ? '${nama.substring(0, 25)}...' : nama).padRight(
              28,
            );
        final status =
            (r.isPaid
                    ? 'Sudah Bayar'
                    : (r.isChecked ? r.status : 'Belum Dicek'))
                .padRight(12);
        final nominalVal = parseNominalRupiah(r.jumlahPbb);
        final nominal =
            (nominalVal > 0 ? 'Rp ${formatRibuan(nominalVal)}' : '-').padRight(
              13,
            );
        final tgl = (r.tanggalBayar ?? '-').padRight(13);
        final stan = (r.nomorStan ?? '-').padRight(16);
        final sttsStatus = r.buktiBayarDownloaded == true
            ? 'Terunduh'
            : (r.isPaid ? 'Gagal/Tidak Terbit' : '-');

        buf.writeln(
          '$no | $nop | $namaTrunc | $status | $nominal | $tgl | $stan | $sttsStatus',
        );
      }

      buf
        ..writeln(doubleLine)
        ..writeln('Catatan:')
        ..writeln(
          '- Berkas STTS (.pdf) hanya dapat diunduh untuk NOP yang telah berstatus Sudah Bayar.',
        )
        ..writeln(
          '- Berkas ini dihasilkan secara otomatis oleh Aplikasi Cek PBB Cianjur.',
        )
        ..writeln(doubleLine);

      await File('${dir.path}/$txtName').writeAsString(buf.toString());
    } catch (e) {
      debugPrint('Gagal menulis berkas informasi blok: $e');
    }
  }
}
