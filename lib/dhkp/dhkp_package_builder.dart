import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../backup_password_store.dart';
import '../blok_record.dart';
import '../cianjur_wilayah_data.dart';
import '../dusun_data.dart';
import '../map/kml_parser.dart';
import '../map/map_pin_store.dart';
import '../nop_helper.dart';
import 'blok_csv_codec.dart';
import 'dhkp_crypto.dart';
import 'dhkp_photo_store.dart';
import 'dhkp_record_merger.dart';

/// Informasi satu berkas `.dkhp` hasil pemecahan (Master Desa atau per Dusun).
class SplitDkhpExportEntry {
  final bool isMaster;
  final int? dusunNumber;
  final String label;
  final File file;
  final int recordCount;
  final List<String> blokList;

  const SplitDkhpExportEntry({
    required this.isMaster,
    this.dusunNumber,
    required this.label,
    required this.file,
    required this.recordCount,
    required this.blokList,
  });
}

/// Hasil keseluruhan proses pemecahan (split) paket `.dkhp` terenkripsi per Kedusunan.
class SplitDkhpExportResult {
  final Directory outputDirectory;
  final SplitDkhpExportEntry? masterEntry;
  final List<SplitDkhpExportEntry> dusunEntries;
  final int totalRecords;
  final int assignedRecordCount;
  final int unassignedRecordCount;
  final List<String> unassignedBloks;

  const SplitDkhpExportResult({
    required this.outputDirectory,
    this.masterEntry,
    required this.dusunEntries,
    required this.totalRecords,
    required this.assignedRecordCount,
    required this.unassignedRecordCount,
    required this.unassignedBloks,
  });

  List<SplitDkhpExportEntry> get allEntries => [
    ?masterEntry,
    ...dusunEntries,
  ];
}

/// Value object tak-berubah yang menyatukan resolusi metadata wilayah & tahun pajak
/// untuk pengemasan `.dkhp` (Master Desa maupun Split per Kedusunan).
class DhkpWilayahContext {
  final String kecCode3;
  final String kecName;
  final String kelCode3;
  final String desaName;
  final String tahunPajak;

  const DhkpWilayahContext({
    required this.kecCode3,
    required this.kecName,
    required this.kelCode3,
    required this.desaName,
    required this.tahunPajak,
  });

  static String _pick(String? preferred, String active, String fallback) {
    final trimmed = preferred?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    return active.isNotEmpty ? active : fallback;
  }

  factory DhkpWilayahContext.resolve({
    required List<BlokRecord> records,
    String? kecamatanCode,
    String? kecamatanName,
    String? kelurahanCode,
    String? desaName,
    String? tahunPajak,
  }) {
    final rawKec = _pick(kecamatanCode, activeKecamatanCode, '200');
    final extractedKec = extractKecamatanCode3(rawKec);
    final kecCode3 = extractedKec.isNotEmpty ? extractedKec : '200';
    final resolvedKecName = _pick(
      kecamatanName?.toUpperCase(),
      activeKecamatanName,
      lookupKecamatanName(kecCode3),
    );

    final rawKel = _pick(kelurahanCode, activeKelurahanCode, '004');
    final extractedKel = extractKelurahanCode3(rawKel);
    final kelCode3 = extractedKel.isNotEmpty ? extractedKel : '004';
    final resolvedDesaName = _pick(
      desaName?.toUpperCase(),
      activeDesaName,
      lookupKelurahanName(kelCode3, kecamatanCode: kecCode3),
    );

    final firstRecordYear = records.isNotEmpty
        ? records.first.tahunBayar.trim()
        : '';
    final effectiveTahun = _pick(
      tahunPajak,
      firstRecordYear,
      '${DateTime.now().year}',
    );

    return DhkpWilayahContext(
      kecCode3: kecCode3,
      kecName: resolvedKecName,
      kelCode3: kelCode3,
      desaName: resolvedDesaName,
      tahunPajak: effectiveTahun,
    );
  }

  String get safeDesaSegment => sanitizeFileSegment(desaName);
  String get safeTahunSegment => sanitizeFileSegment(tahunPajak);

  static String sanitizeFileSegment(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    return cleaned.isEmpty ? 'DESA' : cleaned;
  }
}

/// Pembangun paket `.dkhp` / `.dat` terenkripsi (tunggal maupun split per Kedusunan).
class DhkpPackageBuilder {
  static final DhkpPackageBuilder instance = DhkpPackageBuilder();

  final DhkpPhotoStore? photoStore;

  const DhkpPackageBuilder({this.photoStore});

  DhkpPhotoStore get _effectivePhotoStore =>
      photoStore ?? DhkpPhotoStore.instance;

