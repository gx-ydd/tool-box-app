import '../models/repeat_type.dart';
import '../models/task_instance.dart';

/// 任务列表排序方式。
enum TaskSort {
  scheduledDesc('提醒时间（新到旧）'),
  scheduledAsc('提醒时间（旧到新）'),
  completedDesc('完成时间（新到旧）');

  const TaskSort(this.label);

  final String label;
}

/// 全部任务列表的查询条件。
class TaskQuery {
  const TaskQuery({
    this.keyword,
    this.statuses = const <TaskStatus>{},
    this.from,
    this.to,
    this.repeatType,
    this.sort = TaskSort.scheduledDesc,
    this.limit = 20,
    this.offset = 0,
  });

  final String? keyword;
  final Set<TaskStatus> statuses;
  final DateTime? from;
  final DateTime? to;
  final RepeatType? repeatType;
  final TaskSort sort;
  final int limit;
  final int offset;

  bool get hasKeyword => keyword != null && keyword!.trim().isNotEmpty;

  bool get hasFilters =>
      hasKeyword ||
      statuses.isNotEmpty ||
      from != null ||
      to != null ||
      repeatType != null;

  TaskQuery copyWith({
    String? Function()? keyword,
    Set<TaskStatus>? statuses,
    DateTime? Function()? from,
    DateTime? Function()? to,
    RepeatType? Function()? repeatType,
    TaskSort? sort,
    int? limit,
    int? offset,
  }) {
    return TaskQuery(
      keyword: keyword != null ? keyword() : this.keyword,
      statuses: statuses ?? this.statuses,
      from: from != null ? from() : this.from,
      to: to != null ? to() : this.to,
      repeatType: repeatType != null ? repeatType() : this.repeatType,
      sort: sort ?? this.sort,
      limit: limit ?? this.limit,
      offset: offset ?? this.offset,
    );
  }
}

/// 首页概览统计数据。
class TaskStats {
  const TaskStats({
    this.pendingToday = 0,
    this.overdue = 0,
    this.completedToday = 0,
  });

  /// 今日待处理数量（含已逾期但提醒时间在今日的任务）。
  final int pendingToday;

  /// 逾期任务数量。
  final int overdue;

  /// 今日已完成数量。
  final int completedToday;

  static const TaskStats empty = TaskStats();
}
