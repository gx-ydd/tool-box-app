import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/repeat_type.dart';
import '../../data/models/task_definition.dart';
import '../providers/task_list_providers.dart';

/// 任务新建 / 编辑页面。
///
/// [taskId] 为空表示新建，否则为编辑模式。
class TaskEditPage extends ConsumerStatefulWidget {
  const TaskEditPage({super.key, this.taskId});

  final String? taskId;

  @override
  ConsumerState<TaskEditPage> createState() => _TaskEditPageState();
}

class _TaskEditPageState extends ConsumerState<TaskEditPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  late DateTime _reminderAt;
  RepeatType _repeatType = RepeatType.none;
  int _weekday = DateTime.now().weekday;
  int _dayOfMonth = DateTime.now().day;

  bool _loading = false;
  bool _saving = false;
  String? _loadError;
  String? _timeError;
  TaskDefinition? _definition;

  bool get _isEditing => widget.taskId != null;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _reminderAt = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      0,
    ).add(const Duration(hours: 1));
    if (_isEditing) {
      _loadDefinition();
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadDefinition() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final definition = await ref
        .read(taskRepositoryProvider)
        .findDefinition(widget.taskId!);
    if (!mounted) return;

    if (definition == null) {
      setState(() {
        _loading = false;
        _loadError = '任务不存在或已被删除';
      });
      return;
    }

    final localReminder = definition.initialReminderAt.toLocal();
    setState(() {
      _definition = definition;
      _titleController.text = definition.title;
      _descriptionController.text = definition.description ?? '';
      _reminderAt = localReminder;
      _repeatType = definition.repeatType;
      _weekday = definition.repeatRule?.weekday ?? localReminder.weekday;
      _dayOfMonth = definition.repeatRule?.dayOfMonth ?? localReminder.day;
      _loading = false;
    });
  }

  bool get _scheduleChanged {
    final definition = _definition;
    if (definition == null) return true;
    if (DateTimeUtils.toUtcMs(definition.initialReminderAt) !=
        DateTimeUtils.toUtcMs(_reminderAt)) {
      return true;
    }
    if (definition.repeatType != _repeatType) return true;
    if (_repeatType == RepeatType.weekly &&
        definition.repeatRule?.weekday != _weekday) {
      return true;
    }
    if (_repeatType == RepeatType.monthly &&
        definition.repeatRule?.dayOfMonth != _dayOfMonth) {
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing ? AppStrings.editTaskTitle : AppStrings.createTaskTitle,
        ),
      ),
      body: _buildBody(),
      bottomNavigationBar: _loading || _loadError != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          _isEditing
                              ? AppStrings.saveTaskChanges
                              : AppStrings.saveTask,
                        ),
                ),
              ),
            ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const LoadingView(message: '正在加载任务…');
    }
    if (_loadError != null) {
      return ErrorState(message: _loadError!, onRetry: _loadDefinition);
    }

    final theme = Theme.of(context);
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        children: <Widget>[
          TextFormField(
            controller: _titleController,
            maxLength: AppConstants.maxTitleLength,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: AppStrings.taskTitleLabel,
              hintText: AppStrings.taskTitleHint,
              counterText: '',
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return '请输入任务标题';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          TextFormField(
            controller: _descriptionController,
            maxLines: 4,
            maxLength: AppConstants.maxDescriptionLength,
            decoration: const InputDecoration(
              labelText: AppStrings.taskDescriptionLabel,
              hintText: AppStrings.taskDescriptionHint,
              alignLabelWithHint: true,
              counterText: '',
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionTitle(
            title: AppStrings.reminderTimeLabel,
            trailing: Text(
              '${DateTimeUtils.formatDate(_reminderAt)} '
              '${DateTimeUtils.formatTime(_reminderAt)}',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: _PickerTile(
                  icon: Icons.calendar_today_rounded,
                  label: '选择日期',
                  value: DateTimeUtils.formatDate(_reminderAt),
                  onTap: _pickDate,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _PickerTile(
                  icon: Icons.access_time_rounded,
                  label: '选择时间',
                  value: DateTimeUtils.formatTime(_reminderAt),
                  onTap: _pickTime,
                ),
              ),
            ],
          ),
          if (_timeError != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _timeError!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          const _SectionTitle(title: AppStrings.repeatLabel),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<RepeatType>(
            segments: const <ButtonSegment<RepeatType>>[
              ButtonSegment<RepeatType>(
                value: RepeatType.none,
                label: Text(AppStrings.repeatNone),
              ),
              ButtonSegment<RepeatType>(
                value: RepeatType.weekly,
                label: Text(AppStrings.repeatWeekly),
              ),
              ButtonSegment<RepeatType>(
                value: RepeatType.monthly,
                label: Text(AppStrings.repeatMonthly),
              ),
            ],
            selected: <RepeatType>{_repeatType},
            showSelectedIcon: false,
            onSelectionChanged: (selection) {
              setState(() {
                _repeatType = selection.first;
                _timeError = null;
              });
            },
          ),
          if (_repeatType == RepeatType.weekly) ...<Widget>[
            const SizedBox(height: AppSpacing.lg),
            const _SectionTitle(title: AppStrings.weekdayLabel),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                for (var day = 1; day <= 7; day++)
                  ChoiceChip(
                    label: Text(DateTimeUtils.weekdayShortLabel(day)),
                    selected: _weekday == day,
                    onSelected: (_) => setState(() => _weekday = day),
                  ),
              ],
            ),
          ],
          if (_repeatType == RepeatType.monthly) ...<Widget>[
            const SizedBox(height: AppSpacing.lg),
            const _SectionTitle(title: AppStrings.monthDayLabel),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<int>(
              initialValue: _dayOfMonth,
              decoration: const InputDecoration(isDense: true),
              items: <DropdownMenuItem<int>>[
                for (var day = 1; day <= 31; day++)
                  DropdownMenuItem<int>(value: day, child: Text('$day 日')),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _dayOfMonth = value);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              AppStrings.monthlyHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (_isEditing && _definition!.isRecurring) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            Text(
              '修改周期规则后，尚未触发的执行记录会被重新生成；已完成的历史记录不受影响。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _reminderAt,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      helpText: '选择提醒日期',
    );
    if (picked == null) return;
    setState(() {
      _reminderAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _reminderAt.hour,
        _reminderAt.minute,
      );
      _timeError = null;
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_reminderAt),
      helpText: '选择提醒时间',
    );
    if (picked == null) return;
    setState(() {
      _reminderAt = DateTime(
        _reminderAt.year,
        _reminderAt.month,
        _reminderAt.day,
        picked.hour,
        picked.minute,
      );
      _timeError = null;
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (!_isEditing || _scheduleChanged) {
      if (!_reminderAt.isAfter(DateTime.now())) {
        setState(() => _timeError = AppStrings.reminderMustBeFuture);
        return;
      }
    }

    RepeatRule? rule;
    if (_repeatType == RepeatType.weekly) {
      rule = RepeatRule.weekly(_weekday);
    } else if (_repeatType == RepeatType.monthly) {
      rule = RepeatRule.monthly(_dayOfMonth);
    }

    setState(() {
      _saving = true;
      _timeError = null;
    });

    try {
      final controller = ref.read(taskActionControllerProvider);
      if (_isEditing) {
        await controller.update(
          taskId: widget.taskId!,
          title: _titleController.text,
          description: _descriptionController.text,
          reminderAt: _reminderAt,
          repeatType: _repeatType,
          repeatRule: rule,
        );
      } else {
        await controller.create(
          title: _titleController.text,
          description: _descriptionController.text,
          reminderAt: _reminderAt,
          repeatType: _repeatType,
          repeatRule: rule,
        );
      }
      if (!mounted) return;
      showAppSnack(
        context,
        _isEditing ? AppStrings.updateSuccess : AppStrings.createSuccess,
      );
      context.pop();
    } on AppException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, isError: true);
    } on Object {
      if (!mounted) return;
      showAppSnack(context, AppStrings.operationFailed, isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Text(title, style: theme.textTheme.titleSmall),
        const Spacer(),
        ?trailing,
      ],
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: AppSpacing.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(value, style: theme.textTheme.bodyMedium),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
