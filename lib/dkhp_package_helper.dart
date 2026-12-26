import 'dart:convert';
import 'dart:io';

import 'app_storage.dart';
import 'blok_data_store.dart';
import 'blok_record.dart';
import 'cianjur_wilayah_data.dart';
import 'dhkp/dhkp_archive_reader.dart';
import 'dhkp/dhkp_crypto.dart';
import 'dhkp/dhkp_package_builder.dart';
import 'dhkp/dhkp_photo_store.dart';
import 'dhkp/dhkp_record_merger.dart';
import 'dusun_data.dart';
import 'map/kml_parser.dart';
import 'map/map_pin_store.dart';
import 'nop_helper.dart';
import 'wilayah_kerja_store.dart';

export 'dhkp/dhkp_crypto.dart';
export 'dhkp/dhkp_package_builder.dart'
    show SplitDkhpExportEntry, SplitDkhpExportResult;

/// Rencana pemasangan berkas `.dkhp`/`.dat` terhadap database DHKP lokal.
/// Digunakan untuk mendeteksi apakah data tahun target masih kosong (langsung
/// diisi/diperbarui tanpa konfirmasi) atau sudah terisi (wajib konfirmasi timpa).
class DhkpInstallPlan {
  final Set<String> incomingYears;
  final Set<String> existingYears;
  final Set<String> overlappingYears;
  final int incomingRecordCount;
  final int existingRecordCount;
  final int existingOverlappingCount;
  final bool isDatOrDelta;

  const DhkpInstallPlan({
    required this.incomingYears,
    required this.existingYears,
    required this.overlappingYears,
    required this.incomingRecordCount,
    required this.existingRecordCount,
    required this.existingOverlappingCount,
    required this.isDatOrDelta,
  });

  bool get isExistingEmpty => existingRecordCount == 0;

  /// True jika tahun pajak pada paket DHKP sudah ada di database lokal
  /// sehingga pemasangan akan menimpa data tahun tersebut dan perlu konfirmasi.
  bool get willOverwriteSameYear =>
      !isDatOrDelta && overlappingYears.isNotEmpty;

  /// True jika database lokal sudah memiliki tahun pajak lain, tetapi tahun
  /// pada paket `.dkhp` ini masih kosong (pembaruan tahun baru tanpa menimpa).
  bool get isYearUpdateOnly =>
      !isDatOrDelta &&
      !isExistingEmpty &&
      overlappingYears.isEmpty &&
      incomingYears.isNotEmpty;

  List<String> get sortedOverlappingYears =>
      overlappingYears.toList()..sort();

  List<String> get sortedIncomingYears => incomingYears.toList()..sort();
}

/// Facade statis pengelola berkas paket `.dkhp` / `.dhkp` — format arsip
/// terenkripsi khusus aplikasi Cek PBB Cianjur.
///
/// Mengomposisikan [DhkpArchiveReader], [DhkpPhotoStore], [DhkpRecordMerger],
/// dan [DhkpPackageBuilder] sambil menjaga kompatibilitas penuh API publik.
class DhkpPackageHelper {
  static const extensionName = 'dkhp';
  static const altExtensionName = 'dhkp';

  static DhkpArchiveReader get _archiveReader => DhkpArchiveReader.instance;
  static DhkpPhotoStore get _photoStore => DhkpPhotoStore.instance;
  static DhkpPackageBuilder get _packageBuilder => DhkpPackageBuilder.instance;

  /// Memeriksa apakah nama/path berkas merupakan paket DHKP (`.dkhp`, `.dhkp`, `.dat`, atau `.zip`).
  static bool isDkhpArchivePath(String path) {
    final lower = path.trim().toLowerCase();
    return lower.endsWith('.dkhp') ||
        lower.endsWith('.dhkp') ||
        lower.endsWith('.dat') ||
        lower.endsWith('.zip');
  }

  /// Menghitung sidik jari (SHA-256 fingerprint) langsung dari daftar NOP di dalam berkas DHKP.
  static String computeDhkpFingerprint(Iterable<BlokRecord> records) =>
      DhkpRecordMerger.computeDhkpFingerprint(records);

