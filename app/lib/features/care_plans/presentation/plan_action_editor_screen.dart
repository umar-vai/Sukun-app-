import 'package:flutter/material.dart';
import 'package:sukun_life/app/router/sukun_back_leading.dart';
import 'package:sukun_life/app/theme/sukun_motion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sukun_life/app/theme/sukun_tones.dart';
import 'package:sukun_life/app/theme/sukun_tokens.dart';
import 'package:sukun_life/core/widgets/async_states.dart';
import 'package:sukun_life/core/widgets/sukun_design.dart';
import 'package:sukun_life/features/care_plans/data/care_plans_providers.dart';
import 'package:sukun_life/features/care_plans/data/care_plans_repository.dart';
import 'package:sukun_life/features/care_plans/data/reminder_controls.dart';
import 'package:sukun_life/features/care_plans/domain/bulk_template_import.dart';
import 'package:sukun_life/features/care_plans/domain/care_plan.dart';
import 'package:sukun_life/features/care_plans/domain/care_plan_inputs.dart';
import 'package:sukun_life/features/care_plans/domain/content_resource_option.dart';
import 'package:sukun_life/features/care_plans/domain/official_prescription_template_catalog.dart';
import 'package:sukun_life/features/care_plans/domain/plan_action.dart';
import 'package:sukun_life/core/widgets/sukun_bangla_format.dart';
import 'package:sukun_life/features/care_plans/presentation/resource_picker_sheet.dart';
import 'package:uuid/uuid.dart';

class PlanActionEditorScreen extends ConsumerStatefulWidget {
  const PlanActionEditorScreen({
    super.key,
    required this.planId,
    this.actionId,
    this.copyActionId,
    this.initialResourceId,
  });

  final String planId;
  final String? actionId;
  final String? copyActionId;
  final String? initialResourceId;

  @override
  ConsumerState<PlanActionEditorScreen> createState() =>
      _PlanActionEditorScreenState();
}