  /// Membungkus data perubahan DHKP dan gambar dokumentasi menjadi paket terenkripsi `.dkhp`.
  Future<File> packDkhp({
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
    DhkpWilayahContext? wilayahContext,
  }) async {
    final archive = Archive();
    final isDatReport = outputPath.toLowerCase().endsWith('.dat');
    final effectiveBase = baseRecords ?? records;
    final dhkpFingerprint = DhkpRecordMerger.computeDhkpFingerprint(
      effectiveBase,
    );
    final changedList = DhkpRecordMerger.extractChangedRecords(records);
    final targetRecords = (deltaOnly && changedList.isNotEmpty)
        ? changedList
        : records;

    final wilayah =
        wilayahContext ??
        DhkpWilayahContext.resolve(
          records: records,
          kecamatanCode: kecamatanCode,
          kecamatanName: kecamatanName,
          kelurahanCode: kelurahanCode,
          desaName: desaName,
          tahunPajak: tahunPajak,
        );

    if (effectiveBase.isNotEmpty ||
        isDatReport ||
        (dusuns?.isNotEmpty ?? false)) {
      final manifestBytes = utf8.encode(
        jsonEncode(
          _buildManifestMap(
            wilayah: wilayah,
            isDatReport: isDatReport,
            deltaOnly: deltaOnly,
            dhkpFingerprint: dhkpFingerprint,
            masterDhkpFingerprint: masterDhkpFingerprint ?? dhkpFingerprint,
            dusunFingerprints: dusunFingerprints,
            baseTotalNop: effectiveBase.length,
            changedCount: changedList.length,
            targetRecords: targetRecords,
            dusuns: dusuns ?? DusunData.instance.allDusuns,
            scope: scope ?? DusunData.instance.scope,
            kantorDesaLat: kantorDesaLat,
            kantorDesaLng: kantorDesaLng,
          ),
        ),
      );
      archive.addFile(
        ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
      );
    }

    if (!deltaOnly || isDatReport) {
      final csvBytes = utf8.encode(BlokCsvCodec.encodeRecords(targetRecords));
      archive.addFile(ArchiveFile('data.csv', csvBytes.length, csvBytes));
    }

    if (includePhotos) {
      await _effectivePhotoStore.addPhotosToArchive(
        archive,
        targetRecords,
        photosDir: photosDir,
      );
    }

    final pins = mapPins ?? await MapPinStore.instance.loadAll();
    _addMapPinsToArchive(
      archive: archive,
      pins: pins,
      records: records,
      desaName: wilayah.desaName,
    );

    return _encodeAndWriteArchive(
      archive: archive,
      outputPath: outputPath,
      encrypt: encrypt,
      password: password,
    );
  }

