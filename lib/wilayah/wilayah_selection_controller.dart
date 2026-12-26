import 'package:material_ui/material_ui.dart';

import '../cianjur_wilayah_data.dart';
import '../nop_helper.dart';

/// Ringkasan wilayah yang berhasil disimpan ke [nop_helper.dart] & SharedPreferences.
typedef SavedWilayahSummary = ({
  String kecCode,
  String kecName,
  String kelCode,
  String desaName,
});

/// Controller terpadu untuk pemilihan Kecamatan, Desa/Kelurahan, serta mode
/// input kode desa manual di Kabupaten Cianjur.
///
/// Seluruh baca/simpan persistensi delegasi penuh ke [initActiveWilayah] dan
/// [saveActiveWilayah] pada `nop_helper.dart` (single source of truth).
class WilayahSelectionController extends ChangeNotifier {
  static const String customDesaValue = 'custom';

  final TextEditingController desaNameController = TextEditingController();
  final TextEditingController kelCodeController = TextEditingController();

  String? _selectedKecCode;
  String? _selectedDesaCode;
  bool _isManualDesa = false;
  bool _suppressTextNotifications = false;
  bool _disposed = false;

  WilayahSelectionController({bool initializeFromActive = false}) {
    desaNameController.addListener(_onTextEdited);
    kelCodeController.addListener(_onTextEdited);
    if (initializeFromActive) {
      applyFromActiveWilayah(notify: false);
    }
  }

  String? get selectedKecCode => _selectedKecCode;
  String? get selectedDesaCode => _selectedDesaCode;
  bool get isManualDesa => _isManualDesa;

  KecamatanOption? get selectedKecamatan =>
      _selectedKecCode != null ? findKecamatanByCode(_selectedKecCode!) : null;

  List<DesaOption> get availableDesaList =>
      selectedKecamatan?.desaList ?? const <DesaOption>[];

  bool get hasPrefixPreview =>
      _selectedKecCode != null && kelCodeController.text.trim().isNotEmpty;

  bool get isValid =>
      _selectedKecCode != null &&
      ((!_isManualDesa &&
              _selectedDesaCode != null &&
              _selectedDesaCode != customDesaValue) ||
          (_isManualDesa &&
              desaNameController.text.trim().isNotEmpty &&
              kelCodeController.text.trim().isNotEmpty));

  String get calculatedNopPrefix {
    if (_selectedKecCode == null || kelCodeController.text.trim().isEmpty) {
      return '32.05.---.---';
    }
    final cleanKel = kelCodeController.text
        .replaceAll(RegExp(r'[^0-9]'), '')
        .padLeft(3, '0');
    return calculateNopPrefix(_selectedKecCode!, cleanKel);
  }

  String get previewSubtitle {
    final kec = selectedKecamatan;
    final cleanKel = kelCodeController.text.trim();
    final cleanDesa = desaNameController.text.trim();
    if (_selectedKecCode == null) {
      return 'Pilih Kecamatan dan Desa terlebih dahulu';
    }
    if (cleanKel.isEmpty) {
      return 'Kec. ${kec?.name ?? _selectedKecCode} — Pilih Desa / Kelurahan';
    }
    final formattedDesa = cleanDesa.isNotEmpty
        ? cleanDesa.toUpperCase()
        : cleanKel.padLeft(3, '0');
    return 'Kec. ${kec?.name ?? _selectedKecCode} - Desa $formattedDesa (${cleanKel.padLeft(3, '0')})';
  }

  /// Memuat konfigurasi wilayah tersimpan melalui [initActiveWilayah].
  /// Hanya mengisi form apabila memang ada data wilayah yang sebelumnya disimpan.
  Future<void> loadSavedSelection() async {
    final beforeRevision = activeWilayahRevision.value;
    await initActiveWilayah();
    if (_disposed) return;
    if (activeWilayahRevision.value != beforeRevision) {
      applyFromActiveWilayah();
    }
  }

  /// Menyelaraskan nilai form dengan wilayah aktif di `nop_helper.dart`.
  void applyFromActiveWilayah({bool notify = true}) {
    _setTextSilently(desaNameController, activeDesaName);
    _setTextSilently(kelCodeController, activeKelurahanCode);
    _selectedKecCode = activeKecamatanCode.isNotEmpty
        ? activeKecamatanCode
        : null;
    _selectedDesaCode = activeKelurahanCode.isNotEmpty
        ? activeKelurahanCode
        : null;
    _syncDesaSelection(fallbackToActive: true);
    if (notify) _notify();
  }