class _PlanActionEditorScreenState
    extends ConsumerState<PlanActionEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _typeController = TextEditingController();
  final _titleController = TextEditingController();
  final _instructionController = TextEditingController();
  final _countController = TextEditingController();
  final _durationController = TextEditingController();
  final _dailyIntervalController = TextEditingController(text: '1');
  final _usageNoteController = TextEditingController();
  final _notificationTitleController = TextEditingController();
  final _requestId = const Uuid().v4();
  final _resourceLinkRequestId = const Uuid().v4();
  final _quranLinkRequestId = const Uuid().v4();

  late Future<_EditorData> _data;
  CarePlan? _plan;
  ActionFrequencyType _frequencyType = ActionFrequencyType.daily;

  /// Calendar dates of a ghusl action; kept as-is when the admin edits text.
  ActionFrequency? _calendarFrequency;
  Set<int> _weekdays = {1};
  String _timeWindow = '';
  DateTime? _exactTime;
  late DateTime _startDate;
  DateTime? _endDate;
  ActionReviewStatus _reviewStatus = ActionReviewStatus.draft;
  bool _reminderEnabled = false;
  String _contentItemId = '';
  String _selectedResourceId = '';
  final Set<String> _contentItemIds = <String>{};
  bool _submitting = false;
  bool _showOptionalDetails = false;

  @override
  void initState() {
    super.initState();
    _startDate = DateUtils.dateOnly(DateTime.now());
    _data = _load();
  }

  Future<_EditorData> _load() async {
    final repository = ref.read(carePlansRepositoryProvider);
    final results = await Future.wait<Object?>([
      repository.getPlan(widget.planId),
      repository.getActions(widget.planId),
      repository.getAvailableResources(),
    ]);
    final plan = results[0] as CarePlan?;
    if (plan == null) {
      throw const CarePlanWorkflowException('Care plan was not found.');
    }
    final actions = results[1] as List<PlanAction>;
    final resources = results[2] as List<ContentResourceOption>;
    final sourceActionId = widget.actionId ?? widget.copyActionId;
    final action = sourceActionId == null
        ? null
        : actions.where((item) => item.id == sourceActionId).firstOrNull;
    if (sourceActionId != null && action == null) {
      throw const CarePlanWorkflowException('Plan action was not found.');
    }
    _plan = plan;
    _startDate = action?.startDate ?? plan.startDate;
    _endDate = action?.endDate ?? plan.endDate;
    if (action != null) {
      _populate(action);
      if (widget.copyActionId != null) {
        // Duplicate creates a NEW draft. Never copy approvals or reminders.
        _reviewStatus = ActionReviewStatus.draft;
        _reminderEnabled = false;
      }
    } else if (widget.initialResourceId != null) {
      final initialResource = resources
          .where(
            (item) => item.id == widget.initialResourceId && item.isLinkable,
          )
          .firstOrNull;
      if (initialResource != null) {
        _selectResource(initialResource);
      }
    }
    return _EditorData(
      plan: plan,
      action: widget.actionId == null ? null : action,
      resources: resources,
    );
  }

  void _populate(PlanAction action) {
    _typeController.text = action.type;
    _titleController.text = action.title;
    _instructionController.text = action.instruction ?? '';
    _notificationTitleController.text = action.notificationTitle ?? '';
    _countController.text = action.countTarget?.toString() ?? '';
    _durationController.text = action.durationMinutes?.toString() ?? '';
    _frequencyType = action.frequency.type;
    if (action.frequency.type == ActionFrequencyType.dates) {
      _calendarFrequency = action.frequency;
    }
    _dailyIntervalController.text = action.frequency.interval.toString();
    _weekdays = {...action.frequency.weekdays};
    _timeWindow = action.timeWindow ?? '';
    _exactTime = action.exactTime;
    _reviewStatus = action.reviewStatus;
    _reminderEnabled = action.reminderEnabled;
    _showOptionalDetails =
        action.countTarget != null ||
        action.durationMinutes != null ||
        action.startDate != _plan?.startDate ||
        action.endDate != _plan?.endDate;
    final notedResource = action.linkedResources
        .where((resource) => resource.usageNote?.isNotEmpty == true)
        .firstOrNull;
    _contentItemId =
        notedResource?.id ??
        action.linkedResources
            .where((resource) => !resource.id.startsWith('quran:'))
            .firstOrNull
            ?.id ??
        '';
    _contentItemIds
      ..clear()
      ..addAll(action.linkedResources.map((resource) => resource.id));
    _selectedResourceId = _contentItemIds.isEmpty ? '' : _contentItemIds.last;
    _usageNoteController.text = notedResource?.usageNote ?? '';
  }

  void _selectResource(ContentResourceOption resource) {
    if (!_contentItemIds.contains(resource.id) &&
        _contentItemIds.length >= 16) {
      return;
    }
    _contentItemIds.add(resource.id);
    _selectedResourceId = resource.id;
    if (resource.canonicalSurahNumber == null) {
      if (_contentItemId != resource.id) _usageNoteController.clear();
      _contentItemId = resource.id;
    }
    // Resource-first quick action: prefill editable labels, never invent a
    // practitioner instruction or mark the resulting action approved.
    if (_titleController.text.trim().isEmpty) {
      _titleController.text = resource.displayTitle;
    }
    if (_typeController.text.trim().isEmpty) {
      _typeController.text = resource.type;
    }
  }

  /// Official paper transcription presets prefill drafts, never approved care.
  Future<void> _applyOfficialTemplate(
    OfficialPrescriptionTemplate template,
  ) async {
    final controllers = <String, TextEditingController>{
      for (final key in template.requiredVariables)
        key: TextEditingController(),
    };
    Map<String, int>? values;
    try {
      values = await showSukunDialog<Map<String, int>>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(template.title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'শুধু অ্যাডমিন খসড়া। মূল প্রেসক্রিপশন দেখে যাচাই করুন। '
                  'স্বয়ংক্রিয়ভাবে অনুমোদিত বা রোগীর কাছে প্রকাশিত হবে না।',
                ),
                const SizedBox(height: 12),
                Text(template.instruction),
                const SizedBox(height: 10),
                for (final entry in controllers.entries)
                  TextField(
                    key: Key('official-template-variable-${entry.key}'),
                    controller: entry.value,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: '${entry.key} কত?',
                      hintText: 'মূল প্রেসক্রিপশনে লেখা সংখ্যা',
                    ),
                  ),
                if (template.requiresLinkedResource) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'এই পাঠ/অডিওর জন্য আলাদাভাবে প্রকাশিত যাচাইকৃত '
                    'পাঠ বা অডিও বাছতে হবে। শুধু টেমপ্লেট দিয়ে অডিও যুক্ত হয় না।',
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('বাতিল'),
            ),
            FilledButton(
              onPressed: () {
                final filled = <String, int>{};
                for (final entry in controllers.entries) {
                  final parsed = int.tryParse(entry.value.text.trim());
                  if (parsed == null || parsed < 1 || parsed > 365) {
                    ScaffoldMessenger.of(dialog).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'প্রেসক্রিপশন অনুযায়ী সঠিক সংখ্যা লিখুন।',
                        ),
                      ),
                    );
                    return;
                  }
                  filled[entry.key] = parsed;
                }
                Navigator.pop(dialog, filled);
              },
              child: const Text('খসড়ায় ব্যবহার করুন'),
            ),
          ],
        ),
      );
    } finally {
      // Dialog owns its editing window; callbacks never retain these values.
      for (final controller in controllers.values) {
        controller.dispose();
      }
    }
    if (!mounted || values == null) return;
    setState(() {
      _typeController.text = template.actionType;
      _titleController.text = template.title;
      _notificationTitleController.text = template.notificationTitle ?? '';
      _instructionController.text = template.render(values!);
      _reviewStatus = ActionReviewStatus.needsReview;
      _reminderEnabled = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          template.requiresLinkedResource
              ? 'খসড়া বসেছে। প্রকাশিত সঠিক অডিও/সূরা লিংক করে যাচাই করুন।'
              : 'অফিসিয়াল টেমপ্লেটের খসড়া বসেছে। অনুমোদনের আগে যাচাই করুন।',
        ),
      ),
    );
  }

  void _moveResource(String id, int offset) {
    final ids = _contentItemIds.toList();
    final index = ids.indexOf(id);
    final destination = index + offset;
    if (index < 0 || destination < 0 || destination >= ids.length) return;
    setState(() {
      final moved = ids.removeAt(index);
      ids.insert(destination, moved);
      _contentItemIds
        ..clear()
        ..addAll(ids);
    });
  }

  Widget _buildResourceSelection(List<ContentResourceOption> resources) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResourcePickerField(
          resources: resources,
          selectedId: _selectedResourceId,
          enabled: true,
          onOfficialTemplateSelected: (template) {
            _applyOfficialTemplate(template);
          },
          onChanged: (id) {
            final resource = resources
                .where((item) => item.id == id && item.isLinkable)
                .firstOrNull;
            setState(() {
              if (resource != null) {
                _selectResource(resource);
              } else if (id.isEmpty) {
                _contentItemIds.clear();
                _contentItemId = '';
                _selectedResourceId = '';
                _usageNoteController.clear();
              }
            });
          },
        ),
        if (_contentItemIds.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final (index, id) in _contentItemIds.toList().indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 15,
                backgroundColor: context.tones.tint,
                child: Text(
                  banglaDigits(index + 1),
                  style: TextStyle(color: context.tones.strong),
                ),
              ),
              title: Text(
                resources
                        .where((item) => item.id == id)
                        .firstOrNull
                        ?.displayTitle ??
                    'Linked resource',
              ),
              trailing: Wrap(
                spacing: 0,
                children: [
                  IconButton(
                    tooltip: 'উপরে নিন',
                    onPressed: index == 0 ? null : () => _moveResource(id, -1),
                    icon: const Icon(Icons.arrow_upward),
                  ),
                  IconButton(
                    tooltip: 'নিচে নিন',
                    onPressed: index == _contentItemIds.length - 1
                        ? null
                        : () => _moveResource(id, 1),
                    icon: const Icon(Icons.arrow_downward),
                  ),
                  IconButton(
                    tooltip: 'উপকরণ বাদ দিন',
                    onPressed: () => setState(() {
                      _contentItemIds.remove(id);
                      if (_contentItemId == id) {
                        _contentItemId =
                            _contentItemIds
                                .where((item) => !item.startsWith('quran:'))
                                .firstOrNull ??
                            '';
                        _usageNoteController.clear();
                      }
                      if (_selectedResourceId == id) {
                        _selectedResourceId = _contentItemIds.lastOrNull ?? '';
                      }
                    }),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
        ],
        if (_contentItemId.isNotEmpty)
          TextFormField(
            controller: _usageNoteController,
            decoration: const InputDecoration(
              labelText: 'ব্যবহারের নোট (ঐচ্ছিক)',
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _typeController.dispose();
    _titleController.dispose();
    _notificationTitleController.dispose();
    _instructionController.dispose();
    _countController.dispose();
    _durationController.dispose();
    _dailyIntervalController.dispose();
    _usageNoteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool start}) async {
    final plan = _plan!;
    final selected = await showDatePicker(
      context: context,
      initialDate: start ? _startDate : (_endDate ?? _startDate),
      firstDate: plan.startDate,
      lastDate: plan.endDate ?? DateTime.now().add(const Duration(days: 3650)),
    );
    if (selected == null) return;
    setState(() {
      if (start) {
        _startDate = selected;
        if (_endDate?.isBefore(selected) == true) _endDate = null;
      } else {
        _endDate = selected;
      }
    });
  }

  Future<void> _pickTime() async {
    final initial = _exactTime == null
        ? TimeOfDay.now()
        : TimeOfDay.fromDateTime(_exactTime!);
    final selected = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (selected == null) return;
    setState(() {
      _exactTime = DateTime(2000, 1, 1, selected.hour, selected.minute);
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _submitting) return;
    if (_frequencyType == ActionFrequencyType.weekly && _weekdays.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('অন্তত একটি বার বাছুন।')));
      return;
    }
    setState(() => _submitting = true);
    try {
      final calendar = _calendarFrequency;
      final frequency =
          _frequencyType == ActionFrequencyType.dates && calendar != null
          ? calendar
          : _frequencyType == ActionFrequencyType.daily
          ? ActionFrequency.daily(
              interval: int.parse(_dailyIntervalController.text.trim()),
            )
          : ActionFrequency.weekly(_weekdays);
      final repository = ref.read(carePlansRepositoryProvider);
      final saved = await repository.saveAction(
        SavePlanActionInput(
          carePlanId: widget.planId,
          actionId: widget.actionId,
          type: _typeController.text,
          title: _titleController.text,
          instruction: _instructionController.text,
          countTarget: int.tryParse(_countController.text.trim()),
          durationMinutes: int.tryParse(_durationController.text.trim()),
          frequency: frequency,
          timeWindow: _timeWindow.isEmpty ? null : _timeWindow,
          exactTime: _exactTime,
          startDate: _startDate,
          endDate: _endDate,
          reviewStatus: _reviewStatus,
          reminderEnabled: _reminderEnabled,
          contentItemId: _contentItemId.isEmpty ? null : _contentItemId,
          resourceUsageNote: _usageNoteController.text,
          requestId: _requestId,
        ),
      );
      final reminderName = _notificationTitleController.text.trim();
      final previousName = (await _data).action?.notificationTitle ?? '';
      if (reminderName != previousName) {
        await saveReminderName(
          ref,
          saved.id,
          reminderName.isEmpty ? null : reminderName,
        );
      }
      final cmsIds = _contentItemIds
          .where((id) => !id.startsWith('quran:'))
          .toList();
      if (cmsIds.length > 1) {
        await repository.replaceActionResources(
          actionId: saved.id,
          resourceIds: cmsIds,
          requestId: _resourceLinkRequestId,
        );
      }
      final availableResources = (await _data).resources;
      await repository.replaceActionQuranSurahs(
        actionId: saved.id,
        surahs: [
          for (final id in _contentItemIds)
            if (id.startsWith('quran:'))
              ...availableResources.where((item) => item.id == id),
        ],
        requestId: _quranLinkRequestId,
      );
      if (mounted) context.pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('করণীয়টি সংরক্ষণ করা যায়নি। আবার চেষ্টা করুন।'),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.actionId != null;
    return Scaffold(
      appBar: AppBar(
        leading: sukunBackLeading(context),
        title: Text(editing ? 'করণীয় সংশোধন' : 'নতুন করণীয়'),
      ),
      bottomNavigationBar: FutureBuilder<_EditorData>(
        future: _data,
        builder: (context, snapshot) => !snapshot.hasData
            ? const SizedBox.shrink()
            : SukunBottomActionBar(
                children: [
                  FilledButton.icon(
                    onPressed: _submitting ? null : _submit,
                    icon: _submitting
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(
                      _submitting ? 'সংরক্ষণ হচ্ছে…' : 'করণীয় সংরক্ষণ করুন',
                    ),
                  ),
                ],
              ),
      ),
      body: FutureBuilder<_EditorData>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoadingState(label: 'করণীয় আনা হচ্ছে…');
          }
          if (snapshot.hasError) {
            return AppErrorState(
              message: 'করণীয়টি আনা যাচ্ছে না। আবার চেষ্টা করুন।',
              onRetry: () => setState(() => _data = _load()),
            );
          }
          final data = snapshot.data!;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SukunPageIntro(
                        eyebrow: 'রোগীর পরিকল্পনা',
                        title: editing ? 'করণীয় সংশোধন' : 'নতুন করণীয়',
                        subtitle: 'কী করবেন, কখন করবেন এবং কোন উপকরণ খুলবেন—এক জায়গায় সাজান।',
                      ),
                      const SizedBox(height: 18),
                      const _EditorStepHeading(number: '১', title: 'কী করবেন'),
                      const SizedBox(height: 8),
                      _buildResourceSelection(data.resources),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _typeController,
                        decoration: const InputDecoration(
                          labelText: 'করণীয়ের ধরন',
                          hintText: 'যেমন: তিলাওয়াত বা শ্রবণ',
                        ),
                        validator: (value) =>
                            validateActionRequired(value, 'করণীয়ের ধরন'),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _titleController,
                        decoration: const InputDecoration(
                          labelText: 'রোগী যে শিরোনাম দেখবেন',
                        ),
                        validator: (value) =>
                            validateActionRequired(value, 'শিরোনাম'),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _instructionController,
                        minLines: 3,
                        maxLines: 7,
                        decoration: const InputDecoration(
                          labelText: 'রোগীর জন্য নির্দেশনা (ঐচ্ছিক)',
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: 22),
                      const _EditorStepHeading(
                        number: '২',
                        title: 'কখন করবেন ও মনে করাবেন',
                      ),
                      const SizedBox(height: 8),
                      if (_calendarFrequency != null &&
                          _frequencyType == ActionFrequencyType.dates)
                        SukunStatusPill(
                          icon: Icons.calendar_month_rounded,
                          tone: SukunStatusTone.brand,
                          label:
                              '${_calendarFrequency!.ghusl?.label ?? 'ক্যালেন্ডার'}'
                              ' · ${banglaDigits(_calendarFrequency!.dates.length)}টি তারিখ',
                        )
                      else
                        SegmentedButton<ActionFrequencyType>(
                          segments: const [
                            ButtonSegment(
                              value: ActionFrequencyType.daily,
                              label: Text('প্রতিদিন'),
                            ),
                            ButtonSegment(
                              value: ActionFrequencyType.weekly,
                              label: Text('নির্বাচিত দিন'),
                            ),
                          ],
                          selected: {_frequencyType},
                          onSelectionChanged: (value) =>
                              setState(() => _frequencyType = value.single),
                        ),
                      if (_frequencyType == ActionFrequencyType.daily) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const Key('daily-interval-field'),
                          controller: _dailyIntervalController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'কত দিন পরপর করবেন?',
                            helperText: '১ = প্রতিদিন, ২ = এক দিন পরপর',
                          ),
                          validator: (value) {
                            final interval = int.tryParse(value?.trim() ?? '');
                            if (interval == null || interval < 1) {
                              return '১ বা তার বেশি একটি সংখ্যা লিখুন।';
                            }
                            return null;
                          },
                        ),
                      ],
                      if (_frequencyType == ActionFrequencyType.weekly) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (var day = 1; day <= 7; day++)
                              FilterChip(
                                label: Text(_weekdayName(day)),
                                selected: _weekdays.contains(day),
                                onSelected: (selected) => setState(() {
                                  selected
                                      ? _weekdays.add(day)
                                      : _weekdays.remove(day);
                                }),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),
                      SukunChoiceField<String>(
                        label: 'দিনের কোন সময়ে (ঐচ্ছিক)',
                        placeholder: 'সময় নির্ধারিত নয়',
                        value: _timeWindow,
                        options: const [
                          SukunChoiceOption(
                            value: '',
                            title: 'সময় নির্ধারিত নয়',
                            description:
                                'মূল নির্দেশনায় না থাকলে সময় অনুমান করবেন না।',
                          ),
                          SukunChoiceOption(value: 'morning', title: 'সকাল'),
                          SukunChoiceOption(value: 'afternoon', title: 'দুপুর'),
                          SukunChoiceOption(value: 'evening', title: 'সন্ধ্যা'),
                          SukunChoiceOption(value: 'night', title: 'রাত'),
                          SukunChoiceOption(
                            value: 'anytime',
                            title: 'সুবিধামতো',
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => _timeWindow = value),
                      ),
                      const SizedBox(height: 10),
                      SukunSurface(
                        radius: 20,
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          leading: const Icon(Icons.schedule_outlined),
                          title: const Text('নির্দিষ্ট সময় (ঐচ্ছিক)'),
                          subtitle: Text(
                            _exactTime == null
                                ? 'নির্ধারিত নয়'
                                : banglaClock(_exactTime!),
                          ),
                          trailing: _exactTime == null
                              ? const Icon(Icons.chevron_right)
                              : IconButton(
                                  onPressed: () => setState(() {
                                    _exactTime = null;
                                    _reminderEnabled = false;
                                  }),
                                  tooltip: 'নির্দিষ্ট সময় সরান',
                                  icon: const Icon(Icons.close),
                                ),
                          onTap: _pickTime,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _reminderEnabled,
                        onChanged: _exactTime == null
                            ? null
                            : (value) =>
                                  setState(() => _reminderEnabled = value),
                        title: const Text('রিমাইন্ডার চালু'),
                        subtitle: Text(
                          _exactTime == null
                              ? 'আগে নির্দিষ্ট সময় বাছুন। সময় ছাড়া রিমাইন্ডার পাঠানো যায় না।'
                              : 'নির্ধারিত সময়ে রোগীর ডিভাইসে মনে করানো হবে।',
                        ),
                      ),
                      const SizedBox(height: 10),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _titleController,
                        builder: (context, title, _) => TextFormField(
                          key: const Key('plan-action-notification-title'),
                          controller: _notificationTitleController,
                          maxLength: bulkMaxNotificationTitleLength,
                          decoration: InputDecoration(
                            counterText: '',
                            prefixIcon: const Icon(
                              Icons.notifications_none_rounded,
                              size: 20,
                            ),
                            labelText: 'নোটিফিকেশনে যে নাম দেখাবে',
                            hintText: title.text.trim().isEmpty
                                ? null
                                : title.text.trim(),
                            helperText: 'ফাঁকা রাখলে উপরের শিরোনাম দেখাবে',
                          ),
                        ),
                      ),
                      ExpansionTile(
                        key: const Key('optional-clinical-details'),
                        initiallyExpanded: _showOptionalDetails,
                        title: const Text('আরও বিবরণ: সংখ্যা, মেয়াদ ও তারিখ'),
                        subtitle: const Text('প্রয়োজন হলে পূরণ করুন'),
                        childrenPadding: const EdgeInsets.only(bottom: 10),
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _countController,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'কতবার (ঐচ্ছিক)',
                                  ),
                                  validator: (value) =>
                                      validateOptionalPositiveInteger(
                                        value,
                                        'Count',
                                      ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextFormField(
                                  controller: _durationController,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'কত মিনিট (ঐচ্ছিক)',
                                  ),
                                  validator: (value) =>
                                      validateOptionalPositiveInteger(
                                        value,
                                        'Duration',
                                      ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _ActionDateTile(
                            label: 'শুরুর তারিখ',
                            date: _startDate,
                            onTap: () => _pickDate(start: true),
                          ),
                          const SizedBox(height: 10),
                          _ActionDateTile(
                            label: 'শেষ তারিখ',
                            date: _endDate,
                            onTap: () => _pickDate(start: false),
                            onClear: _endDate == null
                                ? null
                                : () => setState(() => _endDate = null),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      const _EditorStepHeading(
                        number: '৩',
                        title: 'যাচাই করে সংরক্ষণ',
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'অস্পষ্ট সংখ্যা, সময় বা নির্দেশনা অনুমান করবেন না। '
                        'মানুষের যাচাই ছাড়া এই করণীয় রোগীর কাছে প্রকাশ করা যাবে না।',
                      ),
                      const SizedBox(height: 10),
                      SukunChoiceField<ActionReviewStatus>(
                        label: 'যাচাইয়ের অবস্থা',
                        placeholder: 'অবস্থা বাছুন',
                        value: _reviewStatus,
                        options: [
                          for (final status in const [
                            ActionReviewStatus.draft,
                            ActionReviewStatus.needsReview,
                            ActionReviewStatus.approved,
                          ])
                            SukunChoiceOption(
                              value: status,
                              title: switch (status) {
                                ActionReviewStatus.draft => 'খসড়া',
                                ActionReviewStatus.needsReview => 'যাচাই বাকি',
                                ActionReviewStatus.approved =>
                                  'যাচাই করে অনুমোদিত',
                                _ => status.label,
                              },
                              description: switch (status) {
                                ActionReviewStatus.draft =>
                                  'এখনো প্রস্তুত করা হচ্ছে।',
                                ActionReviewStatus.needsReview =>
                                  'নির্দেশনায় অস্পষ্ট বা অনুপস্থিত তথ্য আছে।',
                                ActionReviewStatus.approved => 'মানুষ যাচাই করেছেন; পরিকল্পনা চালু করা যাবে।',
                                _ => 'এই ধাপে প্রযোজ্য নয়।',
                              },
                            ),
                        ],
                        onChanged: (value) =>
                            setState(() => _reviewStatus = value),
                      ),
                      const SizedBox(height: SukunSpace.section),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EditorData {
  const _EditorData({
    required this.plan,
    required this.action,
    required this.resources,
  });

  final CarePlan plan;
  final PlanAction? action;
  final List<ContentResourceOption> resources;
}

class _ActionDateTile extends StatelessWidget {
  const _ActionDateTile({
    required this.label,
    required this.date,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final DateTime? date;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return SukunSurface(
      radius: 20,
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.event_outlined),
        title: Text(label),
        subtitle: Text(date == null ? 'শেষ তারিখ নেই' : banglaDate(date!)),
        trailing: onClear == null
            ? const Icon(Icons.chevron_right)
            : IconButton(
                onPressed: onClear,
                tooltip: 'তারিখ মুছুন',
                icon: const Icon(Icons.close),
              ),
        onTap: onTap,
      ),
    );
  }
}

String _weekdayName(int day) =>
    const ['সোম', 'মঙ্গল', 'বুধ', 'বৃহস্পতি', 'শুক্র', 'শনি', 'রবি'][day - 1];

/// Numbered section heading so the three editor parts read as clear steps.
class _EditorStepHeading extends StatelessWidget {
  const _EditorStepHeading({required this.number, required this.title});

  final String number;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.tones.tint,
          shape: BoxShape.circle,
        ),
        child: Text(
          number,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: context.tones.strong,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );
}
