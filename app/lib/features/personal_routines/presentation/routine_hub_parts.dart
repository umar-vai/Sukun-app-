import 'package:flutter/material.dart';
import 'package:sukun_life/app/theme/sukun_motion.dart';
import 'package:sukun_life/core/widgets/sukun_pressable.dart';
import 'package:sukun_life/app/theme/sukun_colors.dart';
import 'package:sukun_life/app/theme/sukun_tones.dart';
import 'package:sukun_life/app/theme/sukun_tokens.dart';
import 'package:sukun_life/core/widgets/sukun_bangla_format.dart';
import 'package:sukun_life/core/widgets/sukun_design.dart';

/// Tabs inside the Routine hub. "আজকের আমল" (today's list plus progress)
/// comes first because it is what people open the app for every day.
enum RoutineHubTab { today, myRoutines }

/// Maps the `?tab=` query (and a library `resourceId`) to the first tab.
/// `assigned` was the old "ready routines" tab; those now live inside
/// My Routines. Progress is part of Today now, so `?tab=progress` opens it.
RoutineHubTab routineHubInitialTab({String? initialTab, String? resourceId}) {
  if (resourceId != null) return RoutineHubTab.myRoutines;
  return switch (initialTab) {
    'assigned' || 'routines' || 'mine' => RoutineHubTab.myRoutines,
    _ => RoutineHubTab.today,
  };
}

String routineHubTabLabel(RoutineHubTab tab) => switch (tab) {
  RoutineHubTab.today => 'আজকের আমল',
  RoutineHubTab.myRoutines => 'আমার রুটিন',
};

/// Routines for the "আমার রুটিন" tab: ones an admin set come first, then
/// the person's own. Within each group active routines lead; otherwise the
/// original (creation) order is kept.
({List<Map<String, dynamic>> assigned, List<Map<String, dynamic>> own})
orderRoutinesForHub(
  List<Map<String, dynamic>> routines,
  Set<String> adminAssignedIds,
) {
  List<Map<String, dynamic>> activeFirst(Iterable<Map<String, dynamic>> rows) =>
      [
        ...rows.where((r) => r['is_active'] == true),
        ...rows.where((r) => r['is_active'] != true),
      ];
  return (
    assigned: activeFirst(
      routines.where((r) => adminAssignedIds.contains(r['id'])),
    ),
    own: activeFirst(
      routines.where((r) => !adminAssignedIds.contains(r['id'])),
    ),
  );
}

/// Consecutive days, ending today, with at least one completed action. If
/// nothing is done yet today the run counts back from yesterday, so an
/// unfinished morning does not reset the streak.
int routineStreakDays(Set<String> doneDates, DateTime today) {
  String key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
  var day = DateTime(today.year, today.month, today.day);
  if (!doneDates.contains(key(day))) {
    day = day.subtract(const Duration(days: 1));
  }
  var streak = 0;
  while (doneDates.contains(key(day))) {
    streak++;
    day = DateTime(day.year, day.month, day.day - 1);
  }
  return streak;
}

