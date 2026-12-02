import '../../../../core/utils/date_time_utils.dart';
import 'repeat_type.dart';
import 'task_category.dart';

/// 任务定义：保存任务基本信息与周期规则。
///
/// 与执行记录（[TaskInstance]）分离，保证修改周期任务时不会影响历史记录。
class TaskDefinition {
  const TaskDefinition({
    required this.id,
    required this.title,
    required this.repeatType,
    required this.initialReminderAt,
    required this.timezone,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
    this.description,
    this.categoryId = TaskCategory.otherId,
    this.repeatRule,
    this.expiresAt,
    this.advanceReminderDays,
    this.sourceTaskId,
    this.sourceTaskInstanceId,
    this.taskChainId,
    this.generationIndex = 0,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String? description;

  /// 所属任务分类 ID（稳定业务标识）。
  final String categoryId;

  final RepeatType repeatType;
  final RepeatRule? repeatRule;

  /// 首次提醒时间（UTC）。
  final DateTime initialReminderAt;

  /// 任务创建时的设备时区标识，用于周期计算。
  final String timezone;

  /// 真实到期时间（UTC），例如证书有效期、服务到期日；与提醒时间分离。
  final DateTime? expiresAt;

  /// 到期前提前提醒天数。
  final int? advanceReminderDays;

  /// 来源任务定义 ID（「生成下次待办」产生）。
  final String? sourceTaskId;

  /// 来源执行记录 ID。
  final String? sourceTaskInstanceId;

  /// 同一系列运维任务的关联 ID，根任务为自身 ID。
  final String? taskChainId;

  /// 当前任务在关联链中的代数，根任务为 0。
  final int generationIndex;

  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  bool get isRecurring => repeatType.isRecurring;

  /// 由「生成下次待办」产生的任务。
  bool get isGeneratedFromAnother => sourceTaskId != null;

  /// 重复规则描述，用于任务卡片展示。
  String get repeatLabel => repeatType.isRecurring
      ? (repeatRule?.describe(repeatType) ?? repeatType.label)
      : '不重复';

  TaskDefinition copyWith({
    String? title,
    String? Function()? description,
    String? categoryId,
    RepeatType? repeatType,
    RepeatRule? Function()? repeatRule,
    DateTime? initialReminderAt,
    String? timezone,
    DateTime? Function()? expiresAt,
    int? Function()? advanceReminderDays,
    String? Function()? sourceTaskId,
    String? Function()? sourceTaskInstanceId,
    String? Function()? taskChainId,
    int? generationIndex,
    bool? isActive,
    DateTime? updatedAt,
    DateTime? Function()? deletedAt,
  }) {
    return TaskDefinition(
      id: id,
      title: title ?? this.title,
      description: description != null ? description() : this.description,
      categoryId: categoryId ?? this.categoryId,
      repeatType: repeatType ?? this.repeatType,
      repeatRule: repeatRule != null ? repeatRule() : this.repeatRule,
      initialReminderAt: initialReminderAt ?? this.initialReminderAt,
      timezone: timezone ?? this.timezone,
      expiresAt: expiresAt != null ? expiresAt() : this.expiresAt,
      advanceReminderDays: advanceReminderDays != null
          ? advanceReminderDays()
          : this.advanceReminderDays,
      sourceTaskId: sourceTaskId != null ? sourceTaskId() : this.sourceTaskId,
      sourceTaskInstanceId: sourceTaskInstanceId != null
          ? sourceTaskInstanceId()
          : this.sourceTaskInstanceId,
      taskChainId: taskChainId != null ? taskChainId() : this.taskChainId,
      generationIndex: generationIndex ?? this.generationIndex,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt != null ? deletedAt() : this.deletedAt,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'title': title,
      'description': description,
      'category_id': categoryId,
      'repeat_type': repeatType.wire,
      'repeat_rule': repeatRule?.toJsonString(),
      'initial_reminder_at': DateTimeUtils.toUtcMs(initialReminderAt),
      'timezone': timezone,
      'expires_at': expiresAt == null
          ? null
          : DateTimeUtils.toUtcMs(expiresAt!),
      'advance_reminder_days': advanceReminderDays,
      'source_task_id': sourceTaskId,
      'source_task_instance_id': sourceTaskInstanceId,
      'task_chain_id': taskChainId,
      'generation_index': generationIndex,
      'is_active': isActive ? 1 : 0,
      'created_at': DateTimeUtils.toUtcMs(createdAt),
      'updated_at': DateTimeUtils.toUtcMs(updatedAt),
      'deleted_at': deletedAt == null
          ? null
          : DateTimeUtils.toUtcMs(deletedAt!),
    };
  }

  factory TaskDefinition.fromMap(Map<String, Object?> map) {
    final repeatType = RepeatType.fromWire(map['repeat_type'] as String?);
    final deletedAtMs = map['deleted_at'] as int?;
    final expiresAtMs = map['expires_at'] as int?;
    return TaskDefinition(
      id: map['id'] as String,
      title: map['title'] as String,
      description: map['description'] as String?,
      categoryId: (map['category_id'] as String?) ?? TaskCategory.otherId,
      repeatType: repeatType,
      repeatRule: RepeatRule.tryParse(
        map['repeat_rule'] as String?,
        repeatType,
      ),
      initialReminderAt: DateTimeUtils.fromUtcMs(
        map['initial_reminder_at'] as int,
      ),
      timezone: (map['timezone'] as String?) ?? 'UTC',
      expiresAt: expiresAtMs == null
          ? null
          : DateTimeUtils.fromUtcMs(expiresAtMs),
      advanceReminderDays: map['advance_reminder_days'] as int?,
      sourceTaskId: map['source_task_id'] as String?,
      sourceTaskInstanceId: map['source_task_instance_id'] as String?,
      taskChainId: map['task_chain_id'] as String?,
      generationIndex: (map['generation_index'] as int?) ?? 0,
      isActive: (map['is_active'] as int? ?? 0) == 1,
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
      deletedAt: deletedAtMs == null
          ? null
          : DateTimeUtils.fromUtcMs(deletedAtMs),
    );
  }
}
