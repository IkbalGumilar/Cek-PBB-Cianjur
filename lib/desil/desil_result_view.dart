import 'package:material_ui/material_ui.dart';

import '../ui/app_design_system.dart';
import 'bansos_client.dart';

/// Tampilan hasil pencarian data Desil DTSEN dan kepesertaan bantuan sosial.
class DesilResultView extends StatelessWidget {
  final BansosResult result;
  final VoidCallback onReset;

  const DesilResultView({
    super.key,
    required this.result,
    required this.onReset,
  });

  /// Mengembalikan `(minDesil, maxDesil)` dari teks desil Kemensos.
  static (int, int)? parseDesilBounds(String raw) {
    final rangeMatch = RegExp(
      r'\b(10|[1-9])\s*(?:[-–—]|s\.?\/?d\.?|sampai)\s*(10|[1-9])\b',
      caseSensitive: false,
    ).firstMatch(raw);
    if (rangeMatch != null) {
      final a = int.tryParse(rangeMatch.group(1)!);
      final b = int.tryParse(rangeMatch.group(2)!);
      if (a != null && b != null) {
        return a <= b ? (a, b) : (b, a);
      }
    }
    final singleMatch = RegExp(r'\b(10|[1-9])\b').firstMatch(raw);
    if (singleMatch == null) return null;
    final val = int.tryParse(singleMatch.group(1)!);
    return val != null ? (val, val) : null;
  }

  static String describeDesilEligibility((int, int)? bounds) {
    if (bounds == null) {
      return 'Kelompok kesejahteraan berdasarkan Data Tunggal Sosial dan Ekonomi Nasional (DTSEN).';
    }
    final (minD, maxD) = bounds;
    if (minD >= 1 && maxD <= 5) {
      return 'Masuk kelompok sasaran program bantuan sosial (PKH, Sembako, & PBI-JK) sesuai ketentuan DTSEN Kemensos.';
    }
    if (minD >= 6) {
      return 'Di luar kelompok prioritas utama bantuan sosial sesuai ketentuan DTSEN Kemensos.';
    }
    return 'Kelompok kesejahteraan keluarga berdasarkan Data Tunggal Sosial dan Ekonomi Nasional (DTSEN).';
  }

  static bool isPositiveStatus(String status) {
    final s = status.trim().toUpperCase();
    if (s.isEmpty || s == '—' || s == '-') return false;
    if (s.contains('TIDAK') || s.contains('NON') || s.contains('BELUM')) {
      return false;
    }
    return s.contains('YA') || s.contains('AKTIF') || s.contains('TERDAFTAR');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final desilBounds = parseDesilBounds(result.desil);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Kartu Profil & Peringkat Desil
        AppAnimatedReveal(
          duration: const Duration(milliseconds: 220),
          child: Card(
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Hasil Pencarian Data',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (result.periodeDtsen.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            result.periodeDtsen,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Identitas Penerima Manfaat
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(
                            Icons.person_rounded,
                            color: scheme.onPrimary,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'NAMA PENERIMA MANFAAT',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                ),
                              ),
                              const SizedBox(height: 2),
                              SelectableText(
                                result.nama,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Box Kelompok Kesejahteraan DTSEN
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: scheme.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'KELOMPOK DESIL DTSEN',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          result.desil,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          describeDesilEligibility(desilBounds),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  SizedBox(
                    width: double.infinity,
                    child: _DesilMiniStatBox(
                      label: 'STATUS KPD (DISABILITAS)',
                      value: result.statusKpd,
                      icon: Icons.accessible_rounded,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 2. Kartu Program Bansos Beranimasi Bertingkat (Sembako, PKH, PBI-JK)
        AppAnimatedReveal(
          duration: const Duration(milliseconds: 290),
          child: _BansosProgramCard(
            title: 'Bantuan Sembako (BPNT)',
            subtitle: 'Bantuan Pangan Non Tunai',
            icon: Icons.shopping_basket_outlined,
            status: result.sembakoStatus,
            periode: result.sembakoPeriode,
          ),
        ),
        const SizedBox(height: 12),
        AppAnimatedReveal(
          duration: const Duration(milliseconds: 360),
          child: _BansosProgramCard(
            title: 'Program Keluarga Harapan (PKH)',
            subtitle: 'Bantuan tunai bersyarat keluarga prasejahtera',
            icon: Icons.family_restroom_rounded,
            status: result.pkhStatus,
            periode: result.pkhPeriode,
          ),
        ),
        const SizedBox(height: 12),
        AppAnimatedReveal(
          duration: const Duration(milliseconds: 430),
          child: _BansosProgramCard(
            title: 'PBI-JK (BPJS Kesehatan)',
            subtitle: 'Penerima Bantuan Iuran Jaminan Kesehatan',
            icon: Icons.medical_services_outlined,
            status: result.pbiJkStatus,
            periode: result.pbiJkPeriode,
            extraLabel: 'Keterangan PBI',
            extraValue: result.keteranganPbi,
          ),
        ),
        const SizedBox(height: 16),

        AppAnimatedReveal(
          duration: const Duration(milliseconds: 500),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppAlertBanner(
                message:
                    'Desil bersifat dinamis. Perubahan data dapat diajukan melalui desa/kelurahan, dinas sosial, atau aplikasi Cek Bansos resmi.',
                tone: AppBadgeTone.info,
              ),
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: onReset,
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text(
                  'Kembali & Cari NIK Lainnya',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DesilMiniStatBox extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _DesilMiniStatBox({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _BansosProgramCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final String status;
  final String periode;
  final String? extraLabel;
  final String? extraValue;

  const _BansosProgramCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.status,
    required this.periode,
    this.extraLabel,
    this.extraValue,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isActive = DesilResultView.isPositiveStatus(status);

    return Card(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isActive
              ? scheme.primary.withValues(alpha: 0.45)
              : scheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isActive
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    size: 22,
                    color: isActive
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? scheme.primary
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isActive
                            ? Icons.check_circle_rounded
                            : Icons.remove_circle_outline_rounded,
                        size: 14,
                        color: isActive
                            ? scheme.onPrimary
                            : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        status,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isActive
                              ? scheme.onPrimary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _DesilDetailCell(label: 'PERIODE', value: periode),
            if (extraLabel != null &&
                extraValue != null &&
                extraValue!.trim().isNotEmpty &&
                extraValue != '—') ...[
              const SizedBox(height: 8),
              _DesilDetailCell(
                label: extraLabel!.toUpperCase(),
                value: extraValue!,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DesilDetailCell extends StatelessWidget {
  final String label;
  final String value;

  const _DesilDetailCell({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 3),
          SelectableText(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
