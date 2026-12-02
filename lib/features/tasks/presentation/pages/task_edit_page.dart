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
import '../../data/models/quick_reminder_option.dart';
import '../../data/models/repeat_type.dart';
import '../../data/models/task_category.dart';
import '../../data/models/task_definition.dart';
import '../providers/task_list_providers.dart';
import '../widgets/category_icon.dart';
import '../widgets/category_picker_sheet.dart';

/// 任务新建 / 编辑页面。
///
/// 录入顺序按使用频率排列：标题 → 分类 → 描述 → 提醒时间 → 快捷提醒 →
/// 重复提醒 → 更多设置（实际到期时间、提前提醒天数）。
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
  final TextEditingController _advanceDaysController = TextEditingController();

  late DateTime _reminderAt;
  RepeatType _repeatType = RepeatType.none;
  int _weekday = DateTime.now().weekday;
  int _dayOfMonth = DateTime.now().day;

  String _categoryId = TaskCategory.otherId;
  DateTime? _expiresAt;
  int? _advanceDays;
  bool _showAdvanced = false;

  /// 用户是否手动调整过提醒时间；调整后切换分类不再静默覆盖。
  bool _reminderTouched = false;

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
      _reminderTouched = true;
      _loadDefinition();
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _advanceDaysController.dispose();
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
      _categoryId = definition.categoryId;
      _expiresAt = definition.expiresAt?.toLocal();
      _advanceDays = definition.advanceReminderDays;
      _advanceDaysController.text = _advanceDays?.toString() ?? '';
      _showAdvanced = _expiresAt != null;
      _loading = false;
    });
  }

  TaskCategory? _categoryOf(List<TaskCategory> categories) {
    for (final category in categories) {
      if (category.id == _categoryId) return category;
    }
    return null;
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
    final categoriesAsync = ref.watch(taskCategoriesProvider);
    final allCategories = categoriesAsync.value ?? const <TaskCategory>[];
    final selectable = allCategories
        .where((item) => item.isEnabled || item.id == _categoryId)
        .toList(growable: false);
    final selected = _categoryOf(allCategories);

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
          const _SectionTitle(title: '任务分类'),
          const SizedBox(height: AppSpacing.sm),
          _CategorySelector(
            category: selected,
            onTap: () => _pickCategory(selectable),
          ),
          if (selected != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: <Widget>[
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 14,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    selected.hasDefaultStrategy
                        ? '智能提醒策略：根据当前分类，默认${selected.defaultReminderUnit.describe(selected.defaultReminderValue!)}提醒'
                        : '当前分类没有默认提醒策略，请手动选择提醒时间',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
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
          if (selected != null && selected.hasDefaultStrategy) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _applyCategoryDefault(selected, force: true),
                icon: const Icon(Icons.restore_rounded, size: 16),
                label: const Text('使用分类默认时间'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              for (final option in QuickReminderOption.values)
                ActionChip(
                  label: Text(option.label),
                  onPressed: () => _applyQuickOption(option),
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
            const SizedBox(height: AppSpacing.md),
            Text(
              '修改周期规则后，尚未触发的执行记录会被重新生成；已完成的历史记录不受影响。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          const _SectionTitle(title: '更多设置'),
          const SizedBox(height: AppSpacing.sm),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('填写实际到期时间'),
            subtitle: const Text('适用于证书、续费、授权等到期类任务'),
            value: _showAdvanced,
            onChanged: (value) {
              setState(() {
                _showAdvanced = value;
                if (!value) {
                  _expiresAt = null;
                  _advanceDays = null;
                  _advanceDaysController.clear();
                }
              });
            },
          ),
          if (_showAdvanced) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: _PickerTile(
                    icon: Icons.event_busy_outlined,
                    label: '实际到期时间',
                    value: _expiresAt == null
                        ? '未设置'
                        : DateTimeUtils.formatDate(_expiresAt!),
                    onTap: _pickExpiry,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: TextFormField(
                    controller: _advanceDaysController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '提前提醒天数',
                      isDense: true,
                    ),
                    onChanged: (value) {
                      _advanceDays = int.tryParse(value.trim());
                      _applyExpiryReminder();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '实际到期时间与提醒时间分开保存；填写到期时间后，会按提前天数自动计算提醒时间。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickCategory(List<TaskCategory> categories) async {
    final picked = await showCategoryPicker(
      context,
      categories: categories,
      selectedId: _categoryId,
    );
    if (picked == null || !mounted) return;
    setState(() => _categoryId = picked.id);
    // 「其他」没有默认策略，不覆盖用户已填写的时间。
    if (picked.id != TaskCategory.otherId && !_reminderTouched) {
      _applyCategoryDefault(picked);
    }
  }

  /// 应用分类默认提醒时间。
  ///
  /// [force] 为用户主动点击「使用分类默认时间」。
  void _applyCategoryDefault(TaskCategory category, {bool force = false}) {
    if (!category.hasDefaultStrategy) return;
    final computed = ref
        .read(reminderStrategyServiceProvider)
        .defaultReminderAt(category, base: DateTime.now());
    if (computed == null) return;
    setState(() {
      _reminderAt = computed;
      _timeError = null;
      if (force) _reminderTouched = true;
    });
  }

  void _applyQuickOption(QuickReminderOption option) {
    final base = DateTime.now();
    final resolved = option.resolve(base);
    setState(() {
      _reminderAt = DateTimeUtils.atTime(
        resolved,
        base.hour,
        (base.minute ~/ 5) * 5,
      );
      _reminderTouched = true;
      _timeError = null;
    });
  }

  void _applyExpiryReminder() {
    final expires = _expiresAt;
    final days = _advanceDays;
    if (expires == null || days == null) return;
    final selected = _categoryOf(
      ref.read(taskCategoriesProvider).value ?? const <TaskCategory>[],
    );
    final computed = ref
        .read(reminderStrategyServiceProvider)
        .reminderForExpiry(
          expiresAt: expires,
          advanceDays: days,
          hour: selected?.defaultReminderHour ?? 9,
          minute: selected?.defaultReminderMinute ?? 0,
        );
    setState(() {
      _reminderAt = computed;
      _reminderTouched = true;
      _timeError = null;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _reminderAt,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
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
      _reminderTouched = true;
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
      _reminderTouched = true;
      _timeError = null;
    });
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiresAt ?? now.add(const Duration(days: 90)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 10),
      helpText: '选择实际到期日期',
    );
    if (picked == null) return;
    setState(() {
      _expiresAt = picked;
      _advanceDays ??= 7;
      if (_advanceDaysController.text.isEmpty) {
        _advanceDaysController.text = '7';
      }
    });
    _applyExpiryReminder();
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
          categoryId: _categoryId,
          expiresAt: _showAdvanced ? _expiresAt : null,
          advanceReminderDays: _showAdvanced ? _advanceDays : null,
        );
      } else {
        await controller.create(
          title: _titleController.text,
          description: _descriptionController.text,
          reminderAt: _reminderAt,
          repeatType: _repeatType,
          repeatRule: rule,
          categoryId: _categoryId,
          expiresAt: _showAdvanced ? _expiresAt : null,
          advanceReminderDays: _showAdvanced ? _advanceDays : null,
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

/// 分类选择入口：图标 + 名称 + 默认策略。
class _CategorySelector extends StatelessWidget {
  const _CategorySelector({required this.category, required this.onTap});

  final TaskCategory? category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = category == null
        ? theme.colorScheme.primary
        : Color(category!.color);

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
            Icon(CategoryIcons.of(category?.icon), size: 20, color: color),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                category?.name ?? '选择分类',
                style: theme.textTheme.bodyLarge,
              ),
            ),
            Text(
              category?.strategyLabel ?? '',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 20),
          ],
        ),
      ),
    );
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
