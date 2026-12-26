import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../app_storage.dart';
import '../blok_catatan_screen.dart';
import '../blok_data_store.dart';
import '../cianjur_wilayah_data.dart';
import '../dhkp/blok_catatan_dialogs.dart';
import '../dkhp_package_helper.dart';
import '../dusun_data.dart';
import '../incoming_file_service.dart';
import '../nop_helper.dart';
import '../staff_portal_client.dart';
import '../user_friendly_error.dart';
import 'dhkp_manifest_loader.dart';
import 'staff_dhkp_generate_service.dart';
import 'staff_dhkp_generate_widgets.dart';

/// Membuka dialog Generate Paket DHKP Baru dari Portal Staf (tanpa menghapus
/// database lokal sebelum berkas `.dkhp` dipasang).
Future<void> showStaffDhkpGenerateDialog(
  BuildContext context, {
  required StaffPortalClient client,
}) {
  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StaffDhkpGenerateDialog(client: client),
  );
}

class StaffDhkpGenerateDialog extends StatefulWidget {
  final StaffPortalClient client;

  const StaffDhkpGenerateDialog({super.key, required this.client});

  @override
  State<StaffDhkpGenerateDialog> createState() =>
      _StaffDhkpGenerateDialogState();
}

class _StaffDhkpGenerateDialogState extends State<StaffDhkpGenerateDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _tahunAwalController;
  late TextEditingController _tahunAkhirController;
  late TextEditingController _kecamatanController;
  late TextEditingController _desaController;
  late TextEditingController _kantorLatController;
  late TextEditingController _kantorLngController;
  late TextEditingController _encryptionPasswordController;
  final _passwordFieldKey = GlobalKey();
  final _passwordFocusNode = FocusNode();

  String _kecamatanCode = '';
  String _kelurahanCode = '';

  final List<DusunFormEntry> _dusunEntries = [];
  bool _filterByDusunBlocks = true;
  bool _exportSplitByDusun = true;
  bool _includeMasterInSplit = true;
  bool _obscurePassword = true;

  bool _isProcessing = false;
  StaffDhkpGenerateProgress? _progress;
  bool _cancelled = false;

  @override
  void initState() {
    super.initState();
    _tahunAwalController = TextEditingController(text: '2015');
    _tahunAkhirController = TextEditingController(
      text: '${DateTime.now().year}',
    );

    final kecName = widget.client.activeKecamatanName.isNotEmpty
        ? widget.client.activeKecamatanName
        : (activeKecamatanName.isNotEmpty ? activeKecamatanName : 'MANDE');
    final desaName = widget.client.activeKelurahanName.isNotEmpty
        ? widget.client.activeKelurahanName
        : (activeDesaName.isNotEmpty ? activeDesaName : 'BOBOJONG');

    _kecamatanCode = widget.client.activeKecamatanCode.isNotEmpty
        ? extractKecamatanCode3(widget.client.activeKecamatanCode)
        : activeKecamatanCode;
    _kelurahanCode = widget.client.activeKelurahanCode.isNotEmpty
        ? extractKelurahanCode3(widget.client.activeKelurahanCode)
        : activeKelurahanCode;

    _kecamatanController = TextEditingController(text: kecName);
    _desaController = TextEditingController(text: desaName);
    _encryptionPasswordController = TextEditingController();

    final kantorLat = DusunData.instance.kantorDesaLat ?? -6.763587;
    final kantorLng = DusunData.instance.kantorDesaLng ?? 107.238769;
    _kantorLatController = TextEditingController(text: kantorLat.toString());
    _kantorLngController = TextEditingController(text: kantorLng.toString());

    _initDefaultDusuns();
  }

  void _initDefaultDusuns() {
    final existingDusuns = DusunData.instance.allDusuns;
    final sourceDusuns = existingDusuns.isNotEmpty
        ? existingDusuns
        : DusunData.defaultBobojongDusuns;

    for (final d in sourceDusuns) {
      _dusunEntries.add(
        DusunFormEntry(
          name: d.name,
          lat: d.focusLat?.toString() ?? '',
          lng: d.focusLng?.toString() ?? '',
          bloks: d.bloks
              .map((b) => int.tryParse(b)?.toString() ?? b)
              .join(', '),
        ),
      );
    }

    if (_dusunEntries.isEmpty) {
      _dusunEntries.add(DusunFormEntry(name: 'Dusun 1', bloks: '1, 2, 3'));
    }
  }

  @override
  void dispose() {
    _tahunAwalController.dispose();
    _tahunAkhirController.dispose();
    _kecamatanController.dispose();
    _desaController.dispose();
    _kantorLatController.dispose();
    _kantorLngController.dispose();
    _encryptionPasswordController.dispose();
    _passwordFocusNode.dispose();
    for (final e in _dusunEntries) {
      e.dispose();
    }
    super.dispose();
  }

  ({
    String kecCode3,
    String kelCode3,
    String vtaxKecCode,
    String vtaxKelCode,
    String kecName,
    String desaName,
  })
  _currentResolvedWilayah() {
    return StaffDhkpGenerateService.resolveWilayahParameters(
      kelurahanCode: _kelurahanCode,
      kecamatanCode: _kecamatanCode,
      desaName: _desaController.text,
      kecamatanName: _kecamatanController.text,
      clientKelurahanCode: widget.client.activeKelurahanCode,
      clientKecamatanCode: widget.client.activeKecamatanCode,
    );
  }

  Future<void> _showCatalogWilayahPicker() async {
    final resolved = _currentResolvedWilayah();
    final picked = await showCianjurWilayahCatalogPicker(
      context,
      initialKecCode: resolved.kecCode3,
      initialKecName: resolved.kecName,
      initialKelCode: resolved.kelCode3,
    );

    if (picked != null && mounted) {
      final (kec, desa) = picked;
      setState(() {
        _kecamatanCode = kec.code;
        _kelurahanCode = desa.code;
        _kecamatanController.text = kec.name;
        _desaController.text = desa.name;
      });
    }
  }

  void _addDusun() {
    setState(() {
      final nextNum = _dusunEntries.length + 1;
      _dusunEntries.add(DusunFormEntry(name: 'Dusun $nextNum', bloks: ''));
    });
  }

  void _removeDusun(int index) {
    if (_dusunEntries.length <= 1) return;
    setState(() {
      final removed = _dusunEntries.removeAt(index);
      removed.dispose();
    });
  }

  Future<void> _pickManifestFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['dkhp', 'dhkp', 'dat', 'json', 'zip'],
      );
      if (files.isEmpty) return;
      final path = files.first.path;
      if (path == null) return;

      final config = await DhkpManifestLoader.loadFromFile(
        path,
        onPasswordRequired: () => mounted
            ? IncomingFileService.promptBackupPassword(context)
            : Future.value(null),
      );

      if (config == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Berkas tersebut tidak memuat konfigurasi wilayah yang valid.',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      _applyManifestConfig(config);
      setState(() {});

      if (!mounted) return;
      final resolved = _currentResolvedWilayah();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Konfigurasi wilayah dimuat: Desa ${resolved.desaName} • ${_dusunEntries.length} Dusun',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              e,
              fallback: 'Gagal membaca berkas konfigurasi wilayah.',
            ),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _applyManifestConfig(DhkpManifestConfig config) {
    if (config.kecamatanCode != null && config.kecamatanCode!.isNotEmpty) {
      _kecamatanCode = config.kecamatanCode!;
    }
    if (config.kelurahanCode != null && config.kelurahanCode!.isNotEmpty) {
      _kelurahanCode = config.kelurahanCode!;
    }
    if (config.kecamatanName != null && config.kecamatanName!.isNotEmpty) {
      _kecamatanController.text = config.kecamatanName!;
    }
    if (config.desaName != null && config.desaName!.isNotEmpty) {
      _desaController.text = config.desaName!;
    }
    if (config.kantorLat != null) {
      _kantorLatController.text = config.kantorLat!;
    }
    if (config.kantorLng != null) {
      _kantorLngController.text = config.kantorLng!;
    }
    if (config.dusuns.isNotEmpty) {
      for (final e in _dusunEntries) {
        e.dispose();
      }
      _dusunEntries
        ..clear()
        ..addAll(
          config.dusuns.map(
            (d) => DusunFormEntry(
              name: d.name,
              lat: d.lat,
              lng: d.lng,
              bloks: d.bloksText,
            ),
          ),
        );
    }
    if (config.tahunPajak != null) {
      _tahunAkhirController.text = config.tahunPajak!;
    }
  }

  List<Dusun> _buildDusunsFromForm() => [
    for (var i = 0; i < _dusunEntries.length; i++) _dusunEntries[i].toDusun(i),
  ];

  static Future<void> _copyGeneratedFilesToDirectory(
    BuildContext hostContext, {
    SplitDkhpExportResult? split,
    File? masterFile,
  }) async {
    final files = <File>[
      if (split != null)
        for (final entry in split.allEntries) entry.file
      else
        ?masterFile,
    ];
    if (files.isEmpty) return;

    final selectedDir = await FilePicker.getDirectoryPath(
      dialogTitle: 'Pilih Folder Tujuan Simpan Paket DHKP',
    );
    if (selectedDir == null || selectedDir.trim().isEmpty) return;

    final destDir = Directory(selectedDir);
    if (!await destDir.exists()) {
      await destDir.create(recursive: true);
    }

    var copiedCount = 0;
    for (final file in files) {
      final fileName = file.uri.pathSegments.last;
      final targetPath = '${destDir.path}${Platform.pathSeparator}$fileName';
      if (file.path != targetPath) {
        await file.copy(targetPath);
      }
      copiedCount++;
    }

    if (!hostContext.mounted) return;
    ScaffoldMessenger.of(hostContext).showSnackBar(
      SnackBar(
        content: Text(
          '$copiedCount berkas DHKP berhasil disalin ke folder ${friendlyFileName(destDir.path)}.',
        ),
        backgroundColor: Colors.green.shade700,
      ),
    );
  }

  bool _validateFormBeforeAction() {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (isValid) return true;

    final pwdError = DhkpCrypto.validateOptionalPassword(
      _encryptionPasswordController.text,
    );
    if (pwdError != null) {
      final fieldContext = _passwordFieldKey.currentContext;
      if (fieldContext != null) {
        Scrollable.ensureVisible(
          fieldContext,
          duration: const Duration(milliseconds: 250),
          alignment: 0.4,
        );
      }
      showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(
            Icons.password_rounded,
            color: Colors.orange,
            size: 40,
          ),
          title: const Text('Kata Sandi Belum Memenuhi Syarat'),
          content: Text(pwdError),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Perbaiki'),
            ),
          ],
        ),
      ).then((_) {
        if (mounted) _passwordFocusNode.requestFocus();
      });
    }
    return false;
  }

  Future<void> _splitExistingLocalDhkp() async {
    if (!_validateFormBeforeAction()) return;
    final dusuns = _buildDusunsFromForm();
    if (dusuns.isEmpty) return;

    final localRecords = await BlokDataStore.instance.loadAll();
    if (!mounted) return;
    if (localRecords.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Data DHKP lokal masih kosong. Silakan Generate DHKP terlebih dahulu.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final resolved = _currentResolvedWilayah();
    final kantorLat = double.tryParse(_kantorLatController.text.trim());
    final kantorLng = double.tryParse(_kantorLngController.text.trim());
    final customPwd = _encryptionPasswordController.text.trim();

    final selectedDirPath = await FilePicker.getDirectoryPath(
      dialogTitle:
          'Pilih Folder Tujuan Split ${dusuns.length} File Dusun (.dkhp)',
    );
    final targetDir =
        (selectedDirPath != null && selectedDirPath.trim().isNotEmpty)
        ? Directory(selectedDirPath)
        : await AppStorage.getBackupsDirectory();

    if (!mounted) return;
    setState(() {
      _isProcessing = true;
      _progress = StaffDhkpGenerateProgress(
        currentPage: 1,
        estimatedTotalPages: 1,
        checkedRecords: localRecords.length,
        belumBayarCount: 0,
        sudahBayarCount: 0,
        currentStatus:
            'Memecah & mengenkripsi ${dusuns.length} berkas .dkhp Kedusunan...',
      );
    });

    try {
      await DusunData.instance.setDusuns(dusuns);
      if (kantorLat != null && kantorLng != null) {
        await DusunData.instance.setKantorDesaLocation(kantorLat, kantorLng);
      }
      await saveActiveWilayah(
        kecCode: resolved.kecCode3,
        kelCode: resolved.kelCode3,
        desaName: resolved.desaName,
        kecName: resolved.kecName,
      );

      final splitResult = await DhkpPackageHelper.packSplitDkhpByDusun(
        outputDirectory: targetDir,
        records: localRecords,
        dusuns: dusuns,
        kecamatanCode: resolved.kecCode3,
        kecamatanName: resolved.kecName,
        kelurahanCode: resolved.kelCode3,
        desaName: resolved.desaName,
        kantorDesaLat: kantorLat,
        kantorDesaLng: kantorLng,
        tahunPajak: _tahunAkhirController.text.trim(),
        password: customPwd.isNotEmpty ? customPwd : null,
        includeMasterDesa: _includeMasterInSplit,
      );

      if (!mounted) return;
      setState(() => _isProcessing = false);

      await showGenerateSplitResultDialog(
        context,
        split: splitResult,
        desaName: resolved.desaName,
        onCopyToDirectory: () =>
            _copyGeneratedFilesToDirectory(context, split: splitResult),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Gagal memecah paket DHKP.'),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  static Future<bool> _installGeneratedDkhpFile(
    BuildContext hostContext, {
    required File file,
    String? password,
  }) async {
    if (!hostContext.mounted) return false;
    final fileName = file.uri.pathSegments.last;

    DhkpInstallPlan plan;
    try {
      plan = await DhkpPackageHelper.inspectInstallPlan(
        file.path,
        password: password,
      );
    } catch (e) {
      if (hostContext.mounted) {
        ScaffoldMessenger.of(hostContext).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
                fallback: 'Gagal memeriksa berkas DHKP.',
              ),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
      return false;
    }

    if (!hostContext.mounted) return false;
    final confirmed = await confirmDhkpInstallPlanIfNeeded(
      hostContext,
      plan,
      fileName: fileName,
    );
    if (!confirmed || !hostContext.mounted) return false;

    showDialog<void>(
      context: hostContext,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(
          child: Card(
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text(
                    'Memasang berkas DHKP ke aplikasi...',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    try {
      final records = await DhkpPackageHelper.unpackDkhp(
        file.path,
        password: password,
      );
      await BlokDataStore.instance.loadAll();
      BlokCatatanScreen.refreshIfOpen();

      if (hostContext.mounted) {
        Navigator.of(hostContext, rootNavigator: true).pop();
        ScaffoldMessenger.of(hostContext).showSnackBar(
          SnackBar(
            content: Text(
              buildDhkpInstallSuccessMessage(
                plan: plan,
                recordCount: records.length,
                isDat: false,
              ),
            ),
            backgroundColor: Colors.teal.shade800,
          ),
        );
      }
      return true;
    } catch (e) {
      if (hostContext.mounted) {
        Navigator.of(hostContext, rootNavigator: true).pop();
        ScaffoldMessenger.of(hostContext).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, fallback: 'Gagal memasang berkas DHKP.'),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
      return false;
    }
  }

  Future<void> _startGenerate() async {
    if (!_validateFormBeforeAction()) return;

    final tAwal = _tahunAwalController.text.trim();
    final tAkhir = _tahunAkhirController.text.trim();
    final labelTahun = tAwal == tAkhir ? tAwal : '$tAwal s/d $tAkhir';
    final resolvedWilayah = _currentResolvedWilayah();

    final dusuns = _buildDusunsFromForm();
    final allConfiguredBlocks = <String>{
      for (final d in dusuns)
        for (final b in d.bloks)
          if (b.padLeft(3, '0').isNotEmpty) b.padLeft(3, '0'),
    };

    final cakupanKet = (_filterByDusunBlocks && allConfiguredBlocks.isNotEmpty)
        ? '${allConfiguredBlocks.length} blok dusun'
        : 'Semua blok se-desa';
    final splitKet = _exportSplitByDusun
        ? '${dusuns.length} berkas dusun${_includeMasterInSplit ? " + 1 Master Desa" : ""} (terenkripsi)'
        : '1 berkas Master Desa (terenkripsi)';
    final previewPwd = _encryptionPasswordController.text.trim();
    final kunciKet = previewPwd.isNotEmpty
        ? 'Kata sandi khusus (${previewPwd.length} karakter)'
        : 'Kunci cadangan aktif';

    final confirm = await showGenerateConfirmDialog(
      context,
      labelTahun: labelTahun,
      desaName: resolvedWilayah.desaName,
      kecName: resolvedWilayah.kecName,
      cakupanKet: cakupanKet,
      splitKet: splitKet,
      kunciKet: kunciKet,
    );

    if (confirm != true || !mounted) return;

    final kantorLat = double.tryParse(_kantorLatController.text.trim());
    final kantorLng = double.tryParse(_kantorLngController.text.trim());
    final customPwd = _encryptionPasswordController.text.trim();
    final effectivePwd = customPwd.isNotEmpty ? customPwd : null;

    setState(() {
      _isProcessing = true;
      _cancelled = false;
      _progress = null;
    });

    final outcome = await StaffDhkpGenerateService.instance.generateAndApply(
      client: widget.client,
      tahunAwal: tAwal,
      tahunAkhir: tAkhir,
      kelurahanCode: resolvedWilayah.kelCode3,
      kecamatanCode: resolvedWilayah.kecCode3,
      desaName: resolvedWilayah.desaName,
      kecamatanName: resolvedWilayah.kecName,
      dusuns: dusuns,
      filterByDusunBlocks: _filterByDusunBlocks,
      kantorDesaLat: kantorLat,
      kantorDesaLng: kantorLng,
      targetPemdaThreshold: 2000000,
      exportSplitByDusun: _exportSplitByDusun,
      includeMasterInSplit: _includeMasterInSplit,
      encryptionPassword: effectivePwd,
      applyToLocalDb: false,
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
      shouldCancel: () => _cancelled,
    );

    if (!mounted) return;
    setState(() => _isProcessing = false);

    if (outcome.success) {
      final hostContext = Navigator.of(context, rootNavigator: true).context;
      Navigator.of(context).pop();
      if (!hostContext.mounted) return;
      await showGenerateOutcomeSuccessDialog(
        hostContext,
        outcome: outcome,
        onCopyFiles: () => _copyGeneratedFilesToDirectory(
          hostContext,
          split: outcome.splitExportResult,
          masterFile: outcome.generatedMasterFile,
        ),
        onInstallMasterFile: (masterFile) => _installGeneratedDkhpFile(
          hostContext,
          file: masterFile,
          password: effectivePwd,
        ),
      );
    } else if (outcome.isCancelled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Proses generate DHKP dibatalkan.')),
      );
    } else {
      await showGenerateErrorDialog(context, outcome.errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_isProcessing) {
      return GenerateProgressDialog(
        progress: _progress,
        onCancel: () => setState(() => _cancelled = true),
      );
    }

    final resolved = _currentResolvedWilayah();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GenerateDialogHeader(onClose: () => Navigator.of(context).pop()),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _pickManifestFile,
                        icon: const Icon(Icons.file_upload_outlined),
                        label: const Text(
                          '📁 Muat Otomatis dari Berkas .dkhp / .dat (Hanya Ambil Manifest)',
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(42),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      GenerateWilayahFormSection(
                        tahunAwalController: _tahunAwalController,
                        tahunAkhirController: _tahunAkhirController,
                        kecamatanController: _kecamatanController,
                        desaController: _desaController,
                        kantorLatController: _kantorLatController,
                        kantorLngController: _kantorLngController,
                        resolvedCodeSummary:
                            'Kode Wilayah: ${resolved.vtaxKelCode} (Kec. ${resolved.kecName} • Desa ${resolved.desaName})',
                        onSelectCurrentYear: () => setState(() {
                          final y = '${DateTime.now().year}';
                          _tahunAwalController.text = y;
                          _tahunAkhirController.text = y;
                        }),
                        onSelectFullRange: () => setState(() {
                          _tahunAwalController.text = '2015';
                          _tahunAkhirController.text = '${DateTime.now().year}';
                        }),
                        onWilayahTextChanged: () => setState(() {}),
                        onOpenCatalogPicker: _showCatalogWilayahPicker,
                      ),
                      const SizedBox(height: 20),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Pembagian Dusun & Blok (${_dusunEntries.length} Dusun)',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _addDusun,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Tambah Dusun'),
                          ),
                        ],
                      ),
                      Text(
                        'Tuliskan nama dusun, koordinat titik peta (opsional), dan daftar bloknya (pisahkan dengan koma).',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? Colors.grey.shade400
                              : Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 10),

                      for (var idx = 0; idx < _dusunEntries.length; idx++)
                        GenerateDusunCard(
                          index: idx,
                          entry: _dusunEntries[idx],
                          canRemove: _dusunEntries.length > 1,
                          onRemove: () => _removeDusun(idx),
                        ),
                      const SizedBox(height: 10),

                      GenerateOptionsAndSecuritySection(
                        dusunCount: _dusunEntries.length,
                        filterByDusunBlocks: _filterByDusunBlocks,
                        exportSplitByDusun: _exportSplitByDusun,
                        includeMasterInSplit: _includeMasterInSplit,
                        obscurePassword: _obscurePassword,
                        passwordFieldKey: _passwordFieldKey,
                        passwordFocusNode: _passwordFocusNode,
                        passwordController: _encryptionPasswordController,
                        onFilterByDusunBlocksChanged: (v) =>
                            setState(() => _filterByDusunBlocks = v),
                        onExportSplitByDusunChanged: (v) =>
                            setState(() => _exportSplitByDusun = v),
                        onIncludeMasterInSplitChanged: (v) =>
                            setState(() => _includeMasterInSplit = v),
                        onToggleObscurePassword: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        onSplitExistingLocalDhkp: _splitExistingLocalDhkp,
                      ),
                    ],
                  ),
                ),
              ),
            ),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.teal.shade700,
                    ),
                    onPressed: _startGenerate,
                    icon: const Icon(Icons.flash_on_rounded),
                    label: const Text('Mulai Generate Paket DHKP'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