/// Calm Mist segmented switch, the same pattern as patient detail.
class RoutineHubTabs extends StatelessWidget {
  const RoutineHubTabs({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final RoutineHubTab selected;
  final ValueChanged<RoutineHubTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final night = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: night ? const Color(0xFF243848) : SukunColors.mist,
        borderRadius: BorderRadius.circular(SukunRadius.control + 2),
      ),
      child: Row(
        children: [
          for (final tab in RoutineHubTab.values)
            Expanded(
              child: Semantics(
                selected: tab == selected,
                button: true,
                child: SukunPressable(
                  builder: (context, onHighlightChanged) => InkWell(
                    onHighlightChanged: onHighlightChanged,
                    key: Key('routine-hub-tab-${tab.name}'),
                    borderRadius: BorderRadius.circular(
                      SukunRadius.control - 2,
                    ),
                    onTap: () => onSelected(tab),
                    child: AnimatedContainer(
                      duration: SukunMotion.fast,
                      curve: Curves.ease,
                      constraints: const BoxConstraints(minHeight: 42),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: tab == selected
                            ? (night ? const Color(0xFF3A5568) : Colors.white)
                            : null,
                        borderRadius: BorderRadius.circular(
                          SukunRadius.control - 2,
                        ),
                        boxShadow: tab == selected
                            ? [
                                BoxShadow(
                                  color: SukunColors.nightNavy.withValues(
                                    alpha: 0.10,
                                  ),
                                  blurRadius: 3,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        routineHubTabLabel(tab),
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: tab == selected
                              ? (night
                                    ? scheme.onSurface
                                    : SukunColors.nightNavy)
                              : (night
                                    ? const Color(0xFFB4C7D4)
                                    : SukunColors.muted),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Human Bangla text for an action's schedule instead of raw database values.
String routineScheduleLabel(Map<String, dynamic> action) {
  final kind = action['schedule_kind'] as String? ?? 'manual';
  final offset = action['prayer_offset_minutes'] as int?;
  switch (kind) {
    case 'fixed':
      final time = action['local_time'] as String?;
      final parts = (time ?? '').split(':').map(int.tryParse).toList();
      return parts.length >= 2 && parts[0] != null && parts[1] != null
          ? 'প্রতিদিন ${banglaHourMinute(parts[0]!, parts[1]!)}'
          : 'নির্দিষ্ট সময়ে';
    case 'fajr':
      return offset == null
          ? 'ফজরের পরে'
          : 'ফজরের ${banglaDigits(offset)} মিনিট পরে';
    case 'maghrib':
      return offset == null
          ? 'মাগরিবের পরে'
          : 'মাগরিবের ${banglaDigits(offset)} মিনিট পরে';
    default:
      return 'নিজে যখন চাই';
  }
}

/// Today's outcome as a short Bangla label and tone. Raw values (`done`,
/// `skipped`) are never shown to people.
(String, SukunStatusTone) routineOutcomeLabel(String? outcome) =>
    switch (outcome) {
      'done' => ('আজ সম্পন্ন', SukunStatusTone.success),
      'skipped' => ('আজ বাদ', SukunStatusTone.neutral),
      _ => ('আজ বাকি', SukunStatusTone.warning),
    };

/// Asks before anything is deleted. Returns true only on an explicit yes.
Future<bool> confirmRoutineDeletion(
  BuildContext context, {
  required String title,
  required bool isRoutine,
}) => showSukunDecisionDialog(
  context: context,
  title: isRoutine ? 'রুটিনটি মুছে ফেলবেন?' : 'করণীয়টি মুছে ফেলবেন?',
  message: isRoutine
      ? '“$title” ও এর সব করণীয় মুছে যাবে। এটি ফেরানো যাবে না।'
      : '“$title” মুছে যাবে। এটি ফেরানো যাবে না।',
  confirmLabel: 'মুছে ফেলুন',
  cancelLabel: 'বাতিল',
  icon: Icons.delete_outline_rounded,
);

/// One personal routine with its actions. All mutations are callbacks so the
/// screen keeps owning data access exactly as before.
class RoutineCard extends StatelessWidget {
  const RoutineCard({
    super.key,
    required this.routine,
    required this.actions,
    required this.outcomes,
    required this.busy,
    required this.onToggleActive,
    required this.onDeleteRoutine,
    required this.onOpenAction,
    required this.onActionMenu,
    required this.onAddAction,
  });

  final Map<String, dynamic> routine;
  final List<Map<String, dynamic>> actions;
  final Map<String, String> outcomes;
  final bool busy;
  final VoidCallback onToggleActive;
  final VoidCallback onDeleteRoutine;
  final ValueChanged<Map<String, dynamic>> onOpenAction;

  /// value is one of: done, skipped, edit, duplicate, delete.
  final void Function(Map<String, dynamic> action, String value) onActionMenu;
  final VoidCallback onAddAction;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final active = routine['is_active'] == true;
    return SukunSurface(
      key: Key('routine-card-${routine['id']}'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              SukunSpace.lg,
              14,
              SukunSpace.xs,
              SukunSpace.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        routine['title'].toString(),
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SukunStatusPill(
                        label: active ? 'চালু আছে' : 'থামানো আছে',
                        tone: active
                            ? SukunStatusTone.success
                            : SukunStatusTone.neutral,
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  popUpAnimationStyle: SukunMotion.menu,
                  key: Key('routine-menu-${routine['id']}'),
                  tooltip: 'রুটিনের আরও কাজ',
                  enabled: !busy,
                  onSelected: (value) {
                    if (value == 'pause') onToggleActive();
                    if (value == 'delete') onDeleteRoutine();
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'pause',
                      child: Text(active ? 'থামান' : 'আবার চালু করুন'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('মুছে ফেলুন'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          for (final action in actions) ...[
            const Divider(height: 1, indent: 16),
            _RoutineActionRow(
              action: action,
              outcome: outcomes[action['id']],
              busy: busy,
              onOpen: () => onOpenAction(action),
              onMenu: (value) => onActionMenu(action, value),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(
              SukunSpace.md,
              SukunSpace.xs,
              SukunSpace.md,
              SukunSpace.md,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: busy ? null : onAddAction,
                icon: const Icon(Icons.add),
                label: const Text('করণীয় যোগ করুন'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutineActionRow extends StatelessWidget {
  const _RoutineActionRow({
    required this.action,
    required this.outcome,
    required this.busy,
    required this.onOpen,
    required this.onMenu,
  });

  final Map<String, dynamic> action;
  final String? outcome;
  final bool busy;
  final VoidCallback onOpen;
  final ValueChanged<String> onMenu;

  @override
  Widget build(BuildContext context) {
    final (outcomeLabel, outcomeTone) = routineOutcomeLabel(outcome);
    final reminder = action['notification_title']?.toString().trim() ?? '';
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          SukunSpace.lg,
          10,
          SukunSpace.xs,
          10,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    action['title'].toString(),
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    reminder.isEmpty
                        ? routineScheduleLabel(action)
                        : '${routineScheduleLabel(action)} · $reminder',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: context.tones.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SukunStatusPill(label: outcomeLabel, tone: outcomeTone),
            PopupMenuButton<String>(
              popUpAnimationStyle: SukunMotion.menu,
              key: Key('routine-action-menu-${action['id']}'),
              tooltip: 'করণীয়ের আরও কাজ',
              enabled: !busy,
              onSelected: onMenu,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'done', child: Text('আজ সম্পন্ন')),
                PopupMenuItem(value: 'skipped', child: Text('আজ বাদ দিন')),
                PopupMenuItem(value: 'edit', child: Text('সম্পাদনা')),
                PopupMenuItem(value: 'duplicate', child: Text('ডুপ্লিকেট')),
                PopupMenuItem(value: 'delete', child: Text('মুছে ফেলুন')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
