import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../data/models/quick_reminder_option.dart';
import '../../data/models/task_instance.dart';
import '../../domain/services/task_generation_service.dart';
import '../providers/task_list_providers.dart';
import 'category_icon.dart';

/// 「生成下次待办 / 完成并生成下次待办」确认弹层。
///
/// 只做快速确认：不要求用户进入完整的新增任务页面。
Future<GeneratedTaskResult?> showGenerateNextSheet(
  BuildContext context,
  WidgetRef ref, {
  required TaskInstance instance,
  required bool completeSource,
}) {
  return showModalBottomSheet<GeneratedTaskResult>(
    context: context,
    isScrollControlled: true,
    builder: (_) =>
        _GenerateNextSheet(instance: instance, completeSource: completeSource),
  );
}

class _GenerateNextSheet extends ConsumerStatefulWidget {
  const _GenerateNextSheet({
    required this.instance,
    required this.completeSource,
  });

  final TaskInstance instance;
  final bool completeSource;

  @override
  ConsumerState<_GenerateNextSheet> createState() => _GenerateNextSheetState();
}

class _GenerateNextSheetState extends ConsumerState<_GenerateNextSheet> {
  NextTaskPreview? _preview;
  DateTime? _reminderAt;
  DateTime? _expiresAt;
  int? _advanceDays;
  String? _error;
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final preview = await ref
          .read(taskGenerationServiceProvider)
          .preview(widget.instance.id);
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _reminderAt = preview.reminderAt;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is AppException ? error.message : '加载任务信息失败';
        _loading = false;
      });
    }
  }

  bool get _canConfirm => _reminderAt != null && !_submitting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.xl,
          right: AppSpacing.xl,
          top: AppSpacing.sm,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
        ),
        child: _loading
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            : _error != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(_error!, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: AppSpacing.lg),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('关闭'),
                  ),
                ],
              )
            : _buildContent(theme),
      ),
    );
  }

  Widget _buildContent(ThemeData theme) {
    final preview = _preview!;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            widget.completeSource ? '完成并生成下次待办' : '生成下次待办',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            widget.instance.titleSnapshot,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: <Widget>[
              CategoryChip.of(preview.category, dense: true),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  preview.strategyLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_reminderAt == null)
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Text(
                '该分类没有默认提醒策略，请手动选择下一次提醒时间。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
          if (_reminderAt != null)
            Text(
              DateTimeUtils.formatDateTime(_reminderAt!),
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today_rounded, size: 18),
                  label: const Text('修改日期'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.access_time_rounded, size: 18),
                  label: const Text('修改时间'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '快捷提醒',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              for (final option in QuickReminderOption.values)
                ActionChip(
                  label: Text(option.label),
                  onPressed: () {
                    final base = DateTime.now();
                    setState(() {
                      _reminderAt = DateTimeUtils.atTime(
                        option.resolve(base),
                        base.hour,
                        (base.minute ~/ 5) * 5,
                      );
                      _error = null;
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _ExpirySection(
            expiresAt: _expiresAt,
            advanceDays: _advanceDays,
            suggestedDays: preview.category?.advanceReminderDays,
            onPickExpiry: _pickExpiry,
            onClearExpiry: () => setState(() {
              _expiresAt = null;
              _advanceDays = null;
            }),
            onAdvanceChanged: (value) => setState(() => _advanceDays = value),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          if (preview.existing.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Text(
              '已存在 ${preview.existing.length} 条同源待办，'
              '最近一条提醒于 ${DateTimeUtils.formatDateTime(preview.existing.first.reminderAt)}。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: _submitting
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text('取消'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: FilledButton(
                  onPressed: _canConfirm ? _submit : null,
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(widget.completeSource ? '完成并生成' : '确认生成'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = _reminderAt ?? now.add(const Duration(days: 1));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 10),
      helpText: '选择下一次提醒日期',
    );
    if (picked == null) return;
    setState(() {
      final base = _reminderAt ?? now;
      _reminderAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        base.hour,
        base.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final base = _reminderAt ?? DateTime.now();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(base),
      helpText: '选择下一次提醒时间',
    );
    if (picked == null) return;
    setState(() {
      _reminderAt = DateTime(
        base.year,
        base.month,
        base.day,
        picked.hour,
        picked.minute,
      );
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
      _advanceDays ??= _preview?.category?.advanceReminderDays ?? 7;
    });
  }

  Future<void> _submit() async {
    final reminder = _reminderAt;
    if (reminder == null) {
      setState(() => _error = '请选择提醒时间');
      return;
    }
    if (!reminder.isAfter(DateTime.now())) {
      setState(() => _error = '提醒时间必须晚于当前时间，请重新选择');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final result = await ref
          .read(taskActionControllerProvider)
          .generateNext(
            sourceInstanceId: widget.instance.id,
            reminderAt: reminder,
            expiresAt: _expiresAt,
            advanceReminderDays: _advanceDays,
            completeSource: widget.completeSource,
          );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      final needsForceConfirm =
          error.message.contains('周期重复') || error.message.contains('已生成下次待办');
      if (!needsForceConfirm) {
        setState(() => _error = error.message);
        return;
      }
      final confirmed = await showConfirmDialog(
        context,
        title: '确认仍然创建？',
        message: '${error.message}\n\n如确认需要额外创建一条独立任务，请继续。',
        confirmText: '仍然创建',
      );
      if (!confirmed) return;
      await _forceSubmit(reminder);
    } on Object {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = '生成下次待办失败，请稍后重试';
      });
    }
  }

  Future<void> _forceSubmit(DateTime reminder) async {
    if (!mounted) return;
    setState(() => _submitting = true);
    try {
      final result = await ref
          .read(taskActionControllerProvider)
          .generateNext(
            sourceInstanceId: widget.instance.id,
            reminderAt: reminder,
            expiresAt: _expiresAt,
            advanceReminderDays: _advanceDays,
            completeSource: widget.completeSource,
            allowDuplicate: true,
          );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error.message;
      });
    }
  }
}

class _ExpirySection extends StatelessWidget {
  const _ExpirySection({
    required this.expiresAt,
    required this.advanceDays,
    required this.suggestedDays,
    required this.onPickExpiry,
    required this.onClearExpiry,
    required this.onAdvanceChanged,
  });

  final DateTime? expiresAt;
  final int? advanceDays;
  final int? suggestedDays;
  final VoidCallback onPickExpiry;
  final VoidCallback onClearExpiry;
  final ValueChanged<int?> onAdvanceChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              '实际到期时间（可选）',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            if (expiresAt != null)
              TextButton(onPressed: onClearExpiry, child: const Text('清除')),
          ],
        ),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onPickExpiry,
                icon: const Icon(Icons.event_available_rounded, size: 18),
                label: Text(
                  expiresAt == null
                      ? '填写到期日期'
                      : DateTimeUtils.formatDate(expiresAt!),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
              ),
            ),
            if (expiresAt != null) ...<Widget>[
              const SizedBox(width: AppSpacing.sm),
              SizedBox(
                width: 132,
                child: TextFormField(
                  initialValue: (advanceDays ?? suggestedDays ?? 7).toString(),
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '提前天数',
                    isDense: true,
                  ),
                  onChanged: (value) => onAdvanceChanged(int.tryParse(value)),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