  /// Memeriksa apakah satu baris DHKP memiliki perubahan dari petugas.
  static bool isChangedRecord(BlokRecord r) =>
      DhkpRecordMerger.isChangedRecord(r);

  /// Mengambil daftar baris DHKP yang mengalami perubahan saja.
  static List<BlokRecord> extractChangedRecords(Iterable<BlokRecord> records) =>
      DhkpRecordMerger.extractChangedRecords(records);

  /// Membaca metadata `manifest.json` dari berkas `.dkhp` (termasuk `dhkpFingerprint`) jika ada.
  static Future<Map<String, dynamic>?> readBackupManifest(
    String filePath, {
    String? password,
  }) => _archiveReader.readManifest(filePath, password: password);

  /// Membaca data pratinjau (headers, baris data, dan manifest) dari berkas `.dkhp`, `.dhkp`, atau `.dat`
  /// secara aman tanpa langsung menyimpannya ke database aplikasi.
  static Future<DhkpPreviewResult> extractPreviewData(
    String filePath, {
    String? password,
  }) async {
    final contents = await _archiveReader.readArchive(
      filePath,
      password: password,
      missingFileMessage: 'Berkas tidak ditemukan',
    );
    return contents.toPreviewResult();
  }

  static void resetForTesting() {
    _photoStore.resetForTesting();
    _archiveReader.clearCache();
  }

  /// Memperbarui cache nama-nama file foto yang ada di [photosDirectory].
  static Future<Set<String>> refreshPhotoNamesCache() =>
      _photoStore.refreshPhotoNamesCache();

  /// Hapus cache foto di memori agar sinkron ulang dengan berkas fisik baru.
  static void invalidatePhotoCache() => _photoStore.invalidateCache();

  /// Folder lokal aplikasi untuk menyimpan foto-foto dokumen DHKP (publik media).
  static Future<Directory> photosDirectory() => _photoStore.photosDirectory();

  /// Cari file foto untuk sebuah NOP jika sudah tersimpan lokal.
  static Future<File?> findPhotoForNop(String nop, {String? customFileName}) =>
      _photoStore.findPhotoForNop(nop, customFileName: customFileName);

  /// Versi sinkron dari pencarian foto yang memakai cache set nama file di memori.
  static File? findPhotoForNopSync(
    String nop, {
    String? customFileName,
    required Directory photosDir,
    required Set<String> cachedNames,
  }) => _photoStore.findPhotoForNopSync(
    nop,
    customFileName: customFileName,
    photosDir: photosDir,
    cachedNames: cachedNames,
  );

  /// Memeriksa isi berkas `.dkhp`/`.dat` tanpa memodifikasi database lokal
  /// untuk mengetahui apakah tahun pajak pada paket masih kosong atau sudah
  /// memiliki data di aplikasi (sehingga perlu konfirmasi timpa).
  static Future<DhkpInstallPlan> inspectInstallPlan(
    String filePath, {
    String? password,
  }) async {
    final contents = await _archiveReader.readArchive(
      filePath,
      password: password,
      useCache: true,
      missingFileMessage: 'Berkas .dkhp tidak ditemukan',
    );
    final manifest = contents.manifest;
    final isDatReport = contents.isDatReport(filePath);
    final isDeltaArchive = contents.isDeltaArchive;
    final fallbackYear = contents.resolveFallbackYear();

    final incomingRecords = contents.decodeCsvRecords(
      fallbackYear: fallbackYear,
    );

    final incomingYears = incomingRecords
        .map((r) => r.tahunBayar.trim())
        .where((y) => y.isNotEmpty)
        .toSet();
    if (incomingYears.isEmpty && manifest?['changes'] is List) {
      for (final item in (manifest!['changes'] as List)) {
        if (item is Map) {
          final y = (item['tahunBayar'] ?? '').toString().trim();
          if (y.isNotEmpty) incomingYears.add(y);
        }
      }
    }
    if (incomingYears.isEmpty && fallbackYear.isNotEmpty) {
      incomingYears.add(fallbackYear);
    }

    final existingRecords = await BlokDataStore.instance.loadAll();
    final existingYears = existingRecords
        .map((r) => r.tahunBayar.trim())
        .where((y) => y.isNotEmpty)
        .toSet();
    final overlappingYears = incomingYears.intersection(existingYears);
    final existingOverlappingCount = existingRecords
        .where((r) => overlappingYears.contains(r.tahunBayar.trim()))
        .length;

    return DhkpInstallPlan(
      incomingYears: incomingYears,
      existingYears: existingYears,
      overlappingYears: overlappingYears,
      incomingRecordCount: incomingRecords.length,
      existingRecordCount: existingRecords.length,
      existingOverlappingCount: existingOverlappingCount,
      isDatOrDelta: isDatReport || isDeltaArchive,
    );
  }

