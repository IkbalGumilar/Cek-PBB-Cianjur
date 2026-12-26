import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:flutter/widgets.dart';

import '../base_table_exporter.dart';
import '../dhkp/dhkp_archive_reader.dart';

/// Representasi tabel lembar kerja tunggal dalam memori.
class SpreadsheetTable extends SimpleExportableTable {
  final String sheetName;
  final Map<String, dynamic>? manifest;

  const SpreadsheetTable({
    required this.sheetName,
    required super.headers,
    required super.rows,
    this.manifest,
  });

  int get rowCount => rows.length;
  int get columnCount => headers.length;
}

/// Kelas dasar parser spreadsheet berbasis Template Method.
///
/// [parseFile] menangani validasi batas ukuran berkas, pembacaan byte, dan
/// eksekusi di background isolate; subclass hanya mengimplementasikan
/// [decodeBytes] serta memanfaatkan [buildNormalizedTable].
abstract class BaseSpreadsheetParser {
  static const int maxSafeSizeBytes = 100 * 1024 * 1024;

  static bool get canUseIsolate {
    try {
      return !WidgetsBinding.instance.runtimeType.toString().contains('Test');
    } catch (_) {
      return true;
    }
  }

  /// Menentukan apakah [decodeBytes] dijalankan di isolate terpisah.
  @protected
  bool get useIsolateForDecode => true;

  void validateFileSize(int bytes) {
    if (bytes > maxSafeSizeBytes) {
      throw const FormatException(
        'Ukuran berkas melebihi batas aman (maksimal 100 MB).',
      );
    }
  }

  /// Template Method: validasi ukuran, baca byte, lalu delegasikan dekoding ke [decodeBytes].
  Future<List<SpreadsheetTable>> parseFile(
    File file, {
    String? password,
  }) async {
    validateFileSize(await file.length());
    final bytes = await file.readAsBytes();
    if (useIsolateForDecode && canUseIsolate) {
      return Isolate.run(() => decodeBytes(bytes, password: password));
    }
    return decodeBytes(bytes, password: password);
  }

  /// Hook Template Method yang diimplementasikan subclass untuk mendekode byte mentah.
  @protected
  FutureOr<List<SpreadsheetTable>> decodeBytes(
    Uint8List bytes, {
    String? password,
  });

  /// Helper bersama untuk menormalkan baris mentah menjadi [SpreadsheetTable]:
  /// mengisi header kosong dengan `Kolom N` dan menyamakan lebar tiap baris.
  @protected
  SpreadsheetTable buildNormalizedTable(
    String sheetName,
    List<List<String>> rawRows, {
    Map<String, dynamic>? manifest,
  }) {
    final headers = List<String>.generate(rawRows.first.length, (i) {
      final header = rawRows.first[i];
      return header.trim().isEmpty ? 'Kolom ${i + 1}' : header;
    });

    final rows = <List<String>>[
      for (var rowIndex = 1; rowIndex < rawRows.length; rowIndex++)
        List<String>.generate(
          headers.length,
          (col) =>
              col < rawRows[rowIndex].length ? rawRows[rowIndex][col] : '',
        ),
    ];

    return SpreadsheetTable(
      sheetName: sheetName,
      headers: headers,
      rows: rows,
      manifest: manifest,
    );
  }
}

class ExcelSpreadsheetParser extends BaseSpreadsheetParser {
  @override
  List<SpreadsheetTable> decodeBytes(Uint8List bytes, {String? password}) {
    final Excel excel;
    try {
      excel = Excel.decodeBytes(bytes);
    } catch (_) {
      throw const FormatException(
        'Gagal membaca berkas Excel: Format berkas tidak valid atau rusak.',
      );
    }

    if (excel.tables.isEmpty) {
      throw const FormatException(
        'Berkas Excel tidak memiliki lembar kerja (sheet).',
      );
    }

    final tables = <SpreadsheetTable>[];
    for (final entry in excel.tables.entries) {
      if (entry.value.rows.isEmpty) continue;
      final rawSheetRows = <List<String>>[];
      for (final row in entry.value.rows) {
        final cells = row.map((c) => _formatCellValue(c?.value)).toList();
        if (cells.any((c) => c.trim().isNotEmpty)) {
          rawSheetRows.add(cells);
        }
      }
      if (rawSheetRows.isNotEmpty) {
        tables.add(buildNormalizedTable(entry.key, rawSheetRows));
      }
    }

    if (tables.isEmpty) {
      return const [
        SpreadsheetTable(
          sheetName: 'Sheet Kosong',
          headers: ['Informasi'],
          rows: [
            ['Tidak ada baris data pada berkas ini.'],
          ],
        ),
      ];
    }
    return tables;
  }

