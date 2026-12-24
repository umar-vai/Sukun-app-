import 'package:flutter/material.dart';
import 'package:sukun_life/app/router/sukun_back_leading.dart';
import 'package:sukun_life/app/theme/sukun_tones.dart';
import 'package:sukun_life/features/media_library/presentation/audio_library_actions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sukun_life/core/auth/app_session.dart';
import 'package:sukun_life/core/auth/auth_providers.dart';
import 'package:sukun_life/core/media/external_resource_launcher.dart';
import 'package:sukun_life/core/media/resource_media.dart';
import 'package:sukun_life/core/widgets/async_states.dart';
import 'package:sukun_life/core/widgets/reader_settings_sheet.dart';
import 'package:sukun_life/app/theme/app_display_settings.dart';
import 'package:sukun_life/core/widgets/sukun_design.dart';
import 'package:sukun_life/app/theme/sukun_colors.dart';
import 'package:sukun_life/app/theme/sukun_typography.dart';
import 'package:sukun_life/features/resources/data/resources_providers.dart';
import 'package:sukun_life/features/resources/domain/content_resource.dart';
import 'package:sukun_life/features/resources/presentation/audio_player_screen.dart';
import 'package:sukun_life/features/care_plans/domain/plan_action.dart';
import 'package:sukun_life/features/resources/presentation/ayah_reading_card.dart';
import 'package:sukun_life/features/resources/presentation/public_resource_copy.dart';
import 'package:sukun_life/features/resources/presentation/blog_article_body.dart';
import 'package:sukun_life/features/resources/presentation/pdf_reader_screen.dart';
import 'package:sukun_life/features/resources/presentation/youtube_player_screen.dart';

class ResourceDetailScreen extends ConsumerStatefulWidget {
  const ResourceDetailScreen({
    super.key,
    required this.resourceId,
    this.loadAudioResource,
  });

  final String resourceId;

  /// Test seam: the production player uses the existing shared audio engine.
  final Future<void> Function(LinkedResource)? loadAudioResource;

  @override
  ConsumerState<ResourceDetailScreen> createState() =>
      _ResourceDetailScreenState();
}

class _ResourceDetailScreenState extends ConsumerState<ResourceDetailScreen> {
  late Future<ContentResource?> _resource;

  @override
  void initState() {
    super.initState();
    _resource = _load();
  }

