import 'package:material_ui/material_ui.dart';

import '../../blok_record.dart';
import '../map_models.dart';

/// Kartu rincian titik objek pajak (mendukung satu maupun banyak NOP pada 1 koordinat).
class MapTaxDotDetailCard extends StatelessWidget {
  final MapTaxDot dot;
  final String activeDesaName;
  final bool isDark;
  final VoidCallback onClose;
  final VoidCallback onHighlightOwner;
  final VoidCallback onAddNop;
  final ValueChanged<BlokRecord> onRemoveSingleNop;
  final VoidCallback onRemoveWholeDot;

  const MapTaxDotDetailCard({
    super.key,
    required this.dot,
    required this.activeDesaName,
    required this.isDark,
    required this.onClose,
    required this.onHighlightOwner,
    required this.onAddNop,
    required this.onRemoveSingleNop,
    required this.onRemoveWholeDot,
  });

  @override
  Widget build(BuildContext context) {
    final isOwnerSame = dot.isOwnerAddressSame;
    final hasMultiNop = dot.spptList.length > 1;
    final statusLabelText = hasMultiNop && dot.statusBayar.isNotEmpty
        ? dot.statusBayar
        : dot.status.label;

    return Card(
      elevation: 14,
      color: isDark ? const Color(0xF21A2234) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFF1C40F), width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 330),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _DetailCardHeader(
                dot: dot,
                hasMultiNop: hasMultiNop,
                onClose: onClose,
              ),
              const Divider(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _DetailStatItem(
                      label: 'STATUS BAYAR',
                      value: statusLabelText,
                      valueColor: dot.status.color,
                    ),
                  ),
                  Expanded(
                    child: _DetailStatItem(
                      label: hasMultiNop ? 'TOTAL PBB' : 'POKOK PBB',
                      value: dot.jumlahPbb.isNotEmpty ? dot.jumlahPbb : '-',
                    ),
                  ),
                  Expanded(
                    child: _DetailStatItem(
                      label: 'BLOK / NO URUT',
                      value: 'Blok ${dot.blok} (#${dot.nomorUrut})',
                    ),
                  ),
                ],
              ),
              if (hasMultiNop) ...[
                const SizedBox(height: 10),
                _MultiNopListSection(
                  spptList: dot.spptList,
                  isDark: isDark,
                  onRemoveSingleNop: onRemoveSingleNop,
                ),
              ],
              const SizedBox(height: 10),
              _OwnerAddressRelationBanner(
                dot: dot,
                isOwnerSame: isOwnerSame,
                activeDesaName: activeDesaName,
                onHighlightOwner: onHighlightOwner,
              ),
              const SizedBox(height: 10),
              _DotPinActionRow(
                dot: dot,
                hasMultiNop: hasMultiNop,
                onAddNop: onAddNop,
                onRemoveSingleNop: onRemoveSingleNop,
                onRemoveWholeDot: onRemoveWholeDot,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailCardHeader extends StatelessWidget {
  final MapTaxDot dot;
  final bool hasMultiNop;
  final VoidCallback onClose;

  const _DetailCardHeader({
    required this.dot,
    required this.hasMultiNop,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: dot.status.color,
          child: Icon(dot.status.icon, size: 18, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dot.namaWajibPajak,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                hasMultiNop
                    ? '${dot.spptList.length} NOP • ${dot.coordinate.latitude.toStringAsFixed(5)}, ${dot.coordinate.longitude.toStringAsFixed(5)}'
                    : 'NOP: ${dot.nop}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: Colors.blueGrey,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close, size: 18),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          onPressed: onClose,
        ),
      ],
    );
  }
}

