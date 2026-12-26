import 'dart:io';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../google_auth_service.dart';
import '../user_friendly_error.dart';
import '../wilayah/wilayah_selection_controller.dart';
import '../wilayah/wilayah_selector_form.dart';
import 'startup_onboarding_coordinator.dart';

/// Indikator progres 3 langkah wizard setup awal (Sambutan, Wilayah Kerja, Master DHKP).
class StartupStepIndicator extends StatelessWidget {
  final int currentStep;

  const StartupStepIndicator({super.key, required this.currentStep});

  static const _stepLabels = ['Sambutan', 'Wilayah Kerja', 'Master DHKP'];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(_stepLabels.length, (index) {
              final isCurrent = currentStep == index;
              final isPassed = currentStep > index;

              return Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? colorScheme.primaryContainer
                              : isPassed
                              ? colorScheme.secondaryContainer.withValues(
                                  alpha: 0.6,
                                )
                              : colorScheme.surfaceContainerHighest.withValues(
                                  alpha: 0.5,
                                ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isCurrent
                                ? colorScheme.primary
                                : Colors.transparent,
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isCurrent
                                    ? colorScheme.primary
                                    : isPassed
                                    ? colorScheme.secondary
                                    : colorScheme.outline.withValues(
                                        alpha: 0.3,
                                      ),
                              ),
                              child: Center(
                                child: isPassed
                                    ? Icon(
                                        Icons.check,
                                        size: 14,
                                        color: colorScheme.onSecondary,
                                      )
                                    : Text(
                                        '${index + 1}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: isCurrent
                                              ? colorScheme.onPrimary
                                              : colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _stepLabels[index],
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isCurrent
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  color: isCurrent
                                      ? colorScheme.primary
                                      : colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (index < _stepLabels.length - 1) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: colorScheme.outlineVariant,
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

/// Tajuk seksi seragam untuk setiap langkah formulir onboarding.
class StartupSectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const StartupSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: colorScheme.onPrimaryContainer, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Langkah 1: Sapaan Hangat ("Sampurasun!"), sorotan fitur, serta opsi masuk Google / manual.
class StartupGreetingStep extends StatelessWidget {
  final Animation<double> pulseAnimation;
  final bool googleSigningIn;
  final String? googleStatusText;
  final VoidCallback onGoogleSignIn;
  final VoidCallback onCancelGoogleSignIn;
  final VoidCallback onStartManual;

  const StartupGreetingStep({
    super.key,
    required this.pulseAnimation,
    required this.googleSigningIn,
    required this.googleStatusText,
    required this.onGoogleSignIn,
    required this.onCancelGoogleSignIn,
    required this.onStartManual,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 10),
              ScaleTransition(
                scale: pulseAnimation,
                child: Container(
                  width: 100,
                  height: 100,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colorScheme.primaryContainer.withValues(alpha: 0.5),
                    boxShadow: [
                      BoxShadow(
                        color: colorScheme.primary.withValues(alpha: 0.15),
                        blurRadius: 24,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: Image.asset(
                    'logo/kabupaten-cianjur.png',
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.account_balance_rounded,
                      size: 54,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Sampurasun!',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.primary,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Selamat Datang di Cek PBB Cianjur',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Aplikasi pendamping cerdas untuk kolektor, staf desa, dan warga dalam memeriksa ketetapan, memantau realisasi pembayaran, dan mengelola piutang PBB-P2 se-Kabupaten Cianjur.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 24),

              _FeatureHighlightCard(
                icon: Icons.domain_verification_rounded,
                iconColor: Colors.teal.shade600,
                title: 'Multi-Desa & Multi-Kecamatan (32 Kecamatan)',
                subtitle:
                    'Siap digunakan langsung untuk desa mana pun di Kabupaten Cianjur dengan katalog kode wilayah NOP resmi.',
              ),
              const SizedBox(height: 10),
              _FeatureHighlightCard(
                icon: Icons.table_view_rounded,
                iconColor: Colors.indigo.shade600,
                title: 'Otomatisasi Pembagian Blok & DHKP',
                subtitle:
                    'Pembagian dusun dan blok wilayah otomatis terbaca saat berkas DHKP dimuat ke sistem lokal.',
              ),
              const SizedBox(height: 10),
              _FeatureHighlightCard(
                icon: Icons.bolt_rounded,
                iconColor: Colors.amber.shade800,
                title: 'Cepat & Fleksibel Tanpa Hambatan',
                subtitle:
                    'Dapat langsung digunakan memeriksa tagihan online walau berkas DHKP belum diunggah.',
              ),

              if (isMobilePlatform) ...[
                const SizedBox(height: 16),
                const _MobilePermissionsInfoCard(),
              ],

              const SizedBox(height: 28),
              if (GoogleAuthService.instance.isSupportedPlatform) ...[
                FilledButton.icon(
                  key: const ValueKey('btn_google_signin_wizard'),
                  onPressed: googleSigningIn ? null : onGoogleSignIn,
                  icon: googleSigningIn
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const FaIcon(FontAwesomeIcons.google, size: 17),
                  label: Text(
                    googleSigningIn
                        ? (googleStatusText ?? 'Menghubungkan akun Google...')
                        : 'Masuk dengan Akun Google',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Otomatis memulihkan tema, kunci cadangan, dan data DHKP dari Google Drive jika tersedia.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
              ],

              OutlinedButton.icon(
                key: const ValueKey('btn_mulai_wizard'),
                onPressed: googleSigningIn
                    ? onCancelGoogleSignIn
                    : onStartManual,
                icon: Icon(
                  googleSigningIn
                      ? Icons.close_rounded
                      : Icons.arrow_forward_rounded,
                ),
                label: Text(
                  googleSigningIn
                      ? 'Batalkan Login Google'
                      : 'Lewati & Konfigurasi Manual',
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

/// Langkah 2: Identitas Wilayah Kerja Administratif (Deteksi Lokasi + WilayahSelectorForm).
class StartupWilayahStep extends StatelessWidget {
  final WilayahSelectionController wilayahController;
  final bool isStandaloneSettings;
  final bool isDetectingLocation;
  final VoidCallback onAutoDetectLocation;
  final VoidCallback onBack;
  final VoidCallback onNext;

  const StartupWilayahStep({
    super.key,
    required this.wilayahController,
    required this.isStandaloneSettings,
    required this.isDetectingLocation,
    required this.onAutoDetectLocation,
    required this.onBack,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const StartupSectionHeader(
                icon: Icons.domain_rounded,
                title: '1. Identitas Wilayah Administratif',
                subtitle:
                    'Pilih kecamatan dan desa/kelurahan resmi tempat Anda bertugas di Kabupaten Cianjur.',
              ),
              const SizedBox(height: 16),

              // Banner Deteksi Lokasi Otomatis
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      colorScheme.primaryContainer.withValues(alpha: 0.5),
                      colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: colorScheme.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.my_location_rounded,
                            color: colorScheme.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Deteksi Otomatis Lokasi Kerja',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isMobilePlatform
                          ? 'Aktifkan lokasi untuk mengisi Kecamatan dan Desa kerja Anda secara otomatis.'
                          : 'Deteksi otomatis Kecamatan dan Desa kerja melalui perkiraan jaringan internet.',
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      key: const ValueKey('btn_auto_detect_location'),
                      onPressed: isDetectingLocation
                          ? null
                          : onAutoDetectLocation,
                      icon: isDetectingLocation
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.gps_fixed_rounded, size: 16),
                      label: Text(
                        isDetectingLocation
                            ? 'Mendeteksi Posisi...'
                            : 'Deteksi Lokasi Saya Sekarang',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),

              Card(
                elevation: 0,
                color: colorScheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: WilayahSelectorForm(
                    controller: wilayahController,
                    keyPrefix: '',
                    replaceDropdownWhenManual: false,
                    richPrefixPreview: true,
                  ),
                ),
              ),

              const SizedBox(height: 28),
              Row(
                children: [
                  if (!isStandaloneSettings) ...[
                    Expanded(
                      flex: 1,
                      child: OutlinedButton.icon(
                        onPressed: onBack,
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: const Text('Kembali'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    flex: 2,
                    child: ListenableBuilder(
                      listenable: wilayahController,
                      builder: (context, _) {
                        return FilledButton.icon(
                          key: const ValueKey('btn_lanjut_ke_dhkp'),
                          onPressed: wilayahController.isValid ? onNext : null,
                          icon: const Icon(Icons.arrow_forward_rounded),
                          label: const Text('Lanjut ke Data DHKP'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

/// Langkah 3: Pemilihan berkas Master DHKP (opsional) atau pemulihan cadangan Google Drive.
class StartupDhkpStep extends StatelessWidget {
  final CloudBackupCandidate? cloudBackup;
  final File? pickedDhkpFile;
  final bool saving;
  final String? statusMessage;
  final VoidCallback onPickFile;
  final VoidCallback onClearPickedFile;
  final VoidCallback onBack;
  final VoidCallback onPrimaryAction;
  final VoidCallback onSkipImportAction;

  const StartupDhkpStep({
    super.key,
    required this.cloudBackup,
    required this.pickedDhkpFile,
    required this.saving,
    required this.statusMessage,
    required this.onPickFile,
    required this.onClearPickedFile,
    required this.onBack,
    required this.onPrimaryAction,
    required this.onSkipImportAction,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasCloud = cloudBackup != null;
    final hasFile = pickedDhkpFile != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StartupSectionHeader(
                icon: Icons.table_chart_rounded,
                title: hasCloud
                    ? '2. Pilih DHKP Baru atau Cadangan Google'
                    : '2. Data Master DHKP (Ketetapan SPPT)',
                subtitle: hasCloud
                    ? 'Cadangan ditemukan di Google Drive. Unggah DHKP baru jika wilayah berbeda, atau lewati untuk memuat cadangan seutuhnya.'
                    : 'Muat berkas DHKP resmi (.xlsx, .csv, atau .dat). Bagian ini opsional — dapat dilewati dan diimpor nanti.',
              ),
              if (hasCloud) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.green.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.cloud_done_outlined,
                        color: Colors.green,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cadangan Google Drive Tersedia',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: Colors.green.shade800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${cloudBackup!.driveItem.name}'
                              '${cloudBackup!.wilayahLabel != null ? ' (${cloudBackup!.wilayahLabel})' : ''}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),

              Card(
                elevation: 0,
                color: colorScheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: onPickFile,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 24,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: hasFile
                                  ? colorScheme.primary
                                  : colorScheme.outlineVariant,
                              width: hasFile ? 1.5 : 1.0,
                            ),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                hasFile
                                    ? Icons.task_alt_rounded
                                    : Icons.cloud_upload_outlined,
                                size: 38,
                                color: hasFile
                                    ? colorScheme.primary
                                    : colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                hasFile
                                    ? 'Berkas DHKP Terpilih'
                                    : 'Pilih Berkas DHKP (Excel / CSV / DAT)',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                hasFile
                                    ? 'Ketuk untuk mengganti berkas yang dipilih'
                                    : 'Mendukung format .xlsx, .xls, .csv, .dat, .dkhp',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (hasFile) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.insert_drive_file_outlined,
                                size: 20,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  friendlyFileName(pickedDhkpFile!.path),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: onClearPickedFile,
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.5,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Jika belum memiliki berkas DHKP, Anda dapat langsung melanjutkan. Fitur pencarian NOP online tetap berfungsi!',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colorScheme.onSurfaceVariant,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 28),
              if (saving) ...[
                Center(
                  child: Column(
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 14),
                      Text(
                        statusMessage ?? 'Memproses...',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      flex: 1,
                      child: OutlinedButton.icon(
                        onPressed: onBack,
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: const Text('Kembali'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        key: const ValueKey('btn_simpan_selesai'),
                        onPressed: onPrimaryAction,
                        icon: Icon(
                          hasCloud && !hasFile
                              ? Icons.cloud_download_rounded
                              : Icons.rocket_launch_rounded,
                        ),
                        label: Text(
                          hasFile
                              ? (hasCloud
                                    ? 'Gunakan DHKP Baru'
                                    : 'Impor DHKP & Mulai')
                              : (hasCloud
                                    ? 'Muat Data Cadangan & Mulai'
                                    : 'Simpan & Mulai Aplikasi'),
                        ),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (hasFile) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const ValueKey('btn_lewati_dhkp'),
                    onPressed: onSkipImportAction,
                    icon: Icon(
                      hasCloud
                          ? Icons.cloud_download_outlined
                          : Icons.skip_next_rounded,
                    ),
                    label: Text(
                      hasCloud
                          ? 'Lewati Impor & Muat Data Cadangan'
                          : 'Lewati Impor & Selesaikan',
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureHighlightCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;

  const _FeatureHighlightCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MobilePermissionsInfoCard extends StatelessWidget {
  const _MobilePermissionsInfoCard();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, color: colorScheme.primary, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Izin Akses Aplikasi',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const _PermissionInfoRow(
            icon: Icons.notifications_active_outlined,
            title: 'Notifikasi',
            desc: 'Pengingat jatuh tempo PBB & info sinkronisasi data.',
          ),
          const SizedBox(height: 8),
          const _PermissionInfoRow(
            icon: Icons.folder_open_rounded,
            title: 'Penyimpanan',
            desc: 'Membaca paket DHKP (.dkhp/Excel) & ekspor laporan PDF.',
          ),
          const SizedBox(height: 8),
          const _PermissionInfoRow(
            icon: Icons.location_on_outlined,
            title: 'Lokasi GPS',
            desc: 'Deteksi otomatis wilayah kerja & titik objek pajak di peta.',
          ),
        ],
      ),
    );
  }
}

class _PermissionInfoRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String desc;

  const _PermissionInfoRow({
    required this.icon,
    required this.title,
    required this.desc,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
              Text(
                desc,
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
