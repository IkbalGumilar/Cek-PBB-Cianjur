import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'main_shell.dart';
import 'services/location_service.dart';
import 'startup/startup_onboarding_coordinator.dart';
import 'startup/startup_steps.dart';
import 'theme_controller.dart';
import 'user_friendly_error.dart';

/// Widget Wizard Interaktif dengan animasi untuk memandu pengguna saat pertama kali
/// membuka aplikasi:
/// - Langkah 1: Sapaan Hangat & Sambutan ("Sampurasun!").
/// - Langkah 2: Identitas Wilayah Kerja Desa (Kecamatan, Desa, dan Kode Awalan NOP 10 Digit).
/// - Langkah 3: Data Master DHKP (Opsional — dapat diunggah atau dilewati) & Mulai Masuk Beranda.
class StartupSetupScreen extends StatefulWidget {
  final ThemeController? themeController;
  final bool isStandaloneSettings;

  const StartupSetupScreen({
    super.key,
    this.themeController,
    this.isStandaloneSettings = false,
  });

  @override
  State<StartupSetupScreen> createState() => _StartupSetupScreenState();
}

class _StartupSetupScreenState extends State<StartupSetupScreen>
    with SingleTickerProviderStateMixin {
  late final StartupOnboardingCoordinator _coordinator;
  late final PageController _pageController;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    final initialStep = widget.isStandaloneSettings ? 1 : 0;
    _coordinator = StartupOnboardingCoordinator(initialStep: initialStep);
    _pageController = PageController(initialPage: initialStep);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();

    _pulseAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutBack),
    );

    unawaited(_coordinator.initialize());
  }

  @override
  void dispose() {
    _pageController.dispose();
    _pulseController.dispose();
    _coordinator.dispose();
    super.dispose();
  }

  void _goToStep(int step) {
    if (step < 0 || step > 2) return;
    _coordinator.setStep(step);
    _pageController.animateToPage(
      step,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOutCubic,
    );
  }

  Future<void> _handleAutoDetectLocation() async {
    final outcome = await _coordinator.detectLocation();
    if (!mounted) return;

    switch (outcome.status) {
      case LocationDetectStatus.permissionDenied:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Izin lokasi belum diberikan. Silakan pilih Kecamatan & Desa secara manual atau aktifkan izin lokasi.',
            ),
            backgroundColor: Color(0xFFD97706),
          ),
        );
      case LocationDetectStatus.success:
        final result = outcome.result!;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.greenAccent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Lokasi terdeteksi (${result.sourceDescription}): Desa ${result.desaName}, Kec. ${result.kecName}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF1E293B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      case LocationDetectStatus.notFound:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isDesktopPlatform
                  ? 'Lokasi tidak dapat dideteksi dari jaringan internet saat ini. Silakan pilih Kecamatan dan Desa secara manual di bawah.'
                  : 'Tidak dapat mendeteksi koordinat wilayah secara presisi. Silakan pilih dari daftar kecamatan di bawah.',
            ),
          ),
        );
      case LocationDetectStatus.error:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gagal mendeteksi lokasi: ${outcome.errorMessage ?? ''}',
            ),
          ),
        );
    }
  }

  Future<void> _handlePickDhkpFile() async {
    final error = await _coordinator.pickDhkpFile();
    if (error != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memilih berkas DHKP: $error')),
      );
    }
  }

  Future<void> _handleGoogleSignInRestore() async {
    final outcome = await _coordinator.signInWithGoogleAndDiscoverBackup();
    if (!mounted) return;

    switch (outcome.status) {
      case GoogleOnboardingStatus.cancelled:
        return;
      case GoogleOnboardingStatus.connectedWithBackup:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Akun Google (${outcome.user!.email}) terhubung & cadangan ditemukan. '
              'Unggah DHKP baru atau lewati untuk memulihkan cadangan.',
            ),
          ),
        );
        _goToStep(2);
      case GoogleOnboardingStatus.connectedNoBackup:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Akun Google (${outcome.user!.email}) terhubung. Tema & pengaturan disinkronkan.',
            ),
          ),
        );
        _goToStep(1);
      case GoogleOnboardingStatus.error:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal masuk akun Google: ${outcome.errorMessage}'),
            backgroundColor: Colors.red[800],
          ),
        );
    }
  }

  Future<bool> _confirmNewDhkpOverride(String newFileName) async {
    if (!mounted) return false;
    final wilayahLabel = _coordinator.cloudBackup?.wilayahLabel;
    final agreeNew = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange),
            SizedBox(width: 8),
            Expanded(child: Text('Perubahan Data DHKP')),
          ],
        ),
        content: Text(
          'Berkas DHKP baru ("$newFileName") memiliki data/wilayah yang berbeda '
          'dari cadangan sebelumnya di akun Google Anda'
          '${wilayahLabel != null ? ' ($wilayahLabel)' : ''}.\n\n'
          'Apakah Anda setuju menggunakan data DHKP baru ini?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Tidak Setuju'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Setuju, Gunakan Data Baru'),
          ),
        ],
      ),
    );
    return agreeNew == true;
  }

  Future<void> _handleRestoreCloudBackup() async {
    final outcome = await _coordinator.restoreCloudBackup();
    if (!mounted) return;
    if (!outcome.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(outcome.errorMessage ?? 'Gagal memulihkan cadangan.'),
          backgroundColor: Colors.red[800],
        ),
      );
      return;
    }
    if (outcome.successMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(outcome.successMessage!),
          backgroundColor: Colors.green[800],
        ),
      );
    }
    _navigateToHome(allowPopStandalone: false);
  }

  Future<void> _handleSaveAndProceed({bool skipDhkpImport = false}) async {
    final fileToImport = skipDhkpImport ? null : _coordinator.pickedDhkpFile;

    if (_coordinator.cloudBackup != null && fileToImport != null) {
      final isDifferent = await _coordinator.isNewDhkpDifferentFromCloud(
        fileToImport,
      );
      if (!mounted) return;
      if (isDifferent) {
        final agreed = await _confirmNewDhkpOverride(
          friendlyFileName(fileToImport.path),
        );
        if (!mounted) return;
        if (!agreed) {
          _coordinator.clearPickedDhkpFile();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Proses unggah DHKP baru dibatalkan.'),
            ),
          );
          return;
        }
      }
    } else if (_coordinator.cloudBackup != null && fileToImport == null) {
      await _handleRestoreCloudBackup();
      return;
    }

    final outcome = await _coordinator.completeSetup(
      skipDhkpImport: skipDhkpImport,
    );
    if (!mounted) return;
    if (!outcome.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            outcome.errorMessage ?? 'Terjadi kendala saat menyimpan.',
          ),
        ),
      );
      return;
    }
    _navigateToHome(allowPopStandalone: true);
  }

  void _navigateToHome({required bool allowPopStandalone}) {
    if (allowPopStandalone &&
        widget.isStandaloneSettings &&
        Navigator.canPop(context)) {
      Navigator.pop(context, true);
      return;
    }
    Navigator.pushReplacement(
      context,
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, _, _) => MainShell(
          themeController: widget.themeController ?? ThemeController(),
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: _coordinator,
      builder: (context, _) {
        final step = _coordinator.currentStep;
        return Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          appBar: AppBar(
            title: Text(
              widget.isStandaloneSettings
                  ? 'Pengaturan Wilayah Kerja'
                  : 'Setup Awal Wilayah Kerja Desa',
            ),
            centerTitle: true,
            elevation: 0,
            backgroundColor: colorScheme.surface,
            foregroundColor: colorScheme.onSurface,
            leading: widget.isStandaloneSettings
                ? const BackButton()
                : step > 0
                ? IconButton(
                    icon: const Icon(Icons.arrow_back_rounded),
                    tooltip: 'Kembali ke langkah sebelumnya',
                    onPressed: () => _goToStep(step - 1),
                  )
                : null,
          ),
          body: SafeArea(
            child: Column(
              children: [
                StartupStepIndicator(currentStep: step),
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      StartupGreetingStep(
                        pulseAnimation: _pulseAnimation,
                        googleSigningIn: _coordinator.googleSigningIn,
                        googleStatusText: _coordinator.googleStatusText,
                        onGoogleSignIn: _handleGoogleSignInRestore,
                        onCancelGoogleSignIn: _coordinator.cancelGoogleSignIn,
                        onStartManual: () {
                          if (isMobilePlatform) {
                            LocationService.instance
                                .requestAllAppPermissions()
                                .ignore();
                          }
                          _goToStep(1);
                        },
                      ),
                      StartupWilayahStep(
                        wilayahController: _coordinator.wilayahController,
                        isStandaloneSettings: widget.isStandaloneSettings,
                        isDetectingLocation: _coordinator.isDetectingLocation,
                        onAutoDetectLocation: _handleAutoDetectLocation,
                        onBack: () => _goToStep(0),
                        onNext: () => _goToStep(2),
                      ),
                      StartupDhkpStep(
                        cloudBackup: _coordinator.cloudBackup,
                        pickedDhkpFile: _coordinator.pickedDhkpFile,
                        saving: _coordinator.saving,
                        statusMessage: _coordinator.statusMessage,
                        onPickFile: _handlePickDhkpFile,
                        onClearPickedFile: _coordinator.clearPickedDhkpFile,
                        onBack: () => _goToStep(1),
                        onPrimaryAction: () {
                          if (_coordinator.pickedDhkpFile != null) {
                            _handleSaveAndProceed();
                          } else if (_coordinator.cloudBackup != null) {
                            _handleRestoreCloudBackup();
                          } else {
                            _handleSaveAndProceed(skipDhkpImport: true);
                          }
                        },
                        onSkipImportAction: () {
                          if (_coordinator.cloudBackup != null) {
                            _handleRestoreCloudBackup();
                          } else {
                            _handleSaveAndProceed(skipDhkpImport: true);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
