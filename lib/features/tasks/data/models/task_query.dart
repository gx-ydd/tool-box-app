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
    this.categoryIds = const <String>{},
    this.from,
    this.to,
    this.repeatType,
    this.sort = TaskSort.scheduledDesc,
    this.limit = 20,
    this.offset = 0,
  });

  final String? keyword;
  final Set<TaskStatus> statuses;

  /// 分类筛选（可多选），与状态/日期/重复类型条件组合使用。
  final Set<String> categoryIds;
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
      categoryIds.isNotEmpty ||
      from != null ||
      to != null ||
      repeatType != null;

  TaskQuery copyWith({
    String? Function()? keyword,
    Set<TaskStatus>? statuses,
    Set<String>? categoryIds,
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
      categoryIds: categoryIds ?? this.categoryIds,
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
    this.totalOpen = 0,
  });

  /// 今日待处理数量（含已逾期但提醒时间在今日的任务）。
  final int pendingToday;

  /// 逾期任务数量。
  final int overdue;

  /// 今日已完成数量。
  final int completedToday;

  /// 全部待处理数量（待处理 + 已延迟）。
  final int totalOpen;

  static const TaskStats empty = TaskStats();
}
