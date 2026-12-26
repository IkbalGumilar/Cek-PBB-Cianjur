import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../feature_tour/feature_tour.dart';
import '../lookup/base_lookup_view_state.dart';
import '../lookup/captcha_section.dart';
import '../lookup/ocr_scan_flow.dart';
import '../lookup/service_header_banner.dart';
import '../ui/app_design_system.dart';
import '../user_friendly_error.dart';
import 'bansos_client.dart';
import 'desil_result_view.dart';
import 'nik_scanner.dart';

class DesilView extends StatefulWidget {
  final BansosClient? client;
  final GlobalKey? emergencyFabKey;
  final bool isActive;

  const DesilView({
    super.key,
    this.client,
    this.emergencyFabKey,
    this.isActive = false,
  });

  @override
  State<DesilView> createState() => DesilViewState();
}

class DesilViewState extends BaseLookupViewState<DesilView> {
  static const _minNikForCaptcha = 12;

  late final BansosClient _client = widget.client ?? BansosClient();
  final _nikScanner = NikScanner();
  final _nikController = TextEditingController();
  final _captcha = CaptchaController(staleAfter: const Duration(seconds: 90));
  final _scrollController = ScrollController();

  final _nikInputKey = GlobalKey(debugLabel: 'tour_desil_nik');
  final _scanNikButtonKey = GlobalKey(debugLabel: 'tour_desil_scan');
  final _captchaAreaKey = GlobalKey(debugLabel: 'tour_desil_captcha_area');
  final _captchaInputKey = GlobalKey(debugLabel: 'tour_desil_captcha_input');
  final _submitButtonKey = GlobalKey(debugLabel: 'tour_desil_submit');

  BansosResult? _result;
  String? _errorText;
  bool _scanningNik = false;
  bool _submitting = false;
  bool _nikFromOcr = false;
  bool _applyingOcrNik = false;

  bool get _canGenerateCaptcha =>
      _nikController.text.trim().length >= _minNikForCaptcha;

  @override
  bool get isTabActive => widget.isActive;

  @override
  bool wasTabActive(DesilView oldWidget) => oldWidget.isActive;

  @override
  String get tourId => 'desil_view';

  @override
  GlobalKey? get emergencyFabKey => widget.emergencyFabKey;

  @override
  bool get clearSessionOnDeactivate => true;

  @override
  bool get canAutoStartTour => _result == null;

  @override
  void initState() {
    super.initState();
    if (isTabActive && _canGenerateCaptcha) {
      _loadCaptcha();
    }
  }

  @override
  void onTabActivated() {
    if (_canGenerateCaptcha && _captcha.needsRefresh && !_captcha.isLoading) {
      _loadCaptcha();
    }
  }

