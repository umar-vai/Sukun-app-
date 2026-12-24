import 'package:flutter/material.dart';
import 'package:sukun_life/app/router/sukun_back_leading.dart';
import 'package:sukun_life/features/resources/domain/ruqyah_audio_topics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sukun_life/core/auth/auth_providers.dart';
import 'package:go_router/go_router.dart';
import 'package:sukun_life/app/theme/sukun_tones.dart';
import 'package:sukun_life/app/theme/sukun_typography.dart';
import 'package:sukun_life/core/widgets/async_states.dart';
import 'package:sukun_life/core/widgets/sukun_design.dart';
import 'package:sukun_life/features/resources/data/resources_providers.dart';
import 'package:sukun_life/features/resources/presentation/ayah_reading_card.dart';
import 'package:sukun_life/features/resources/presentation/dua_azkar_browse_section.dart';
import 'package:sukun_life/features/media_library/presentation/audio_library_actions.dart';
import 'package:sukun_life/features/resources/presentation/compact_audio_resource_card.dart';
import 'package:sukun_life/features/resources/data/resources_repository.dart';
import 'package:sukun_life/features/resources/domain/content_resource.dart';
import 'package:sukun_life/features/resources/domain/resource_browsing.dart';
import 'package:sukun_life/features/resources/presentation/ruqyah_topic_browser.dart';
import 'package:sukun_life/features/resources/presentation/ruqyah_ayat_library.dart';
import 'package:sukun_life/features/resources/presentation/self_ruqyah_guide_index.dart';
import 'package:sukun_life/core/widgets/sukun_bangla_format.dart';
import 'package:sukun_life/features/resources/presentation/audio_player_screen.dart';

