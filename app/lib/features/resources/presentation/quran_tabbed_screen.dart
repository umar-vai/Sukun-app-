import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sukun_life/app/theme/sukun_motion.dart';
import 'package:sukun_life/features/resources/presentation/quran_continue_card.dart';
import 'package:sukun_life/features/resources/data/quran_last_read_store.dart';
import 'package:sukun_life/core/widgets/sukun_design.dart';
import 'package:sukun_life/app/theme/sukun_tokens.dart';
import 'package:sukun_life/app/theme/sukun_colors.dart';
import 'package:sukun_life/app/theme/sukun_tones.dart';
import 'package:sukun_life/features/media_library/presentation/audio_library_actions.dart';
import 'package:sukun_life/app/theme/bengali_font_settings.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sukun_life/core/media/audio_playback_controller.dart';
import 'package:sukun_life/core/config/app_environment.dart';
import 'package:sukun_life/app/theme/app_display_settings.dart';
import 'package:sukun_life/app/theme/sukun_typography.dart';
import 'package:sukun_life/core/widgets/reader_settings_sheet.dart';
import 'package:sukun_life/features/resources/presentation/ruqyah_ayat_library.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Playing verses must never use a pale surface with dark-theme white text.
@visibleForTesting
Color quranHighlightedVerseBackground(ColorScheme scheme) =>
    scheme.brightness == Brightness.dark
    ? scheme.surfaceContainerHigh
    : const Color(0xFFE1F3FC);

@visibleForTesting
double quranArabicFontSize({required double width, required double scale}) =>
    (width < 500 ? 28 : 32) * AppDisplaySettings.validArabicScale(scale);

@visibleForTesting
double quranBengaliTranslationFontSize(double scale) =>
    15 * AppDisplaySettings.validBengaliScale(scale);

/// Keeps the original Uthmani Arabic untouched and responds to the reader
/// slider without requiring a refresh or a new Quran API request.
@visibleForTesting
class QuranArabicVerseText extends StatelessWidget {
  const QuranArabicVerseText({required this.arabic, super.key});

  final String arabic;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<AppDisplayPreferences>(
        valueListenable: AppDisplaySettings.instance,
        builder: (context, settings, _) => Directionality(
          textDirection: TextDirection.rtl,
          child: SelectableText(
            arabic,
            key: const Key('quran-arabic-verse-text'),
            textAlign: TextAlign.right,
            style: readerArabicStyle(
              settings,
              fontSize: quranArabicFontSize(
                width: MediaQuery.sizeOf(context).width,
                scale: settings.arabicScale,
              ),
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      );
}

/// Center long Arabic/Bengali reading lines on wide browser windows, while
/// using all available space on compact phones.
@visibleForTesting
class QuranReaderViewport extends StatelessWidget {
  const QuranReaderViewport({
    super.key,
    required this.children,
    this.controller,
    this.padding = EdgeInsets.zero,
  });

  static const double maxReadingWidth = 900;

  final List<Widget> children;
  final ScrollController? controller;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: maxReadingWidth),
      child: ListView(
        controller: controller,
        padding: padding,
        children: children,
      ),
    ),
  );
}

/// Two independent catalogs: remote canonical Quran content, and the owner's
/// 101 source-book editorial excerpts. Never identify the latter as complete
/// canonical verses or silently mix them into the 114-surah browser.
class QuranTabbedScreen extends StatelessWidget {
  const QuranTabbedScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('কুরআন'),
        bottom: const TabBar(
          tabs: [
            Tab(text: 'কুরআন'),
            Tab(text: 'রুকইয়াহ আয়াত'),
          ],
        ),
      ),
      body: const TabBarView(
        children: [_CanonicalSurahCatalog(), RuqyahAyatLibrary()],
      ),
    ),
  );
}

class _QuranContentApi {
  const _QuranContentApi();

