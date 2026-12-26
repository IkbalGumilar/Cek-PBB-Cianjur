import 'dart:convert';
import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';

import '../app_storage.dart';
import '../base_preferences_store.dart';

/// Implementasi [Storage] untuk [PersistCookieJar] yang menyimpan cookie sesi
/// Portal Staf secara terenkripsi di Android Keystore / Linux libsecret /
/// Windows DPAPI melalui [BaseSecureStore], bukan berkas plaintext di disk.
///
/// - Inheritance: mewarisi [BaseSecureStore] untuk akses aman lintas platform.
/// - Interface & Polymorphism: mengimplementasikan kontrak [Storage] milik
///   `package:cookie_jar` sehingga langsung kompatibel dengan [PersistCookieJar].
/// - Composition: menerima opsional [legacyDirectoryProvider] untuk membersihkan
///   sisa direktori cookie plaintext dari versi sebelumnya secara terisolasi.
class SecureCookieStorage extends BaseSecureStore implements Storage {
  static const String _keyPrefix = 'staff_portal_cookie_v1_';
  static const String _indexKey = 'staff_portal_cookie_v1_index';

  final Future<Directory?> Function()? _legacyDirectoryProvider;
  bool _initialized = false;

  SecureCookieStorage({
    Future<Directory?> Function()? legacyDirectoryProvider,
  }) : _legacyDirectoryProvider =
           legacyDirectoryProvider ?? _defaultLegacyDirectory;

  static Future<Directory?> _defaultLegacyDirectory() async {
    try {
      final dataDir = await AppStorage.getDataDirectory();
      return Directory('${dataDir.path}/cookies');
    } catch (_) {
      return null;
    }
  }

  String _storageKey(String key) =>
      '$_keyPrefix${base64Url.encode(utf8.encode(key))}';

  Future<Set<String>> _readIndex() async {
    final raw = await readSecure(_indexKey);
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toSet();
      }
    } catch (_) {
      // Abaikan indeks rusak; akan dibangun ulang saat write berikutnya.
    }
    return <String>{};
  }

  Future<void> _writeIndex(Set<String> keys) async {
    if (keys.isEmpty) {
      await deleteSecure(_indexKey);
      return;
    }
    await writeSecure(_indexKey, jsonEncode(keys.toList()));
  }

  Future<void> _purgeLegacyPlaintextDirectory() async {
    final provider = _legacyDirectoryProvider;
    if (provider == null) return;
    try {
      final dir = await provider();
      if (dir != null && await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // Best-effort cleanup agar kegagalan I/O tidak menghalangi login.
    }
  }

  @override
  Future<void> init(bool persistSession, bool ignoreExpires) async {
    if (_initialized) return;
    _initialized = true;
    await _purgeLegacyPlaintextDirectory();
  }

  @override
  Future<String?> read(String key) => readSecure(_storageKey(key));

  @override
  Future<void> write(String key, String value) async {
    final encodedKey = _storageKey(key);
    await writeSecure(encodedKey, value);
    final index = await _readIndex();
    if (index.add(encodedKey)) {
      await _writeIndex(index);
    }
  }

  @override
  Future<void> delete(String key) async {
    final encodedKey = _storageKey(key);
    await deleteSecure(encodedKey);
    final index = await _readIndex();
    if (index.remove(encodedKey)) {
      await _writeIndex(index);
    }
  }

  @override
  Future<void> deleteAll(List<String> keys) async {
    final index = await _readIndex();
    final allTargets = <String>{
      ...index,
      for (final key in keys) _storageKey(key),
    };
    for (final encodedKey in allTargets) {
      await deleteSecure(encodedKey);
    }
    await deleteSecure(_indexKey);
    await _purgeLegacyPlaintextDirectory();
  }
}