  static String _pad2(int n) => n.toString().padLeft(2, '0');
  static String _fmtDate(int y, int m, int d) =>
      '${y.toString().padLeft(4, '0')}-${_pad2(m)}-${_pad2(d)}';

  static String _formatCellValue(CellValue? cell) => switch (cell) {
    null => '',
    TextCellValue(:final value) => value.toString(),
    IntCellValue(:final value) => value.toString(),
    DoubleCellValue(:final value) =>
      value % 1 == 0 ? value.toInt().toString() : value.toString(),
    BoolCellValue(:final value) => value ? 'YA' : 'TIDAK',
    DateCellValue(:final year, :final month, :final day) =>
      _fmtDate(year, month, day),
    DateTimeCellValue(
      :final year,
      :final month,
      :final day,
      :final hour,
      :final minute,
    ) =>
      '${_fmtDate(year, month, day)} ${_pad2(hour)}:${_pad2(minute)}',
    TimeCellValue(:final hour, :final minute) =>
      '${_pad2(hour)}:${_pad2(minute)}',
    _ => cell.toString(),
  };
}

class CsvSpreadsheetParser extends BaseSpreadsheetParser {
  @override
  List<SpreadsheetTable> decodeBytes(Uint8List bytes, {String? password}) {
    String content;
    try {
      content = utf8.decode(bytes);
    } catch (_) {
      content = latin1.decode(bytes);
    }
    if (content.trim().isEmpty) {
      throw const FormatException('Berkas CSV kosong.');
    }

    final firstLine = content.split('\n').first;
    final delimiter =
        ';'.allMatches(firstLine).length > ','.allMatches(firstLine).length
        ? ';'
        : ',';
    final rawRows = Csv(fieldDelimiter: delimiter).decode(content);
    if (rawRows.isEmpty) {
      throw const FormatException(
        'Tidak ada data yang dapat dibaca dari berkas CSV.',
      );
    }

    final normalizedRawRows = <List<String>>[
      rawRows.first.map((v) => v.toString().trim()).toList(),
      for (final row in rawRows.skip(1))
        if (!(row.isEmpty ||
            (row.length == 1 && row.first.toString().trim().isEmpty)))
          row.map((c) => c?.toString().trim() ?? '').toList(),
    ];
    return [buildNormalizedTable('Data CSV', normalizedRawRows)];
  }
}

class DkhpSpreadsheetParser extends BaseSpreadsheetParser {
  // Dekripsi DHKP mengakses BackupPasswordStore di main isolate lalu menjalankan
  // PBKDF2 di isolate internal melalui DhkpCrypto.
  @override
  bool get useIsolateForDecode => false;

  @override
  Future<List<SpreadsheetTable>> decodeBytes(
    Uint8List bytes, {
    String? password,
  }) async {
    final preview = (await DhkpArchiveReader.instance.readArchiveBytes(
      bytes,
      password: password,
    )).toPreviewResult();

    return [
      SpreadsheetTable(
        sheetName: 'Pratinjau DHKP',
        headers: preview.headers,
        rows: preview.rows,
        manifest: preview.manifest,
      ),
    ];
  }
}

class SpreadsheetParserFactory {
  static BaseSpreadsheetParser parserForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.xlsx') || lower.endsWith('.xls')) {
      return ExcelSpreadsheetParser();
    }
    if (lower.endsWith('.csv')) return CsvSpreadsheetParser();
    if (lower.endsWith('.dkhp') ||
        lower.endsWith('.dhkp') ||
        lower.endsWith('.dat')) {
      return DkhpSpreadsheetParser();
    }
    return ExcelSpreadsheetParser();
  }
}
