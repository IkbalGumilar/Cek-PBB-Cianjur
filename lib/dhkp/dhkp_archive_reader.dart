import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:csv/csv.dart';

import '../backup_password_store.dart';
import '../blok_record.dart';
import 'blok_csv_codec.dart';
import 'dhkp_crypto.dart';

/// Hasil pemindaian isi arsip `.dkhp` / `.dhkp` / `.dat` / `.zip` yang sudah terdekripsi.
class DhkpArchiveContents {
  final Map<String, dynamic>? manifest;
  final ArchiveFile? csvFile;
  final ArchiveFile? mapPinsJsonFile;
  final ArchiveFile? mapPinsKmlFile;
  final List<ArchiveFile> photoFiles;
  final bool isEncrypted;

  const DhkpArchiveContents({
    this.manifest,
    this.csvFile,
    this.mapPinsJsonFile,
    this.mapPinsKmlFile,
    this.photoFiles = const [],
    this.isEncrypted = false,
  });

  bool isDatReport(String filePath) =>
      filePath.toLowerCase().endsWith('.dat') ||
      manifest?['format'] == 'laporan_dat_v1';

  bool get isDeltaArchive => manifest?['isDeltaOnly'] == true;

  /// Resolusi tahun fallback dari `manifest.json` (`tahun_pajak` -> `tahun` -> [defaultYear]).
  String resolveFallbackYear({String? defaultYear}) {
    final tahunPajak = manifest?['tahun_pajak']?.toString().trim() ?? '';
    if (tahunPajak.isNotEmpty) return tahunPajak;
    final tahun = manifest?['tahun']?.toString().trim() ?? '';
    if (tahun.isNotEmpty) return tahun;
    return defaultYear ?? '${DateTime.now().year}';
  }

  /// Mendekode berkas CSV di dalam arsip menjadi daftar [BlokRecord].
  List<BlokRecord> decodeCsvRecords({required String fallbackYear}) {
    final file = csvFile;
    if (file == null) return <BlokRecord>[];
    final content = utf8.decode(file.content as List<int>);
    return BlokCsvCodec.decodeArchiveCsv(content, fallbackYear: fallbackYear);
  }

  /// Membangun hasil pratinjau aman (headers, rows, manifest) tanpa menyentuh database lokal.
  DhkpPreviewResult toPreviewResult() {
    var headers = <String>[];
    var rows = <List<String>>[];

    final file = csvFile;
    if (file != null) {
      try {
        final content = utf8.decode(file.content as List<int>);
        final rawRows = Csv().decode(content);
        if (rawRows.isNotEmpty) {
          headers = rawRows.first.map((e) => e.toString().trim()).toList();
          rows = rawRows
              .skip(1)
              .map((r) => r.map((c) => c.toString().trim()).toList())
              .toList();
        }
      } catch (_) {}
    }

    // Jika tidak ada berkas CSV tapi terdapat rincian perubahan pada manifest
    final rawChanges = manifest?['changes'];
    if (rows.isEmpty && rawChanges is List) {
      headers = [
        'No',
        'Blok',
        'Nomor',
        'NOP',
        'Tahun',
        'Status Bayar',
        'Tanggal Bayar',
      ];
      for (var i = 0; i < rawChanges.length; i++) {
        final change = rawChanges[i];
        if (change is Map) {
          rows.add([
            '${i + 1}',
            (change['blok'] ?? '').toString(),
            (change['nomor'] ?? '').toString(),
            (change['nop'] ?? '').toString(),
            (change['tahunBayar'] ?? '').toString(),
            (change['statusBayar'] ?? '').toString(),
            (change['tanggalBayar'] ?? '').toString(),
          ]);
        }
      }
    }

    if (headers.isEmpty) {
      headers = ['Data'];
    }

    return DhkpPreviewResult(
      manifest: manifest,
      headers: headers,
      rows: rows,
      isEncrypted: isEncrypted,
    );
  }
}

class _DecryptedZipCacheEntry {
  final String path;
  final int length;
  final int mtimeMs;
  final String normalizedPassword;
  final Uint8List zipBytes;
  final bool isEncrypted;

  const _DecryptedZipCacheEntry({
    required this.path,
    required this.length,
    required this.mtimeMs,
    required this.normalizedPassword,
    required this.zipBytes,
    required this.isEncrypted,
  });

  bool matches({
    required String path,
    required int length,
    required int mtimeMs,
    required String normalizedPassword,
  }) =>
      this.path == path &&
      this.length == length &&
      this.mtimeMs == mtimeMs &&
      this.normalizedPassword == normalizedPassword;
}

/// Pembaca dan pemindai arsip `.dkhp` / `.dhkp` / `.dat` terenkapsulasi.
///
/// Mengelola dekripsi `DKH2` (termasuk pencarian kunci pemulihan otomatis),
/// cache ZIP terdekripsi jangka pendek antara `inspectInstallPlan` -> `unpackDkhp`,
/// serta pemindaian entri arsip menjadi [DhkpArchiveContents].
class DhkpArchiveReader {
  static const _defaultDecryptError =
      'Kata sandi salah atau berkas tidak dapat dibuka di perangkat ini.';

  static final DhkpArchiveReader instance = DhkpArchiveReader();

  _DecryptedZipCacheEntry? _cache;

  void clearCache() {
    _cache = null;
  }

  /// Membaca `manifest.json` dari berkas paket secara aman (mengembalikan `null` jika gagal).
  Future<Map<String, dynamic>?> readManifest(
    String filePath, {
    String? password,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) return null;
    try {
      final rawBytes = await file.readAsBytes();
      final contents = await readArchiveBytes(
        rawBytes,
        password: password,
        errorMsgOnNull: '',
      );
      return contents.manifest;
    } catch (_) {
      return null;
    }
  }

