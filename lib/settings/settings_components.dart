import 'package:material_ui/material_ui.dart';

/// Kerangka halaman standar untuk seluruh sub-halaman Pengaturan.
class SettingsPageScaffold extends StatelessWidget {
  final String title;
  final List<Widget>? actions;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  const SettingsPageScaffold({
    super.key,
    required this.title,
    this.actions,
    required this.children,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      body: SafeArea(
        child: ListView(padding: padding, children: children),
      ),
    );
  }
}

/// Kartu seksi standar dengan elevasi datar, sudut membulat, dan garis tepi
/// halus yang digunakan konsisten di seluruh modul Pengaturan.
class SettingsSectionCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final double borderAlpha;
  final Clip? clipBehavior;

  const SettingsSectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.borderRadius = 16,
    this.borderAlpha = 0.5,
    this.clipBehavior,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = padding != null
        ? Padding(padding: padding!, child: child)
        : child;

    return Card(
      elevation: 0,
      margin: margin,
      color: scheme.surfaceContainerLow,
      clipBehavior: clipBehavior,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(borderRadius),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: borderAlpha),
        ),
      ),
      child: content,
    );
  }
}

/// Header konsisten untuk kartu pengaturan dengan ikon, judul, widget trailing
/// opsional, dan deskripsi singkat opsional.
class SettingsSectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? description;
  final Widget? trailing;

  const SettingsSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: scheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
        if (description != null) ...[
          const SizedBox(height: 6),
          Text(description!, style: textTheme.bodySmall),
        ],
      ],
    );
  }
}

/// Satu opsi pilihan tunggal untuk [showSettingsRadioDialog].
class SettingsRadioOption<T> {
  final T value;
  final String title;
  final String? subtitle;
  final bool enabled;

  const SettingsRadioOption({
    required this.value,
    required this.title,
    this.subtitle,
    this.enabled = true,
  });
}

/// Dialog pilihan tunggal generik berbasis [RadioGroup] untuk seluruh opsi
/// pengaturan (metode kunci, waktu timeout, frekuensi cadangan, jaringan).
Future<T?> showSettingsRadioDialog<T>(
  BuildContext context, {
  required String title,
  required T groupValue,
  required List<SettingsRadioOption<T>> options,
}) {
  return showDialog<T>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: RadioGroup<T>(
        groupValue: groupValue,
        onChanged: (val) => Navigator.of(ctx).pop(val),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: options
              .map(
                (option) => RadioListTile<T>(
                  title: Text(option.title),
                  subtitle: option.subtitle != null
                      ? Text(option.subtitle!)
                      : null,
                  value: option.value,
                  enabled: option.enabled,
                ),
              )
              .toList(),
        ),
      ),
    ),
  );
}
