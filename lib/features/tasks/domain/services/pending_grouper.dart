import '../../../../core/utils/date_time_utils.dart';
import '../../data/models/task_instance.dart';

/// 待处理任务分组。
enum PendingGroup {
  overdue('已逾期'),
  today('今日任务'),
  tomorrow('明日任务'),
  thisWeek('本周任务'),
  later('后续任务');

  const PendingGroup(this.label);

  final String label;
}

/// 分组后的任务列表。
class PendingTaskGroup {
  const PendingTaskGroup({required this.group, required this.tasks});

  final PendingGroup group;
  final List<TaskInstance> tasks;
}

/// 待处理任务分组器。
///
/// 分组规则（以本地时间计算）：
/// - 已逾期：提醒时间早于当前时间；
/// - 今日 / 明日：提醒时间落在当天；
/// - 本周：未来 7 天内（不含明日）；
/// - 后续：其余更远的任务。
class PendingGrouper {
  PendingGrouper._();

  static List<PendingTaskGroup> group(
    List<TaskInstance> instances, {
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final today = DateTimeUtils.startOfDay(current);
    final tomorrow = today.add(const Duration(days: 1));
    final dayAfterTomorrow = today.add(const Duration(days: 2));
    final weekEnd = today.add(const Duration(days: 7));

    final buckets = <PendingGroup, List<TaskInstance>>{
      for (final group in PendingGroup.values) group: <TaskInstance>[],
    };

    for (final instance in instances) {
      final reminder = instance.reminderAt.toLocal();
      if (reminder.isBefore(current)) {
        buckets[PendingGroup.overdue]!.add(instance);
      } else if (!reminder.isBefore(today) && reminder.isBefore(tomorrow)) {
        buckets[PendingGroup.today]!.add(instance);
      } else if (!reminder.isBefore(tomorrow) &&
          reminder.isBefore(dayAfterTomorrow)) {
        buckets[PendingGroup.tomorrow]!.add(instance);
      } else if (!reminder.isBefore(dayAfterTomorrow) &&
          reminder.isBefore(weekEnd)) {
        buckets[PendingGroup.thisWeek]!.add(instance);
      } else {
        buckets[PendingGroup.later]!.add(instance);
      }
    }

    final result = <PendingTaskGroup>[];
    for (final group in PendingGroup.values) {
      final tasks = buckets[group]!;
      if (tasks.isEmpty) continue;
      // 组内按提醒时间升序，逾期组同样按时间先后排列。
      tasks.sort((a, b) => a.reminderAt.compareTo(b.reminderAt));
      result.add(PendingTaskGroup(group: group, tasks: tasks));
    }
    return result;
  }
}
