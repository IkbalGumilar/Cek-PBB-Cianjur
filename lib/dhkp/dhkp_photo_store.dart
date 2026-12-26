import 'dart:io';

import 'package:archive/archive.dart';

import '../app_storage.dart';
import '../blok_record.dart';
import '../nop_helper.dart';

/// Penyimpanan dan cache foto dokumentasi DHKP per NOP.
///
/// Mengenkapsulasi cache nama berkas foto di memori (`O(1)` lookup tanpa I/O disk),
/// resolusi nama foto kandidat untuk NOP, serta ekstraksi/pengemasan foto arsip `.dkhp`.
class DhkpPhotoStore {
  static final DhkpPhotoStore instance = DhkpPhotoStore();

  Set<String>? _cachedPhotoNames;

  /// Folder lokal aplikasi untuk menyimpan foto-foto dokumen DHKP (publik media).
  Future<Directory> photosDirectory() => AppStorage.getPhotosDirectory();

  /// Memperbarui cache nama-nama file foto yang ada di [photosDirectory].
  Future<Set<String>> refreshPhotoNamesCache() async {
    final dir = await photosDirectory();
    final names = <String>{};
    if (dir.existsSync()) {
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is File) {
          names.add(entity.uri.pathSegments.last.toLowerCase());
        }
      }
    }
    _cachedPhotoNames = names;
    return names;
  }

  /// Hapus cache foto di memori agar sinkron ulang dengan berkas fisik baru.
  void invalidateCache() {
    _cachedPhotoNames = null;
  }

  void resetForTesting() {
    _cachedPhotoNames = null;
  }

  /// Cari file foto untuk sebuah NOP jika sudah tersimpan lokal.
  Future<File?> findPhotoForNop(String nop, {String? customFileName}) async {
    final dir = await photosDirectory();
    final cached = _cachedPhotoNames ?? await refreshPhotoNamesCache();
    return findPhotoForNopSync(
      nop,
      customFileName: customFileName,
      photosDir: dir,
      cachedNames: cached,
    );
  }

  /// Versi sinkron dari pencarian foto yang memakai cache set nama file di memori.
  /// Sangat cepat (O(1)) tanpa I/O disk, aman dipanggil di dalam widget build/DataCell.
  File? findPhotoForNopSync(
    String nop, {
    String? customFileName,
    required Directory photosDir,
    required Set<String> cachedNames,
  }) {
    final cleanNop = nop.replaceAll(RegExp(r'[^0-9]'), '');

    if (customFileName != null &&
        customFileName.isNotEmpty &&
        cachedNames.contains(customFileName.toLowerCase())) {
      return File('${photosDir.path}/$customFileName');
    }

    final blok = nopBlok(cleanNop);
    final wilayah = nopWilayah(cleanNop);
    final candidates = [
      '$cleanNop.jpg',
      '$cleanNop.jpeg',
      '$cleanNop.png',
      '${blok}_$wilayah.jpg',
      '${blok}_$wilayah.png',
    ];

    for (final name in candidates) {
      if (cachedNames.contains(name.toLowerCase())) {
        return File('${photosDir.path}/$name');
      }
    }
    return null;
  }

  /// Mengekstrak foto dokumentasi dari entri arsip ke direktori lokal, lalu menyegarkan cache.
  Future<void> extractPhotosFromArchive(
    List<ArchiveFile> photoFiles, {
    Directory? photosDir,
  }) async {
    final targetDir = photosDir ?? await photosDirectory();
    for (final entry in photoFiles) {
      final baseName = entry.name
          .split(RegExp(r'[\\/]'))
          .last
          .replaceAll('..', '')
          .trim();
      if (baseName.isEmpty) continue;
      final targetFile = File('${targetDir.path}/$baseName');
      await targetFile.writeAsBytes(entry.content as List<int>);
    }
    invalidateCache();
  }

  /// Menambahkan berkas foto lokal yang dirujuk oleh [records] ke dalam [archive].
  Future<void> addPhotosToArchive(
    Archive archive,
    Iterable<BlokRecord> records, {
    Directory? photosDir,
  }) async {
    final sourceDir = photosDir ?? await photosDirectory();
    if (!await sourceDir.exists()) return;

    for (final record in records) {
      final photoName = record.namaFoto;
      if (photoName == null || photoName.isEmpty) continue;
      final photoFile = File('${sourceDir.path}/$photoName');
      if (await photoFile.exists()) {
        final photoBytes = await photoFile.readAsBytes();
        archive.addFile(
          ArchiveFile('foto/$photoName', photoBytes.length, photoBytes),
        );
      }
    }
  }
}
