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

/// 通知调度状态。
///
/// 语义约定：
/// - [pending]：尚未注册（含超出滚动窗口、排队等待），不代表系统会提醒；
/// - [scheduled]：已用精确闹钟注册成功，**不代表用户一定收到**；
/// - [deferred]：已注册，但系统只能按非精确模式投递（精确闹钟权限缺失）；
/// - [failed]：注册失败，下次对账会重试；
/// - [cancelled]：任务结束或时间变更后主动取消；
/// - [expired]：提醒时间已过且未送达，由对账服务标记。
enum NotificationStatus {
  pending('pending'),
  scheduled('scheduled'),
  deferred('deferred'),
  failed('failed'),
  cancelled('cancelled'),
  expired('expired');

  const NotificationStatus(this.wire);

  final String wire;

  /// 是否代表"插件里应存在一条待调度通知"。
  bool get isRegistered => this == scheduled || this == deferred;

  static NotificationStatus fromWire(String? value) {
    // 兼容 v3 及更早的 notification_state 取值。
    return switch (value) {
      'scheduled' => NotificationStatus.scheduled,
      'failed' => NotificationStatus.failed,
      'cancelled' => NotificationStatus.cancelled,
      'deferred' => NotificationStatus.deferred,
      'expired' => NotificationStatus.expired,
      _ => NotificationStatus.pending,
    };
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
    this.notificationStatus = NotificationStatus.pending,
    this.notificationScheduledAt,
    this.notificationError,
    this.notificationRetryCount = 0,
    this.notificationLastCheckedAt,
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
  final NotificationStatus notificationStatus;

  /// 注册通知时对应的提醒时间（UTC），用于检测"提醒时间已变化"。
  final DateTime? notificationScheduledAt;

  /// 最近一次调度失败原因（用户可读，不含堆栈）。
  final String? notificationError;

  /// 连续调度失败次数，用于排查与限制重试噪音。
  final int notificationRetryCount;

  /// 最近一次对账检查时间（UTC）。
  final DateTime? notificationLastCheckedAt;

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
    NotificationStatus? notificationStatus,
    DateTime? Function()? notificationScheduledAt,
    String? Function()? notificationError,
    int? notificationRetryCount,
    DateTime? Function()? notificationLastCheckedAt,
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
      notificationStatus: notificationStatus ?? this.notificationStatus,
      notificationScheduledAt: notificationScheduledAt != null
          ? notificationScheduledAt()
          : this.notificationScheduledAt,
      notificationError: notificationError != null
          ? notificationError()
          : this.notificationError,
      notificationRetryCount:
          notificationRetryCount ?? this.notificationRetryCount,
      notificationLastCheckedAt: notificationLastCheckedAt != null
          ? notificationLastCheckedAt()
          : this.notificationLastCheckedAt,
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
      'notification_status': notificationStatus.wire,
      'notification_scheduled_at': notificationScheduledAt == null
          ? null
          : DateTimeUtils.toUtcMs(notificationScheduledAt!),
      'notification_error': notificationError,
      'notification_retry_count': notificationRetryCount,
      'notification_last_checked_at': notificationLastCheckedAt == null
          ? null
          : DateTimeUtils.toUtcMs(notificationLastCheckedAt!),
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
      notificationStatus: NotificationStatus.fromWire(
        (map['notification_status'] as String?) ??
            map['notification_state'] as String?,
      ),
      notificationScheduledAt: _parseDate(map['notification_scheduled_at']),
      notificationError: map['notification_error'] as String?,
      notificationRetryCount: (map['notification_retry_count'] as int?) ?? 0,
      notificationLastCheckedAt: _parseDate(
        map['notification_last_checked_at'],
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

  static DateTime? _parseDate(Object? value) {
    if (value is int) return DateTimeUtils.fromUtcMs(value);
    return null;
  }
}