class QuranBrowserScreen extends ConsumerWidget {
  const QuranBrowserScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(resourcesRepositoryProvider);
    return Scaffold(
      appBar: AppBar(
        leading: sukunBackLeading(context),
        title: const Text('কুরআন'),
      ),
      body: FutureBuilder<List<QuranSurahSummary>>(
        future: repository.browseSurahs(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoadingState(label: 'সূরার তালিকা আনা হচ্ছে…');
          }
          if (snapshot.hasError) {
            return AppErrorState(
              message: 'তথ্য আনা যাচ্ছে না। আবার চেষ্টা করুন।',
              onRetry: () => ref.invalidate(resourcesRepositoryProvider),
            );
          }
          final surahs = snapshot.data ?? const <QuranSurahSummary>[];
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
            children: [
              const SukunPageIntro(
                title: 'কুরআন',
                subtitle: 'সূরা ও আয়াত',
                trailing: SukunIconBadge(
                  icon: Icons.menu_book_rounded,
                  size: 54,
                ),
              ),
              const SizedBox(height: 18),
              SukunSurface(
                tone: SukunSurfaceTone.navy,
                showBorder: false,
                onTap: () => context.push('/resources/quran/collections'),
                child: const Row(
                  children: [
                    SukunIconBadge(
                      icon: Icons.collections_bookmark_outlined,
                      color: Colors.white,
                      backgroundColor: Color(0x3326B6EA),
                    ),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Selected & Ruqyah Ayat',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'নির্বাচিত ও রুকইয়াহ আয়াত',
                            style: TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.arrow_forward_rounded),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const SukunSectionHeader(title: 'সূরাসমূহ'),
              const SizedBox(height: 8),
              if (surahs.isEmpty)
                const AppEmptyState(
                  icon: Icons.auto_stories_outlined,
                  title: 'এখনো কোনো সূরা নেই',
                  message: 'পরে আবার দেখুন।',
                )
              else
                for (final surah in surahs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SukunSurface(
                      padding: const EdgeInsets.all(16),
                      radius: 20,
                      onTap: () =>
                          context.push('/resources/quran/${surah.surahNumber}'),
                      child: Row(
                        children: [
                          const SukunIconBadge(
                            icon: Icons.auto_stories_outlined,
                            size: 46,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  surah.nameBn ?? surah.name,
                                  style: SukunTypography.banglaBody(
                                    textStyle: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${banglaDigits(surah.surahNumber)} · ${surah.name} · ${banglaDigits(surah.ayahCount)} আয়াত',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: context.tones.muted),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                        ],
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class QuranSurahScreen extends ConsumerWidget {
  const QuranSurahScreen({required this.surahNumber, super.key});

  final int surahNumber;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        leading: sukunBackLeading(context),
        title: Text('সূরা ${banglaDigits(surahNumber)}'),
      ),
      body: FutureBuilder<List<ContentResource>>(
        future: ref.watch(resourcesRepositoryProvider).browseSurah(surahNumber),
        builder: (context, snapshot) => _ResourceFutureList(
          snapshot: snapshot,
          onRetry: () => ref.invalidate(resourcesRepositoryProvider),
          emptyTitle: 'এই সূরার আয়াত এখনো প্রকাশ করা হয়নি',
          itemBuilder: (resource) =>
              resource.arabicText?.trim().isNotEmpty == true
              ? AyahReadingCard(
                  arabicText: resource.arabicText!,
                  transliteration: resource.transliteration,
                  title: resource.titleBn ?? resource.title,
                  onOpenDetail: () => context.push('/resources/${resource.id}'),
                )
              : _ResourceListTile(
                  resource: resource,
                  leadingLabel: resource.ayahNumber?.toString(),
                ),
        ),
      ),
    );
  }
}

class QuranCollectionsScreen extends ConsumerWidget {
  const QuranCollectionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        leading: sukunBackLeading(context),
        title: const Text('আয়াতের সংকলন'),
      ),
      body: FutureBuilder<List<ContentCollection>>(
        future: ref
            .watch(resourcesRepositoryProvider)
            .browseCollections(types: const {'selected_ayat', 'ruqyah_ayat'}),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoadingState(label: 'সংকলন আনা হচ্ছে…');
          }
          if (snapshot.hasError) {
            return AppErrorState(
              message: 'তথ্য আনা যাচ্ছে না। আবার চেষ্টা করুন।',
              onRetry: () => ref.invalidate(resourcesRepositoryProvider),
            );
          }
          final collections = snapshot.data ?? const <ContentCollection>[];
          final publishedBySlug = <String, ContentCollection>{
            for (final collection in collections) collection.slug: collection,
          };
          final otherCollections = collections
              .where(
                (item) => !ruqyahAyatIndex.any(
                  (section) => section.slug == item.slug,
                ),
              )
              .toList(growable: false);
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 40),
            children: [
              const SukunPageIntro(
                eyebrow: 'নির্বাচিত আয়াত',
                title: 'রুকইয়াহ আয়াতসমূহ',
                subtitle: 'বিষয়ভিত্তিক আয়াত ও দোয়া',
                trailing: SukunIconBadge(
                  icon: Icons.auto_stories_outlined,
                  size: 54,
                ),
              ),
              const SizedBox(height: 16),
              for (final section in ruqyahAyatIndex) ...[
                Builder(
                  builder: (context) {
                    final collection = publishedBySlug[section.slug];
                    final available = section.isDua || collection != null;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SukunSurface(
                        radius: 18,
                        padding: const EdgeInsets.all(16),
                        onTap: available
                            ? () => context.push(
                                section.isDua
                                    ? '/resources/dua-azkar'
                                    : '/resources/quran/collections/${collection!.id}',
                              )
                            : null,
                        child: Row(
                          children: [
                            SukunIconBadge(
                              icon: section.isDua
                                  ? Icons.menu_book_outlined
                                  : Icons.auto_stories_outlined,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    section.titleBn,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    section.isDua
                                        ? 'দুআ ও আযকার বিভাগ'
                                        : collection == null
                                        ? 'যাচাইকৃত আয়াত প্রকাশের অপেক্ষায়'
                                        : 'আয়াত দেখুন',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: context.tones.muted),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              available
                                  ? Icons.arrow_forward_ios_rounded
                                  : Icons.hourglass_empty_rounded,
                              size: 16,
                              color: context.tones.muted,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
              if (otherCollections.isNotEmpty) ...[
                const SizedBox(height: 12),
                const SukunSectionHeader(title: 'অন্যান্য যাচাইকৃত সংকলন'),
                const SizedBox(height: 10),
                for (final collection in otherCollections)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SukunSurface(
                      radius: 18,
                      padding: const EdgeInsets.all(16),
                      onTap: () => context.push(
                        '/resources/quran/collections/${collection.id}',
                      ),
                      child: Row(
                        children: [
                          const SukunIconBadge(
                            icon: Icons.collections_bookmark_outlined,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              collection.titleBn ?? collection.title,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class QuranCollectionDetailScreen extends ConsumerWidget {
  const QuranCollectionDetailScreen({required this.collectionId, super.key});

  final String collectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        leading: sukunBackLeading(context),
        title: const Text('আয়াতের সংকলন'),
      ),
      body: FutureBuilder<ContentCollectionDetails?>(
        future: ref
            .watch(resourcesRepositoryProvider)
            .getCollection(collectionId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoadingState(label: 'সংকলন আনা হচ্ছে…');
          }
          if (snapshot.hasError) {
            return AppErrorState(
              message: 'তথ্য আনা যাচ্ছে না। আবার চেষ্টা করুন।',
              onRetry: () => ref.invalidate(resourcesRepositoryProvider),
            );
          }
          final details = snapshot.data;
          if (details == null) {
            return const AppEmptyState(
              title: 'সংকলনটি পাওয়া যাচ্ছে না',
              message: 'পাঠটি পাওয়া যায়নি।',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
            children: [
              SukunPageIntro(
                eyebrow: 'আয়াতের সংকলন',
                title: details.collection.titleBn ?? details.collection.title,
                trailing: const SukunIconBadge(
                  icon: Icons.collections_bookmark_outlined,
                  size: 54,
                ),
              ),
              const SizedBox(height: 18),
              for (final resource in details.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child:
                      resource.type == 'quran' &&
                          resource.arabicText?.trim().isNotEmpty == true
                      ? AyahReadingCard(
                          arabicText: resource.arabicText!,
                          transliteration: resource.transliteration,
                          title: resource.titleBn ?? resource.title,
                          onOpenDetail: () =>
                              context.push('/resources/${resource.id}'),
                        )
                      : _ResourceListTile(resource: resource),
                ),
            ],
          );
        },
      ),
    );
  }
}

class HadithBrowserScreen extends ConsumerStatefulWidget {
  const HadithBrowserScreen({super.key});

  @override
  ConsumerState<HadithBrowserScreen> createState() =>
      _HadithBrowserScreenState();
}

class _HadithBrowserScreenState extends ConsumerState<HadithBrowserScreen> {
  String? _topicSlug;

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(resourcesRepositoryProvider);
    return Scaffold(
      appBar: AppBar(
        leading: sukunBackLeading(context),
        title: const Text('বিষয়ভিত্তিক হাদিস'),
      ),
      body: FutureBuilder<(List<ResourceTopic>, List<ContentResource>)>(
        future: _load(repository),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoadingState(label: 'হাদিসের বিষয় আনা হচ্ছে…');
          }
          if (snapshot.hasError) {
            return AppErrorState(
              message: 'তথ্য আনা যাচ্ছে না। আবার চেষ্টা করুন।',
              onRetry: () => ref.invalidate(resourcesRepositoryProvider),
            );
          }
          final data = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
            children: [
              const SukunPageIntro(
                title: 'বিষয়ভিত্তিক হাদিস',
                subtitle: 'বিষয়ভিত্তিক হাদিস',
                trailing: SukunIconBadge(
                  icon: Icons.format_quote_rounded,
                  size: 54,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SukunFilterPill(
                    label: 'সব বিষয়',
                    selected: _topicSlug == null,
                    onTap: () => setState(() => _topicSlug = null),
                  ),
                  for (final topic in data.$1)
                    SukunFilterPill(
                      label:
                          '${topic.nameBn ?? topic.name} (${banglaDigits(topic.resourceCount)})',
                      selected: _topicSlug == topic.slug,
                      onTap: () => setState(() => _topicSlug = topic.slug),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              if (data.$2.isEmpty)
                const AppEmptyState(
                  title: 'এই বিষয়ে এখনো কোনো হাদিস প্রকাশিত হয়নি',
                  message: 'অন্য বিষয় দেখুন।',
                )
              else
                for (final resource in data.$2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ResourceListTile(resource: resource),
                  ),
            ],
          );
        },
      ),
    );
  }

  Future<(List<ResourceTopic>, List<ContentResource>)> _load(
    ResourcesRepository repository,
  ) async {
    final topics = await repository.browseTopics(types: const {'hadith'});
    final resources = await repository.browseResources(
      types: const {'hadith'},
      categoryPrefixes: _topicSlug == null ? const {} : {_topicSlug!},
    );
    return (topics, resources);
  }
}

enum TaxonomyKind { duaAzkar, ruqyah }

class TaxonomyBrowserScreen extends ConsumerStatefulWidget {
  const TaxonomyBrowserScreen({
    required this.kind,
    this.groupSlug,
    this.categorySlug,
    this.topicSlug,
    this.guideChapterNumber,
    this.guideGroupSlug,
    super.key,
  });

  final TaxonomyKind kind;
  final String? groupSlug;
  final String? categorySlug;
  final String? topicSlug;
  final int? guideChapterNumber;
  final String? guideGroupSlug;

  @override
  ConsumerState<TaxonomyBrowserScreen> createState() =>
      _TaxonomyBrowserScreenState();
}

class _TaxonomyBrowserScreenState extends ConsumerState<TaxonomyBrowserScreen> {
  late Future<List<ContentResource>> _resourcesFuture;
  late String _sessionSignature;

  String _accessSignature() {
    final session = ref.read(appSessionProvider).value;
    return '${session?.userId ?? 'guest'}:${session?.role.name ?? 'guest'}';
  }

  Future<List<ContentResource>> _loadResources() {
    if (widget.kind == TaxonomyKind.ruqyah &&
        widget.topicSlug == 'ruqyah-ayat') {
      // The ayat library fetches its own approved excerpt collection.
      return Future.value(const <ContentResource>[]);
    }
    final isDua = widget.kind == TaxonomyKind.duaAzkar;
    final isGuide =
        widget.kind == TaxonomyKind.ruqyah &&
        widget.topicSlug == 'ruqyah-self-guide';
    return ref
        .read(resourcesRepositoryProvider)
        .browseResources(
          types: isDua
              ? const {'dua', 'amal'}
              : isGuide
              ? const {'guide'}
              : const {'quran', 'amal', 'audio', 'guide'},
          categoryPrefixes: isDua ? const {} : const {'ruqyah'},
        );
  }

  @override
  void initState() {
    super.initState();
    _sessionSignature = _accessSignature();
    _resourcesFuture = _loadResources();
  }

  void _reloadResources() =>
      setState(() => _resourcesFuture = _loadResources());

  void _openRuqyahItem(ContentResource resource) {
    if (resource.type == 'audio' &&
        AudioLibraryActions.supports(resource.linkedResource)) {
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => AudioPlayerScreen(resource: resource.linkedResource),
        ),
      );
      return;
    }
    context.push('/resources/${Uri.encodeComponent(resource.id)}');
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(appSessionProvider).value;
    final signature =
        '${session?.userId ?? 'guest'}:${session?.role.name ?? 'guest'}';
    if (signature != _sessionSignature) {
      _sessionSignature = signature;
      _resourcesFuture = _loadResources();
    }
    final isDua = widget.kind == TaxonomyKind.duaAzkar;
    final isIndex = isDua ? widget.groupSlug == null : widget.topicSlug == null;
    final guideChapter = widget.guideChapterNumber;
    final pageTitle = isDua
        ? DuaAzkarBrowseSection.titleFor(widget.groupSlug, widget.categorySlug)
        : widget.guideGroupSlug != null
        ? selfRuqyahGroupBySlug(
                guideChapter ?? 0,
                widget.guideGroupSlug,
              )?.title ??
              'বিষয় পাওয়া যায়নি'
        : guideChapter != null && guideChapter >= 1 && guideChapter <= 4
        ? selfRuqyahChapterTitles[guideChapter - 1]
        : RuqyahTopicBrowser.titleFor(widget.topicSlug);
    final parentPath = isDua
        ? widget.categorySlug != null
              ? '/resources/dua-azkar/${widget.groupSlug}'
              : '/resources/dua-azkar'
        : widget.guideGroupSlug != null && guideChapter != null
        ? '/resources/ruqyah/ruqyah-self-guide/chapter/$guideChapter'
        : guideChapter != null
        ? '/resources/ruqyah/ruqyah-self-guide'
        : _isRuqyahAudioGroup(widget.topicSlug)
        ? '/resources/ruqyah/ruqyah-audio'
        : '/resources/ruqyah';
    // An audio group sits under "রুকইয়াহ অডিও", which is a sibling route,
    // so back must go there rather than pop to the Ruqyah index.
    final backGoesToParent = !isDua && _isRuqyahAudioGroup(widget.topicSlug);
    return Scaffold(
      appBar: AppBar(
        title: Text(pageTitle),
        leading: isIndex
            ? null
            : BackButton(
                onPressed: () {
                  if (!backGoesToParent && context.canPop()) {
                    context.pop();
                  } else {
                    context.go(parentPath);
                  }
                },
              ),
        actions: const [AudioLibraryShortcut(compact: true)],
      ),
      body: !isDua && widget.topicSlug == 'ruqyah-ayat'
          ? const RuqyahAyatLibrary()
          : FutureBuilder<List<ContentResource>>(
              future: _resourcesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const AppLoadingState(label: 'পাঠ আনা হচ্ছে');
                }
                if (snapshot.hasError) {
                  return AppErrorState(
                    message: 'তথ্য আনা যাচ্ছে না। আবার চেষ্টা করুন।',
                    onRetry: _reloadResources,
                  );
                }
                final resources = snapshot.data ?? const <ContentResource>[];
                return ListView(
                  key: PageStorageKey<String>(
                    'taxonomy-${isDua ? 'dua' : 'ruqyah'}-${widget.groupSlug}-${widget.categorySlug}-${widget.topicSlug}',
                  ),
                  padding: EdgeInsets.fromLTRB(20, isIndex ? 24 : 16, 20, 96),
                  children: [
                    if (isIndex) ...[
                      SukunPageIntro(
                        title: isDua ? 'দোয়া ও যিকর' : 'রুকইয়াহ',
                        subtitle: isDua
                            ? 'দৈনন্দিন দোয়া ও যিকির'
                            : 'অডিও, আয়াত ও আমল',
                        trailing: SukunIconBadge(
                          icon: isDua
                              ? Icons.auto_awesome_rounded
                              : Icons.health_and_safety_outlined,
                          size: 54,
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (isDua)
                      DuaAzkarBrowseSection(
                        resources: resources,
                        groupSlug: widget.groupSlug,
                        categorySlug: widget.categorySlug,
                      )
                    else
                      RuqyahTopicBrowser(
                        resources: resources,
                        topicSlug: widget.topicSlug,
                        guideChapterNumber: guideChapter,
                        guideGroupSlug: widget.guideGroupSlug,
                        onOpenResource: _openRuqyahItem,
                        onOpenAyat: () =>
                            context.push('/resources/quran/collections'),
                      ),
                  ],
                );
              },
            ),
    );
  }
}

class _ResourceFutureList extends StatelessWidget {
  const _ResourceFutureList({
    required this.snapshot,
    required this.onRetry,
    required this.emptyTitle,
    required this.itemBuilder,
  });

  final AsyncSnapshot<List<ContentResource>> snapshot;
  final VoidCallback onRetry;
  final String emptyTitle;
  final Widget Function(ContentResource) itemBuilder;

  @override
  Widget build(BuildContext context) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const AppLoadingState(label: 'পাঠ আনা হচ্ছে…');
    }
    if (snapshot.hasError) {
      return AppErrorState(
        message: 'তথ্য আনা যাচ্ছে না। আবার চেষ্টা করুন।',
        onRetry: onRetry,
      );
    }
    final resources = snapshot.data ?? const <ContentResource>[];
    if (resources.isEmpty) {
      return AppEmptyState(title: emptyTitle, message: 'পরে আবার দেখুন।');
    }
    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: resources.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) => itemBuilder(resources[index]),
    );
  }
}

class _ResourceListTile extends StatelessWidget {
  const _ResourceListTile({required this.resource, this.leadingLabel});

  final ContentResource resource;
  final String? leadingLabel;

  @override
  Widget build(BuildContext context) {
    if (AudioLibraryActions.supports(resource.linkedResource)) {
      return CompactAudioResourceCard(
        resource: resource,
        onTap: () => context.push('/resources/${resource.id}'),
      );
    }
    return SukunSurface(
      radius: 20,
      padding: const EdgeInsets.all(16),
      onTap: () => context.push('/resources/${resource.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          leadingLabel == null
              ? SukunIconBadge(icon: _resourceIcon(resource.type), size: 46)
              : Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: context.tones.tintSoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    leadingLabel!,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: context.tones.strong),
                  ),
                ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  resource.titleBn ?? resource.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: SukunTypography.banglaBody(
                    textStyle: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.arrow_forward_ios_rounded, size: 16),
        ],
      ),
    );
  }
}

IconData _resourceIcon(String type) => switch (type) {
  'quran' => Icons.menu_book_rounded,
  'hadith' => Icons.format_quote_rounded,
  'dua' || 'amal' => Icons.auto_awesome_rounded,
  'audio' => Icons.headphones_rounded,
  'video' => Icons.play_circle_outline_rounded,
  'pdf' || 'book' => Icons.library_books_outlined,
  _ => Icons.article_outlined,
};

bool _isRuqyahAudioGroup(String? topicSlug) =>
    isRuqyahLibraryCategory(topicSlug) ||
    topicSlug == ruqyahUngroupedAudioTopic.slug;