class _DetailStatItem extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _DetailStatItem({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w900,
            color: Colors.blueGrey,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: valueColor,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _MultiNopListSection extends StatelessWidget {
  final List<BlokRecord> spptList;
  final bool isDark;
  final ValueChanged<BlokRecord> onRemoveSingleNop;

  const _MultiNopListSection({
    required this.spptList,
    required this.isDark,
    required this.onRemoveSingleNop,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.blueGrey.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.blueGrey.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Daftar ${spptList.length} NOP pada Koordinat Ini:',
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: Colors.blueGrey,
            ),
          ),
          const SizedBox(height: 4),
          ...spptList.map((rec) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Icon(
                    rec.isPaid
                        ? Icons.check_circle_rounded
                        : Icons.schedule_rounded,
                    size: 14,
                    color: rec.isPaid
                        ? Colors.green.shade600
                        : Colors.orange.shade700,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rec.namaWajibPajak,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${rec.nop} • ${rec.jumlahPbb.isNotEmpty ? rec.jumlahPbb : '-'}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9.5,
                            color: Colors.blueGrey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    tooltip: 'Hapus NOP ini dari koordinat',
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 16,
                      color: Colors.redAccent,
                    ),
                    onPressed: () => onRemoveSingleNop(rec),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _OwnerAddressRelationBanner extends StatelessWidget {
  final MapTaxDot dot;
  final bool isOwnerSame;
  final String activeDesaName;
  final VoidCallback onHighlightOwner;

  const _OwnerAddressRelationBanner({
    required this.dot,
    required this.isOwnerSame,
    required this.activeDesaName,
    required this.onHighlightOwner,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isOwnerSame
            ? Colors.green.withValues(alpha: 0.1)
            : Colors.amber.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isOwnerSame
              ? Colors.green.withValues(alpha: 0.3)
              : Colors.amber.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isOwnerSame ? Icons.home_rounded : Icons.landscape_rounded,
            size: 20,
            color: isOwnerSame ? Colors.green : Colors.amber.shade800,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isOwnerSame
                      ? '🏠 Rumah Tempat Tinggal WP'
                      : '🌾 Objek Terpisah (Sawah/Kebun/Tanah)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isOwnerSame ? Colors.green : Colors.amber.shade800,
                  ),
                ),
                Text(
                  isOwnerSame
                      ? 'Alamat Objek: ${dot.alamatObjek.isNotEmpty ? dot.alamatObjek : 'Desa $activeDesaName'}'
                      : 'Alamat Pemilik: ${dot.alamatWp.isNotEmpty ? dot.alamatWp : 'Luar Wilayah Objek'}',
                  style: const TextStyle(fontSize: 10),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (!isOwnerSame && dot.ownerCoordinate != null)
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              icon: const Icon(Icons.my_location_rounded, size: 14),
              label: const Text(
                'Sorot Pemilik',
                style: TextStyle(fontSize: 10),
              ),
              onPressed: onHighlightOwner,
            ),
        ],
      ),
    );
  }
}

class _DotPinActionRow extends StatelessWidget {
  final MapTaxDot dot;
  final bool hasMultiNop;
  final VoidCallback onAddNop;
  final ValueChanged<BlokRecord> onRemoveSingleNop;
  final VoidCallback onRemoveWholeDot;

  const _DotPinActionRow({
    required this.dot,
    required this.hasMultiNop,
    required this.onAddNop,
    required this.onRemoveSingleNop,
    required this.onRemoveWholeDot,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: FilledButton.tonalIcon(
            key: const ValueKey('btn_add_nop_at_dot'),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.add_location_alt_rounded, size: 15),
            label: const Text(
              'Tambah NOP di Titik Ini',
              style: TextStyle(fontSize: 11),
            ),
            onPressed: onAddNop,
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          key: const ValueKey('btn_remove_pin_dot'),
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            foregroundColor: Colors.redAccent,
            side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.45)),
          ),
          icon: const Icon(Icons.delete_outline_rounded, size: 15),
          label: Text(
            hasMultiNop ? 'Hapus Titik' : 'Hapus Pin',
            style: const TextStyle(fontSize: 11),
          ),
          onPressed: () {
            if (!hasMultiNop && dot.spptList.length == 1) {
              onRemoveSingleNop(dot.spptList.first);
            } else {
              onRemoveWholeDot();
            }
          },
        ),
      ],
    );
  }
}
