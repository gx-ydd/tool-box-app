import '../../../../core/utils/date_time_utils.dart';
import 'repeat_type.dart';
import 'task_category.dart';

/// 任务执行记录状态。
enum TaskStatus {
  pending('pending', '待处理'),
  snoozed('snoozed', '已延迟'),
  completed('completed', '已完成'),
  cancelled('cancelled', '已取消');

  const TaskStatus(this.wire, this.label);

  final String wire;
  final String label;

  static TaskStatus fromWire(String? value) {
    return TaskStatus.values.firstWhere(
      (status) => status.wire == value,
      orElse: () => TaskStatus.pending,
    );
  }

  /// 是否仍需要用户处理。
  bool get isOpen => this == TaskStatus.pending || this == TaskStatus.snoozed;
}

/// 通知调度状态，用于失败重试与排查。
enum NotificationState {
  none('none'),
  scheduled('scheduled'),
  cancelled('cancelled'),
  failed('failed');

  const NotificationState(this.wire);

  final String wire;

  static NotificationState fromWire(String? value) {
    return NotificationState.values.firstWhere(
      (state) => state.wire == value,
      orElse: () => NotificationState.none,
    );
  }
}

/// 任务执行记录：记录每一次实际需要处理的任务。
///
/// 周期任务每到达一个周期点都会生成一条独立记录，
/// 因此历史记录、延迟操作与统计互不影响。
class TaskInstance {
  const TaskInstance({
    required this.id,
    required this.taskId,
    required this.titleSnapshot,
    required this.scheduledAt,
    required this.reminderAt,
    required this.status,
    required this.snoozeCount,
    required this.createdAt,
    required this.updatedAt,
    this.descriptionSnapshot,
    this.categoryId = TaskCategory.otherId,
    this.categoryNameSnapshot,
    this.notificationId,
    this.notificationState = NotificationState.none,
    this.expiresAt,
    this.completedAt,
    this.repeatType = RepeatType.none,
  });

  final String id;
  final String taskId;

  /// 任务标题快照，避免修改任务定义后影响历史记录。
  final String titleSnapshot;
  final String? descriptionSnapshot;

  /// 分类 ID 与名称快照：分类改名不会破坏历史记录。
  final String categoryId;
  final String? categoryNameSnapshot;

  /// 原始计划执行时间（UTC），周期任务据此推导下一次时间。
  final DateTime scheduledAt;

  /// 当前实际提醒时间（UTC），延迟操作只会修改该字段。
  final DateTime reminderAt;

  /// 该次执行对应的真实到期时间（UTC，可空）。
  final DateTime? expiresAt;

  final TaskStatus status;
  final int? notificationId;
  final NotificationState notificationState;
  final int snoozeCount;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// 由查询关联出的重复类型（非数据库字段），用于列表展示。
  final RepeatType repeatType;

  bool get isOpen => status.isOpen;

  bool get isCompleted => status == TaskStatus.completed;

  /// 分类展示名，优先使用执行当时的快照。
  String get categoryLabel => categoryNameSnapshot ?? '其他';

  /// 逾期状态由当前时间动态计算，不持久化，避免状态不一致。
  bool isOverdue({DateTime? now}) {
    if (!isOpen) return false;
    return reminderAt.isBefore(now ?? DateTime.now());
  }

  /// 展示用的提醒时间描述。
  String get reminderLabel => DateTimeUtils.formatDateTime(reminderAt);

  TaskInstance copyWith({
    String? titleSnapshot,
    String? Function()? descriptionSnapshot,
    String? categoryId,
    String? Function()? categoryNameSnapshot,
    DateTime? scheduledAt,
    DateTime? reminderAt,
    DateTime? Function()? expiresAt,
    TaskStatus? status,
    int? Function()? notificationId,
    NotificationState? notificationState,
    int? snoozeCount,
    DateTime? Function()? completedAt,
    DateTime? updatedAt,
    RepeatType? repeatType,
  }) {
    return TaskInstance(
      id: id,
      taskId: taskId,
      titleSnapshot: titleSnapshot ?? this.titleSnapshot,
      descriptionSnapshot: descriptionSnapshot != null
          ? descriptionSnapshot()
          : this.descriptionSnapshot,
      categoryId: categoryId ?? this.categoryId,
      categoryNameSnapshot: categoryNameSnapshot != null
          ? categoryNameSnapshot()
          : this.categoryNameSnapshot,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      reminderAt: reminderAt ?? this.reminderAt,
      expiresAt: expiresAt != null ? expiresAt() : this.expiresAt,
      status: status ?? this.status,
      notificationId: notificationId != null
          ? notificationId()
          : this.notificationId,
      notificationState: notificationState ?? this.notificationState,
      snoozeCount: snoozeCount ?? this.snoozeCount,
      completedAt: completedAt != null ? completedAt() : this.completedAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      repeatType: repeatType ?? this.repeatType,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'task_id': taskId,
      'title_snapshot': titleSnapshot,
      'description_snapshot': descriptionSnapshot,
      'category_id': categoryId,
      'category_name_snapshot': categoryNameSnapshot,
      'scheduled_at': DateTimeUtils.toUtcMs(scheduledAt),
      'reminder_at': DateTimeUtils.toUtcMs(reminderAt),
      'expires_at': expiresAt == null
          ? null
          : DateTimeUtils.toUtcMs(expiresAt!),
      'status': status.wire,
      'notification_id': notificationId,
      'notification_state': notificationState.wire,
      'snooze_count': snoozeCount,
      'completed_at': completedAt == null
          ? null
          : DateTimeUtils.toUtcMs(completedAt!),
      'created_at': DateTimeUtils.toUtcMs(createdAt),
      'updated_at': DateTimeUtils.toUtcMs(updatedAt),
    };
  }

  /// 从数据库行构造。查询中若关联了 `t.repeat_type` 则一并读取。
  factory TaskInstance.fromMap(Map<String, Object?> map) {
    final completedAtMs = map['completed_at'] as int?;
    final expiresAtMs = map['expires_at'] as int?;
    return TaskInstance(
      id: map['id'] as String,
      taskId: map['task_id'] as String,
      titleSnapshot: map['title_snapshot'] as String,
      descriptionSnapshot: map['description_snapshot'] as String?,
      categoryId: (map['category_id'] as String?) ?? TaskCategory.otherId,
      categoryNameSnapshot: map['category_name_snapshot'] as String?,
      scheduledAt: DateTimeUtils.fromUtcMs(map['scheduled_at'] as int),
      reminderAt: DateTimeUtils.fromUtcMs(map['reminder_at'] as int),
      expiresAt: expiresAtMs == null
          ? null
          : DateTimeUtils.fromUtcMs(expiresAtMs),
      status: TaskStatus.fromWire(map['status'] as String?),
      notificationId: map['notification_id'] as int?,
      notificationState: NotificationState.fromWire(
        map['notification_state'] as String?,
      ),
      snoozeCount: (map['snooze_count'] as int?) ?? 0,
      completedAt: completedAtMs == null
          ? null
          : DateTimeUtils.fromUtcMs(completedAtMs),
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
      repeatType: RepeatType.fromWire(map['repeat_type'] as String?),
    );
  }
}