  /// Menghapus seluruh data input, hasil cek, dan gambar captcha dari memori.
  @override
  void clearSessionData() {
    if (!mounted) return;
    _captcha.clearAll();
    setState(() {
      _result = null;
      _errorText = null;
      _nikController.clear();
      _nikFromOcr = false;
      _applyingOcrNik = false;
      _submitting = false;
    });
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  void showTour() {
    if (!mounted) return;
    if (_result != null) {
      _reset();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) super.showTour();
      });
      return;
    }
    super.showTour();
  }

  @override
  List<FeatureTourStep> buildTourSteps({bool fullTour = true}) {
    return [
      FeatureTourStep(
        targetKey: _nikInputKey,
        title: 'Kolom Nomor Induk Kependudukan (NIK)',
        description:
            'Ketik 16 angka NIK warga sesuai yang tertera pada KTP atau Kartu Keluarga (KK) untuk memeriksa tingkat kesejahteraan (Desil) dan kepesertaan bantuan sosial.',
        actionHint:
            'Begitu 16 angka selesai diketik, kursor akan otomatis berpindah ke kolom huruf kode di bawah.',
        icon: Icons.badge_outlined,
      ),
      if (isMobilePlatform)
        FeatureTourStep(
          targetKey: _scanNikButtonKey,
          title: 'Tombol Pindai Foto KTP atau KK',
          description:
              'Tidak perlu mengetik 16 angka satu per satu! Tekan tombol ini untuk memotret KTP atau Kartu Keluarga warga, dan aplikasi akan otomatis mengenali serta mengisi angka NIK-nya.',
          actionHint:
              'Pastikan foto diambil di tempat terang dan tulisan NIK terlihat jelas.',
          icon: Icons.document_scanner_outlined,
        ),
      FeatureTourStep(
        targetKey: _captchaAreaKey,
        title: 'Gambar Huruf Kode & Tombol Ganti Kode',
        description:
            'Gambar kode akan dimuat otomatis setelah Anda mengisi minimal 12 digit NIK agar tidak mudah kedaluwarsa. Jika gambarnya kurang terbaca, tekan tombol "Ganti Kode" untuk memuat gambar baru.',
        actionHint:
            'Gambar kode diambil langsung dari layanan resmi Kementerian Sosial.',
        icon: Icons.refresh_rounded,
      ),
      FeatureTourStep(
        targetKey: _captchaInputKey,
        title: 'Kolom Pengisian Huruf Kode',
        description:
            'Ketikkan huruf atau angka sesuai gambar kode di atas ke dalam kotak ini.',
        actionHint:
            'Perhatikan kemiripan huruf dan angka sebelum menekan tombol Cari Data.',
        icon: Icons.keyboard_alt_outlined,
      ),
      FeatureTourStep(
        targetKey: _submitButtonKey,
        title: 'Tombol Cari Data Desil & Bantuan Sosial',
        description:
            'Tekan tombol ini untuk menampilkan nama penerima manfaat, kelompok Desil DTSEN, serta status bantuan Sembako, PKH, dan PBI-JK (BPJS Kesehatan Gratis).',
        actionHint:
            'Tekan tombol Kembali jika Anda ingin memeriksa NIK warga lainnya.',
        icon: Icons.search_rounded,
      ),
    ];
  }

  @override
  void dispose() {
    _nikController.dispose();
    _captcha.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadCaptcha({
    bool clearError = true,
    bool spinRefreshIcon = false,
  }) async {
    if (clearError && _errorText != null) {
      setState(() => _errorText = null);
    }
    await _captcha.load(
      _client.fetchCaptchaImage,
      spinRefreshIcon: spinRefreshIcon,
      onError: (error) {
        if (!mounted) return;
        setState(() {
          _errorText = error is BansosException
              ? error.message
              : 'Gagal memuat gambar kode. Periksa koneksi internet lalu coba lagi.';
        });
      },
    );
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_nikFromOcr) {
      setState(() => _nikFromOcr = false);
    }
    final nik = _nikController.text.trim();
    final captcha = _captcha.code;
    if (!RegExp(r'^\d{16}$').hasMatch(nik)) {
      setState(
        () => _errorText = 'NIK harus terdiri dari tepat 16 digit angka.',
      );
      return;
    }
    if (captcha.isEmpty) {
      setState(
        () => _errorText = 'Masukkan huruf kode captcha terlebih dahulu.',
      );
      _captcha.requestFocus();
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
      _result = null;
    });
    try {
      final result = await _client.checkByNik(nik: nik, captcha: captcha);
      if (!mounted) return;
      _captcha.clearAll();
      setState(() {
        _result = result;
        _nikController.clear();
      });
      _scrollToTop();
    } on BansosException catch (error) {
      if (!mounted) return;
      final shouldRefocusCaptcha = error.kind == BansosErrorKind.captcha;
      _captcha.clearInput();
      setState(() => _errorText = error.message);
      await _loadCaptcha(clearError: false);
      if (mounted) {
        if (shouldRefocusCaptcha) {
          _captcha.requestFocus();
        } else {
          FocusScope.of(context).unfocus();
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorText =
              'Gagal menghubungi layanan. Periksa koneksi lalu coba lagi.',
        );
      }
      await _loadCaptcha(clearError: false);
      if (mounted) FocusScope.of(context).unfocus();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _onNikChanged(String value) {
    final trimmed = value.trim();
    if (!_applyingOcrNik && _nikFromOcr) {
      setState(() => _nikFromOcr = false);
    }
    if (_errorText != null && trimmed.length <= 16) {
      setState(() => _errorText = null);
    }
    if (trimmed.length >= _minNikForCaptcha) {
      if (_captcha.needsRefresh && !_captcha.isLoading) {
        _loadCaptcha(clearError: false);
      }
    } else if (_captcha.imageBytes != null ||
        _captcha.textController.text.isNotEmpty) {
      _captcha.clearAll();
    }
    if (trimmed.length == 16 && RegExp(r'^\d{16}$').hasMatch(trimmed)) {
      _focusCaptcha();
    }
  }

  void _focusCaptcha() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _captcha.requestFocus();
    });
  }

  Future<void> _scanAndFillNik() async {
    if (!isMobilePlatform) return;
    try {
      final outcome = await OcrScanFlow.pickAndScan<List<String>>(
        context: context,
        sourceDialogTitle: 'Scan NIK dari Dokumen',
        scan: (source) => _nikScanner.scan(source: source),
        onStart: () => setState(() {
          _scanningNik = true;
          _errorText = null;
        }),
        onFinish: () {
          if (mounted) setState(() => _scanningNik = false);
        },
      );
      if (outcome.cancelled || !mounted) return;
      final candidates = outcome.data;
      if (candidates == null || candidates.isEmpty) {
        setState(
          () => _errorText = 'NIK 16 digit tidak ditemukan pada dokumen.',
        );
        return;
      }

      final selected = await OcrScanFlow.pickCandidate<String>(
        context,
        candidates: candidates,
        title: 'Pilih NIK',
        message:
            'Lebih dari satu nomor 16 digit terdeteksi. Pilih NIK yang benar:',
        labelBuilder: (candidate, _) => candidate,
        confirmLabel: 'Gunakan NIK',
      );
      if (!mounted || selected == null) return;

      _applyingOcrNik = true;
      _nikController.value = TextEditingValue(
        text: selected,
        selection: TextSelection.collapsed(offset: selected.length),
      );
      _applyingOcrNik = false;
      setState(() => _nikFromOcr = true);
      if (_captcha.needsRefresh && !_captcha.isLoading) {
        _loadCaptcha(clearError: false);
      }
      _focusCaptcha();
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorText =
              'Gagal membaca gambar. Coba foto KTP atau KK lebih dekat dan terang.',
        );
      }
    }
  }

  /// Menangani tombol back dari perangkat.
  /// Jika sedang menampilkan hasil pengecekan, kembali dulu ke menu/form awal.
  @override
  bool handleBack() {
    if (_result != null) {
      _reset();
      _scrollToTop();
      return true;
    }
    return false;
  }

  void _reset() {
    _captcha.clearAll();
    setState(() {
      _result = null;
      _errorText = null;
      _nikController.clear();
    });
  }

  void _scrollToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final slide = Tween<Offset>(
                begin: const Offset(0, 0.03),
                end: Offset.zero,
              ).animate(animation);
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(position: slide, child: child),
              );
            },
            child: _result == null
                ? KeyedSubtree(
                    key: const ValueKey('desil_form_view'),
                    child: _buildForm(context),
                  )
                : KeyedSubtree(
                    key: const ValueKey('desil_result_view'),
                    child: DesilResultView(result: _result!, onReset: _reset),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final nikLen = _nikController.text.trim().length;
    final isNikComplete = nikLen == 16;
    final nikProgress = (nikLen / 16).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          elevation: 0,
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.55),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ServiceHeaderBanner(
                  logoAsset: 'logo/Kemensos logo.jpeg',
                  badgeLabel: 'DTSEN KEMENSOS RI',
                  title: 'Cek Desil & Bansos',
                  subtitle:
                      'Pencarian Data Penerima Manfaat (Sembako, PKH, PBI-JK) berdasarkan NIK.',
                ),
                const SizedBox(height: 20),

                // Label NIK + Indikator 16 Digit
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'NOMOR INDUK KEPENDUDUKAN (NIK)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isNikComplete
                            ? scheme.primaryContainer
                            : scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isNikComplete) ...[
                            Icon(
                              Icons.check_circle_rounded,
                              size: 13,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            '$nikLen / 16 digit',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isNikComplete
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                LayoutBuilder(
                  builder: (context, constraints) {
                    final isCompact = constraints.maxWidth < 420;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            key: _nikInputKey,
                            controller: _nikController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            maxLength: 16,
                            onChanged: (val) {
                              setState(() {});
                              _onNikChanged(val);
                            },
                            onSubmitted: (value) {
                              if (value.length == 16 &&
                                  RegExp(r'^\d{16}$').hasMatch(value)) {
                                _focusCaptcha();
                              } else {
                                setState(
                                  () => _errorText =
                                      'NIK harus terdiri dari tepat 16 digit angka.',
                                );
                              }
                            },
                            decoration: InputDecoration(
                              labelText: isCompact
                                  ? 'NIK (16 Digit KTP)'
                                  : 'NIK (Nomor Induk Kependudukan)',
                              hintText: 'Masukkan 16 digit NIK sesuai KTP',
                              prefixIcon: const Icon(Icons.badge_outlined),
                              suffixIcon: nikLen > 0
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                      ),
                                      tooltip: 'Bersihkan NIK',
                                      onPressed: () {
                                        _captcha.clearAll();
                                        setState(() {
                                          _nikController.clear();
                                          _nikFromOcr = false;
                                          _errorText = null;
                                        });
                                      },
                                    )
                                  : null,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              counterText: '',
                            ),
                          ),
                        ),
                        if (isMobilePlatform) ...[
                          const SizedBox(width: 10),
                          SizedBox(
                            height: 56,
                            width: 56,
                            child: _scanningNik
                                ? const Center(
                                    child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                      ),
                                    ),
                                  )
                                : IconButton.filledTonal(
                                    key: _scanNikButtonKey,
                                    onPressed: _scanAndFillNik,
                                    icon: const Icon(
                                      Icons.document_scanner_outlined,
                                    ),
                                    tooltip: 'Pindai NIK dari Foto KTP atau KK',
                                    style: IconButton.styleFrom(
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                  ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: nikProgress),
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 4,
                      backgroundColor: scheme.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isNikComplete
                            ? scheme.primary
                            : scheme.primary.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                ),

                if (_nikFromOcr) ...[
                  const SizedBox(height: 10),
                  const AppAlertBanner(
                    message:
                        'NIK terisi otomatis dari pindaian dokumen. Pastikan 16 digit sudah sesuai KTP/KK.',
                    tone: AppBadgeTone.warning,
                  ),
                ],

                const SizedBox(height: 20),
                CaptchaVerificationSection(
                  controller: _captcha,
                  sectionLabel: 'VERIFIKASI HURUF KODE (CAPTCHA)',
                  captchaAreaKey: _captchaAreaKey,
                  captchaInputKey: _captchaInputKey,
                  enabled: _canGenerateCaptcha,
                  busy: _submitting,
                  disabledHint:
                      'Isi minimal $_minNikForCaptcha digit NIK untuk memuat huruf kode',
                  refreshLabel: 'Ganti Kode',
                  inputLabel: 'Huruf kode',
                  inputHint: 'Ketik 4 huruf/angka kode di atas',
                  inputPrefixIcon: const Icon(Icons.key_rounded),
                  showClearButton: false,
                  wrappedCard: true,
                  imageHeight: 70,
                  inputBorderRadius: 14,
                  textInputAction: TextInputAction.search,
                  onRefresh: () => _loadCaptcha(spinRefreshIcon: true),
                  onSubmitted: _submit,
                ),

                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: _errorText == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: AppAlertBanner(
                            message: _errorText!,
                            tone: AppBadgeTone.error,
                          ),
                        ),
                ),

                const SizedBox(height: 20),
                ListenableBuilder(
                  listenable: _captcha,
                  builder: (context, _) {
                    return FilledButton.icon(
                      key: _submitButtonKey,
                      onPressed: _submitting || _captcha.isLoading
                          ? null
                          : _submit,
                      icon: _submitting
                          ? SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: scheme.onPrimary,
                              ),
                            )
                          : const Icon(Icons.search_rounded),
                      label: Text(
                        _submitting ? 'Memeriksa Data DTSEN...' : 'Cari Data',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(double.infinity, 52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
