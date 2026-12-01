import '../../../../core/utils/date_time_utils.dart';
import 'repeat_type.dart';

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
    this.repeatRule,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String? description;
  final RepeatType repeatType;
  final RepeatRule? repeatRule;

  /// 首次提醒时间（UTC）。
  final DateTime initialReminderAt;

  /// 任务创建时的设备时区标识，用于周期计算。
  final String timezone;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  bool get isRecurring => repeatType.isRecurring;

  /// 重复规则描述，用于任务卡片展示。
  String get repeatLabel => repeatType.isRecurring
      ? (repeatRule?.describe(repeatType) ?? repeatType.label)
      : '不重复';

  TaskDefinition copyWith({
    String? title,
    String? Function()? description,
    RepeatType? repeatType,
    RepeatRule? Function()? repeatRule,
    DateTime? initialReminderAt,
    String? timezone,
    bool? isActive,
    DateTime? updatedAt,
    DateTime? Function()? deletedAt,
  }) {
    return TaskDefinition(
      id: id,
      title: title ?? this.title,
      description: description != null ? description() : this.description,
      repeatType: repeatType ?? this.repeatType,
      repeatRule: repeatRule != null ? repeatRule() : this.repeatRule,
      initialReminderAt: initialReminderAt ?? this.initialReminderAt,
      timezone: timezone ?? this.timezone,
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
      'repeat_type': repeatType.wire,
      'repeat_rule': repeatRule?.toJsonString(),
      'initial_reminder_at': DateTimeUtils.toUtcMs(initialReminderAt),
      'timezone': timezone,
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
    return TaskDefinition(
      id: map['id'] as String,
      title: map['title'] as String,
      description: map['description'] as String?,
      repeatType: repeatType,
      repeatRule: RepeatRule.tryParse(
        map['repeat_rule'] as String?,
        repeatType,
      ),
      initialReminderAt: DateTimeUtils.fromUtcMs(
        map['initial_reminder_at'] as int,
      ),
      timezone: (map['timezone'] as String?) ?? 'UTC',
      isActive: (map['is_active'] as int? ?? 0) == 1,
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
      deletedAt: deletedAtMs == null
          ? null
          : DateTimeUtils.fromUtcMs(deletedAtMs),
    );
  }
}