  /// Membaca, mendekripsi, dan memindai isi arsip dari [filePath].
  ///
  /// Bila [useCache] bernilai `true`, hasil dekripsi dicache berdasarkan path,
  /// ukuran, mtime, dan kata sandi agar tidak mengulang PBKDF2 saat
  /// `inspectInstallPlan` langsung disusul `unpackDkhp`.
  Future<DhkpArchiveContents> readArchive(
    String filePath, {
    String? password,
    bool useCache = false,
    bool clearCacheAfterRead = false,
    String missingFileMessage = 'Berkas tidak ditemukan',
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileSystemException(missingFileMessage, filePath);
    }

    if (!useCache) {
      final rawBytes = await file.readAsBytes();
      return readArchiveBytes(rawBytes, password: password);
    }

    final entry = await _readAndDecryptZipCached(file, password: password);
    if (clearCacheAfterRead) {
      _cache = null;
    }
    return _decodeAndScanZip(entry.zipBytes, isEncrypted: entry.isEncrypted);
  }

  /// Mendekripsi dan memindai isi arsip dari byte mentah di memori.
  Future<DhkpArchiveContents> readArchiveBytes(
    Uint8List rawBytes, {
    String? password,
    String errorMsgOnNull = _defaultDecryptError,
  }) async {
    final isEncrypted = DhkpCrypto.isEncrypted(rawBytes);
    final zipBytes = await _resolveArchiveZipBytes(
      rawBytes,
      password: password,
      errorMsgOnNull: errorMsgOnNull,
    );
    return _decodeAndScanZip(zipBytes, isEncrypted: isEncrypted);
  }

  Future<_DecryptedZipCacheEntry> _readAndDecryptZipCached(
    File file, {
    String? password,
  }) async {
    final stat = await file.stat();
    final len = stat.size;
    final mtime = stat.modified.millisecondsSinceEpoch;
    final normPass = password?.trim() ?? '';

    final cached = _cache;
    if (cached != null &&
        cached.matches(
          path: file.path,
          length: len,
          mtimeMs: mtime,
          normalizedPassword: normPass,
        )) {
      return cached;
    }

    final rawBytes = await file.readAsBytes();
    final isEncrypted = DhkpCrypto.isEncrypted(rawBytes);
    final zipBytes = await _resolveArchiveZipBytes(
      rawBytes,
      password: password,
      errorMsgOnNull: _defaultDecryptError,
    );

    final next = _DecryptedZipCacheEntry(
      path: file.path,
      length: len,
      mtimeMs: mtime,
      normalizedPassword: normPass,
      zipBytes: zipBytes,
      isEncrypted: isEncrypted,
    );
    _cache = next;
    return next;
  }

  Future<Uint8List> _resolveArchiveZipBytes(
    Uint8List rawBytes, {
    String? password,
    required String errorMsgOnNull,
  }) async {
    if (DhkpCrypto.isLegacyFormat(rawBytes)) {
      throw const UnsupportedLegacyBackupException();
    }

    if (DhkpCrypto.isDkh2Format(rawBytes)) {
      final explicitPass = password?.trim();
      if (explicitPass != null && explicitPass.isNotEmpty) {
        final decrypted = await DhkpCrypto.decryptBytes(
          rawBytes,
          password: explicitPass,
        );
        if (decrypted == null) {
          throw FormatException(errorMsgOnNull);
        }
        return decrypted;
      }

      final candidates = await BackupPasswordStore.instance
          .readCandidateSecrets();
      for (final secret in candidates) {
        try {
          final decrypted = await DhkpCrypto.decryptBytes(
            rawBytes,
            password: secret,
          );
          if (decrypted != null) return decrypted;
        } on DkhpPasswordException {
          continue;
        }
      }

      throw const DkhpPasswordException(
        'Kata sandi atau kunci pemulihan diperlukan untuk membuka backup ini.',
      );
    }

    return rawBytes;
  }

  static DhkpArchiveContents _decodeAndScanZip(
    Uint8List zipBytes, {
    required bool isEncrypted,
  }) {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    Map<String, dynamic>? manifest;
    ArchiveFile? csvFile;
    ArchiveFile? mapPinsJsonFile;
    ArchiveFile? mapPinsKmlFile;
    final photoFiles = <ArchiveFile>[];

    for (final entry in archive.files) {
      if (!entry.isFile) continue;
      final nameLower = entry.name.toLowerCase();
      if (nameLower.endsWith('manifest.json')) {
        manifest = _decodeManifestEntry(entry) ?? manifest;
      } else if (nameLower.endsWith('map_pins.json')) {
        mapPinsJsonFile = entry;
      } else if (nameLower.endsWith('.kml')) {
        mapPinsKmlFile = entry;
      } else if (nameLower.endsWith('.csv')) {
        csvFile = entry;
      } else if (_isPhotoFile(nameLower)) {
        photoFiles.add(entry);
      }
    }

    return DhkpArchiveContents(
      manifest: manifest,
      csvFile: csvFile,
      mapPinsJsonFile: mapPinsJsonFile,
      mapPinsKmlFile: mapPinsKmlFile,
      photoFiles: photoFiles,
      isEncrypted: isEncrypted,
    );
  }

  static Map<String, dynamic>? _decodeManifestEntry(ArchiveFile entry) {
    try {
      final text = utf8.decode(entry.content as List<int>);
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  static bool _isPhotoFile(String nameLower) =>
      nameLower.endsWith('.jpg') ||
      nameLower.endsWith('.jpeg') ||
      nameLower.endsWith('.png') ||
      nameLower.endsWith('.webp');
}