  /// Buka dan ekstrak berkas `.dkhp` (terenkripsi maupun tidak) atau `.zip`, lalu simpan datanya ke
  /// [BlokDataStore] dan foto-fotonya ke folder lokal aplikasi.
  static Future<List<BlokRecord>> unpackDkhp(
    String filePath, {
    String? password,
    bool requireBaseDhkp = false,
  }) async {
    final contents = await _archiveReader.readArchive(
      filePath,
      password: password,
      useCache: true,
      clearCacheAfterRead: true,
      missingFileMessage: 'Berkas .dkhp tidak ditemukan',
    );
    final manifest = contents.manifest;
    final isDatReport = contents.isDatReport(filePath);
    final isDeltaArchive = contents.isDeltaArchive;
    final currentYear = '${DateTime.now().year}';

    final records = contents.decodeCsvRecords(fallbackYear: currentYear);

    // Validasi kecocokan berkas DHKP dasar sebelum mengekstrak foto & menerapkan perubahan
    final existingRecords = await BlokDataStore.instance.loadAll();
    DhkpRecordMerger.validateArchiveCompatibility(
      isDatReport: isDatReport,
      requireBaseDhkp: requireBaseDhkp,
      isDeltaArchive: isDeltaArchive,
      existingRecords: existingRecords,
      manifest: manifest,
    );

    // Pengaturan dusun & scope hanya diterapkan untuk paket DHKP dasar (.dkhp)
    // setelah validasi kompatibilitas berhasil dilalui.
    if (!isDatReport && manifest != null) {
      await _applyManifestMetadata(manifest, isDeltaArchive: isDeltaArchive);
    }

    // Fallback rekonstruksi data jika data.csv kosong
    if (records.isEmpty && manifest?['changes'] is List) {
      records.addAll(
        DhkpRecordMerger.recordsFromManifestChanges(
          changesList: manifest!['changes'] as List,
          existingRecords: existingRecords,
          currentYear: currentYear,
        ),
      );
    }
    if (records.isEmpty && contents.photoFiles.isNotEmpty) {
      records.addAll(
        DhkpRecordMerger.recordsFromPhotoFiles(
          contents.photoFiles,
          currentYear: currentYear,
        ),
      );
    }

    // Ekstrak semua foto dokumentasi ke folder lokal setelah validasi lulus
    await _photoStore.extractPhotosFromArchive(contents.photoFiles);

    // Gabungkan data masuk dengan database DHKP lokal
    var mergedRecords = DhkpRecordMerger.mergeWithExisting(
      incomingRecords: records,
      existingRecords: existingRecords,
      isDeltaOrDat: isDeltaArchive || isDatReport,
    );

    // Terapkan hasil ekstraksi ke database lokal secara cerdas berbasis tahun
    mergedRecords = await _persistUnpackedRecords(
      mergedRecords: mergedRecords,
      existingRecords: existingRecords,
      isDatOrDelta: isDatReport || isDeltaArchive,
    );

    // Gabungkan data koordinat/pin peta bila tersedia di arsip backup (.dat / .dkhp)
    await _mergeMapPinsFromArchive(contents, mergedRecords);

    return mergedRecords;
  }

