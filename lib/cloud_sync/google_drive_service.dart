import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../google_auth_service.dart';
import '../google_drive_backup_policy.dart';
import 'google_account_store.dart';

/// Representasi item berkas atau folder di Google Drive.
class GoogleDriveItem {
  final String id;
  final String name;
  final int size;
  final DateTime? modifiedTime;
  final String mimeType;
  final bool isFolder;

  const GoogleDriveItem({
    required this.id,
    required this.name,
    this.size = 0,
    this.modifiedTime,
    this.mimeType = '',
    this.isFolder = false,
  });

  String get formattedSize {
    if (isFolder) return 'Folder';
    if (size <= 0) return '';
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get formattedModifiedDate {
    if (modifiedTime == null) return '';
    final dt = modifiedTime!.toLocal();
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${p2(dt.day)}/${p2(dt.month)}/${dt.year} ${p2(dt.hour)}:${p2(dt.minute)}';
  }
}

/// Kontrak abstrak klien penyimpanan cloud untuk operasi folder, berkas cadangan,
/// dan penyimpanan JSON tersembunyi `appDataFolder`.
abstract interface class CloudDriveClient {
  Future<String?> findFolder(String folderName, {String? parentFolderId});
  Future<String?> createFolder(String folderName, {String? parentFolderId});
  Future<String?> ensureDedicatedFolder({
    String folderName = GoogleDriveBackupPolicy.dedicatedFolderName,
  });
  Future<String?> ensureBackupSubfolder({String? parentFolderId});
  Future<String?> uploadFile({
    required File file,
    String? folderId,
    String? customFileName,
    String mimeType = 'application/octet-stream',
  });
  Future<List<GoogleDriveItem>> listDkhpFiles({String? folderId});
  Future<File> downloadFile({
    required String fileId,
    required String fileName,
    void Function(int received, int total)? onProgress,
  });
  Future<File> downloadFromPublicId(
    String fileId, {
    String? fileName,
    void Function(int received, int total)? onProgress,
  });
  Future<Map<String, dynamic>?> readAppDataJson(String fileName);
  Future<bool> writeAppDataJson(String fileName, Map<String, dynamic> payload);
}

/// Service komunikasi langsung ke Google Drive API v3 (REST API resmi) dan downloader berkas.
class GoogleDriveService implements CloudDriveClient {
  GoogleDriveService._({GoogleAccountStore? accountStore})
    : _accountStore = accountStore ?? GoogleAccountStore.instance;

  static final instance = GoogleDriveService._();

  static const _driveFilesUrl = 'https://www.googleapis.com/drive/v3/files';
  static const _driveUploadUrl =
      'https://www.googleapis.com/upload/drive/v3/files';
  static const _folderMimeType = 'application/vnd.google-apps.folder';
  static const _supportedExtensions = [
    '.dkhp', '.dhkp', '.dat', '.zip', '.csv', '.xlsx', '.xls', '.txt',
  ];

  final http.Client _httpClient = http.Client();
  final GoogleAccountStore _accountStore;

  @visibleForTesting
  static List<GoogleDriveItem>? mockItems;

  static bool get hasMockItems => mockItems != null;

  @visibleForTesting
  static Future<File> Function(String fileId, String fileName)? mockDownloader;

  @visibleForTesting
  static Future<String?> Function(String folderName, {String? parentFolderId})?
  mockFolderFinder;

  @visibleForTesting
  static Future<String?> Function(String folderName, {String? parentFolderId})?
  mockFolderCreator;

  @visibleForTesting
  static Future<String?> Function({
    required File file,
    String? folderId,
    String? customFileName,
    String mimeType,
  })?
  mockUploader;

  /// Mock penyimpanan in-memory untuk berkas JSON di `appDataFolder` saat pengujian.
  @visibleForTesting
  static Map<String, Map<String, dynamic>>? mockAppDataStore;

  @visibleForTesting
  static void resetForTesting() {
    mockItems = null;
    mockDownloader = null;
    mockFolderFinder = null;
    mockFolderCreator = null;
    mockUploader = null;
    mockAppDataStore = null;
  }

