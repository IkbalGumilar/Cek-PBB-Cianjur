import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_security_service.dart';

/// Pembungkus aman untuk [FilePicker] yang secara otomatis mengaktifkan
/// bypass sementara pada [AppSecurityService] agar layar kunci aplikasi tidak
/// terpicu saat pengguna berpindah ke pemilih berkas bawaan sistem operasi.
abstract final class SafeFilePicker {
  static const Duration _bypassResetDelay = Duration(milliseconds: 600);

  /// Membuka pemilih berkas sistem dengan proteksi bypass kunci sementara.
  static Future<List<PlatformFile>> pickFiles({
    FileType type = FileType.custom,
    List<String>? allowedExtensions,
  }) async {
    AppSecurityService.instance.setTemporaryLockBypass(true);
    try {
      return await FilePicker.pickFiles(
        type: type,
        allowedExtensions: allowedExtensions,
      );
    } finally {
      Future.delayed(_bypassResetDelay, () {
        AppSecurityService.instance.setTemporaryLockBypass(false);
      });
    }
  }

  /// Memilih satu berkas lokal berdasarkan daftar ekstensi yang diizinkan.
  static Future<({File file, String name})?> pickSingleFile({
    required List<String> allowedExtensions,
  }) async {
    final files = await pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
    );
    if (files.isEmpty || files.first.path == null) return null;
    return (file: File(files.first.path!), name: files.first.name);
  }
}

/// Kelas dasar Template Method untuk layar penampil dokumen dalam mode kotak
/// pasir (*sandboxed viewer*).
///
/// Mengelola siklus hidup [AppSecurityService.enterSandboxedViewer] dan
/// [AppSecurityService.exitSandboxedViewer], serta menangani navigasi kembali
/// (`PopScope` dan [SystemNavigator.pop] saat dokumen dibuka dari aplikasi
/// eksternal).
abstract class SandboxedViewerState<T extends StatefulWidget> extends State<T> {
  /// Menandakan apakah penampil dibuka langsung dari intent/aplikasi eksternal.
  bool get isExternalViewer;

  @override
  void initState() {
    super.initState();
    enterSandboxedViewer();
  }

  /// Masuk ke mode kotak pasir penampil dokumen.
  @protected
  void enterSandboxedViewer() {
    AppSecurityService.instance.enterSandboxedViewer();
  }

  /// Keluar dari mode kotak pasir penampil dokumen dan menjalankan kait
  /// pembersihan [onExitSandboxedViewer].
  @protected
  void exitSandboxedViewer() {
    onExitSandboxedViewer();
    AppSecurityService.instance.exitSandboxedViewer();
  }

  /// Kait pembersihan opsional yang dijalankan tepat sebelum keluar dari mode
  /// kotak pasir (misalnya menonaktifkan `FLAG_SECURE`).
  @protected
  void onExitSandboxedViewer() {}

  /// Kait yang dapat di-override subkelas untuk mencegat tombol kembali
  /// (misalnya menutup bilah pencarian). Kembalikan `true` jika aksi kembali
  /// sudah ditangani dan layar tidak perlu ditutup.
  @protected
  bool handleViewerBack() => false;

  /// Menjalankan alur kembali: memeriksa [handleViewerBack] terlebih dahulu,
  /// lalu menutup penampil melalui [exitViewer] jika tidak dicegat.
  @protected
  void handleBackNavigation() {
    if (handleViewerBack()) return;
    exitViewer();
  }

  /// Menutup layar penampil dokumen secara langsung dan membersihkan status
  /// mode kotak pasir.
  @protected
  void exitViewer() {
    exitSandboxedViewer();
    if (isExternalViewer) {
      SystemNavigator.pop();
    } else {
      Navigator.pop(context);
    }
  }

  /// Membungkus konten layar dengan [PopScope] standar untuk penampil kotak
  /// pasir.
  @protected
  Widget buildSandboxedPopScope({required Widget child}) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        handleBackNavigation();
      },
      child: child,
    );
  }

  @override
  void dispose() {
    exitSandboxedViewer();
    super.dispose();
  }
}
