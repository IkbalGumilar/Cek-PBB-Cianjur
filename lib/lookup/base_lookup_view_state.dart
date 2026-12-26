import 'package:material_ui/material_ui.dart';

import '../feature_tour/feature_tour.dart';
import '../user_friendly_error.dart';

/// Kontrak polimorfik untuk setiap tab layanan publik di dalam `MainShell`.
///
/// Menyatukan aksi panduan fitur (`showTour`), pembersihan data sesi sensitif
/// (`clearSessionData`), dan navigasi tombol kembali (`handleBack`) tanpa
/// perlu percabangan imperatif per-layanan di shell utama.
abstract interface class LookupTabController {
  /// Memutar ulang panduan fitur untuk tab aktif.
  void showTour();

  /// Menghapus data sesi sementara yang bersifat sensitif dari memori.
  void clearSessionData();

  /// Menangani tombol kembali perangkat. Mengembalikan `true` jika tab sudah
  /// menangani aksi secara internal (misal kembali ke form atau gulir ke atas).
  bool handleBack();
}

/// Kelas dasar (Template Method) bagi seluruh state tab layanan publik.
///
/// Mengelola transisi `isActive`, pembersihan otomatis saat berpindah tab atau
/// aplikasi masuk latar belakang (`WidgetsBindingObserver`), penyusunan langkah
/// panduan (termasuk penyisipan otomatis langkah Kontak Darurat 112), serta
/// perilaku default tombol kembali (gulir ke puncak halaman).
abstract class BaseLookupViewState<W extends StatefulWidget> extends State<W>
    with WidgetsBindingObserver
    implements LookupTabController {
  /// Apakah tab ini sedang aktif ditampilkan pada shell utama.
  bool get isTabActive;

  /// Menentukan apakah [oldWidget] sebelumnya berstatus aktif.
  bool wasTabActive(W oldWidget);

  /// Identifier unik panduan untuk [FeatureTourController].
  String get tourId;

  /// Kunci FAB Kontak Darurat 112 (jika tersedia di platform seluler).
  GlobalKey? get emergencyFabKey => null;

  /// Apakah sesi harus dibersihkan otomatis saat tab tidak aktif atau aplikasi dijeda.
  bool get clearSessionOnDeactivate => false;

  /// Apakah panduan otomatis dijalankan pada [initState] saat tab langsung aktif.
  bool get autoStartTourOnInit => true;

  /// Apakah kondisi layar saat ini siap untuk memulai panduan.
  bool get canAutoStartTour => true;

  /// Menentukan apakah panduan otomatis pertama kali menggunakan mode penuh.
  bool get autoTourFullMode => true;

  /// ScrollController opsional untuk perilaku default [handleBack] (gulir ke puncak).
  ScrollController? get lookupScrollController => null;

  /// Callback registrasi kontroler opsional ke host shell.
  ValueChanged<LookupTabController>? get controllerRegistrar => null;

  /// Callback kompatibilitas lama untuk registrasi `showTour`.
  ValueChanged<VoidCallback>? get legacyTourRegistrar => null;

  /// Template method: daftar langkah panduan khusus tab turunan.
  List<FeatureTourStep> buildTourSteps({bool fullTour = true});

  /// Langkah panduan tambahan yang ditampilkan setelah langkah Kontak Darurat 112.
  List<FeatureTourStep> buildTrailingTourSteps({bool fullTour = true}) =>
      const [];

  /// Langkah panduan bersama untuk FAB Kontak Darurat 112 (otomatis disisipkan di seluler).
  @protected
  FeatureTourStep? buildEmergencyTourStep() {
    final key = emergencyFabKey;
    if (!isMobilePlatform || key?.currentContext == null) return null;
    return FeatureTourStep(
      targetKey: key!,
      title: 'Kontak Darurat 112 Cianjur',
      description:
          'Akses cepat satu ketuk ke Cianjur Siaga 112, Polres, BPBD, RSUD/PSC 119, Damkar, PLN, SP4N-LAPOR!, serta kontak darurat desa seperti Bidan Desa & Kepala Desa.',
      actionHint:
          'Kontak darurat desa yang Anda tambahkan otomatis tersimpan ke akun Google.',
      icon: Icons.emergency_rounded,
    );
  }

  /// Menggabungkan langkah spesifik tab, langkah Darurat 112 bersama, dan langkah penutup.
  @protected
  List<FeatureTourStep> composeTourSteps({bool fullTour = true}) {
    final emergency = buildEmergencyTourStep();
    return [
      ...buildTourSteps(fullTour: fullTour),
      ?emergency,
      ...buildTrailingTourSteps(fullTour: fullTour),
    ];
  }

  /// Hook saat tab berpindah dari tidak aktif menjadi aktif.
  @protected
  void onTabActivated() {}

  /// Hook saat tab berpindah dari aktif menjadi tidak aktif.
  @protected
  void onTabDeactivated() {
    if (clearSessionOnDeactivate) {
      clearSessionData();
    }
  }

  @override
  void initState() {
    super.initState();
    if (clearSessionOnDeactivate) {
      WidgetsBinding.instance.addObserver(this);
    }
    controllerRegistrar?.call(this);
    legacyTourRegistrar?.call(showTour);
    if (isTabActive && autoStartTourOnInit) {
      maybeStartAutoTour();
    }
  }

  @override
  void didUpdateWidget(covariant W oldWidget) {
    super.didUpdateWidget(oldWidget);
    controllerRegistrar?.call(this);
    legacyTourRegistrar?.call(showTour);

    final wasActive = wasTabActive(oldWidget);
    if (wasActive && !isTabActive) {
      onTabDeactivated();
      return;
    }
    if (!wasActive && isTabActive) {
      onTabActivated();
      maybeStartAutoTour();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (clearSessionOnDeactivate &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached)) {
      clearSessionData();
    }
  }

  @override
  void dispose() {
    if (clearSessionOnDeactivate) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }

  /// Menjalankan panduan otomatis sekali lihat apabila tab aktif dan siap.
  @protected
  void maybeStartAutoTour() {
    if (!mounted || !isTabActive || !canAutoStartTour) return;
    FeatureTourController.startTourIfNeeded(
      context: context,
      tourId: tourId,
      steps: composeTourSteps(fullTour: autoTourFullMode),
    );
  }

  @override
  void showTour() {
    if (!mounted || !canAutoStartTour) return;
    FeatureTourController.showTour(
      context: context,
      tourId: tourId,
      steps: composeTourSteps(fullTour: true),
    );
  }

  @override
  void clearSessionData() {}

  @override
  bool handleBack() {
    final controller = lookupScrollController;
    if (controller != null && controller.hasClients && controller.offset > 20) {
      controller.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
      return true;
    }
    return false;
  }
}