  @override
  void didUpdateWidget(covariant ResourceDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resourceId != widget.resourceId) {
      // GoRouter may reuse this State when a different resource is opened.
      // Never render content fetched for the previous resource identifier.
      _resource = _load();
    }
  }

  Future<ContentResource?> _load() =>
      ref.read(resourcesRepositoryProvider).getResource(widget.resourceId);

  void _reload() {
    setState(() {
      _resource = _load();
    });
  }

  Future<void> _openMedia(ContentResource resource) async {
    final target = resolveResourceMedia(resource.linkedResource);
    if (target == null) {
      _showError('লিংকটি এখন কাজ করছে না।');
      return;
    }
    if (target.kind == ResourceMediaKind.audio) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) =>
              AudioPlayerScreen(resource: resource.linkedResource),
        ),
      );
      return;
    }
    if (target.kind == ResourceMediaKind.pdf) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) =>
              PdfReaderScreen(resource: resource.linkedResource),
        ),
      );
      return;
    }
    try {
      await ref.read(resourceLauncherProvider).open(resource.linkedResource);
    } catch (error) {
      _showError('এখন খোলা যাচ্ছে না। আবার চেষ্টা করুন।');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    // Public resource routes remain mounted across sign-in/sign-out. Re-fetch
    // with the *new* database-verified identity instead of retaining content
    // from the previous Patient/Admin in the same browser tab.
    ref.listen<AsyncValue<AppSession>>(appSessionProvider, (previous, next) {
      final before = previous?.value;
      final after = next.value;
      // Initial loading -> Guest is not an account switch.
      if (before?.userId == null && after?.userId == null) return;
      if (before?.userId != after?.userId || before?.role != after?.role) {
        _reload();
      }
    });
    return FutureBuilder<ContentResource?>(
      future: _resource,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            appBar: AppBar(
              leading: sukunBackLeading(context),
              title: const Text('পাঠ'),
            ),
            body: const AppLoadingState(label: 'পাঠ আনা হচ্ছে…'),
          );
        }
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(
              leading: sukunBackLeading(context),
              title: const Text('পাঠ'),
            ),
            body: AppErrorState(
              message: 'তথ্য আনা যাচ্ছে না। আবার চেষ্টা করুন।',
              onRetry: _reload,
            ),
          );
        }
        final resource = snapshot.data;
        if (resource == null) {
          return Scaffold(
            appBar: AppBar(
              leading: sukunBackLeading(context),
              title: const Text('পাঠ'),
            ),
            body: const AppEmptyState(
              title: 'পাঠটি পাওয়া যায়নি',
              message:
                  'এই পাঠটি এখনো প্রকাশিত হয়নি অথবা আপনার জন্য দেওয়া হয়নি।',
            ),
          );
        }
        // A playable audio item goes straight to its full player. Retain
        // the existing resource route so deep links, Guest/Patient RLS
        // checks, refreshes and browser back all keep working.
        if (resource.type == 'audio' &&
            resolveResourceMedia(resource.linkedResource)?.kind ==
                ResourceMediaKind.audio) {
          return AudioPlayerScreen(
            resource: resource.linkedResource,
            loadResource: widget.loadAudioResource,
          );
        }
        return Scaffold(
          appBar: AppBar(
            leading: sukunBackLeading(context),
            title: const Text('পাঠ'),
            actions: [
              ReaderSettingsAction(
                showTranslationSwitch: resource.type == 'quran',
              ),
              if (resolveResourceMedia(resource.linkedResource)?.kind ==
                  ResourceMediaKind.pdf)
                OfflineDownloadAction(resourceId: resource.id, iconOnly: true),
              if (ref.watch(appSessionProvider).value?.isSuperAdmin == true)
                IconButton(
                  onPressed: () async {
                    await context.push('/admin/content/${resource.id}/edit');
                    if (mounted) _reload();
                  },
                  tooltip: 'কনটেন্ট সম্পাদনা করুন',
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            children: [
              SukunPageIntro(
                title: resource.titleBn?.isNotEmpty == true
                    ? resource.titleBn!
                    : resource.title,
              ),
              if (ref.watch(appSessionProvider).value?.isAuthenticated ==
                  true) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => context.push(
                    '/my-routines?resourceId=${Uri.encodeQueryComponent(resource.id)}',
                  ),
                  icon: const Icon(Icons.playlist_add_rounded),
                  label: const Text('আমার রুটিনে যুক্ত করুন'),
                ),
              ],
              if (resource.arabicText?.trim().isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: AyahReadingCard(
                    arabicText: resource.arabicText!,
                    transliteration: resource.transliteration,
                  ),
                ),
              if (_isDailyDhikr(resource))
                _Section(
                  label: 'পড়ার নিয়ম',
                  value: publicResourceInstructions(resource.summary),
                  bangla: true,
                ),
              _Section(
                label: 'বাংলা',
                value: resource.banglaText,
                bangla: true,
              ),
              if (resource.arabicText?.trim().isNotEmpty != true)
                _Section(label: 'উচ্চারণ', value: resource.transliteration),
              ValueListenableBuilder<AppDisplayPreferences>(
                valueListenable: AppDisplaySettings.instance,
                builder: (context, reading, _) =>
                    resource.type == 'quran' &&
                        !reading.showQuranBanglaTranslation
                    ? const SizedBox.shrink()
                    : _Section(label: 'অনুবাদ', value: resource.translation),
              ),
              if (_isDailyDhikr(resource))
                _Section(
                  label: 'রেফারেন্স',
                  value: _publicReference(resource.referenceText),
                ),
              if (isBlogResourceSlug(resource.slug)) ...[
                if (resource.thumbnailUrl?.startsWith('https://') == true)
                  Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Image.network(
                        resource.thumbnailUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                BlogArticleBody(content: resource.body ?? ''),
              ] else
                _Section(
                  label: 'নির্দেশনা',
                  showLabel: false,
                  value: resource.isRuqyahBdAudio
                      ? null
                      : publicResourceInstructions(resource.body),
                ),
              // Source, publication and rights metadata stay in the Admin CMS.
              if (resolveResourceMedia(resource.linkedResource)?.kind ==
                  ResourceMediaKind.youtube) ...[
                const SizedBox(height: 20),
                SukunYoutubePlayer(
                  resource: resource.linkedResource,
                  autoPlay: false,
                ),
              ] else if (resolveResourceMedia(resource.linkedResource) !=
                  null) ...[
                const SizedBox(height: 24),
                SukunSurface(
                  tone: SukunSurfaceTone.navy,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: SukunColors.nightNavy,
                        ),
                        onPressed: () => _openMedia(resource),
                        icon: Icon(_openIcon(resource.mediaSourceType)),
                        label: Text(_openLabel(resource.mediaSourceType)),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Dua and amal show their reading instruction and hadith reference.
bool _isDailyDhikr(ContentResource resource) =>
    resource.type == 'dua' || resource.type == 'amal';

/// A hadith reference, never an editor's repeat-count or review note.
String? _publicReference(String? raw) {
  final value = publicResourceInstructions(raw);
  if (value == null) return null;
  final editorNote = RegExp(
    r'Repeat count from approved source|কতবার',
    caseSensitive: false,
  );
  return editorNote.hasMatch(value) ? null : value;
}

class _Section extends StatelessWidget {
  const _Section({
    required this.label,
    this.value,
    this.bangla = false,
    this.showLabel = true,
  });

  final String label;
  final String? value;
  final bool bangla;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    if (value?.trim().isNotEmpty != true) return const SizedBox.shrink();
    final base = bangla
        ? SukunTypography.banglaBody(
            textStyle: Theme.of(context).textTheme.bodyLarge,
          ).copyWith(height: 1.75)
        : Theme.of(context).textTheme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: SukunSurface(
        tone: SukunSurfaceTone.white,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showLabel) ...[
              Text(
                label.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: context.accentText,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 10),
            ],
            Directionality(
              textDirection: TextDirection.ltr,
              child: ValueListenableBuilder<AppDisplayPreferences>(
                valueListenable: AppDisplaySettings.instance,
                builder: (context, reading, _) => SelectableText(
                  value!,
                  style: base?.copyWith(
                    height: 1.75 * reading.readerLineSpacing,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _openLabel(String? mediaType) => switch (mediaType) {
  'direct_audio_url' => 'অডিও শুনুন',
  'youtube' => 'ভিডিও দেখুন',
  'direct_video_url' => 'ভিডিও চালু করুন',
  'external_pdf' => 'পিডিএফ খুলুন',
  _ => 'খুলুন',
};

IconData _openIcon(String? mediaType) => switch (mediaType) {
  'direct_audio_url' => Icons.play_arrow_rounded,
  'youtube' || 'direct_video_url' => Icons.ondemand_video_outlined,
  'external_pdf' => Icons.picture_as_pdf_outlined,
  _ => Icons.open_in_new,
};
