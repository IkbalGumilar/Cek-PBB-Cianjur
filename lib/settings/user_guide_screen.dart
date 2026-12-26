import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../feature_tour/feature_tour.dart';
import 'settings_components.dart';
import 'user_guide_data.dart';
import 'user_guide_detail_screen.dart';
import 'user_guide_pin_canvas.dart';

export 'user_guide_detail_screen.dart' show GuideTopicDetailScreen;

class UserGuideScreen extends StatefulWidget {
  const UserGuideScreen({super.key});

  @override
  State<UserGuideScreen> createState() => _UserGuideScreenState();
}

class _UserGuideScreenState extends State<UserGuideScreen> {
  final TextEditingController _searchController = TextEditingController();
  GuideCategory _selectedCategory = GuideCategory.all;
  String _searchQuery = '';
  int? _expandedFaqIndex = 0;

  static const List<String> _quickKeywords = [
    'QRIS',
    'Banyak NOP',
    'DHKP',
    'Kolektif',
    'Google Drive',
    'Saweria',
    'Keamanan',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<GuideTopic> get _filteredTopics {
    final q = _searchQuery.trim().toLowerCase();
    return UserGuideRepository.topics.where((topic) {
      if (_selectedCategory != GuideCategory.all &&
          _selectedCategory != GuideCategory.faq &&
          topic.category != _selectedCategory) {
        return false;
      }
      if (_selectedCategory == GuideCategory.faq) {
        return false;
      }
      if (q.isEmpty) return true;
      if (topic.title.toLowerCase().contains(q) ||
          topic.subtitle.toLowerCase().contains(q) ||
          topic.summary.toLowerCase().contains(q) ||
          topic.chapterBadge.toLowerCase().contains(q)) {
        return true;
      }
      for (final pin in topic.pins) {
        if (pin.title.toLowerCase().contains(q) ||
            pin.description.toLowerCase().contains(q) ||
            (pin.tip?.toLowerCase().contains(q) ?? false)) {
          return true;
        }
      }
      return false;
    }).toList();
  }

  List<GuideFaqItem> get _filteredFaqs {
    final q = _searchQuery.trim().toLowerCase();
    return UserGuideRepository.faqs.where((faq) {
      if (_selectedCategory != GuideCategory.all &&
          _selectedCategory != GuideCategory.faq &&
          faq.category != _selectedCategory) {
        return false;
      }
      if (q.isEmpty) return true;
      return faq.question.toLowerCase().contains(q) ||
          faq.answer.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _resetInteractiveTours() async {
    await FeatureTourStore.resetAllTours();
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Tur petunjuk interaktif di semua halaman telah diaktifkan kembali.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openTopic(GuideTopic topic) {
    final allTopics = UserGuideRepository.topics;
    final initialIndex = allTopics.indexOf(topic);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GuideTopicDetailScreen(
          topics: allTopics,
          initialTopicIndex: initialIndex >= 0 ? initialIndex : 0,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final topics = _filteredTopics;
    final faqs = _filteredFaqs;
    final totalPins = UserGuideRepository.topics.fold<int>(
      0,
      (sum, item) => sum + item.pins.length,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Buku Panduan & Bantuan')),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: _buildHeroCard(context, scheme, totalPins),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: _buildSearchSection(scheme),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final cat in GuideCategory.values)
                      FilterChip(
                        visualDensity: VisualDensity.compact,
                        selected: _selectedCategory == cat,
                        showCheckmark: false,
                        avatar: Icon(
                          cat.icon,
                          size: 16,
                          color: _selectedCategory == cat
                              ? scheme.onPrimary
                              : cat.color,
                        ),
                        label: Text(
                          cat.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: _selectedCategory == cat
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: _selectedCategory == cat
                                ? scheme.onPrimary
                                : scheme.onSurface,
                          ),
                        ),
                        selectedColor: scheme.primary,
                        backgroundColor: scheme.surfaceContainerLow,
                        side: BorderSide(
                          color: _selectedCategory == cat
                              ? scheme.primary
                              : scheme.outlineVariant.withValues(alpha: 0.5),
                        ),
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedCategory = cat);
                        },
                      ),
                  ],
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            if (topics.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.menu_book_rounded,
                        size: 20,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Daftar Bab Panduan Visual (${topics.length} Layar)',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        'Ketuk untuk membuka',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.separated(
                  itemCount: topics.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final topic = topics[index];
                    return _GuideTopicCard(
                      topic: topic,
                      onTap: () => _openTopic(topic),
                    );
                  },
                ),
              ),
            ],
            if (faqs.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.quiz_rounded,
                        size: 20,
                        color: Colors.orange.shade800,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Tanya Jawab & Solusi Cepat (FAQ)',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                sliver: SliverList.separated(
                  itemCount: faqs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final faq = faqs[index];
                    final isExpanded = _expandedFaqIndex == index;
                    return _FaqCard(
                      faq: faq,
                      isExpanded: isExpanded,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _expandedFaqIndex = isExpanded ? null : index;
                        });
                      },
                    );
                  },
                ),
              ),
            ],
            if (topics.isEmpty && faqs.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Column(
                    children: [
                      Icon(
                        Icons.search_off_rounded,
                        size: 56,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Tidak ditemukan panduan untuk "$_searchQuery"',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Coba gunakan kata kunci lain seperti "Blok", "QRIS", "DHKP", atau "Kolektif".',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                            _selectedCategory = GuideCategory.all;
                          });
                        },
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Tampilkan Semua Panduan'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroCard(
    BuildContext context,
    ColorScheme scheme,
    int totalPins,
  ) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primaryContainer, scheme.surfaceContainerHighest],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.auto_stories_rounded,
                  color: scheme.onPrimary,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Panduan Visual Interaktif',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Pelajari fungsi setiap tombol dan menu melalui tangkapan layar bertitik nomor yang dapat diketuk secara langsung.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildStatPill(
                scheme,
                Icons.phone_android_rounded,
                '${UserGuideRepository.topics.length} Layar Fitur',
              ),
              _buildStatPill(
                scheme,
                Icons.touch_app_rounded,
                '$totalPins Titik Panduan',
              ),
              _buildStatPill(
                scheme,
                Icons.offline_pin_rounded,
                'Bisa Dibaca Offline',
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _resetInteractiveTours,
              icon: const Icon(Icons.replay_circle_filled_rounded, size: 18),
              label: const Text(
                'Aktifkan Ulang Tur Layar',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: scheme.surface.withValues(alpha: 0.65),
                side: BorderSide(color: scheme.primary.withValues(alpha: 0.4)),
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatPill(ColorScheme scheme, IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.primary),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchSection(ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          onChanged: (val) => setState(() => _searchQuery = val),
          decoration: InputDecoration(
            hintText:
                'Cari fitur, tombol, atau masalah (mis. QRIS, Kolektif)...',
            hintStyle: TextStyle(
              fontSize: 13.5,
              color: scheme.onSurfaceVariant,
            ),
            prefixIcon: Icon(Icons.search_rounded, color: scheme.primary),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            filled: true,
            fillColor: scheme.surfaceContainerLow,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Text(
                'Populer:',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 6),
              ..._quickKeywords.map((kw) {
                final isSelected =
                    _searchQuery.toLowerCase() == kw.toLowerCase();
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: isSelected
                        ? scheme.secondaryContainer
                        : scheme.surfaceContainerLowest,
                    side: BorderSide(
                      color: isSelected
                          ? scheme.primary
                          : scheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                    label: Text(
                      kw,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        if (isSelected) {
                          _searchController.clear();
                          _searchQuery = '';
                        } else {
                          _searchController.text = kw;
                          _searchQuery = kw;
                          _selectedCategory = GuideCategory.all;
                        }
                      });
                    },
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }
}

class _GuideTopicCard extends StatelessWidget {
  final GuideTopic topic;
  final VoidCallback onTap;

  const _GuideTopicCard({required this.topic, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final catColor = topic.category.color;

    return SettingsSectionCard(
      padding: EdgeInsets.zero,
      margin: EdgeInsets.zero,
      borderAlpha: 0.45,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 68,
                height: 136,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.6),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      topic.imageAsset,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          Icon(topic.icon, color: Colors.white54),
                    ),
                    Positioned(
                      bottom: 4,
                      right: 4,
                      left: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${topic.pins.length} titik',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: catColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${topic.chapterBadge} • ${topic.category.label}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: catColor,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 14,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      topic.title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      topic.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ...topic.pins.take(3).map((pin) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest.withValues(
                                alpha: 0.65,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                GuidePinBadge(
                                  number: pin.number,
                                  color: pin.color,
                                  size: 14,
                                  fontSize: 8.5,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    pin.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        if (topic.pins.length > 3)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer.withValues(
                                alpha: 0.6,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '+${topic.pins.length - 3} lainnya',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                      ],
                    ),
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

class _FaqCard extends StatelessWidget {
  final GuideFaqItem faq;
  final bool isExpanded;
  final VoidCallback onTap;

  const _FaqCard({
    required this.faq,
    required this.isExpanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: isExpanded
          ? scheme.secondaryContainer.withValues(alpha: 0.35)
          : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isExpanded
              ? scheme.primary.withValues(alpha: 0.5)
              : scheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(faq.icon, size: 20, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      faq.question,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              if (isExpanded) ...[
                const SizedBox(height: 10),
                const Divider(height: 1),
                const SizedBox(height: 10),
                Text(
                  faq.answer,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