  /// Menerapkan hasil deteksi lokasi otomatis (GPS / jaringan).
  void applyDetectedWilayah({
    required String kecCode,
    required String desaCode,
    required String desaName,
  }) {
    _selectedKecCode = kecCode;
    _selectedDesaCode = desaCode;
    _isManualDesa = false;
    _setTextSilently(desaNameController, desaName);
    _setTextSilently(kelCodeController, desaCode);
    _syncDesaSelection();
    _notify();
  }

  void selectKecamatan(String kecCode) {
    _selectedKecCode = kecCode;
    _selectedDesaCode = null;
    _isManualDesa = false;
    _setTextSilently(desaNameController, '');
    _setTextSilently(kelCodeController, '');
    _notify();
  }

  void selectDesa(String desaCode) {
    _selectedDesaCode = desaCode;
    if (desaCode == customDesaValue) {
      _isManualDesa = true;
    } else {
      _isManualDesa = false;
      final list = availableDesaList;
      final match = list.firstWhere(
        (d) => d.code == desaCode,
        orElse: () => DesaOption(code: desaCode, name: desaNameController.text),
      );
      _setTextSilently(desaNameController, match.name);
      _setTextSilently(kelCodeController, match.code);
    }
    _notify();
  }

  /// Kembali dari mode input manual ke daftar katalog desa kecamatan terpilih.
  void exitManualDesaMode() {
    final list = availableDesaList;
    _isManualDesa = false;
    final typedCode = kelCodeController.text.trim();
    final hasMatch = list.any((d) => d.code == typedCode);
    if (hasMatch) {
      _selectedDesaCode = typedCode;
      _syncDesaSelection();
    } else {
      _selectedDesaCode = null;
      _setTextSilently(desaNameController, '');
      _setTextSilently(kelCodeController, '');
    }
    _notify();
  }

  /// Menyimpan pilihan wilayah saat ini secara permanen via [saveActiveWilayah].
  Future<SavedWilayahSummary> persistSelection({
    bool fallbackToActive = false,
  }) async {
    final kecCode =
        _selectedKecCode ?? (fallbackToActive ? activeKecamatanCode : null);
    if (kecCode == null || kecCode.isEmpty) {
      throw StateError('Kecamatan belum dipilih.');
    }
    final kec = findKecamatanByCode(kecCode);
    final kecName = kec?.name ?? 'Kec. $kecCode';
    final rawDesa = desaNameController.text.trim();
    final rawKel = kelCodeController.text.trim();
    final desaName = rawDesa.isNotEmpty
        ? rawDesa.toUpperCase()
        : (fallbackToActive ? activeDesaName : '');
    final kelCode = rawKel.isNotEmpty
        ? rawKel.padLeft(3, '0')
        : (fallbackToActive ? activeKelurahanCode : '000');

    await saveActiveWilayah(
      kecCode: kecCode,
      kelCode: kelCode,
      desaName: desaName,
      kecName: kecName,
    );

    return (
      kecCode: kecCode,
      kecName: kecName,
      kelCode: kelCode,
      desaName: desaName,
    );
  }

  void _syncDesaSelection({bool fallbackToActive = false}) {
    if (_selectedKecCode == null) return;
    final kec = findKecamatanByCode(_selectedKecCode!);
    if (kec == null || kec.desaList.isEmpty) {
      _isManualDesa = true;
      _selectedDesaCode = customDesaValue;
      return;
    }

    if (_selectedDesaCode == null) return;

    final hasMatchingDesa = kec.desaList.any(
      (d) => d.code == _selectedDesaCode,
    );
    if (!hasMatchingDesa) {
      _isManualDesa = true;
      _selectedDesaCode = customDesaValue;
      if (fallbackToActive) {
        if (kelCodeController.text.trim().isEmpty &&
            activeKelurahanCode.isNotEmpty) {
          _setTextSilently(kelCodeController, activeKelurahanCode);
        }
        if (desaNameController.text.trim().isEmpty &&
            activeDesaName.isNotEmpty) {
          _setTextSilently(desaNameController, activeDesaName);
        }
      }
    } else {
      _isManualDesa = false;
      final desa = kec.desaList.firstWhere((d) => d.code == _selectedDesaCode);
      _setTextSilently(desaNameController, desa.name);
      _setTextSilently(kelCodeController, desa.code);
    }
  }

  void _setTextSilently(TextEditingController ctrl, String value) {
    if (ctrl.text == value) return;
    _suppressTextNotifications = true;
    ctrl.text = value;
    _suppressTextNotifications = false;
  }

  void _onTextEdited() {
    if (!_suppressTextNotifications) {
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    desaNameController.removeListener(_onTextEdited);
    kelCodeController.removeListener(_onTextEdited);
    desaNameController.dispose();
    kelCodeController.dispose();
    super.dispose();
  }
}
