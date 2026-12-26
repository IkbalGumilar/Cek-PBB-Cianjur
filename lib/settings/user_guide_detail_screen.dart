import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'user_guide_data.dart';
import 'user_guide_pin_canvas.dart';

/// Layar pembaca detail topik panduan visual interaktif bertitik nomor.
class GuideTopicDetailScreen extends StatefulWidget {
  final List<GuideTopic> topics;
  final int initialTopicIndex;

  const GuideTopicDetailScreen({
    super.key,
    required this.topics,
    required this.initialTopicIndex,
  });

  @override
  State<GuideTopicDetailScreen> createState() => _GuideTopicDetailScreenState();
}

class _GuideTopicDetailScreenState extends State<GuideTopicDetailScreen> {
  late int _topicIndex;
  int _selectedPinIndex = 0;
  bool _showPins = true;
  final ScrollController _scrollController = ScrollController();

  GuideTopic get _topic => widget.topics[_topicIndex];

  @override
  void initState() {
    super.initState();
    _topicIndex = widget.initialTopicIndex.clamp(0, widget.topics.length - 1);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _selectPin(int index) {
    if (index < 0 || index >= _topic.pins.length) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedPinIndex = index;
      _showPins = true;
    });
  }

  void _switchTopic(int newIndex) {
    if (newIndex < 0 || newIndex >= widget.topics.length) return;
    HapticFeedback.lightImpact();
    setState(() {
      _topicIndex = newIndex;
      _selectedPinIndex = 0;
      _showPins = true;
    });
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _openFullscreenViewer() {
    showDialog<void>(
      context: context,
      builder: (_) => _FullscreenGuideImageDialog(
        topic: _topic,
        initialSelectedPinIndex: _selectedPinIndex,
        onPinSelected: (idx) => setState(() => _selectedPinIndex = idx),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final topic = _topic;
    final activePin = topic.pins.isNotEmpty
        ? topic.pins[_selectedPinIndex.clamp(0, topic.pins.length - 1)]
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${topic.chapterBadge} • ${topic.title}',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          IconButton(
            tooltip: 'Perbesar Gambar Layar',
            icon: const Icon(Icons.zoom_out_map_rounded),
            onPressed: _openFullscreenViewer,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _buildTopicSummaryCard(context, scheme, topic),
            const SizedBox(height: 14),
            _buildInteractiveSpotlightCard(context, scheme, topic, activePin),
            const SizedBox(height: 18),
            Row(
              children: [
                Icon(
                  Icons.format_list_numbered_rounded,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Daftar Lengkap Elemen & Fungsi (${topic.pins.length} Titik)',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...List.generate(topic.pins.length, (idx) {
              return _GuidePinDetailTile(
                pin: topic.pins[idx],
                isSelected: idx == _selectedPinIndex,
                onTap: () => _selectPin(idx),
              );
            }),
            const SizedBox(height: 14),
            _buildChapterNavigationRow(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopicSummaryCard(
    BuildContext context,
    ColorScheme scheme,
    GuideTopic topic,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: topic.category.color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${topic.chapterBadge} • ${topic.category.label}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: topic.category.color,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                'Layar ${_topicIndex + 1} dari ${widget.topics.length}',
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            topic.title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            topic.summary,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          if (topic.warningNote != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.amber.shade700.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: Colors.amber.shade800,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      topic.warningNote!,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInteractiveSpotlightCard(
    BuildContext context,
    ColorScheme scheme,
    GuideTopic topic,
    GuidePin? activePin,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.touch_app_rounded, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Ketuk nomor pada gambar atau tombol panah di bawah',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                selected: _showPins,
                label: Text(
                  _showPins ? 'Titik Aktif' : 'Sembunyi',
                  style: const TextStyle(fontSize: 11),
                ),
                onSelected: (val) => setState(() => _showPins = val),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Center(
            child: SizedBox(
              width: 196,
              child: AspectRatio(
                aspectRatio: 1080 / 2246,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: scheme.outline.withValues(alpha: 0.45),
                      width: 2.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.20),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InteractiveGuideScreenshot(
                    imageAsset: topic.imageAsset,
                    pins: topic.pins,
                    selectedPinIndex: _selectedPinIndex,
                    showPins: _showPins,
                    onPinTapped: _selectPin,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: _openFullscreenViewer,
            icon: const Icon(Icons.zoom_in_rounded, size: 17),
            label: const Text(
              'Perbesar Layar Penuh (Zoom)',
              style: TextStyle(fontSize: 11.5),
            ),
          ),
          if (activePin != null) ...[
            const SizedBox(height: 6),
            _buildActivePinSpotlight(context, scheme, topic, activePin),
          ],
        ],
      ),
    );
  }

  Widget _buildActivePinSpotlight(
    BuildContext context,
    ColorScheme scheme,
    GuideTopic topic,
    GuidePin activePin,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: activePin.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: activePin.color.withValues(alpha: 0.65),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: activePin.color,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Titik #${activePin.number} dari ${topic.pins.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Spacer(),
              IconButton.filledTonal(
                visualDensity: VisualDensity.compact,
                tooltip: 'Titik Sebelumnya',
                onPressed: _selectedPinIndex > 0
                    ? () => _selectPin(_selectedPinIndex - 1)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              const SizedBox(width: 4),
              IconButton.filledTonal(
                visualDensity: VisualDensity.compact,
                tooltip: 'Titik Berikutnya',
                onPressed: _selectedPinIndex < topic.pins.length - 1
                    ? () => _selectPin(_selectedPinIndex + 1)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            activePin.title,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            activePin.description,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: scheme.onSurface,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChapterNavigationRow() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _topicIndex > 0
                ? () => _switchTopic(_topicIndex - 1)
                : null,
            icon: const Icon(Icons.arrow_back_rounded, size: 18),
            label: Text(
              _topicIndex > 0
                  ? widget.topics[_topicIndex - 1].title
                  : 'Bab Awal',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            onPressed: _topicIndex < widget.topics.length - 1
                ? () => _switchTopic(_topicIndex + 1)
                : null,
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(
              _topicIndex < widget.topics.length - 1
                  ? widget.topics[_topicIndex + 1].title
                  : 'Bab Akhir',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            ),
          ),
        ),
      ],
    );
  }
}

class _GuidePinDetailTile extends StatelessWidget {
  final GuidePin pin;
  final bool isSelected;
  final VoidCallback onTap;

  const _GuidePinDetailTile({
    required this.pin,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: isSelected
                ? pin.color.withValues(alpha: 0.10)
                : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? pin.color
                  : scheme.outlineVariant.withValues(alpha: 0.4),
              width: isSelected ? 1.8 : 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GuidePinBadge(
                number: pin.number,
                color: pin.color,
                size: 28,
                fontSize: 13,
                highlighted: isSelected,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            pin.title,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (isSelected)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: pin.color,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              'Disorot',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      pin.description,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    if (pin.tip != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest.withValues(
                            alpha: 0.6,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.lightbulb_outline_rounded,
                              size: 15,
                              color: pin.color,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                pin.tip!,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FullscreenGuideImageDialog extends StatefulWidget {
  final GuideTopic topic;
  final int initialSelectedPinIndex;
  final ValueChanged<int> onPinSelected;

  const _FullscreenGuideImageDialog({
    required this.topic,
    required this.initialSelectedPinIndex,
    required this.onPinSelected,
  });

  @override
  State<_FullscreenGuideImageDialog> createState() =>
      _FullscreenGuideImageDialogState();
}

class _FullscreenGuideImageDialogState
    extends State<_FullscreenGuideImageDialog> {
  late int _selectedIdx;

  @override
  void initState() {
    super.initState();
    _selectedIdx = widget.initialSelectedPinIndex;
  }

  @override
  Widget build(BuildContext context) {
    final pin = widget.topic.pins[_selectedIdx];
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.topic.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1080 / 2246,
                    child: InteractiveGuideScreenshot(
                      imageAsset: widget.topic.imageAsset,
                      pins: widget.topic.pins,
                      selectedPinIndex: _selectedIdx,
                      showPins: true,
                      onPinTapped: (idx) {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedIdx = idx);
                        widget.onPinSelected(idx);
                      },
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              color: Colors.grey.shade900,
              child: Row(
                children: [
                  GuidePinBadge(
                    number: pin.number,
                    color: pin.color,
                    size: 28,
                    fontSize: 13,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          pin.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          pin.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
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
