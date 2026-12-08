import '../../../../core/utils/date_time_utils.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../data/models/task_instance.dart';

/// 按自然日聚合的任务分组。
class TaskDateGroup {
  const TaskDateGroup({
    required this.day,
    required this.tasks,
    required this.now,
    required this.totalCount,
  });

  /// 分组对应的本地自然日零点。
  final DateTime day;
  final List<TaskInstance> tasks;

  /// 分组计算时的当前时间，用于判断「今天/昨天/逾期」。
  final DateTime now;

  /// 该自然日的未处理任务总数（可能大于当前已加载数量）。
  final int totalCount;

  String get key => DateTimeUtils.dateKey(day);

  int get dayOffset => DateTimeUtils.daysBetween(now, day);

  bool get isToday => dayOffset == 0;

  bool get isYesterday => dayOffset == -1;

  bool get isTomorrow => dayOffset == 1;

  /// 早于今天的分组视为逾期分组。
  bool get isOverdueGroup => dayOffset < 0;

  /// 组内逾期任务数量（今天早些时候已过期但未处理）。
  int get overdueCount => tasks
      .where((task) => task.isOpen && task.reminderAt.isBefore(now))
      .length;

  /// 标题：`2026年12月1日 星期二` / `Dec 1, 2026 Tuesday`，跨年时显示年份。
  ///
  /// 显式接收 [AppLocalizations]：语言切换时由外层 Widget 重建驱动，
  /// 不依赖全局状态，避免「语言已切换但标题还是旧语言」。
  String title(AppLocalizations l10n) {
    // 同年内省略年份，跨年时带上年份，避免多年任务混淆。
    final date = day.year == now.year
        ? DateTimeUtils.formatMonthDay(day, l10n: l10n)
        : DateTimeUtils.formatDate(day, l10n: l10n);
    return '$date ${DateTimeUtils.weekdayLabel(day.weekday, l10n: l10n)}';
  }

  /// 相对日期标签：昨天 / 今天 / 明天，其余为 `null`。
  String? relativeLabel(AppLocalizations l10n) {
    if (isToday) return l10n.relativeToday;
    if (isYesterday) return l10n.relativeYesterday;
    if (isTomorrow) return l10n.relativeTomorrow;
    return null;
  }

  /// 默认展开规则：逾期、今天、以及不超过 3 条的未来分组默认展开。
  bool get defaultExpanded {
    if (isOverdueGroup || isToday) return true;
    return totalCount <= 3;
  }
}

/// 任务按自然日分组服务。
///
/// 排序规则：
/// 1. 逾期分组（更早的日期）优先；
/// 2. 今日分组；
/// 3. 未来分组按日期升序；
/// 4. 组内按提醒时间升序，时间相同按创建时间、ID 稳定排序。
class TaskGroupingService {
  const TaskGroupingService();

  List<TaskDateGroup> group(
    List<TaskInstance> instances, {
    DateTime? now,
    Map<String, int> counts = const <String, int>{},
  }) {
    final current = now ?? DateTime.now();
    final buckets = <String, List<TaskInstance>>{};
    final days = <String, DateTime>{};

    for (final instance in instances) {
      final local = instance.reminderAt.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      final key = DateTimeUtils.dateKey(day);
      days[key] = day;
      buckets.putIfAbsent(key, () => <TaskInstance>[]).add(instance);
    }

    final keys = buckets.keys.toList()
      ..sort((a, b) => days[a]!.compareTo(days[b]!));

    return <TaskDateGroup>[
      for (final key in keys)
        TaskDateGroup(
          day: days[key]!,
          now: current,
          totalCount: counts[key] ?? buckets[key]!.length,
          tasks: buckets[key]!..sort(_compareTasks),
        ),
    ];
  }

  /// 组内稳定排序：提醒时间 → 创建时间 → ID。
  static int _compareTasks(TaskInstance a, TaskInstance b) {
    final byReminder = a.reminderAt.compareTo(b.reminderAt);
    if (byReminder != 0) return byReminder;
    final byCreated = a.createdAt.compareTo(b.createdAt);
    if (byCreated != 0) return byCreated;
    return a.id.compareTo(b.id);
  }

  /// 合并新加载的一页数据，避免跨页的同一日期被拆成两个分组。
  List<TaskInstance> mergePage(
    List<TaskInstance> existing,
    List<TaskInstance> page,
  ) {
    final seen = existing.map((item) => item.id).toSet();
    final merged = <TaskInstance>[...existing];
    for (final item in page) {
      if (seen.contains(item.id)) continue;
      seen.add(item.id);
      merged.add(item);
    }
    return merged;
  }
}
