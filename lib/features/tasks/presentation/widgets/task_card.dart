import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../data/models/task_instance.dart';
import 'task_status_chip.dart';

/// 任务卡片。
///
/// 展示标题、状态、提醒时间、重复规则与相对时间，
/// 并提供完成、延迟与更多操作入口。
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.instance,
    this.onTap,
    this.onComplete,
    this.onSnooze,
    this.onEdit,
    this.onDelete,
    this.onCancel,
    this.onStopRepeat,
    this.showQuickActions = true,
  });

  final TaskInstance instance;
  final VoidCallback? onTap;
  final VoidCallback? onComplete;
  final VoidCallback? onSnooze;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onCancel;
  final VoidCallback? onStopRepeat;
  final bool showQuickActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = TaskStatusColors.of(context);
    final overdue = instance.isOverdue();
    final accent = statusColors.resolve(instance.status, isOverdue: overdue);
    final isDone = instance.status == TaskStatus.completed;
    final isCancelled = instance.status == TaskStatus.cancelled;

    final menuItems = <PopupMenuEntry<String>>[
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
                        TaskStatusChip(
                          status: instance.status,
                          isOverdue: overdue,
                        ),
                        if (instance.repeatType.isRecurring) ...<Widget>[
                          const SizedBox(width: AppSpacing.sm),
                          Icon(
                            Icons.repeat_rounded,
                            size: 13,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            instance.repeatType.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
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
                          instance.reminderLabel,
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
    if (value == 'edit') {
      onEdit?.call();
      return;
    }
    if (value == 'cancel') {
      onCancel?.call();
      return;
    }
    if (value == 'stopRepeat') {
      onStopRepeat?.call();
      return;
    }
    if (value == 'delete') {
      onDelete?.call();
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