  /// Memecah (split) data DHKP menjadi beberapa berkas `.dkhp` terenkripsi (`DKH2` `AES-256-GCM`)
  /// sesuai jumlah Kedusunan di dalam manifest/konfigurasi, ditambah opsional 1 berkas Master Desa.
  Future<SplitDkhpExportResult> packSplitDkhpByDusun({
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
  }) async {
    if (dusuns.isEmpty) {
      throw ArgumentError(
        'Daftar dusun tidak boleh kosong saat memecah (split) berkas .dkhp.',
      );
    }
    final pwdError = DhkpCrypto.validateOptionalPassword(password);
    if (pwdError != null) {
      throw FormatException(pwdError);
    }
    if (!await outputDirectory.exists()) {
      await outputDirectory.create(recursive: true);
    }

    final wilayah = DhkpWilayahContext.resolve(
      records: records,
      kecamatanCode: kecamatanCode,
      kecamatanName: kecamatanName,
      kelurahanCode: kelurahanCode,
      desaName: desaName,
      tahunPajak: tahunPajak,
    );
    final allPins = mapPins ?? await MapPinStore.instance.loadAll();
    final masterFingerprint = DhkpRecordMerger.computeDhkpFingerprint(records);
    final dusunFingerprints = <String, String>{};
    final dusunRecordsByNumber = <int, List<BlokRecord>>{};
    final dusunBloksByNumber = <int, List<String>>{};
    final allAssignedBloks = <String>{};

    for (final d in dusuns) {
      final normalizedBloks =
          d.bloks
              .map(DhkpRecordMerger.digitsOnly)
              .where((b) => b.isNotEmpty)
              .map((b) => b.padLeft(3, '0'))
              .toSet()
              .toList()
            ..sort();
      final blokSet = normalizedBloks.toSet();
      allAssignedBloks.addAll(blokSet);

      final filtered = records
          .where((r) => blokSet.contains(DhkpRecordMerger.normalizeBlok(r.blok)))
          .toList();
      dusunRecordsByNumber[d.number] = filtered;
      dusunBloksByNumber[d.number] = normalizedBloks;
      dusunFingerprints['${d.number}'] =
          DhkpRecordMerger.computeDhkpFingerprint(filtered);
    }

    Future<File> packSlice({
      required String fileName,
      required List<BlokRecord> sliceRecords,
      required DusunScope sliceScope,
      required List<MapPinEntry> slicePins,
    }) => packDkhp(
      outputPath: '${outputDirectory.path}${Platform.pathSeparator}$fileName',
      records: sliceRecords,
      baseRecords: sliceRecords,
      photosDir: photosDir,
      encrypt: true,
      includePhotos: includePhotos,
      deltaOnly: false,
      password: password,
      dusuns: dusuns,
      scope: sliceScope,
      mapPins: slicePins,
      kantorDesaLat: kantorDesaLat,
      kantorDesaLng: kantorDesaLng,
      masterDhkpFingerprint: masterFingerprint,
      dusunFingerprints: dusunFingerprints,
      wilayahContext: wilayah,
    );

    SplitDkhpExportEntry? masterEntry;
    if (includeMasterDesa) {
      final allBlokSet =
          records
              .map((r) => DhkpRecordMerger.digitsOnly(r.blok))
              .where((b) => b.isNotEmpty)
              .map((b) => b.padLeft(3, '0'))
              .toSet()
              .toList()
            ..sort();
      final masterFile = await packSlice(
        fileName:
            'DHKP_MASTER_${wilayah.safeDesaSegment}_${wilayah.safeTahunSegment}.dkhp',
        sliceRecords: records,
        sliceScope: const DusunScope(role: 'desa'),
        slicePins: allPins,
      );
      masterEntry = SplitDkhpExportEntry(
        isMaster: true,
        label: 'Master Desa ${wilayah.desaName}',
        file: masterFile,
        recordCount: records.length,
        blokList: allBlokSet,
      );
    }

    final dusunEntries = <SplitDkhpExportEntry>[];
    var assignedCount = 0;

    for (final d in dusuns) {
      final filteredRecords = dusunRecordsByNumber[d.number] ?? const [];
      final normalizedBloks = dusunBloksByNumber[d.number] ?? const [];
      final blokSet = normalizedBloks.toSet();
      assignedCount += filteredRecords.length;

      final filteredPins = allPins
          .where(
            (p) => blokSet.contains(nopBlok(DhkpRecordMerger.digitsOnly(p.nop))),
          )
          .toList();
      final safeDusunName = DhkpWilayahContext.sanitizeFileSegment(d.name);
      final dusunFile = await packSlice(
        fileName:
            'DHKP_${wilayah.safeDesaSegment}_Dusun_${d.number}_${safeDusunName}_${wilayah.safeTahunSegment}.dkhp',
        sliceRecords: filteredRecords,
        sliceScope: DusunScope(
          role: 'dusun',
          dusunNumber: d.number,
          dusunName: d.name,
          allowedBloks: normalizedBloks,
        ),
        slicePins: filteredPins,
      );

      dusunEntries.add(
        SplitDkhpExportEntry(
          isMaster: false,
          dusunNumber: d.number,
          label: d.name,
          file: dusunFile,
          recordCount: filteredRecords.length,
          blokList: normalizedBloks,
        ),
      );
    }

    final unassignedBlokSet = <String>{};
    var unassignedCount = 0;
    for (final r in records) {
      final b = DhkpRecordMerger.normalizeBlok(r.blok);
      if (!allAssignedBloks.contains(b)) {
        unassignedCount++;
        unassignedBlokSet.add(b);
      }
    }

    return SplitDkhpExportResult(
      outputDirectory: outputDirectory,
      masterEntry: masterEntry,
      dusunEntries: dusunEntries,
      totalRecords: records.length,
      assignedRecordCount: assignedCount,
      unassignedRecordCount: unassignedCount,
      unassignedBloks: unassignedBlokSet.toList()..sort(),
    );
  }