  Future<Map<String, dynamic>> fetch(Map<String, Object> payload) async {
    if (!AppEnvironment.isSupabaseConfigured) {
      throw const FormatException('কুরআন এখন পাওয়া যাচ্ছে না।');
    }
    final result = await Supabase.instance.client.functions.invoke(
      'quran-content',
      body: payload,
    );
    final data = result.data;
    if (data is! Map) {
      throw const FormatException('কুরআনের তথ্য পাওয়া যায়নি।');
    }
    return Map<String, dynamic>.from(data);
  }
}

final Map<int, String> _surahTitles = {};
final Map<int, String> _surahArabicNames = {};

class _CanonicalSurahCatalog extends StatefulWidget {
  const _CanonicalSurahCatalog();

  @override
  State<_CanonicalSurahCatalog> createState() => _CanonicalSurahCatalogState();
}

class _CanonicalSurahCatalogState extends State<_CanonicalSurahCatalog> {
  late Future<Map<String, dynamic>> _result;

  @override
  void initState() {
    super.initState();
    _result = const _QuranContentApi().fetch({'action': 'chapters'});
  }

  void _retry() => setState(() {
    _result = const _QuranContentApi().fetch({'action': 'chapters'});
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _result,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ConnectionNotice(
            message: 'কুরআন পাওয়া যাচ্ছে না। আবার চেষ্টা করুন।',
            onRetry: _retry,
          );
        }
        final chapters = (snapshot.data?['chapters'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList(growable: false);
        for (final chapter in chapters) {
          final number = chapter['id'];
          if (number is int) {
            _surahTitles[number] = _chapterTitle(chapter);
            _surahArabicNames[number] = chapter['name_arabic'] as String? ?? '';
          }
        }
        final isPrelive = snapshot.data?['environment'] == 'prelive';
        return RefreshIndicator(
          onRefresh: () async {
            _retry();
            await _result;
          },
          child: QuranSurahList(
            chapters: chapters,
            chapterTitle: _chapterTitle,
            onOpenSurah: (number) => context.push('/resources/quran/$number'),
            isPrelive: isPrelive,
          ),
        );
      },
    );
  }

  String _chapterTitle(Map<String, dynamic> chapter) {
    final translated = chapter['translated_name'];
    final bangla = translated is Map ? translated['name'] : null;
    final simple = chapter['name_simple'] ?? 'সূরা ${chapter['id']}';
    return bangla is String && bangla.isNotEmpty
        ? '$simple — $bangla'
        : '$simple';
  }
}

/// Shows the real surah list directly: no introductory API/legal copy above it.
/// Edition and reciter attribution remain available in the full surah reader's
/// existing "উৎস তথ্য" action.
@visibleForTesting
class QuranSurahList extends StatelessWidget {
  const QuranSurahList({
    required this.chapters,
    required this.chapterTitle,
    required this.onOpenSurah,
    this.isPrelive = false,
    super.key,
  });