  /// Membungkus data perubahan DHKP dan gambar dokumentasi menjadi paket terenkripsi `.dkhp`.
  static Future<File> packDkhp({
    required String outputPath,
    required List<BlokRecord> records,
    List<BlokRecord>? baseRecords,
    Directory? photosDir,
    bool encrypt = true,
    bool includePhotos = true,
    bool deltaOnly = false,
    String? password,
    List<Dusun>? dusuns,
    DusunScope? scope,
    List<MapPinEntry>? mapPins,
    String? kecamatanCode,
    String? kecamatanName,
    String? kelurahanCode,
    String? desaName,
    double? kantorDesaLat,
    double? kantorDesaLng,
    String? tahunPajak,
    String? masterDhkpFingerprint,
    Map<String, String>? dusunFingerprints,
  }) => _packageBuilder.packDkhp(
    outputPath: outputPath,
    records: records,
    baseRecords: baseRecords,
    photosDir: photosDir,
    encrypt: encrypt,
    includePhotos: includePhotos,
    deltaOnly: deltaOnly,
    password: password,
    dusuns: dusuns,
    scope: scope,
    mapPins: mapPins,
    kecamatanCode: kecamatanCode,
    kecamatanName: kecamatanName,
    kelurahanCode: kelurahanCode,
    desaName: desaName,
    kantorDesaLat: kantorDesaLat,
    kantorDesaLng: kantorDesaLng,
    tahunPajak: tahunPajak,
    masterDhkpFingerprint: masterDhkpFingerprint,
    dusunFingerprints: dusunFingerprints,
  );

  /// Memecah (split) data DHKP menjadi beberapa berkas `.dkhp` terenkripsi (`DKH2` `AES-256-GCM`)
  /// sesuai jumlah Kedusunan di dalam manifest/konfigurasi.
  static Future<SplitDkhpExportResult> packSplitDkhpByDusun({
    required Directory outputDirectory,
    required List<BlokRecord> records,
    required List<Dusun> dusuns,
    String? kecamatanCode,
    String? kecamatanName,
    String? kelurahanCode,
    String? desaName,
    double? kantorDesaLat,
    double? kantorDesaLng,
    String? tahunPajak,
    String? password,
    bool includeMasterDesa = true,
    bool includePhotos = true,
    Directory? photosDir,
    List<MapPinEntry>? mapPins,
  }) => _packageBuilder.packSplitDkhpByDusun(
    outputDirectory: outputDirectory,
    records: records,
    dusuns: dusuns,
    kecamatanCode: kecamatanCode,
    kecamatanName: kecamatanName,
    kelurahanCode: kelurahanCode,
    desaName: desaName,
    kantorDesaLat: kantorDesaLat,
    kantorDesaLng: kantorDesaLng,
    tahunPajak: tahunPajak,
    password: password,
    includeMasterDesa: includeMasterDesa,
    includePhotos: includePhotos,
    photosDir: photosDir,
    mapPins: mapPins,
  );

  static Future<void> _applyManifestMetadata(
    Map<String, dynamic> manifest, {
    required bool isDeltaArchive,
  }) async {
    final rawDusunList = manifest['dusuns'] is List
        ? manifest['dusuns'] as List
        : (manifest['kadus'] is List ? manifest['kadus'] as List : null);
    if (rawDusunList != null) {
      final parsedDusuns = <Dusun>[
        for (final item in rawDusunList)
          if (item is Map) Dusun.fromJson(Map<String, dynamic>.from(item)),
      ];
      if (parsedDusuns.isNotEmpty) {
        await DusunData.instance.setDusuns(parsedDusuns);
      }
    }

    if (!isDeltaArchive && manifest['scope'] is Map) {
      final parsedScope = DusunScope.fromJson(
        Map<String, dynamic>.from(manifest['scope'] as Map),
      );
      await DusunData.instance.setScope(parsedScope);
      if (parsedScope.isDusunScope && parsedScope.dusunNumber != null) {
        await WilayahKerjaStore.instance.setSelectedDusun(
          parsedScope.dusunNumber,
        );
        await WilayahKerjaStore.instance.markAsked();
      }
    }

    // Sinkronisasi wilayah & NOP aktif dari manifest
    if (manifest['desa'] is Map) {
      final desaMap = manifest['desa'] as Map;
      final kecMap = manifest['kecamatan'] as Map?;
      final kecCode = extractKecamatanCode3(
        kecMap?['kode']?.toString() ?? activeKecamatanCode,
      );
      final kelCode = extractKelurahanCode3(
        desaMap['kode']?.toString() ?? activeKelurahanCode,
      );

      await saveActiveWilayah(
        kecCode: kecCode.isNotEmpty ? kecCode : activeKecamatanCode,
        kelCode: kelCode.isNotEmpty ? kelCode : activeKelurahanCode,
        desaName: desaMap['nama']?.toString(),
        kecName: kecMap?['nama']?.toString(),
      );
    }

    // Sinkronisasi koordinat kantor desa dari manifest
    final geo = manifest['geospasial'] is Map
        ? manifest['geospasial'] as Map
        : null;
    final kantor =
        geo?['kantor_desa'] as Map? ??
        (manifest['desa'] is Map
            ? (manifest['desa'] as Map)['kantor_desa'] as Map?
            : null);
    if (kantor != null) {
      final lat = (kantor['lat'] as num?)?.toDouble();
      final lng = (kantor['lng'] as num?)?.toDouble();
      if (lat != null && lng != null) {
        await DusunData.instance.setKantorDesaLocation(lat, lng);
      }
    }
  }

