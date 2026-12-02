import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../data/models/task_category.dart';
import '../../data/models/task_instance.dart';
import 'category_icon.dart';
import 'task_status_chip.dart';

/// 任务卡片。
///
/// 展示分类、标题、状态、提醒时间、重复/延迟标识、到期时间与逾期时长；
/// 在日期分组内使用时通过 [showDate] 只显示时分，避免重复展示年月日。
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.instance,
    this.category,
    this.onTap,
    this.onComplete,
    this.onSnooze,
    this.onEdit,
    this.onDelete,
    this.onCancel,
    this.onStopRepeat,
    this.onGenerateNext,
    this.onCompleteAndGenerate,
    this.showQuickActions = true,
    this.showDate = true,
  });

  final TaskInstance instance;

  /// 分类配置（图标/颜色）；缺失时退回快照名称与默认样式。
  final TaskCategory? category;
  final VoidCallback? onTap;
  final VoidCallback? onComplete;
  final VoidCallback? onSnooze;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onCancel;
  final VoidCallback? onStopRepeat;
  final VoidCallback? onGenerateNext;
  final VoidCallback? onCompleteAndGenerate;
  final bool showQuickActions;

  /// 为 `false` 时只显示时分（用于自然日分组内部）。
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = TaskStatusColors.of(context);
    final overdue = instance.isOverdue();
    final accent = statusColors.resolve(instance.status, isOverdue: overdue);
    final isDone = instance.status == TaskStatus.completed;
    final isCancelled = instance.status == TaskStatus.cancelled;

    final menuItems = <PopupMenuEntry<String>>[
      if (onTap != null)
        const PopupMenuItem<String>(
          value: 'detail',
          child: Text(AppStrings.detail),
        ),
      if (onComplete != null && instance.isOpen)
        const PopupMenuItem<String>(value: 'complete', child: Text('标记完成')),
      if (onCompleteAndGenerate != null && instance.isOpen)
        const PopupMenuItem<String>(
          value: 'completeAndGenerate',
          child: Text('完成并生成下次待办'),
        ),
      if (onSnooze != null && instance.isOpen)
        const PopupMenuItem<String>(
          value: 'snooze',
          child: Text(AppStrings.snoozeTitle),
        ),
      if (onGenerateNext != null)
        const PopupMenuItem<String>(
          value: 'generateNext',
          child: Text('生成下次待办'),
        ),
      if (onEdit != null)
        const PopupMenuItem<String>(
          value: 'edit',
          child: Text(AppStrings.edit),
        ),
      if (onCancel != null && instance.isOpen)
        const PopupMenuItem<String>(
          value: 'cancel',
          child: Text(AppStrings.cancelTask),
        ),
      if (onStopRepeat != null)
        const PopupMenuItem<String>(
          value: 'stopRepeat',
          child: Text(AppStrings.stopRepeat),
        ),
      if (onDelete != null)
        PopupMenuItem<String>(
          value: 'delete',
          child: Text(
            AppStrings.delete,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ),
    ];

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 4,
                height: 40,
                margin: const EdgeInsets.only(right: AppSpacing.md, top: 2),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isCancelled ? 0.4 : 0.9),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        CategoryChip.of(
                          category,
                          dense: true,
                          fallbackName: instance.categoryLabel,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        TaskStatusChip(
                          status: instance.status,
                          isOverdue: overdue,
                        ),
                        if (instance.repeatType.isRecurring) ...<Widget>[
                          const SizedBox(width: AppSpacing.xs),
                          Icon(
                            Icons.repeat_rounded,
                            size: 13,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          Text(
                            instance.repeatType.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (instance.snoozeCount > 0) ...<Widget>[
                          const SizedBox(width: AppSpacing.xs),
                          Icon(
                            Icons.snooze_rounded,
                            size: 13,
                            color: statusColors.snoozed,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      instance.titleSnapshot,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        decoration: isDone || isCancelled
                            ? TextDecoration.lineThrough
                            : null,
                        color: isDone || isCancelled
                            ? theme.colorScheme.onSurfaceVariant
                            : null,
                      ),
                    ),
                    if ((instance.descriptionSnapshot ?? '')
                        .isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        instance.descriptionSnapshot!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: <Widget>[
                        Icon(
                          Icons.schedule_rounded,
                          size: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          showDate
                              ? instance.reminderLabel
                              : DateTimeUtils.formatTime(instance.reminderAt),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Flexible(
                          child: Text(
                            instance.isOpen
                                ? _relativeLabel(instance, overdue)
                                : _closedLabel(instance),
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (instance.expiresAt != null) ...<Widget>[
                      const SizedBox(height: 4),
                      Row(
                        children: <Widget>[
                          Icon(
                            Icons.event_busy_outlined,
                            size: 13,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '到期 ${DateTimeUtils.formatDate(instance.expiresAt!)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                children: <Widget>[
                  if (showQuickActions && instance.isOpen) ...<Widget>[
                    IconButton(
                      tooltip: AppStrings.done,
                      visualDensity: VisualDensity.compact,
                      onPressed: onComplete,
                      icon: Icon(
                        Icons.check_circle_outline_rounded,
                        color: statusColors.completed,
                      ),
                    ),
                    IconButton(
                      tooltip: AppStrings.snoozeTitle,
                      visualDensity: VisualDensity.compact,
                      onPressed: onSnooze,
                      icon: Icon(
                        Icons.snooze_rounded,
                        color: statusColors.snoozed,
                      ),
                    ),
                  ],
                  if (menuItems.isNotEmpty) _buildMenu(menuItems),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenu(List<PopupMenuEntry<String>> items) {
    return PopupMenuButton<String>(
      tooltip: AppStrings.more,
      onSelected: _handleMenuAction,
      itemBuilder: (_) => items,
    );
  }

  void _handleMenuAction(String value) {
    switch (value) {
      case 'detail':
        onTap?.call();
        return;
      case 'complete':
        onComplete?.call();
        return;
      case 'completeAndGenerate':
        onCompleteAndGenerate?.call();
        return;
      case 'snooze':
        onSnooze?.call();
        return;
      case 'generateNext':
        onGenerateNext?.call();
        return;
      case 'edit':
        onEdit?.call();
        return;
      case 'cancel':
        onCancel?.call();
        return;
      case 'stopRepeat':
        onStopRepeat?.call();
        return;
      case 'delete':
        onDelete?.call();
        return;
    }
  }

  String _relativeLabel(TaskInstance instance, bool overdue) {
    if (overdue) {
      return '逾期 ${_durationText(instance.reminderAt)}';
    }
    return '${_durationText(instance.reminderAt)}后';
  }

  String _closedLabel(TaskInstance instance) {
    final completedAt = instance.completedAt;
    if (instance.status == TaskStatus.completed && completedAt != null) {
      return '完成于 ${_shortDate(completedAt)}';
    }
    return '';
  }

  String _durationText(DateTime target) {
    final diff = target.difference(DateTime.now()).abs();
    if (diff.inMinutes < 1) return '不到 1 分钟';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟';
    if (diff.inDays < 1) return '${diff.inHours} 小时';
    return '${diff.inDays} 天';
  }

  String _shortDate(DateTime value) {
    final local = value.toLocal();
    return '${local.month}月${local.day}日 '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}
