import 'package:flutter/material.dart';
import 'package:sukun_life/app/theme/sukun_tones.dart';
import 'package:sukun_life/core/widgets/sukun_pressable.dart';
import 'package:go_router/go_router.dart';
import 'package:sukun_life/app/theme/sukun_typography.dart';
import 'package:sukun_life/features/resources/domain/content_resource.dart';
import 'package:sukun_life/features/resources/domain/resource_browsing.dart';
import 'package:sukun_life/features/resources/domain/ruqyah_audio_topics.dart';
import 'package:sukun_life/core/widgets/sukun_bangla_format.dart';
import 'package:sukun_life/features/resources/presentation/dua_inline_entry.dart';

/// Distinct route pages: group index → group categories → published content.
/// Every page displays only records provided by the authorized repository.
class DuaAzkarBrowseSection extends StatelessWidget {
  const DuaAzkarBrowseSection({
    required this.resources,
    this.groupSlug,
    this.categorySlug,
    super.key,
  });

  final List<ContentResource> resources;
  final String? groupSlug;
  final String? categorySlug;

  static const reviewSlug = '_unclassified';

  List<ContentResource> get _unclassified => resources
      .where(
        (item) =>
            !duaAzkarTaxonomy.any((entry) => entry.slug == item.categorySlug),
      )
      .toList(growable: false);

  int _count(String slug) =>
      resources.where((item) => item.categorySlug == slug).length;

  DuaAzkarNavigationGroup? get _group {
    final slug = duaAzkarGroupAliases[groupSlug] ?? groupSlug;
    for (final group in duaAzkarNavigationGroups) {
      if (group.slug == slug) return group;
    }
    return null;
  }

  ResourceTaxonomyEntry? get _category {
    for (final entry in duaAzkarTaxonomy) {
      if (entry.slug == categorySlug) return entry;
    }
    return null;
  }

  static String titleFor(String? groupSlug, String? categorySlug) {
    if (categorySlug == reviewSlug) return 'অন্যান্য দোয়া';
    for (final category in duaAzkarTaxonomy) {
      if (category.slug == categorySlug) return category.titleBn;
    }
    if (groupSlug == 'all') return 'সব দোয়া ও যিকর';
    for (final group in duaAzkarNavigationGroups) {
      if (group.slug == groupSlug) return group.titleBn;
    }
    return 'দোয়া ও যিকর';
  }

  IconData _icon(String slug) => switch (slug) {
    'time-based' => Icons.schedule_rounded,
    'everyday' => Icons.auto_stories_outlined,
    'support' => Icons.health_and_safety_outlined,
    'masnun-morning-evening' => Icons.wb_twilight_rounded,
    'masnun-sleep' => Icons.bedtime_outlined,
    'masnun-daily' => Icons.event_repeat_rounded,
    'masnun-needs' => Icons.volunteer_activism_outlined,
    _ => Icons.menu_book_outlined,
  };

  @override
  Widget build(BuildContext context) {
    if (groupSlug == null) return _index(context);
    if (groupSlug == 'all' && categorySlug == null) {
      return _allGrouped(context);
    }
    if (groupSlug == 'other' && categorySlug == reviewSlug) {
      return _items(context, _unclassified);
    }
    final group = _group;
    if (group == null) return _empty(context);
    if (categorySlug == null) return _subcategories(context, group);
    final category = _category;
    if (category == null || !group.categorySlugs.contains(category.slug)) {
      return _empty(context);
    }
    // The last step: every dua of the category on one page, with its text and
    // audio, rather than a list that needs another tap for each dua.
    return _inlineItems(
      context,
      resources.where((item) => item.categorySlug == category.slug).toList()
        ..sort(compareResourcesByOrder),
    );
  }