  static Future<List<BlokRecord>> _persistUnpackedRecords({
    required List<BlokRecord> mergedRecords,
    required List<BlokRecord> existingRecords,
    required bool isDatOrDelta,
  }) async {
    if (isDatOrDelta) {
      if (mergedRecords.isNotEmpty) {
        await BlokDataStore.instance.upsertAll(mergedRecords);
      }
      return mergedRecords;
    }

    final activeScope = DusunData.instance.scope;
    Set<String>? allowedSet;
    var scopedRecords = mergedRecords;
    if (activeScope.isDusunScope && activeScope.allowedBloks.isNotEmpty) {
      allowedSet = activeScope.allowedBloks
          .map(DhkpRecordMerger.normalizeBlok)
          .toSet();
      scopedRecords = mergedRecords
          .where(
            (r) => allowedSet!.contains(DhkpRecordMerger.normalizeBlok(r.blok)),
          )
          .toList();
    }

    final incomingYears = scopedRecords
        .map((r) => r.tahunBayar.trim())
        .where((y) => y.isNotEmpty)
        .toSet();
    final existingYears = existingRecords
        .map((r) => r.tahunBayar.trim())
        .where((y) => y.isNotEmpty)
        .toSet();

    if (incomingYears.intersection(existingYears).isNotEmpty &&
        existingRecords.isNotEmpty) {
      try {
        final currentFile = await AppStorage.getDatabaseFile();
        if (await currentFile.exists()) {
          final backupDir = await AppStorage.getBackupsDirectory();
          final ts = DateTime.now().millisecondsSinceEpoch;
          await currentFile.copy(
            '${backupDir.path}/cadangan_sebelum_pasang_$ts.csv',
          );
        }
      } catch (_) {}
    }

    await BlokDataStore.instance.replaceByYears(
      targetYears: incomingYears,
      newRecords: scopedRecords,
      allowedBloks: allowedSet,
    );
    return scopedRecords;
  }

  static Future<void> _mergeMapPinsFromArchive(
    DhkpArchiveContents contents,
    List<BlokRecord> mergedRecords,
  ) async {
    final jsonFile = contents.mapPinsJsonFile;
    if (jsonFile != null) {
      try {
        final pinsJsonStr = utf8.decode(jsonFile.content as List<int>);
        final importedPins = MapPinStore.decodePinsJson(pinsJsonStr);
        await MapPinStore.instance.mergeImportedPins(importedPins);
      } catch (_) {}
      return;
    }

    final kmlFile = contents.mapPinsKmlFile;
    if (kmlFile != null) {
      try {
        final kmlStr = utf8.decode(kmlFile.content as List<int>);
        final parsed = KmlParser.parse(kmlStr, dhkpRecords: mergedRecords);
        final importedPins = MapPinStore.entriesFromDots(
          parsed.dots,
          source: 'kml_backup',
        );
        await MapPinStore.instance.mergeImportedPins(importedPins);
      } catch (_) {}
    }
  }
}
