import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sukun_life/app/theme/sukun_motion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sukun_life/app/theme/sukun_colors.dart';
import 'package:sukun_life/app/theme/sukun_tones.dart';
import 'package:sukun_life/core/widgets/async_states.dart';
import 'package:sukun_life/core/widgets/sukun_bangla_format.dart';
import 'package:sukun_life/core/widgets/sukun_celebration.dart';
import 'package:sukun_life/core/widgets/sukun_design.dart';
import 'package:sukun_life/core/notifications/notification_providers.dart';
import 'package:sukun_life/core/notifications/precise_alarm_warning.dart';
import 'package:sukun_life/features/personal_routines/presentation/today_routine_panel.dart';
import 'package:sukun_life/features/patient_care/data/patient_care_providers.dart';
import 'package:sukun_life/features/patient_care/domain/patient_day.dart';
import 'package:sukun_life/features/patient_care/domain/patient_task.dart';
import 'package:sukun_life/features/care_plans/domain/plan_action.dart';
import 'package:sukun_life/features/patient_care/domain/verified_quran_link_resolver.dart';
import 'package:sukun_life/features/patient_care/presentation/linked_resource_buttons.dart';
import 'package:sukun_life/features/patient_care/presentation/patient_scaffold.dart';
import 'package:uuid/uuid.dart';

class PatientHomeScreen extends ConsumerStatefulWidget {
  const PatientHomeScreen({super.key, this.displayName, this.openTaskId});

  final String? displayName;
  final String? openTaskId;

  @override
  ConsumerState<PatientHomeScreen> createState() => _PatientHomeScreenState();
}

class _PatientHomeScreenState extends ConsumerState<PatientHomeScreen> {
  late Future<PatientDay> _day;
  String? _updatingTaskId;
  bool _notificationTaskOpened = false;

  @override
  void initState() {
    super.initState();
    _day = _load();
  }

