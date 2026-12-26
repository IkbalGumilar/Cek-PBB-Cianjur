import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Pengendali keadaan (state controller) bersama untuk verifikasi Captcha.
///
/// Mengenkapsulasi teks input, fokus, byte gambar, status pemuatan, deteksi
/// kedaluwarsa (`staleAfter`), rotasi ikon segarkan, serta validasi error kolom.
class CaptchaController extends ChangeNotifier {
  final TextEditingController textController = TextEditingController();
  final FocusNode focusNode = FocusNode();
  final Duration? staleAfter;

  Uint8List? _imageBytes;
  DateTime? _loadedAt;
  bool _loading = false;
  String? _fieldError;
  int _refreshTurns = 0;
  bool _disposed = false;

  CaptchaController({this.staleAfter});

  Uint8List? get imageBytes => _imageBytes;
  DateTime? get loadedAt => _loadedAt;
  bool get isLoading => _loading;
  String? get fieldError => _fieldError;
  int get refreshTurns => _refreshTurns;
  String get code => textController.text.trim();

  bool get isStale {
    final ttl = staleAfter;
    if (ttl == null) return _loadedAt == null;
    return _loadedAt == null || DateTime.now().difference(_loadedAt!) > ttl;
  }

  bool get needsRefresh => _imageBytes == null || isStale;

  void setFieldError(String? message) {
    if (_fieldError == message) return;
    _fieldError = message;
    _notify();
  }

  void clearFieldErrorIfFilled(String value) {
    if (_fieldError != null && value.trim().isNotEmpty) {
      _fieldError = null;
      _notify();
    }
  }

  void clearInput() {
    textController.clear();
    if (_fieldError != null) {
      _fieldError = null;
      _notify();
    }
  }

  void clearAll() {
    textController.clear();
    _imageBytes = null;
    _loadedAt = null;
    _loading = false;
    _fieldError = null;
    _notify();
  }

  void requestFocus() {
    if (!_disposed) {
      focusNode.requestFocus();
    }
  }

  Future<bool> load(
    Future<Uint8List> Function() fetcher, {
    bool spinRefreshIcon = false,
    void Function(Object error)? onError,
  }) async {
    if (_disposed) return false;
    if (spinRefreshIcon) {
      _refreshTurns++;
    }
    _loading = true;
    _notify();

    try {
      final bytes = await fetcher();
      if (_disposed) return false;
      _imageBytes = bytes;
      _loadedAt = DateTime.now();
      return true;
    } catch (e) {
      if (_disposed) return false;
      onError?.call(e);
      return false;
    } finally {
      if (!_disposed) {
        _loading = false;
        _notify();
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    textController.dispose();
    focusNode.dispose();
    super.dispose();
  }
}

/// Komponen UI terpadu untuk menampilkan gambar Captcha, tombol muat ulang,
/// serta kolom pengisian kode verifikasi yang dipakai oleh PBB dan Desil.
class CaptchaVerificationSection extends StatelessWidget {
  final CaptchaController controller;
  final VoidCallback onRefresh;
  final VoidCallback onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final bool busy;
  final String? sectionLabel;
  final String? disabledHint;
  final String refreshLabel;
  final String inputLabel;
  final String inputHint;
  final Widget? inputPrefixIcon;
  final bool showClearButton;
  final bool wrappedCard;
  final double imageHeight;
  final double? inputBorderRadius;
  final TextInputAction textInputAction;
  final GlobalKey? captchaAreaKey;
  final GlobalKey? captchaInputKey;

  const CaptchaVerificationSection({
    super.key,
    required this.controller,
    required this.onRefresh,
    required this.onSubmitted,
    this.onChanged,
    this.enabled = true,
    this.busy = false,
    this.sectionLabel,
    this.disabledHint,
    this.refreshLabel = 'Ganti Kode Gambar',
    this.inputLabel = 'Kode Verifikasi',
    this.inputHint = 'Ketik huruf pada gambar di atas',
    this.inputPrefixIcon,
    this.showClearButton = true,
    this.wrappedCard = false,
    this.imageHeight = 84,
    this.inputBorderRadius,
    this.textInputAction = TextInputAction.go,
    this.captchaAreaKey,
    this.captchaInputKey,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final inputField = _buildInputField(context);

        if (wrappedCard) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sectionLabel != null) ...[
                Text(
                  sectionLabel!,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Container(
                key: captchaAreaKey,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          height: imageHeight + 4,
                          child: _buildAnimatedImagePreview(context),
                        ),
                        _buildRefreshButton(),
                      ],
                    ),
                    const SizedBox(height: 12),
                    inputField,
                  ],
                ),
              ),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              key: captchaAreaKey,
              children: [
                Center(child: _buildInlineImagePreview(context)),
                const SizedBox(height: 6),
                Center(child: _buildRefreshButton()),
              ],
            ),
            const SizedBox(height: 8),
            inputField,
          ],
        );
      },
    );
  }

  Widget _buildInlineImagePreview(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (controller.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: CircularProgressIndicator(),
      );
    }
    final bytes = controller.imageBytes;
    if (bytes == null) {
      return const Text('Gambar kode belum muncul');
    }
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.memory(bytes, height: imageHeight),
    );
  }

  Widget _buildAnimatedImagePreview(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bytes = controller.imageBytes;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: controller.isLoading
          ? Center(
              key: const ValueKey('cap_loading'),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                  const SizedBox(width: 10),
                  Text('Memuat kode...', style: theme.textTheme.bodySmall),
                ],
              ),
            )
          : !enabled
          ? Center(
              key: const ValueKey('cap_wait_condition'),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_clock_outlined,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      disabledHint ?? 'Lengkapi data untuk memuat huruf kode',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : bytes == null
          ? Center(
              key: const ValueKey('cap_empty'),
              child: Text(
                'Gambar kode belum muncul',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          : Container(
              key: ValueKey(bytes.hashCode),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.memory(
                bytes,
                height: imageHeight,
                fit: BoxFit.contain,
              ),
            ),
    );
  }

  Widget _buildRefreshButton() {
    final disabled = controller.isLoading || busy || !enabled;
    return TextButton.icon(
      onPressed: disabled ? null : onRefresh,
      icon: AnimatedRotation(
        turns: controller.refreshTurns.toDouble(),
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutBack,
        child: const Icon(Icons.refresh_rounded, size: 18),
      ),
      label: Text(refreshLabel),
    );
  }

  Widget _buildInputField(BuildContext context) {
    final border = inputBorderRadius != null
        ? OutlineInputBorder(
            borderRadius: BorderRadius.circular(inputBorderRadius!),
          )
        : const OutlineInputBorder();

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller.textController,
      builder: (context, value, _) {
        return TextField(
          key: captchaInputKey,
          controller: controller.textController,
          focusNode: controller.focusNode,
          enabled: enabled,
          textInputAction: textInputAction,
          onEditingComplete: () {},
          textCapitalization: TextCapitalization.none,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: inputLabel,
            hintText: inputHint,
            prefixIcon: inputPrefixIcon,
            border: border,
            errorText: controller.fieldError,
            errorMaxLines: 2,
            suffixIcon: showClearButton && value.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 20),
                    tooltip: 'Hapus teks',
                    onPressed: () {
                      controller.clearInput();
                      controller.requestFocus();
                    },
                  )
                : null,
          ),
          onChanged: (val) {
            controller.clearFieldErrorIfFilled(val);
            onChanged?.call(val);
          },
          onSubmitted: (_) {
            if (!busy && (!wrappedCard || !controller.isLoading)) {
              onSubmitted();
            }
          },
        );
      },
    );
  }
}
