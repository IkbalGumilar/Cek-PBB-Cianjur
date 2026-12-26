import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../google_auth_service.dart';
import '../google_drive_backup_policy.dart';
import '../google_drive_picker_dialog.dart';
import '../incoming_file_service.dart';
import '../unity_lerp_widgets.dart';
import '../user_friendly_error.dart';
import 'backup_operations_coordinator.dart';
import 'google_drive_settings_dialogs.dart';
import 'settings_components.dart';

/// Halaman terpisah untuk pengaturan Pencadangan Data DHKP.
class BackupSettingsScreen extends StatelessWidget {
  const BackupSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SettingsPageScaffold(
      title: 'Pencadangan Data',
      children: [BackupSettingsSection()],
    );
  }
}

/// Widget terpisah untuk pengaturan Pencadangan Data DHKP.
class BackupSettingsSection extends StatefulWidget {
  const BackupSettingsSection({super.key});

  static String frequencyLabel(int days) => switch (days) {
    0 => 'Jangan pernah (Hanya manual)',
    1 => 'Harian (setiap pukul 02.00 pagi)',
    7 => 'Mingguan (setiap 7 hari)',
    14 => 'Setiap 14 hari',
    30 => 'Bulanan (setiap 30 hari)',
    _ => 'Harian (setiap pukul 02.00 pagi)',
  };

  @override
  State<BackupSettingsSection> createState() => _BackupSettingsSectionState();
}

class _BackupSettingsSectionState extends State<BackupSettingsSection> {
  final BackupOperationsCoordinator _coordinator =
      const BackupOperationsCoordinator();

  BackupSettingsSnapshot _snapshot = const BackupSettingsSnapshot();
  bool _isBackingUp = false;
  String _busyMessage = '';

  @override
  void initState() {
    super.initState();
    _loadBackupSettings();
  }

  Future<void> _loadBackupSettings() async {
    final snapshot = await _coordinator.loadSnapshot();
    if (!mounted) return;
    setState(() => _snapshot = snapshot);
  }

  static String frequencyLabel(int days) =>
      BackupSettingsSection.frequencyLabel(days);