  @override
  void didUpdateWidget(covariant PatientHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.openTaskId != widget.openTaskId) {
      // GoRouter can reuse this widget for another reminder tap. Always
      // resolve the new target against a freshly scoped Patient Today query.
      _notificationTaskOpened = false;
      _day = _load();
    }
  }

  Future<PatientDay> _load() async {
    final day = await ref.read(patientCareRepositoryProvider).getToday();
    unawaited(ref.read(notificationCoordinatorProvider).syncIfEnabled());
    return day;
  }

  void _reload() {
    setState(() {
      _day = _load();
    });
  }

  Future<void> _record(
    PatientTask task,
    PatientTaskStatus status, {
    DateTime? snoozedUntil,
    String? skipReason,
  }) async {
    if (_updatingTaskId != null) return;
    setState(() => _updatingTaskId = task.id);
    try {
      final updated = await ref
          .read(patientCareRepositoryProvider)
          .recordTask(
            task: task,
            status: status,
            clientEventId: const Uuid().v4(),
            snoozedUntil: snoozedUntil,
            skipReason: skipReason,
          );
      final notifications = ref.read(notificationCoordinatorProvider);
      if (status == PatientTaskStatus.snoozed && snoozedUntil != null) {
        unawaited(notifications.scheduleSnooze(updated, snoozedUntil));
      } else {
        unawaited(notifications.cancelTask(updated));
      }
      final currentDay = await _day;
      if (!mounted) return;
      final updatedDay = currentDay.replaceTask(updated);
      setState(() {
        // Already known, so the list never flashes a loader and the
        // progress bar can glide.
        _day = SynchronousFuture(updatedDay);
      });
      if (status == PatientTaskStatus.completed &&
          !updated.isPendingSync &&
          !_allDone(updatedDay)) {
        // The last one is answered by the "all done" card instead.
        showSukunDoneMessage(context, 'আলহামদুলিল্লাহ, কাজটি সম্পন্ন হয়েছে।');
      }
      if (updated.isPendingSync) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'কাজটি ফোনে রাখা আছে। ইন্টারনেট পেলে নিজে থেকেই জমা হবে।',
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('কাজটি সংরক্ষণ করা যায়নি। আবার চেষ্টা করুন।'),
        ),
      );
    } finally {
      if (mounted) setState(() => _updatingTaskId = null);
    }
  }

  Future<void> _openQuran(VerifiedQuranLink link) async {
    await context.push<void>(link.route);
  }

  Future<void> _openResource(LinkedResource resource) async {
    if (resource.publicRoute != null) {
      await context.push<void>(resource.publicRoute!);
      return;
    }
    await context.push<void>(
      '/patient/resources/${Uri.encodeComponent(resource.id)}',
    );
  }

  Future<void> _snooze(PatientTask task) async {
    final minutes = await showModalBottomSheet<int>(
      sheetAnimationStyle: SukunMotion.sheet,
      context: context,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SukunPageIntro(
              eyebrow: 'মনে করিয়ে দেওয়া',
              title: 'পরে মনে করিয়ে দিন',
              subtitle: 'কতক্ষণ পরে মনে করিয়ে দেব?',
            ),
            const SizedBox(height: 18),
            SukunSurface(
              onTap: () => Navigator.pop(context, 15),
              radius: 18,
              padding: const EdgeInsets.all(16),
              child: const Row(
                children: [
                  SukunIconBadge(icon: Icons.timer_outlined, size: 42),
                  SizedBox(width: 12),
                  Expanded(child: Text('১৫ মিনিট পরে')),
                  Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SukunSurface(
              onTap: () => Navigator.pop(context, 60),
              radius: 18,
              padding: const EdgeInsets.all(16),
              child: const Row(
                children: [
                  SukunIconBadge(icon: Icons.schedule_rounded, size: 42),
                  SizedBox(width: 12),
                  Expanded(child: Text('১ ঘণ্টা পরে')),
                  Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (minutes == null) return;
    await _record(
      task,
      PatientTaskStatus.snoozed,
      snoozedUntil: DateTime.now().add(Duration(minutes: minutes)),
    );
  }

  Future<void> _skip(PatientTask task) async {
    final confirmed = await showSukunDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SukunIconBadge(
                icon: Icons.skip_next_rounded,
                color: context.tones.error,
                backgroundColor: context.tones.errorSoft,
              ),
              const SizedBox(height: 16),
              Text(
                'আজ এই কাজটি করবেন না?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'এটি আজকের অগ্রগতিতে লেখা থাকবে। আপনার নির্ধারিত পরিকল্পনা বদলাবে না।',
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('আজ করব না'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('কাজটি রাখুন'),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed == true) {
      await _record(task, PatientTaskStatus.skipped);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PatientScaffold(
      title: 'আজকের কাজ',
      // The patient's clinical today belongs to the Routine tab
      // (PatientScaffold maps legacy index 3 to Routine).
      selectedIndex: 3,
      body: FutureBuilder<PatientDay>(
        future: _day,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoadingState(label: 'আজকের কাজগুলো আনা হচ্ছে…');
          }
          if (snapshot.hasError) {
            return AppErrorState(
              message: 'আজকের কাজগুলো আনা যাচ্ছে না। আবার চেষ্টা করুন।',
              onRetry: _reload,
            );
          }
          final day = snapshot.data!;
          // Resolve the payload only against today's RLS-scoped patient tasks.
          // Never use task IDs as resource IDs or route directly from a push.
          final requestedTask = day.tasks
              .where((task) => task.id == widget.openTaskId)
              .firstOrNull;
          if (requestedTask != null &&
              requestedTask.action.linkedResources.length +
                      verifiedQuranLinksForAction(requestedTask.action)
                          .length ==
                  1 &&
              !_notificationTaskOpened) {
            _notificationTaskOpened = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                if (requestedTask.action.linkedResources.length == 1) {
                  _openResource(requestedTask.action.linkedResources.single);
                } else {
                  _openQuran(
                    verifiedQuranLinksForAction(requestedTask.action).single,
                  );
                }
              }
            });
          }
          final highlightedTaskId =
              requestedTask != null &&
                  requestedTask.action.linkedResources.length +
                          verifiedQuranLinksForAction(requestedTask.action)
                              .length >
                      1
              ? requestedTask.id
              : null;
          final remainingTasks = day.remainingTasks
              .where((task) => task.id != highlightedTaskId)
              .toList(growable: false);
          return RefreshIndicator(
            onRefresh: () async {
              final updated = await _load();
              if (mounted) {
                setState(() {
                  _day = Future.value(updated);
                });
              }
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
              children: [
                SukunPageIntro(
                  eyebrow: _longDate(DateTime.now()),
                  title:
                      'আসসালামু আলাইকুম${widget.displayName == null ? '' : ', ${widget.displayName}'}',
                  subtitle: 'আজ আপনার জন্য নির্ধারিত কাজগুলো এখানে রয়েছে।',
                ),
                const SizedBox(height: 16),
                PreciseAlarmWarning(
                  margin: const EdgeInsets.only(bottom: 16),
                  onGranted: () => unawaited(
                    ref.read(notificationCoordinatorProvider).syncIfEnabled(),
                  ),
                ),
                if (requestedTask != null &&
                    requestedTask.action.linkedResources.length +
                            verifiedQuranLinksForAction(requestedTask.action)
                                .length >
                        1) ...[
                  SukunSectionHeader(
                    title: 'নোটিফিকেশনের আমল',
                    subtitle: requestedTask.action.title,
                  ),
                  const SizedBox(height: 10),
                  _TaskCard(
                    task: requestedTask,
                    featured: true,
                    busy: _updatingTaskId == requestedTask.id,
                    onDone: () =>
                        _record(requestedTask, PatientTaskStatus.completed),
                    onSnooze: () => _snooze(requestedTask),
                    onSkip: () => _skip(requestedTask),
                    onOpenResource: _openResource,
                    onOpenQuran: _openQuran,
                  ),
                  const SizedBox(height: 24),
                ],
                if (day.activePlan == null)
                  const SukunSurface(
                    tone: SukunSurfaceTone.soft,
                    showBorder: false,
                    child: Row(
                      children: [
                        SukunIconBadge(icon: Icons.hourglass_empty_rounded),
                        SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'আপনার জন্য এখনো কোনো পরিকল্পনা চালু করা হয়নি।',
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  _DayProgress(day: day),
                  SukunCelebration(
                    visible: _allDone(day),
                    builder: (context, celebrate) => Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TodayAllDoneCard(
                        key: const Key('patient-all-done'),
                        celebrate: celebrate,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (day.nextTask != null &&
                      day.nextTask!.id != highlightedTaskId) ...[
                    const SukunSectionHeader(
                      title: 'এখন যে কাজটি করবেন',
                      subtitle: 'এই কাজটি দিয়ে শুরু করুন',
                    ),
                    const SizedBox(height: 10),
                    _TaskCard(
                      task: day.nextTask!,
                      featured: true,
                      busy: _updatingTaskId == day.nextTask!.id,
                      onDone: () =>
                          _record(day.nextTask!, PatientTaskStatus.completed),
                      onSnooze: () => _snooze(day.nextTask!),
                      onSkip: () => _skip(day.nextTask!),
                      onOpenResource: _openResource,
                      onOpenQuran: _openQuran,
                    ),
                    const SizedBox(height: 22),
                  ],
                  if (day.nextTask == null || remainingTasks.isNotEmpty) ...[
                    SukunSectionHeader(
                      title: day.nextTask == null
                          ? 'আজকের সব কাজ'
                          : 'আজকের অন্য কাজ',
                      subtitle:
                          '${banglaDigits(day.tasks.length)}টির মধ্যে ${banglaDigits(day.completedCount)}টি করেছেন',
                    ),
                    const SizedBox(height: 10),
                    if (day.tasks.isEmpty)
                      const SukunSurface(
                        tone: SukunSurfaceTone.soft,
                        showBorder: false,
                        child: Text('আজ আপনার জন্য কোনো কাজ নির্ধারিত নেই।'),
                      )
                    else
                      for (final task in remainingTasks) ...[
                        _TaskCard(
                          task: task,
                          busy: _updatingTaskId == task.id,
                          onDone: () =>
                              _record(task, PatientTaskStatus.completed),
                          onSnooze: () => _snooze(task),
                          onSkip: () => _skip(task),
                          onOpenResource: _openResource,
                          onOpenQuran: _openQuran,
                        ),
                        const SizedBox(height: 10),
                      ],
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

bool _allDone(PatientDay day) =>
    day.tasks.isNotEmpty && day.completedCount == day.tasks.length;

class _DayProgress extends StatelessWidget {
  const _DayProgress({required this.day});

  final PatientDay day;

  @override
  Widget build(BuildContext context) {
    return SukunSurface(
      tone: SukunSurfaceTone.navy,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  day.activePlan!.name,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: Colors.white),
                ),
              ),
              SukunStatusPill(
                label: '${banglaDigits((day.completionRatio * 100).round())}%',
                tone: SukunStatusTone.brand,
              ),
            ],
          ),
          const SizedBox(height: 12),
          SukunProgressBar(
            value: day.completionRatio,
            color: SukunColors.saffron,
            backgroundColor: Colors.white24,
          ),
          const SizedBox(height: 8),
          Text(
            '${banglaDigits(day.tasks.length)}টির মধ্যে ${banglaDigits(day.completedCount)}টি করেছেন',
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.busy,
    required this.onDone,
    required this.onSnooze,
    required this.onSkip,
    required this.onOpenResource,
    required this.onOpenQuran,
    this.featured = false,
  });

  final PatientTask task;
  final bool busy;
  final bool featured;
  final VoidCallback onDone;
  final VoidCallback onSnooze;
  final VoidCallback onSkip;
  final ValueChanged<LinkedResource> onOpenResource;
  final ValueChanged<VerifiedQuranLink> onOpenQuran;

  @override
  Widget build(BuildContext context) {
    final canUpdate = task.status.canUpdate && !busy;
    return SukunSurface(
      tone: featured ? SukunSurfaceTone.soft : SukunSurfaceTone.white,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SukunIconBadge(
                size: 42,
                icon: task.status == PatientTaskStatus.completed
                    ? Icons.check_rounded
                    : featured
                    ? Icons.notifications_active_outlined
                    : Icons.circle_outlined,
                color: task.status == PatientTaskStatus.completed
                    ? context.tones.success
                    : context.tones.strong,
                backgroundColor: task.status == PatientTaskStatus.completed
                    ? context.tones.successSoft
                    : context.tones.card,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.action.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(_timing(task)),
                  ],
                ),
              ),
              SukunStatusPill(
                label: _taskStatusInBangla(task.status),
                tone: task.status == PatientTaskStatus.completed
                    ? SukunStatusTone.success
                    : task.status == PatientTaskStatus.skipped
                    ? SukunStatusTone.warning
                    : SukunStatusTone.brand,
              ),
            ],
          ),
          if (task.action.instruction?.isNotEmpty == true) ...[
            const SizedBox(height: 12),
            Text(task.action.instruction!),
          ],
          if (task.action.countTarget != null ||
              task.action.durationMinutes != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                if (task.action.countTarget != null)
                  Chip(
                    label: Text(
                      '${banglaDigits(task.action.countTarget!)} বার',
                    ),
                  ),
                if (task.action.durationMinutes != null)
                  Chip(
                    label: Text(
                      '${banglaDigits(task.action.durationMinutes!)} মিনিট',
                    ),
                  ),
              ],
            ),
          ],
          if (task.action.linkedResources.isNotEmpty) ...[
            const SizedBox(height: 10),
            LinkedResourceButtons(
              resources: task.action.linkedResources,
              onOpenResource: onOpenResource,
            ),
          ],
          if (verifiedQuranLinksForAction(task.action).isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final link in verifiedQuranLinksForAction(task.action))
                  OutlinedButton.icon(
                    onPressed: () => onOpenQuran(link),
                    icon: const Icon(Icons.auto_stories_outlined, size: 18),
                    label: Text(link.title),
                  ),
              ],
            ),
          ],
          if (task.isPendingSync) ...[
            const SizedBox(height: 8),
            const Row(
              children: [
                Icon(Icons.cloud_upload_outlined, size: 18),
                SizedBox(width: 7),
                Expanded(child: Text('অনলাইনে জমা বাকি')),
              ],
            ),
          ],
          if (task.status == PatientTaskStatus.snoozed &&
              task.snoozedUntil != null) ...[
            const SizedBox(height: 8),
            Text('মনে করাবে: ${banglaClock(task.snoozedUntil!)}'),
          ],
          if (task.status.canUpdate) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: canUpdate ? onDone : null,
                  icon: const Icon(Icons.check),
                  label: const Text('করেছি'),
                ),
                OutlinedButton(
                  onPressed: canUpdate ? onSnooze : null,
                  child: const Text('পরে মনে করান'),
                ),
                TextButton(
                  onPressed: canUpdate ? onSkip : null,
                  child: const Text('আজ করব না'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

String _timing(PatientTask task) {
  if (task.scheduledAt != null) {
    final local = task.scheduledAt!.toLocal();
    return banglaClock(local);
  }
  final window = task.action.timeWindow;
  if (window == null || window.isEmpty) return 'আজ সুবিধামতো সময়ে';
  return switch (window.toLowerCase()) {
    'morning' => 'সকালে',
    'afternoon' => 'দুপুরের পরে',
    'evening' => 'সন্ধ্যায়',
    'night' => 'রাতে',
    'anytime' => 'আজ সুবিধামতো সময়ে',
    _ => 'নির্ধারিত সময়ে',
  };
}

String _taskStatusInBangla(PatientTaskStatus status) => switch (status) {
  PatientTaskStatus.pending => 'বাকি',
  PatientTaskStatus.completed => 'করেছি',
  PatientTaskStatus.snoozed => 'পরে করব',
  PatientTaskStatus.skipped => 'আজ করা হয়নি',
  PatientTaskStatus.missed => 'সময় পেরিয়েছে',
  PatientTaskStatus.cancelled => 'বাতিল',
};

String _longDate(DateTime date) {
  const months = [
    'জানুয়ারি',
    'ফেব্রুয়ারি',
    'মার্চ',
    'এপ্রিল',
    'মে',
    'জুন',
    'জুলাই',
    'আগস্ট',
    'সেপ্টেম্বর',
    'অক্টোবর',
    'নভেম্বর',
    'ডিসেম্বর',
  ];
  return banglaDigits('${date.day} ${months[date.month - 1]} ${date.year}');
}