  final List<Map<String, dynamic>> chapters;
  final String Function(Map<String, dynamic>) chapterTitle;
  final ValueChanged<int> onOpenSurah;
  final bool isPrelive;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(
      SukunSpace.page,
      SukunSpace.md,
      SukunSpace.page,
      40,
    ),
    children: [
      const QuranContinueCard(),
      const SizedBox(height: SukunSpace.md),
      if (isPrelive)
        const Padding(
          padding: EdgeInsets.only(bottom: SukunSpace.md),
          child: SukunSurface(
            tone: SukunSurfaceTone.warning,
            showBorder: false,
            padding: EdgeInsets.all(14),
            child: Text('কিছু সূরা এখনো পাওয়া যাচ্ছে না।'),
          ),
        ),
      if (chapters.isEmpty)
        const Center(child: Text('এখনো কোনো সূরা পাওয়া যায়নি।')),
      for (final chapter in chapters)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SukunSurface(
            key: Key('quran-surah-${chapter['id']}'),
            radius: SukunRadius.tile + 2,
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            onTap: () {
              final number = chapter['id'];
              if (number is int && number >= 1 && number <= 114) {
                onOpenSurah(number);
              }
            },
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: context.tones.tint,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Text(
                    '${chapter['id'] ?? ''}',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: context.tones.strong,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        chapterTitle(chapter),
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${chapter['verses_count'] ?? '—'} আয়াত',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: context.tones.muted),
                      ),
                    ],
                  ),
                ),
                if ((chapter['name_arabic'] as String? ?? '').isNotEmpty)
                  ValueListenableBuilder<AppDisplayPreferences>(
                    valueListenable: AppDisplaySettings.instance,
                    builder: (context, settings, _) => Text(
                      chapter['name_arabic'] as String,
                      textDirection: TextDirection.rtl,
                      style: readerArabicStyle(
                        settings,
                        fontSize: 20,
                        defaultHeight: 1.4,
                        color: context.tones.strong,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

class QuranApiSurahScreen extends ConsumerStatefulWidget {
  const QuranApiSurahScreen({
    required this.surahNumber,
    this.initialAyah,
    super.key,
  });

  final int surahNumber;
  final int? initialAyah;

  @override
  ConsumerState<QuranApiSurahScreen> createState() =>
      _QuranApiSurahScreenState();
}

class _QuranApiSurahScreenState extends ConsumerState<QuranApiSurahScreen> {
  final List<Map<String, dynamic>> _verses = [];
  final ScrollController _scroll = ScrollController();
  final Map<String, GlobalKey> _verseKeys = {};
  AudioPlaybackController? _controller;
  String? _lastAutoScrolled;
  String _surahTitle = 'কুরআন';
  String _arabicTitle = '';
  String? _provider;
  String? _translationEdition;
  String? _recitationEdition;
  bool _loading = false;
  bool _locatingInitialAyah = false;
  bool _showFromTarget = true;
  bool _masterLoading = false;
  bool _verseLoading = false;
  bool _more = true;
  String? _error;
  int _page = 0;
  String? _lastReadKey;
  Timer? _positionTimer;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScrollForPosition);
    QuranLastReadStore.load().then((_) {
      final saved = QuranLastReadStore.current.value;
      if (mounted && saved?.surah == widget.surahNumber) {
        setState(() => _lastReadKey = '${saved!.surah}:${saved.ayah}');
      }
    });
    _surahTitle = _surahTitles[widget.surahNumber] ?? 'কুরআন';
    _arabicTitle = _surahArabicNames[widget.surahNumber] ?? '';
    _loadTitle();
    final firstPage = _nextPage();
    if (widget.initialAyah != null) {
      _locatingInitialAyah = true;
      unawaited(firstPage.then((_) => _locateInitialAyah()));
    }
  }

  Future<void> _locateInitialAyah() async {
    final target = widget.initialAyah;
    if (target == null || target < 1 || target > 286) {
      if (mounted) setState(() => _locatingInitialAyah = false);
      return;
    }
    final expected = '${widget.surahNumber}:$target';
    for (
      var count = 0;
      mounted &&
          count < 20 &&
          _more &&
          !_verses.any((verse) => verse['verse_key'] == expected);
      count++
    ) {
      await _nextPage();
    }
    if (mounted) setState(() => _locatingInitialAyah = false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = ref.read(audioPlaybackControllerProvider);
    if (!identical(next, _controller)) {
      _controller?.removeListener(_onAudioChanged);
      _controller = next;
      next.addListener(_onAudioChanged);
    }
  }

  Future<void> _loadTitle() async {
    if (_surahTitles.containsKey(widget.surahNumber)) return;
    try {
      final result = await const _QuranContentApi().fetch({
        'action': 'chapters',
      });
      final chapters = result['chapters'] as List? ?? const [];
      for (final raw in chapters) {
        if (raw is! Map) continue;
        final chapter = Map<String, dynamic>.from(raw);
        final number = chapter['id'];
        if (number is! int) continue;
        final translated = chapter['translated_name'];
        final bn = translated is Map ? translated['name'] as String? : null;
        _surahTitles[number] = bn != null && bn.isNotEmpty
            ? bn
            : chapter['name_simple'] as String? ?? 'কুরআন';
        _surahArabicNames[number] = chapter['name_arabic'] as String? ?? '';
      }
      if (mounted) {
        setState(() {
          _surahTitle = _surahTitles[widget.surahNumber] ?? 'কুরআন';
          _arabicTitle = _surahArabicNames[widget.surahNumber] ?? '';
        });
      }
    } catch (_) {
      // The verse reader remains usable if chapter-label lookup fails.
    }
  }

  void _onAudioChanged() {
    if (!mounted) return;
    final playingKey = _controller?.currentVerseKey;
    if (playingKey != null &&
        playingKey.startsWith('${widget.surahNumber}:') &&
        _lastAutoScrolled != playingKey) {
      _lastAutoScrolled = playingKey;
      // Listening also moves the "continue reading" place forward.
      _rememberVerse(playingKey);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final target = _verseKeys[playingKey]?.currentContext;
        if (target != null) {
          Scrollable.ensureVisible(
            target,
            alignment: 0.22,
            duration: SukunMotion.movement(
              context,
              const Duration(milliseconds: 280),
            ),
            curve: SukunMotion.easeInOut,
          );
        } else if (_scroll.hasClients && _verses.isNotEmpty) {
          final index = _verses.indexWhere((v) => v['verse_key'] == playingKey);
          if (index >= 0) {
            final approximate =
                _scroll.position.maxScrollExtent * index / _verses.length;
            final offset = approximate.clamp(
              0.0,
              _scroll.position.maxScrollExtent,
            );
            if (SukunMotion.reduced(context)) {
              _scroll.jumpTo(offset);
            } else {
              unawaited(
                _scroll.animateTo(
                  offset,
                  duration: const Duration(milliseconds: 280),
                  curve: SukunMotion.easeInOut,
                ),
              );
            }
          }
        }
      });
    }
    setState(() {});
  }

  @override
  void didUpdateWidget(covariant QuranApiSurahScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.surahNumber != widget.surahNumber) {
      _verses.clear();
      _verseKeys.clear();
      _page = 0;
      _more = true;
      _error = null;
      _lastAutoScrolled = null;
      _surahTitle = _surahTitles[widget.surahNumber] ?? 'কুরআন';
      _arabicTitle = _surahArabicNames[widget.surahNumber] ?? '';
      _locatingInitialAyah = widget.initialAyah != null;
      _showFromTarget = true;
      _loadTitle();
      final firstPage = _nextPage();
      if (widget.initialAyah != null) {
        unawaited(firstPage.then((_) => _locateInitialAyah()));
      }
    }
  }

  Future<void> _nextPage() async {
    if (_loading || !_more) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await const _QuranContentApi().fetch({
        'action': 'verses',
        'chapter': widget.surahNumber,
        'page': _page + 1,
      });
      if (!mounted) return;
      final next = (result['verses'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);
      final pagination = result['pagination'];
      final nextPage = pagination is Map ? pagination['next_page'] : null;
      setState(() {
        _verses.addAll(next);
        _provider = result['provider'] as String? ?? 'Quran Foundation';
        _translationEdition = result['translation_name'] as String?;
        _recitationEdition = result['recitation_name'] as String?;
        _page++;
        _more = nextPage is num && nextPage > _page;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'এই সূরার আয়াত লোড করা যাচ্ছে না।');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _audioUrl(Map<String, dynamic> verse) {
    final audio = verse['audio'];
    return audio is Map ? audio['url'] as String? : null;
  }

  Future<void> _playVerse(Map<String, dynamic> verse) async {
    if (_verseLoading || _masterLoading) return;
    final url = _audioUrl(verse);
    final key = verse['verse_key'] as String?;
    if (key == null || url == null) return;
    final controller = ref.read(audioPlaybackControllerProvider);
    if (controller.currentVerseKey == key && !controller.isQuranSequence) {
      if (controller.player.playing) {
        await controller.pause();
      } else {
        controller.resumeCurrent();
      }
      return;
    }
    setState(() => _verseLoading = true);
    _rememberVerse(key);
    try {
      await controller.loadQuran(
        title: _surahTitle,
        verses: [QuranVerseAudio(key: key, url: url)],
      );
      controller.resumeCurrent();
    } catch (_) {
      if (mounted) _showPlaybackError();
    } finally {
      if (mounted) setState(() => _verseLoading = false);
    }
  }

  Future<void> _playEntireSurah() async {
    if (_masterLoading || _verseLoading || _loading) return;
    final controller = ref.read(audioPlaybackControllerProvider);
    if (controller.isQuranSequence &&
        controller.currentVerseKey?.startsWith('${widget.surahNumber}:') ==
            true) {
      if (controller.player.playing) {
        await controller.pause();
      } else {
        controller.resumeCurrent();
      }
      return;
    }
    if (_verses.isEmpty) return;
    setState(() => _masterLoading = true);
    try {
      // Fetch all pages once so one just_audio playlist can handle transitions
      // while other routes remain open. No permanent on-device verse corpus.
      final allVerses = List<Map<String, dynamic>>.from(_verses);
      var nextPage = _more ? _page + 1 : null;
      while (nextPage != null) {
        final result = await const _QuranContentApi().fetch({
          'action': 'verses',
          'chapter': widget.surahNumber,
          'page': nextPage,
        });
        final extra = (result['verses'] as List? ?? const [])
            .whereType<Map>()
            .map((v) => Map<String, dynamic>.from(v));
        allVerses.addAll(extra);
        final pagination = result['pagination'];
        final candidate = pagination is Map ? pagination['next_page'] : null;
        nextPage = candidate is num ? candidate.toInt() : null;
        if (nextPage != null && nextPage > 20) {
          throw const FormatException('Invalid Quran pagination');
        }
      }
      final playlist = <QuranVerseAudio>[];
      for (final verse in allVerses) {
        final key = verse['verse_key'] as String?;
        final url = _audioUrl(verse);
        if (key == null || url == null) {
          throw const FormatException('Missing Quran verse audio');
        }
        playlist.add(QuranVerseAudio(key: key, url: url));
      }
      await controller.loadQuran(title: _surahTitle, verses: playlist);
      if (mounted) {
        setState(() {
          _verses
            ..clear()
            ..addAll(allVerses);
          _more = false;
          _page = (allVerses.length / 50).ceil();
        });
      }
      controller.resumeCurrent();
    } catch (_) {
      if (mounted) _showPlaybackError();
    } finally {
      if (mounted) setState(() => _masterLoading = false);
    }
  }

  void _showPlaybackError() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('তিলাওয়াত চালু হয়নি। আবার চেষ্টা করুন।')),
    );
  }

  /// Saves this verse as the device's "continue reading" place.
  void _rememberVerse(String verseKey, {bool announce = false}) {
    final parts = verseKey.split(':');
    final ayah = parts.length == 2 ? int.tryParse(parts.last) : null;
    if (ayah == null || int.tryParse(parts.first) != widget.surahNumber) {
      return;
    }
    if (mounted) setState(() => _lastReadKey = verseKey);
    unawaited(
      QuranLastReadStore.save(
        QuranLastRead(
          surah: widget.surahNumber,
          ayah: ayah,
          title: _surahTitle == 'কুরআন'
              ? 'সূরা ${widget.surahNumber}'
              : _surahTitle,
        ),
      ),
    );
    if (announce && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('এই আয়াত মনে রাখা হলো।')));
    }
  }

  /// After scrolling settles, remember the first verse in view.
  void _onScrollForPosition() {
    _positionTimer?.cancel();
    _positionTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted || !_scroll.hasClients || _scroll.offset < 40) return;
      for (final verse in _verses) {
        final key = verse['verse_key'] as String?;
        final box =
            _verseKeys[key]?.currentContext?.findRenderObject() as RenderBox?;
        if (key == null || box == null || !box.attached) continue;
        final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
        if (bottom > kToolbarHeight + 60) {
          _rememberVerse(key);
          return;
        }
      }
    });
  }

  @override
  void dispose() {
    _positionTimer?.cancel();
    _scroll.removeListener(_onScrollForPosition);
    _controller?.removeListener(_onAudioChanged);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(audioPlaybackControllerProvider);
    final sameSurahPlaying =
        controller.isQuranSequence &&
        controller.currentVerseKey?.startsWith('${widget.surahNumber}:') ==
            true &&
        controller.player.playing;
    return Scaffold(
      appBar: AppBar(
        title: Text(_surahTitle),
        actions: [
          const AudioLibraryShortcut(compact: true),
          ReaderSettingsAction(
            showTranslationSwitch: true,
            sourceLines: [
              'কুরআন পাঠ: ${_provider ?? 'Quran Content API'}',
              if (_translationEdition != null)
                'বাংলা অনুবাদ: $_translationEdition',
              if (_recitationEdition != null) 'তিলাওয়াত: $_recitationEdition',
              'সকল অনুবাদ ও তিলাওয়াতের স্বত্ব সংশ্লিষ্ট প্রকাশক ও কারির।',
              'তিলাওয়াত অনলাইনে শুনুন। অফলাইন সংরক্ষণ এখন উপলব্ধ নয়।',
            ],
          ),
        ],
      ),
      body: QuranReaderViewport(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 210),
        children: [
          SukunSurface(
            key: const Key('quran-surah-header'),
            radius: SukunRadius.hero,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _surahTitle,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (_arabicTitle.isNotEmpty)
                        ValueListenableBuilder<AppDisplayPreferences>(
                          valueListenable: AppDisplaySettings.instance,
                          builder: (context, settings, _) => Text(
                            _arabicTitle,
                            textDirection: TextDirection.rtl,
                            style: readerArabicStyle(
                              settings,
                              fontSize: 27 * settings.arabicScale,
                              defaultHeight: 1.7,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_masterLoading)
                  const SizedBox(
                    width: 36,
                    height: 36,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  )
                else
                  IconButton.filled(
                    tooltip: sameSurahPlaying
                        ? 'পূর্ণ সূরা বিরতি দিন'
                        : 'সম্পূর্ণ সূরা শুনুন',
                    onPressed: _verses.isEmpty ? null : _playEntireSurah,
                    style: IconButton.styleFrom(
                      backgroundColor: SukunColors.deepTide,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(56, 56),
                    ),
                    iconSize: 30,
                    icon: Icon(
                      sameSurahPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: SukunSpace.lg),
          if (widget.initialAyah != null && _showFromTarget) ...[
            SukunSurface(
              tone: SukunSurfaceTone.soft,
              showBorder: false,
              padding: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'নির্ধারিত আয়াত: ${widget.surahNumber}:${widget.initialAyah}',
                    ),
                    if (_locatingInitialAyah) const LinearProgressIndicator(),
                    if (!_locatingInitialAyah)
                      TextButton(
                        onPressed: () =>
                            setState(() => _showFromTarget = false),
                        child: const Text('সূরার শুরু থেকে পড়ুন'),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: SukunSpace.md),
          ],
          for (final verse in _verses)
            if (!_showFromTarget ||
                widget.initialAyah == null ||
                (int.tryParse(
                          (verse['verse_key'] as String? ?? '').split(':').last,
                        ) ??
                        0) >=
                    widget.initialAyah!)
              _verseCard(context, verse),
          if (_error != null)
            _ConnectionNotice(message: _error!, onRetry: _nextPage),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (!_loading && _more && _error == null)
            OutlinedButton.icon(
              onPressed: _nextPage,
              icon: const Icon(Icons.expand_more),
              label: const Text('পরের আয়াতগুলো দেখুন'),
            ),
        ],
      ),
    );
  }

  Widget _verseCard(BuildContext context, Map<String, dynamic> verse) {
    final translations = (verse['translations'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final bangla = translations
        .where(
          (item) =>
              (item['language_name'] ?? '').toString().toLowerCase() ==
              'bengali',
        )
        .toList();
    final arabic = verse['text_uthmani'] as String? ?? '';
    final audioUrl = _audioUrl(verse);
    final key = verse['verse_key'] as String? ?? '';
    final controller = ref.read(audioPlaybackControllerProvider);
    final highlighted =
        controller.currentVerseKey == key && controller.player.playing;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: _verseKeys.putIfAbsent(key, GlobalKey.new),
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: highlighted
              ? quranHighlightedVerseBackground(scheme)
              : Theme.of(context).brightness == Brightness.dark
              ? scheme.surface
              : Colors.white,
          borderRadius: BorderRadius.circular(SukunRadius.card),
          border: Border.all(
            color: highlighted ? scheme.primary : Colors.transparent,
            width: 2,
          ),
          boxShadow: Theme.of(context).brightness == Brightness.dark
              ? null
              : SukunShadows.card,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: context.tones.tint,
                      borderRadius: BorderRadius.circular(SukunRadius.chip),
                    ),
                    child: Text(
                      key,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: context.tones.strong,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    key: Key('quran-bookmark-$key'),
                    tooltip: 'এখান থেকে পরে পড়ব',
                    onPressed: () => _rememberVerse(key, announce: true),
                    icon: Icon(
                      _lastReadKey == key
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      color: _lastReadKey == key
                          ? context.tones.strong
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                  if (highlighted)
                    Icon(Icons.equalizer_rounded, color: context.accentText),
                  if (audioUrl != null)
                    IconButton(
                      tooltip: highlighted && !controller.isQuranSequence
                          ? 'আয়াত বিরতি দিন'
                          : 'শুধু এই আয়াত শুনুন',
                      onPressed: _verseLoading || _masterLoading
                          ? null
                          : () => _playVerse(verse),
                      icon: Icon(
                        highlighted && !controller.isQuranSequence
                            ? Icons.pause_circle_outline
                            : Icons.play_circle_outline,
                        color: scheme.onSurface,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              QuranArabicVerseText(arabic: arabic),
              if (bangla.isNotEmpty)
                ValueListenableBuilder<AppDisplayPreferences>(
                  valueListenable: AppDisplaySettings.instance,
                  builder: (context, settings, _) =>
                      settings.showQuranBanglaTranslation
                      ? Padding(
                          key: const Key('quran-bangla-translation'),
                          padding: const EdgeInsets.only(top: 14),
                          child: ValueListenableBuilder<BengaliFontChoice>(
                            valueListenable: BengaliFontSettings.instance,
                            builder: (context, font, _) => Text(
                              _plainText(bangla.first['text']),
                              style: SukunTypography.previewBengaliFont(
                                font,
                                textStyle: TextStyle(
                                  fontSize: quranBengaliTranslationFontSize(
                                    settings.bengaliScale,
                                  ),
                                  height: 1.7 * settings.readerLineSpacing,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                ),
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _plainText(Object? value) => (value ?? '')
      .toString()
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .trim();
}

class _ConnectionNotice extends StatelessWidget {
  const _ConnectionNotice({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, size: 40),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: onRetry,
            child: const Text('আবার চেষ্টা করুন'),
          ),
          TextButton(
            onPressed: () => launchUrl(Uri.parse('https://quran.com/')),
            child: const Text('Quran.com এ পড়ুন'),
          ),
        ],
      ),
    ),
  );
}
