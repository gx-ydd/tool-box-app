import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../data/models/task_instance.dart';

/// 任务状态标签。
///
/// 状态不仅依赖颜色区分，同时展示图标与文字，满足可访问性要求。
class TaskStatusChip extends StatelessWidget {
  const TaskStatusChip({
    super.key,
    required this.status,
    this.isOverdue = false,
  });

  final TaskStatus status;
  final bool isOverdue;

  @override
  Widget build(BuildContext context) {
    final colors = TaskStatusColors.of(context);
    final color = colors.resolve(status, isOverdue: isOverdue);
    final label = status.isOpen && isOverdue
        ? AppStrings.overdue
        : status.label;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(_icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  IconData get _icon {
    switch (status) {
      case TaskStatus.pending:
        return isOverdue ? Icons.warning_amber_rounded : Icons.schedule_rounded;
      case TaskStatus.snoozed:
        return Icons.snooze_rounded;
      case TaskStatus.completed:
        return Icons.check_circle_rounded;
      case TaskStatus.cancelled:
        return Icons.block_rounded;
    }
  }
}