  Map<String, dynamic> _buildManifestMap({
    required DhkpWilayahContext wilayah,
    required bool isDatReport,
    required bool deltaOnly,
    required String dhkpFingerprint,
    required String masterDhkpFingerprint,
    required Map<String, String>? dusunFingerprints,
    required int baseTotalNop,
    required int changedCount,
    required List<BlokRecord> targetRecords,
    required List<Dusun> dusuns,
    required DusunScope scope,
    required double? kantorDesaLat,
    required double? kantorDesaLng,
  }) {
    final kantorLat =
        kantorDesaLat ?? DusunData.instance.kantorDesaLat ?? -6.763587;
    final kantorLng =
        kantorDesaLng ?? DusunData.instance.kantorDesaLng ?? 107.238769;
    final kantorDesaMap = <String, dynamic>{
      'nama': 'Kantor Desa ${wilayah.desaName}',
      'lat': kantorLat,
      'lng': kantorLng,
      'zoom_fokus': 17.5,
    };

    var pusatLat = kantorLat;
    var pusatLng = kantorLng;
    var pusatZoom = 14.5;
    if (scope.isDusunScope && scope.dusunNumber != null) {
      for (final d in dusuns) {
        if (d.number == scope.dusunNumber &&
            d.focusLat != null &&
            d.focusLng != null) {
          pusatLat = d.focusLat!;
          pusatLng = d.focusLng!;
          pusatZoom = d.focusZoom ?? 16.0;
          break;
        }
      }
    }

    final dusunJsonList = dusuns.map((d) => d.toJson()).toList();
    return <String, dynamic>{
      'format': isDatReport ? 'laporan_dat_v1' : 'dhkp_delta_v1',
      'versi_manifest': '2.0',
      'tahun': wilayah.tahunPajak,
      'tahun_pajak': wilayah.tahunPajak,
      'isDeltaOnly': deltaOnly,
      'dhkpFingerprint': dhkpFingerprint,
      'masterDhkpFingerprint': masterDhkpFingerprint,
      if (dusunFingerprints != null && dusunFingerprints.isNotEmpty)
        'dusunFingerprints': dusunFingerprints,
      'baseTotalNop': baseTotalNop,
      'changedCount': changedCount,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'kabupaten': {
        'kode': '3205',
        'nama': 'CIANJUR',
        'provinsi': 'JAWA BARAT',
      },
      'kecamatan': {
        'kode': wilayah.kecCode3,
        'kode_vtax': '3205${wilayah.kecCode3}',
        'nama': wilayah.kecName,
      },
      'desa': {
        'kode': wilayah.kelCode3,
        'kode_vtax': '3205${wilayah.kecCode3}${wilayah.kelCode3}',
        'nama': wilayah.desaName,
        'prefix_nop': '3205${wilayah.kecCode3}${wilayah.kelCode3}',
        'kantor_desa': kantorDesaMap,
      },
      'geospasial': {
        'pusat_peta': {
          'lat': pusatLat,
          'lng': pusatLng,
          'zoom_awal': pusatZoom,
        },
        'kantor_desa': kantorDesaMap,
      },
      if (dusunJsonList.isNotEmpty) ...{
        'dusuns': dusunJsonList,
        'kadus': dusunJsonList,
      },
      'scope': scope.toJson(),
      'changes': [
        for (final r in targetRecords)
          {
            'blok': r.blok,
            'nomor': r.wilayah,
            'tahunBayar': r.tahunBayar,
            'statusBayar': r.statusBayar,
            'tanggalBayar': r.tanggalBayar,
            'catatan': r.catatan,
            if (r.namaFoto != null && r.namaFoto!.isNotEmpty)
              'namaFoto': r.namaFoto,
            'isTargetPemda': r.isTargetPemda,
          },
      ],
    };
  }

  void _addMapPinsToArchive({
    required Archive archive,
    required List<MapPinEntry> pins,
    required List<BlokRecord> records,
    required String desaName,
  }) {
    if (pins.isEmpty) return;

    final pinsBytes = utf8.encode(MapPinStore.encodePinsJson(pins));
    archive.addFile(
      ArchiveFile('map_pins.json', pinsBytes.length, pinsBytes),
    );

    final groupedDots = MapPinStore.buildGroupedDots(
      pins: pins,
      dhkpRecords: records,
    );
    if (groupedDots.isNotEmpty) {
      final kmlBytes = utf8.encode(
        KmlParser.exportToKml(villageName: desaName, dots: groupedDots),
      );
      archive.addFile(ArchiveFile('map_pins.kml', kmlBytes.length, kmlBytes));
    }
  }

  Future<File> _encodeAndWriteArchive({
    required Archive archive,
    required String outputPath,
    required bool encrypt,
    String? password,
  }) async {
    final zipBytes = ZipEncoder().encode(archive);
    if (zipBytes == null) {
      throw Exception('Gagal mengompresi data ke arsip ZIP.');
    }

    final Uint8List outputBytes;
    if (!encrypt) {
      outputBytes = Uint8List.fromList(zipBytes);
    } else {
      final explicitPassword = password?.trim();
      final effectivePassword =
          (explicitPassword != null && explicitPassword.isNotEmpty)
          ? explicitPassword
          : await BackupPasswordStore.instance.getOrCreateActiveSecret();
      outputBytes = await DhkpCrypto.encryptBytes(
        Uint8List.fromList(zipBytes),
        password: effectivePassword,
      );
    }

    final file = File(outputPath);
    await file.writeAsBytes(outputBytes, flush: true);
    return file;
  }
}