  Widget _inlineItems(BuildContext context, List<ContentResource> items) {
    if (items.isEmpty) return _empty(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in items) ...[
          DuaInlineEntry(
            key: ValueKey('dua-inline-${item.id}'),
            resource: item,
          ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _index(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'বিভাগ নির্বাচন করুন',
        style: SukunTypography.banglaBody(
          textStyle: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      const SizedBox(height: 16),
      // A group whose categories hold no published dua is not shown.
      for (final group in duaAzkarNavigationGroups.where(
        (group) => resources.any(
          (item) => group.categorySlugs.contains(item.categorySlug),
        ),
      )) ...[
        _categoryCard(
          context,
          key: Key('dua-group-card-${group.slug}'),
          title: group.titleBn,
          subtitle:
              '${banglaDigits(group.categorySlugs.where((slug) => _count(slug) > 0).length)}টি বিভাগ · ${banglaDigits(resources.where((item) => group.categorySlugs.contains(item.categorySlug)).length)}টি দোয়া/আমল',
          icon: _icon(group.slug),
          onTap: () => context.go('/resources/dua-azkar/${group.slug}'),
        ),
        const SizedBox(height: 16),
      ],
      _categoryCard(
        context,
        key: const Key('dua-show-all'),
        title: 'সব দোয়া ও যিকর',
        subtitle: '${banglaDigits(resources.length)}টি দোয়া/আমল',
        icon: Icons.library_books_outlined,
        onTap: () => context.go('/resources/dua-azkar/all'),
      ),
      if (_unclassified.isNotEmpty) ...[
        const SizedBox(height: 16),
        _categoryCard(
          context,
          key: const Key('dua-unclassified'),
          title: 'অন্যান্য দোয়া',
          subtitle: '${banglaDigits(_unclassified.length)}টি দোয়া/আমল',
          icon: Icons.book_outlined,
          onTap: () => context.go('/resources/dua-azkar/other/$reviewSlug'),
        ),
      ],
    ],
  );

  Widget _subcategories(BuildContext context, DuaAzkarNavigationGroup group) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'বিভাগ নির্বাচন করুন',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          // Same order as the group lists them; empty categories are hidden.
          for (final category in [
            for (final slug in group.categorySlugs)
              ...duaAzkarTaxonomy.where(
                (entry) => entry.slug == slug && _count(slug) > 0,
              ),
          ]) ...[
            _categoryCard(
              context,
              key: Key('dua-select-${category.slug}'),
              title: category.titleBn,
              subtitle: '${banglaDigits(_count(category.slug))}টি দোয়া/আমল',
              icon: Icons.auto_stories_outlined,
              onTap: () => context.go(
                '/resources/dua-azkar/${group.slug}/${category.slug}',
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      );

  /// Every dua in one scroll, but under group and category headings in
  /// the same order as the index, so a long list stays easy to scan.
  Widget _allGrouped(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final children = <Widget>[];
    for (final group in duaAzkarNavigationGroups) {
      final categories = [
        for (final slug in group.categorySlugs)
          if (_count(slug) > 0) slug,
      ];
      if (categories.isEmpty) continue;
      children.add(
        Padding(
          key: Key('dua-all-group-${group.slug}'),
          padding: const EdgeInsets.only(top: 8, bottom: 10),
          child: Row(
            children: [
              Icon(_icon(group.slug), color: context.accentText, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  group.titleBn,
                  style: SukunTypography.banglaBody(
                    textStyle: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      for (final slug in categories) {
        final items =
            resources.where((item) => item.categorySlug == slug).toList()
              ..sort(compareResourcesByOrder);
        children.add(
          Padding(
            key: Key('dua-all-category-$slug'),
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
            child: Text(
              '${duaAzkarCategoryTitle(slug) ?? slug} · ${banglaDigits(items.length)}টি',
              style: SukunTypography.banglaBody(
                textStyle: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        );
        children.add(_items(context, items));
      }
      children.add(const SizedBox(height: 8));
    }
    if (_unclassified.isNotEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 10),
          child: Text(
            'অন্যান্য দোয়া',
            style: SukunTypography.banglaBody(
              textStyle: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
      children.add(_items(context, _unclassified));
    }
    if (children.isEmpty) return _empty(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _items(BuildContext context, List<ContentResource> items) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (items.isEmpty)
        _empty(context)
      else
        for (final item in items) ...[
          Material(
            key: Key('dua-card-${item.id}'),
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              leading: const Icon(Icons.menu_book_outlined),
              title: Text(
                item.titleBn?.trim().isNotEmpty == true
                    ? item.titleBn!
                    : item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: SukunTypography.banglaBody(
                  textStyle: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              subtitle: item.summary?.trim().isNotEmpty == true
                  ? Text(
                      item.summary!.trim().split('\n').first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  : null,
              trailing: item.mediaUrl?.trim().isNotEmpty == true
                  ? const Icon(Icons.headphones_rounded, size: 20)
                  : const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  context.push('/resources/${Uri.encodeComponent(item.id)}'),
            ),
          ),
          const SizedBox(height: 12),
        ],
    ],
  );

  Widget _empty(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(
      'এই বিভাগে এখনো প্রকাশিত দোয়া নেই।',
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );

  Widget _categoryCard(
    BuildContext context, {
    required Key key,
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return SukunPressable(
      pressedScale: SukunPressable.cardScale,
      builder: (context, onHighlightChanged) => Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onHighlightChanged: onHighlightChanged,
          key: key,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
            decoration: BoxDecoration(
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: context.accentText),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: SukunTypography.banglaBody(
                          textStyle: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