  static String _escapeDriveQueryValue(String value) =>
      value.replaceAll(r'\', r'\\').replaceAll("'", r"\'");

  static String _sanitizeFileName(String name) =>
      name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

  static String _extractDriveErrorMessage(String body, String fallback) {
    try {
      final errJson = json.decode(body);
      if (errJson is Map && errJson['error'] is Map) {
        final m = errJson['error']['message'] as String?;
        if (m != null && m.isNotEmpty) return m;
      }
    } catch (_) {}
    return fallback;
  }

  static ({String boundary, List<int> body}) _buildMultipartRelated({
    required Map<String, dynamic> metadata,
    required List<int> payloadBytes,
    required String payloadContentType,
    required String boundary,
  }) {
    final header = utf8.encode(
      '--$boundary\r\n'
      'Content-Type: application/json; charset=UTF-8\r\n\r\n'
      '${json.encode(metadata)}\r\n'
      '--$boundary\r\n'
      'Content-Type: $payloadContentType\r\n\r\n',
    );
    final footer = utf8.encode('\r\n--$boundary--\r\n');
    return (boundary: boundary, body: <int>[...header, ...payloadBytes, ...footer]);
  }

  Future<http.Response> _postMultipartRelated({
    required Uri uri,
    required Map<String, String> authHeaders,
    required Map<String, dynamic> metadata,
    required List<int> payloadBytes,
    required String payloadContentType,
    required String boundary,
    bool interactiveIfNeeded = false,
    Duration? timeout,
  }) {
    final multipart = _buildMultipartRelated(
      metadata: metadata,
      payloadBytes: payloadBytes,
      payloadContentType: payloadContentType,
      boundary: boundary,
    );
    return _withAuthRetry(
      initialHeaders: authHeaders,
      interactiveIfNeeded: interactiveIfNeeded,
      send: (headers) async {
        final req = http.Request('POST', uri)
          ..headers.addAll(headers)
          ..headers['Content-Type'] =
              'multipart/related; boundary=${multipart.boundary}'
          ..headers['Content-Length'] = multipart.body.length.toString()
          ..bodyBytes = multipart.body;
        final future = _httpClient.send(req);
        final streamed = timeout != null ? await future.timeout(timeout) : await future;
        return http.Response.fromStream(streamed);
      },
    );
  }

  Never _throwForStatus(
    int statusCode, {
    required String operation,
    required String authErrorMessage,
    required String fallbackMessage,
    String? notFoundMessage,
    String? responseBody,
  }) {
    final detail = responseBody != null
        ? ': ${_extractDriveErrorMessage(responseBody, 'status $statusCode')}'
        : '';
    debugPrint('Google Drive $operation failed ($statusCode)$detail');
    if (statusCode == 401 || statusCode == 403) {
      throw Exception(authErrorMessage);
    }
    if (statusCode == 404 && notFoundMessage != null) {
      throw Exception(notFoundMessage);
    }
    throw Exception(fallbackMessage);
  }

  Future<T> _withAuthRetry<T extends http.BaseResponse>({
    required Map<String, String> initialHeaders,
    required Future<T> Function(Map<String, String> headers) send,
    bool interactiveIfNeeded = false,
  }) async {
    var res = await send(initialHeaders);
    if (res.statusCode == 401) {
      final refreshed = await GoogleAuthService.instance.getAuthHeaders(
        interactiveIfNeeded: interactiveIfNeeded,
        forceRefresh: true,
      );
      if (refreshed != null) {
        res = await send(refreshed);
      }
    }
    return res;
  }

  Future<String?> _queryFirstFileId({
    required Map<String, String> authHeaders,
    required Map<String, String> queryParameters,
    Duration? timeout,
  }) async {
    final uri = Uri.parse(
      _driveFilesUrl,
    ).replace(queryParameters: {...queryParameters, 'pageSize': '1'});
    final res = await _withAuthRetry(
      initialHeaders: authHeaders,
      send: (headers) {
        final req = _httpClient.get(uri, headers: headers);
        return timeout != null ? req.timeout(timeout) : req;
      },
    );
    if (res.statusCode != 200) return null;
    final data = json.decode(utf8.decode(res.bodyBytes));
    if (data is Map && data['files'] is List) {
      final files = data['files'] as List;
      if (files.isNotEmpty && files.first is Map) {
        return files.first['id'] as String?;
      }
    }
    return null;
  }

  Future<String?> _ensureFolder(
    String folderName, {
    String? parentFolderId,
  }) async {
    final existingId = await findFolder(
      folderName,
      parentFolderId: parentFolderId,
    );
    if (existingId != null && existingId.isNotEmpty) return existingId;

    final createdId = await createFolder(
      folderName,
      parentFolderId: parentFolderId,
    );
    return (createdId != null && createdId.isNotEmpty) ? createdId : null;
  }

  Future<void> _writeStreamToFile(
    http.StreamedResponse streamedResponse,
    File targetFile, {
    void Function(int received, int total)? onProgress,
  }) async {
    final contentLength = streamedResponse.contentLength ?? 0;
    var receivedBytes = 0;
    final sink = targetFile.openWrite();
    try {
      await for (final chunk in streamedResponse.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (onProgress != null && contentLength > 0) {
          onProgress(receivedBytes, contentLength);
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
  }

  Future<void> _streamPublicUrlToFile(
    Uri url,
    File targetFile, {
    void Function(int received, int total)? onProgress,
  }) async {
    final streamed = await _httpClient.send(http.Request('GET', url));
    await _writeStreamToFile(streamed, targetFile, onProgress: onProgress);
  }

  /// Mencari folder di Google Drive berdasarkan nama.
  @override
  Future<String?> findFolder(
    String folderName, {
    String? parentFolderId,
  }) async {
    if (mockFolderFinder != null) {
      return mockFolderFinder!(folderName, parentFolderId: parentFolderId);
    }
    final authHeaders = await GoogleAuthService.instance.getAuthHeaders();
    if (authHeaders == null) return null;

    final queries = <String>[
      "mimeType = '$_folderMimeType'",
      "name = '${_escapeDriveQueryValue(folderName)}'",
      'trashed = false',
      if (parentFolderId != null && parentFolderId.isNotEmpty)
        "'${_escapeDriveQueryValue(parentFolderId)}' in parents",
    ];

    try {
      return await _queryFirstFileId(
        authHeaders: authHeaders,
        queryParameters: {'q': queries.join(' and '), 'fields': 'files(id, name)'},
        timeout: const Duration(seconds: 15),
      );
    } catch (e) {
      debugPrint('findFolder error: $e');
      return null;
    }
  }

  /// Membuat folder baru di Google Drive pengguna.
  @override
  Future<String?> createFolder(
    String folderName, {
    String? parentFolderId,
  }) async {
    if (mockFolderCreator != null) {
      return mockFolderCreator!(folderName, parentFolderId: parentFolderId);
    }
    final authHeaders = await GoogleAuthService.instance.getAuthHeaders();
    if (authHeaders == null) return null;

    final encodedBody = json.encode(<String, dynamic>{
      'name': folderName,
      'mimeType': _folderMimeType,
      if (parentFolderId != null && parentFolderId.isNotEmpty)
        'parents': [parentFolderId],
    });

    try {
      final res = await _withAuthRetry(
        initialHeaders: authHeaders,
        send: (headers) => _httpClient
            .post(
              Uri.parse(_driveFilesUrl),
              headers: {
                ...headers,
                'Content-Type': 'application/json; charset=UTF-8',
              },
              body: encodedBody,
            )
            .timeout(const Duration(seconds: 15)),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        final data =
            json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        return data['id'] as String?;
      }
      debugPrint('createFolder failed (${res.statusCode}): ${res.body}');
    } catch (e) {
      debugPrint('createFolder error: $e');
    }
    return null;
  }

  /// Memastikan folder khusus "Cek PBB Cianjur" ada di Google Drive pengguna.
  @override
  Future<String?> ensureDedicatedFolder({
    String folderName = GoogleDriveBackupPolicy.dedicatedFolderName,
  }) async {
    try {
      final folderId = await _ensureFolder(folderName);
      if (folderId != null) {
        await _accountStore.setGoogleDriveFolderId(folderId);
      }
      return folderId;
    } catch (e) {
      debugPrint('ensureDedicatedFolder error: $e');
      return null;
    }
  }

  /// Memastikan subfolder "backup" ada di dalam folder utama Google Drive.
  @override
  Future<String?> ensureBackupSubfolder({String? parentFolderId}) async {
    try {
      final parentId = (parentFolderId != null && parentFolderId.isNotEmpty)
          ? parentFolderId
          : await ensureDedicatedFolder();
      if (parentId == null || parentId.isEmpty) return null;
      return await _ensureFolder('backup', parentFolderId: parentId);
    } catch (e) {
      debugPrint('ensureBackupSubfolder error: $e');
      return null;
    }
  }

  /// Mengunggah berkas ke Google Drive (ke dalam folder khusus atau folder bersama).
  @override
  Future<String?> uploadFile({
    required File file,
    String? folderId,
    String? customFileName,
    String mimeType = 'application/octet-stream',
  }) async {
    if (mockUploader != null) {
      return mockUploader!(
        file: file,
        folderId: folderId,
        customFileName: customFileName,
        mimeType: mimeType,
      );
    }

    final authHeaders = await GoogleAuthService.instance.getAuthHeaders(
      interactiveIfNeeded: true,
    );
    if (authHeaders == null) {
      throw Exception(
        'Akun Google belum terhubung atau sesi berakhir. Silakan masuk kembali.',
      );
    }

    final targetFolderId = (folderId != null && folderId.isNotEmpty)
        ? folderId
        : await ensureDedicatedFolder();
    final res = await _postMultipartRelated(
      uri: Uri.parse('$_driveUploadUrl?uploadType=multipart&fields=id,name,size'),
      authHeaders: authHeaders,
      interactiveIfNeeded: true,
      timeout: const Duration(seconds: 45),
      metadata: <String, dynamic>{
        'name': customFileName ?? file.uri.pathSegments.last,
        if (targetFolderId != null && targetFolderId.isNotEmpty)
          'parents': [targetFolderId],
      },
      payloadBytes: await file.readAsBytes(),
      payloadContentType: mimeType,
      boundary: '----BoundaryUpload${DateTime.now().millisecondsSinceEpoch}',
    );

    if (res.statusCode == 200 || res.statusCode == 201) {
      final resData =
          json.decode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      return resData['id'] as String?;
    }
    _throwForStatus(
      res.statusCode,
      operation: 'upload',
      responseBody: res.body,
      authErrorMessage:
          'Akses unggah ke Google Drive belum diizinkan atau sesi berakhir. Silakan hubungkan ulang Akun Google Anda.',
      fallbackMessage:
          'Gagal mengunggah berkas ke Google Drive. Periksa koneksi internet Anda lalu coba lagi.',
    );
  }

  static bool isSupportedDkhpFileName(String name, {bool isFolder = false}) =>
      isFolder || _supportedExtensions.any(name.trim().toLowerCase().endsWith);

  List<GoogleDriveItem> _parseDriveItems(Map<String, dynamic> data) {
    final files = data['files'];
    if (files is! List) return const [];
    final items = <GoogleDriveItem>[];
    for (final item in files) {
      if (item is! Map) continue;
      final name = item['name'] as String? ?? '';
      final mime = item['mimeType'] as String? ?? '';
      final isFolder = mime == _folderMimeType;
      if (!isSupportedDkhpFileName(name, isFolder: isFolder)) continue;
      items.add(
        GoogleDriveItem(
          id: item['id'] as String? ?? '',
          name: name,
          size: int.tryParse(item['size']?.toString() ?? '') ?? 0,
          modifiedTime: DateTime.tryParse(item['modifiedTime']?.toString() ?? ''),
          mimeType: mime,
          isFolder: isFolder,
        ),
      );
    }
    return items;
  }

  void _collectItemsById(
    Map<String, GoogleDriveItem> target,
    List<int> responseBytes, {
    bool overwrite = true,
  }) {
    final decoded =
        json.decode(utf8.decode(responseBytes)) as Map<String, dynamic>;
    for (final item in _parseDriveItems(decoded)) {
      if (item.id.isEmpty) continue;
      if (overwrite) {
        target[item.id] = item;
      } else {
        target.putIfAbsent(item.id, () => item);
      }
    }
  }

  /// Mengambil daftar berkas DHKP (.dhkp / .dkhp) dan data tabel dari Google Drive pengguna.
  @override
  Future<List<GoogleDriveItem>> listDkhpFiles({String? folderId}) async {
    if (mockItems != null) return mockItems!;

    var authHeaders = await GoogleAuthService.instance.getAuthHeaders(
      interactiveIfNeeded: true,
    );
    if (authHeaders == null) return [];

    final targetFolderId = (folderId != null && folderId.isNotEmpty)
        ? folderId
        : await ensureDedicatedFolder();
    final queries = <String>[
      'trashed = false',
      if (targetFolderId != null && targetFolderId.isNotEmpty)
        "'${_escapeDriveQueryValue(targetFolderId)}' in parents",
    ];
    final uri = Uri.parse(_driveFilesUrl).replace(
      queryParameters: {
        'q': queries.join(' and '),
        'pageSize': '50',
        'fields': 'files(id, name, mimeType, size, modifiedTime)',
        'orderBy': 'folder desc, modifiedTime desc',
      },
    );

    try {
      final response = await _withAuthRetry(
        initialHeaders: authHeaders,
        interactiveIfNeeded: true,
        send: (headers) {
          authHeaders = headers;
          return _httpClient
              .get(uri, headers: headers)
              .timeout(const Duration(seconds: 20));
        },
      );
      if (response.statusCode != 200) {
        _throwForStatus(
          response.statusCode,
          operation: 'list',
          responseBody: response.body,
          authErrorMessage:
              'Akses folder Google Drive belum diizinkan atau sesi berakhir. Silakan hubungkan ulang Akun Google atau pilih berkas dari penyimpanan perangkat.',
          fallbackMessage:
              'Belum dapat memuat daftar berkas dari Google Drive. Silakan coba lagi atau pilih berkas dari penyimpanan perangkat.',
        );
      }

      final itemsById = <String, GoogleDriveItem>{};
      _collectItemsById(itemsById, response.bodyBytes);

      // Di level utama, cari juga berkas .dhkp/.dkhp di luar folder ID baru agar selalu terdeteksi.
      if (folderId == null || folderId.isEmpty) {
        try {
          final fallbackUri = Uri.parse(_driveFilesUrl).replace(
            queryParameters: {
              'q':
                  "trashed = false and mimeType != '$_folderMimeType' and (name contains '.dhkp' or name contains '.dkhp' or name contains 'dhkp' or name contains 'dkhp')",
              'pageSize': '50',
              'fields': 'files(id, name, mimeType, size, modifiedTime)',
              'orderBy': 'modifiedTime desc',
            },
          );
          final fallbackRes = await _httpClient
              .get(fallbackUri, headers: authHeaders)
              .timeout(const Duration(seconds: 12));
          if (fallbackRes.statusCode == 200) {
            _collectItemsById(itemsById, fallbackRes.bodyBytes, overwrite: false);
          }
        } catch (_) {}
      }

      return itemsById.values.toList();
    } catch (e) {
      debugPrint('Gagal mengambil daftar berkas Google Drive: $e');
      rethrow;
    }
  }

  /// Mengunduh berkas Google Drive ke direktori sementara lokal via REST API v3.
  @override
  Future<File> downloadFile({
    required String fileId,
    required String fileName,
    void Function(int received, int total)? onProgress,
  }) async {
    if (mockDownloader != null) return mockDownloader!(fileId, fileName);

    final authHeaders = await GoogleAuthService.instance.getAuthHeaders(
      interactiveIfNeeded: true,
    );
    if (authHeaders == null) {
      return downloadFromPublicId(
        fileId,
        fileName: fileName,
        onProgress: onProgress,
      );
    }

    final tempDir = await getTemporaryDirectory();
    final targetFile = File('${tempDir.path}/gdrive_${_sanitizeFileName(fileName)}');
    final url = Uri.parse('$_driveFilesUrl/$fileId?alt=media');

    final streamedResponse = await _withAuthRetry(
      initialHeaders: authHeaders,
      interactiveIfNeeded: true,
      send: (headers) =>
          _httpClient.send(http.Request('GET', url)..headers.addAll(headers)),
    );
    if (streamedResponse.statusCode != 200) {
      _throwForStatus(
        streamedResponse.statusCode,
        operation: 'download',
        authErrorMessage:
            'Berkas tidak dapat diakses. Pastikan Akun Google terhubung atau izin berbagi berkas sudah aktif.',
        notFoundMessage: 'Berkas tidak ditemukan di Google Drive.',
        fallbackMessage:
            'Gagal mengunduh berkas dari Google Drive. Silakan coba lagi.',
      );
    }

    await _writeStreamToFile(streamedResponse, targetFile, onProgress: onProgress);
    return targetFile;
  }

  /// Mengunduh berkas dari link atau ID publik Google Drive.
  @override
  Future<File> downloadFromPublicId(
    String fileId, {
    String? fileName,
    void Function(int received, int total)? onProgress,
  }) async {
    if (mockDownloader != null) {
      return mockDownloader!(fileId, fileName ?? 'file.dkhp');
    }

    final tempDir = await getTemporaryDirectory();
    final rawName = (fileName != null && fileName.isNotEmpty)
        ? fileName
        : 'dkhp_drive_$fileId.dkhp';
    final targetFile = File('${tempDir.path}/${_sanitizeFileName(rawName)}');

    await _streamPublicUrlToFile(
      Uri.parse('https://drive.google.com/uc?export=download&id=$fileId&confirm=t'),
      targetFile,
      onProgress: onProgress,
    );

    // Periksa jika respons merupakan halaman HTML peringatan scan virus Google
    if (await targetFile.exists() && await targetFile.length() < 50000) {
      final content = utf8.decode(
        await targetFile.readAsBytes(),
        allowMalformed: true,
      );
      if (content.contains('<html') &&
          (content.contains('confirm=') ||
              content.contains('uc-download-link'))) {
        final confirmCode = RegExp(
          r'confirm=([0-9a-zA-Z_-]+)',
        ).firstMatch(content)?.group(1);
        if (confirmCode != null) {
          await _streamPublicUrlToFile(
            Uri.parse(
              'https://drive.google.com/uc?export=download&confirm=$confirmCode&id=$fileId',
            ),
            targetFile,
            onProgress: onProgress,
          );
        }
      }
    }

    return targetFile;
  }

  Future<String?> _findAppDataFileId(
    String fileName,
    Map<String, String> authHeaders,
  ) => _queryFirstFileId(
    authHeaders: authHeaders,
    queryParameters: {
      'spaces': GoogleDriveBackupPolicy.appDataFolderId,
      'q': "name = '${_escapeDriveQueryValue(fileName)}' and trashed = false",
      'fields': 'files(id, modifiedTime)',
      'orderBy': 'modifiedTime desc',
    },
  );

  /// Membaca berkas JSON tersembunyi dari Google Drive `appDataFolder`.
  @override
  Future<Map<String, dynamic>?> readAppDataJson(String fileName) async {
    if (mockAppDataStore != null) {
      final entry = mockAppDataStore![fileName];
      return entry == null ? null : Map<String, dynamic>.from(entry);
    }
    final authHeaders = await GoogleAuthService.instance.getAuthHeaders();
    if (authHeaders == null) return null;

    try {
      final fileId = await _findAppDataFileId(fileName, authHeaders);
      if (fileId == null || fileId.isEmpty) return null;

      final downloadUri = Uri.parse(
        '$_driveFilesUrl/${Uri.encodeComponent(fileId)}?alt=media',
      );
      final res = await _withAuthRetry(
        initialHeaders: authHeaders,
        send: (headers) => _httpClient.get(downloadUri, headers: headers),
      );
      if (res.statusCode != 200 || res.body.trim().isEmpty) return null;
      final decoded = json.decode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return null;
    } catch (e) {
      debugPrint('GoogleDriveService.readAppDataJson($fileName) error: $e');
      return null;
    }
  }

  /// Menulis atau memperbarui berkas JSON tersembunyi di Google Drive `appDataFolder`.
  @override
  Future<bool> writeAppDataJson(
    String fileName,
    Map<String, dynamic> payload,
  ) async {
    if (mockAppDataStore != null) {
      mockAppDataStore![fileName] = Map<String, dynamic>.from(payload);
      return true;
    }
    final authHeaders = await GoogleAuthService.instance.getAuthHeaders();
    if (authHeaders == null) return false;

    try {
      final jsonText = json.encode(payload);
      final existingId = await _findAppDataFileId(fileName, authHeaders);

      if (existingId != null && existingId.isNotEmpty) {
        final patchUri = Uri.parse(
          '$_driveUploadUrl/${Uri.encodeComponent(existingId)}?uploadType=media',
        );
        final res = await _withAuthRetry(
          initialHeaders: authHeaders,
          send: (headers) => _httpClient.patch(
            patchUri,
            headers: {
              ...headers,
              'Content-Type': 'application/json; charset=utf-8',
            },
            body: jsonText,
          ),
        );
        return res.statusCode == 200;
      }

      final res = await _postMultipartRelated(
        uri: Uri.parse('$_driveUploadUrl?uploadType=multipart'),
        authHeaders: authHeaders,
        metadata: {
          'name': fileName,
          'parents': [GoogleDriveBackupPolicy.appDataFolderId],
          'mimeType': 'application/json',
        },
        payloadBytes: utf8.encode(jsonText),
        payloadContentType: 'application/json; charset=UTF-8',
        boundary: 'cpbb_appdata_boundary_v1',
      );
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('GoogleDriveService.writeAppDataJson($fileName) error: $e');
      return false;
    }
  }
}