  Future<void> _performBackup({bool enforcePreviousDhkpMatch = true}) async {
    setState(() {
      _isBackingUp = true;
      _busyMessage = _snapshot.googleAccount.isNotEmpty
          ? 'Mengecek & menggabungkan data terbaru dari perangkat lain...'
          : 'Menyimpan cadangan perubahan DHKP...';
    });

    final result = await _coordinator.performBackup(
      googleAccount: _snapshot.googleAccount,
      enforcePreviousDhkpMatch: enforcePreviousDhkpMatch,
      onProgress: (msg) {
        if (mounted) setState(() => _busyMessage = msg);
      },
    );

    await _loadBackupSettings();
    if (!mounted) return;
    setState(() {
      _isBackingUp = false;
      _busyMessage = '';
    });

    switch (result) {
      case BackupExecutionSuccess(:final fileSizeBytes, :final cloudStatusSuffix):
        final sizeText = _coordinator.formatBackupFileSize(fileSizeBytes);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Cadangan data DHKP berhasil disimpan ($sizeText).$cloudStatusSuffix',
            ),
            backgroundColor: Colors.green[800],
          ),
        );
      case BackupExecutionDhkpMismatch():
        final startNew = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Wilayah / Data DHKP Berbeda'),
            content: const Text(
              'Berkas DHKP saat ini berbeda dengan cadangan sebelumnya '
              '(misalnya karena perpindahan wilayah kerja atau tahun baru).\n\n'
              'Mulai riwayat cadangan baru untuk DHKP ini? Cadangan wilayah lama di Google Drive tetap aman.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Buat Cadangan Baru'),
              ),
            ],
          ),
        );
        if (startNew == true && mounted) {
          await _performBackup(enforcePreviousDhkpMatch: false);
        }
      case BackupExecutionFailure(:final message, :final isErrorStyle):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: isErrorStyle ? Colors.red[800] : null,
          ),
        );
    }
  }

  Future<void> _restoreFromDriveDialog() async {
    try {
      final filePath = await showGoogleDrivePickerDialog(context);
      if (filePath == null || !mounted) return;
      await _restoreFromFilePath(filePath);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gagal memuat berkas cadangan: ${friendlyErrorMessage(e)}',
          ),
        ),
      );
    }
  }

  Future<void> _confirmAndRestoreLocalBackup(File file) async {
    if (_isBackingUp) return;
    final fileName = friendlyFileName(file.path);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pulihkan Cadangan?'),
        content: Text(
          'Data DHKP akan dipulihkan dari berkas "$fileName". Lanjutkan?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.restore_rounded, size: 18),
            label: const Text('Pulihkan'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      await _restoreFromFilePath(file.path);
    }
  }

  Future<void> _restoreFromFilePath(String path, {String? password}) async {
    setState(() {
      _isBackingUp = true;
      _busyMessage = 'Memulihkan & mencocokkan berkas DHKP...';
    });

    final result = await _coordinator.restoreFromFile(path, password: password);
    if (!mounted) return;

    setState(() {
      _isBackingUp = false;
      _busyMessage = '';
    });

    switch (result) {
      case RestoreExecutionSuccess(:final restoredCount):
        await _loadBackupSettings();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Berhasil memulihkan $restoredCount data DHKP.'),
            backgroundColor: Colors.green[800],
          ),
        );
      case RestoreExecutionPasswordRequired():
        final enteredPassword = await IncomingFileService.promptBackupPassword(
          context,
        );
        if (enteredPassword != null && enteredPassword.isNotEmpty && mounted) {
          await _restoreFromFilePath(path, password: enteredPassword);
        }
      case RestoreExecutionFailure(:final message):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: Colors.red[800]),
        );
    }
  }

  Future<void> _showFrequencyDialog() async {
    const options = [1, 7, 14, 30, 0];
    final chosen = await showSettingsRadioDialog<int>(
      context,
      title: 'Frekuensi Cadangan Otomatis',
      groupValue: _snapshot.frequencyDays,
      options: options
          .map(
            (days) => SettingsRadioOption<int>(
              value: days,
              title: frequencyLabel(days),
            ),
          )
          .toList(),
    );
    if (chosen != null && chosen != _snapshot.frequencyDays) {
      await _coordinator.setFrequencyDays(chosen);
      await _loadBackupSettings();
    }
  }

  Future<void> _showGoogleAccountDialog() async {
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => GoogleAccountDialog(
        initialEmail: _snapshot.googleAccount,
        initialDisplayName: _snapshot.googleDisplayName,
        initialPhotoUrl: _snapshot.googlePhotoUrl,
      ),
    );

    if (result == null || result == 'cancel') return;

    if (result == 'remove') {
      await _coordinator.disconnectGoogleAccount();
      await _loadBackupSettings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Akun Google dilepas dari pencadangan otomatis.'),
          ),
        );
      }
      return;
    }

    await _coordinator.connectGoogleAccount(result);
    await _loadBackupSettings();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.isEmpty
                ? 'Akun Google telah dilepas.'
                : 'Akun Google berhasil dihubungkan ($result)',
          ),
        ),
      );
    }
  }

  Future<void> _showNetworkDialog() async {
    final chosen = await showSettingsRadioDialog<bool>(
      context,
      title: 'Cadangkan Melalui',
      groupValue: _snapshot.overCellular,
      options: const [
        SettingsRadioOption<bool>(
          value: false,
          title: 'Hanya Wi-Fi',
          subtitle: 'Hemat kuota internet seluler',
        ),
        SettingsRadioOption<bool>(
          value: true,
          title: 'Wi-Fi atau Seluler',
          subtitle: 'Tetap mencadangkan saat memakai paket data',
        ),
      ],
    );

    if (chosen != null && chosen != _snapshot.overCellular) {
      await _coordinator.setOverCellular(chosen);
      await _loadBackupSettings();
    }
  }

  Future<void> _openBackupLocation(File file) async {
    try {
      final opened = await _coordinator.openBackupLocation(file);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Berkas cadangan tidak ditemukan.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gagal membuka lokasi berkas: ${friendlyErrorMessage(e)}',
          ),
        ),
      );
    }
  }

  Future<void> _shareBackupFile(File file) async {
    try {
      await _coordinator.shareBackupFile(file);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gagal membagikan berkas: ${friendlyErrorMessage(e)}',
            ),
          ),
        );
      }
    }
  }

  Future<void> _deleteBackupFile(File file) async {
    final fileName = friendlyFileName(file.path);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Cadangan?'),
        content: Text('Berkas $fileName akan dihapus dari perangkat.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    setState(() {
      _isBackingUp = true;
      _busyMessage = 'Menghapus berkas cadangan...';
    });
    try {
      await _coordinator.deleteLocalBackup(file);
      await _loadBackupSettings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Berkas cadangan berhasil dihapus.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gagal menghapus berkas: ${friendlyErrorMessage(e)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isBackingUp = false;
          _busyMessage = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final snap = _snapshot;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SettingsSectionHeader(
                icon: Icons.cloud_sync_outlined,
                title: 'Cadangan Data DHKP',
                description:
                    'Cadangan hanya menyimpan data perubahan (blok & nomor NOP yang diubah beserta gambar dokumentasinya) dan wajib cocok dengan berkas DHKP yang sedang aktif.',
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cadangan Terakhir',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _coordinator.formatBackupDate(snap.lastBackupTime),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    if (snap.lastBackupSize != null &&
                        snap.lastBackupSize! > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Ukuran: ${_coordinator.formatBackupFileSize(snap.lastBackupSize!)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    if (snap.dhkpFingerprint.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Data tercatat: ${snap.changedNopCount} perubahan dari ${snap.totalNop} objek pajak',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.secondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (snap.googleAccount.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Google Drive: ${snap.googleAccount} (Folder: ${GoogleDriveBackupPolicy.dedicatedFolderName})',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: scheme.primary),
                      ),
                    ],
                    SmoothActivityBanner(
                      isActive: _isBackingUp && _busyMessage.isNotEmpty,
                      message: _busyMessage,
                      icon: Icons.cloud_sync_outlined,
                      margin: const EdgeInsets.only(top: 12),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _isBackingUp ? null : _performBackup,
                        icon: _isBackingUp
                            ? const Icon(Icons.hourglass_top_outlined, size: 18)
                            : const Icon(Icons.backup_outlined),
                        label: Text(
                          _isBackingUp
                              ? 'Sedang Mencadangkan...'
                              : 'Cadangkan Sekarang',
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _isBackingUp
                            ? null
                            : _restoreFromDriveDialog,
                        icon: const Icon(
                          Icons.cloud_download_outlined,
                          size: 18,
                        ),
                        label: const Text('Pulihkan / Muat Berkas DHKP'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SettingsSectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule_outlined),
                title: const Text('Cadangkan Otomatis'),
                subtitle: Text(frequencyLabel(snap.frequencyDays)),
                trailing: const Icon(Icons.chevron_right),
                onTap: _showFrequencyDialog,
              ),
              if (isMobilePlatform) ...[
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.wifi_outlined),
                  title: const Text('Cadangkan Lewat'),
                  subtitle: Text(
                    snap.overCellular ? 'Wi-Fi atau Seluler' : 'Hanya Wi-Fi',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _showNetworkDialog,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        SettingsSectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: snap.googlePhotoUrl.isNotEmpty
                ? CircleAvatar(
                    radius: 14,
                    backgroundImage: NetworkImage(snap.googlePhotoUrl),
                    onBackgroundImageError: (_, _) {},
                  )
                : const Icon(Icons.add_to_drive_outlined),
            title: Text(
              snap.googleDisplayName.isNotEmpty
                  ? 'Akun Google (${snap.googleDisplayName})'
                  : 'Akun Google (Google Drive)',
            ),
            subtitle: Text(
              !GoogleAuthService.instance.isSupportedPlatform
                  ? 'Masuk akun Google tidak didukung di platform ini'
                  : (snap.googleAccount.isEmpty
                        ? 'Belum terhubung • Folder "${GoogleDriveBackupPolicy.dedicatedFolderName}/backup"'
                        : '${snap.googleAccount} • Folder backup aktif'),
            ),
            trailing: GoogleAuthService.instance.isSupportedPlatform
                ? const Icon(Icons.chevron_right)
                : null,
            onTap: GoogleAuthService.instance.isSupportedPlatform
                ? _showGoogleAccountDialog
                : null,
          ),
        ),
        if (snap.localBackups.isNotEmpty) ...[
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Berkas Cadangan',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 4),
          ...snap.localBackups.map((file) {
            final fileName = friendlyFileName(file.path);
            final size = file.existsSync() ? file.lengthSync() : 0;
            final modTime = file.existsSync() ? file.lastModifiedSync() : null;
            return SettingsSectionCard(
              padding: EdgeInsets.zero,
              margin: const EdgeInsets.only(top: 8),
              borderRadius: 12,
              borderAlpha: 0.35,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: scheme.primaryContainer,
                  child: Icon(
                    Icons.inventory_2_outlined,
                    color: scheme.onPrimaryContainer,
                    size: 20,
                  ),
                ),
                title: Text(
                  fileName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${_coordinator.formatBackupDate(modTime)} • ${_coordinator.formatBackupFileSize(size)}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.restore_rounded,
                        size: 20,
                        color: scheme.primary,
                      ),
                      tooltip: 'Pulihkan cadangan ini',
                      onPressed: _isBackingUp
                          ? null
                          : () => _confirmAndRestoreLocalBackup(file),
                    ),
                    IconButton(
                      icon: Icon(
                        isDesktopPlatform
                            ? Icons.folder_open_outlined
                            : Icons.share_outlined,
                        size: 20,
                      ),
                      tooltip: isDesktopPlatform
                          ? 'Buka Lokasi Berkas'
                          : 'Bagikan berkas cadangan',
                      onPressed: _isBackingUp
                          ? null
                          : () => isDesktopPlatform
                                ? _openBackupLocation(file)
                                : _shareBackupFile(file),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 20,
                        color: Colors.red,
                      ),
                      tooltip: 'Hapus berkas ini',
                      onPressed: _isBackingUp
                          ? null
                          : () => _deleteBackupFile(file),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }
}
