import 'dart:convert';
import 'dart:io';

import '../cianjur_wilayah_data.dart';
import '../dkhp_package_helper.dart';
import '../nop_helper.dart';

/// DTO hasil pembacaan satu entri dusun dari berkas manifest DHKP.
class DhkpManifestDusunEntry {
  final String name;
  final String lat;
  final String lng;
  final String bloksText;

  const DhkpManifestDusunEntry({
    required this.name,
    this.lat = '',
    this.lng = '',
    this.bloksText = '',
  });
}

/// DTO konfigurasi wilayah & pembagian dusun yang diekstrak dari manifest `.dkhp`/`.dat`/`.json`.
class DhkpManifestConfig {
  final String? kecamatanCode;
  final String? kelurahanCode;
  final String? kecamatanName;
  final String? desaName;
  final String? kantorLat;
  final String? kantorLng;
  final List<DhkpManifestDusunEntry> dusuns;
  final String? tahunPajak;

  const DhkpManifestConfig({
    this.kecamatanCode,
    this.kelurahanCode,
    this.kecamatanName,
    this.desaName,
    this.kantorLat,
    this.kantorLng,
    this.dusuns = const [],
    this.tahunPajak,
  });
}

/// Layanan murni untuk membaca dan mengurai manifest konfigurasi wilayah DHKP
/// dari berkas `.json`, `.dkhp`, `.dhkp`, `.dat`, atau `.zip`.
class DhkpManifestLoader {
  DhkpManifestLoader._();

  /// Membaca berkas konfigurasi dari [path]. Jika berkas terproteksi kata sandi,
  /// memanggil [onPasswordRequired] untuk meminta kata sandi dari pengguna.
  static Future<DhkpManifestConfig?> loadFromFile(
    String path, {
    Future<String?> Function()? onPasswordRequired,
  }) async {
    Map<String, dynamic>? manifest;
    final lower = path.toLowerCase();

    if (lower.endsWith('.json')) {
      final text = await File(path).readAsString();
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) {
        manifest = decoded;
      }
    } else {
      manifest = await DhkpPackageHelper.readBackupManifest(path);
      if (manifest == null &&
          await DhkpCrypto.isPasswordProtectedFile(path) &&
          onPasswordRequired != null) {
        final pwd = await onPasswordRequired();
        if (pwd != null && pwd.isNotEmpty) {
          manifest = await DhkpPackageHelper.readBackupManifest(
            path,
            password: pwd,
          );
        }
      }
    }

    if (manifest == null) return null;
    return parseManifestMap(manifest);
  }

  /// Mengurai peta JSON manifest menjadi [DhkpManifestConfig] secara deterministik.
  static DhkpManifestConfig parseManifestMap(Map<String, dynamic> manifest) {
    final kec = manifest['kecamatan'] as Map?;
    final desa = manifest['desa'] as Map?;
    final rawKecName = kec?['nama']?.toString();
    final rawDesaName = desa?['nama']?.toString();
    final kecKode =
        kec?['kode']?.toString() ?? kec?['kode_vtax']?.toString() ?? '';
    final desaKode =
        desa?['kode']?.toString() ??
        desa?['kode_vtax']?.toString() ??
        desa?['prefix_nop']?.toString() ??
        '';

    final kecCode3 = kecKode.isNotEmpty ? extractKecamatanCode3(kecKode) : null;
    final kelCode3 = desaKode.isNotEmpty
        ? extractKelurahanCode3(desaKode)
        : null;

    String? kecName;
    if (rawKecName != null && rawKecName.isNotEmpty) {
      kecName = rawKecName;
    } else if (kecCode3 != null && kecCode3.isNotEmpty) {
      kecName = lookupKecamatanName(kecCode3);
    }

    String? desaName;
    if (rawDesaName != null && rawDesaName.isNotEmpty) {
      desaName = rawDesaName;
    } else if (kelCode3 != null && kelCode3.isNotEmpty) {
      desaName = lookupKelurahanName(kelCode3, kecamatanCode: kecCode3 ?? '');
    }

    final kantor =
        (manifest['geospasial'] as Map?)?['kantor_desa'] as Map? ??
        (desa?['kantor_desa'] as Map?);
    final rawLat = kantor?['lat']?.toString();
    final rawLng = kantor?['lng']?.toString();
    final kantorLat = (rawLat != null && rawLat.isNotEmpty) ? rawLat : null;
    final kantorLng = (rawLng != null && rawLng.isNotEmpty) ? rawLng : null;

    final dusuns = <DhkpManifestDusunEntry>[];
    final rawDusuns =
        (manifest['dusuns'] as List?) ?? (manifest['kadus'] as List?);
    if (rawDusuns != null && rawDusuns.isNotEmpty) {
      for (final item in rawDusuns) {
        if (item is! Map) continue;
        final name =
            item['name']?.toString() ??
            item['nama']?.toString() ??
            'Dusun ${item['number'] ?? (dusuns.length + 1)}';
        final titikFokus = item['titik_fokus'] as Map?;
        final lat =
            titikFokus?['lat']?.toString() ??
            item['focusLat']?.toString() ??
            '';
        final lng =
            titikFokus?['lng']?.toString() ??
            item['focusLng']?.toString() ??
            '';
        final bloksList =
            (item['bloks'] as List?) ?? (item['daftar_blok'] as List?);
        final bloksStr = bloksList != null
            ? bloksList
                  .map(
                    (b) =>
                        int.tryParse(b.toString())?.toString() ?? b.toString(),
                  )
                  .join(', ')
            : '';

        dusuns.add(
          DhkpManifestDusunEntry(
            name: name,
            lat: lat,
            lng: lng,
            bloksText: bloksStr,
          ),
        );
      }
    }

    final rawTahun =
        manifest['tahun']?.toString() ??
        manifest['tahun_pajak']?.toString() ??
        manifest['tahunPajak']?.toString();
    final tahunPajak = (rawTahun != null && rawTahun.isNotEmpty)
        ? rawTahun
        : null;

    return DhkpManifestConfig(
      kecamatanCode: kecCode3,
      kelurahanCode: kelCode3,
      kecamatanName: kecName,
      desaName: desaName,
      kantorLat: kantorLat,
      kantorLng: kantorLng,
      dusuns: dusuns,
      tahunPajak: tahunPajak,
    );
  }
}
