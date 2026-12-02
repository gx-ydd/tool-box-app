import '../../../../core/utils/date_time_utils.dart';
import 'reminder_unit.dart';

/// 任务分类。
///
/// 分类是任务录入的「模板」：决定图标、颜色与默认提醒策略。
/// 内置分类由数据库初始化写入，`id` 为稳定的业务标识（如 `ssl_certificate`），
/// 禁止用中文名称做关联字段，避免改名破坏历史数据。
class TaskCategory {
  const TaskCategory({
    required this.id,
    required this.name,
    required this.defaultReminderUnit,
    required this.defaultReminderHour,
    required this.defaultReminderMinute,
    required this.sortOrder,
    required this.isSystem,
    required this.isEnabled,
    required this.createdAt,
    required this.updatedAt,
    this.description,
    this.icon = 'other',
    this.color = 0xFF5F6368,
    this.defaultReminderValue,
    this.advanceReminderDays,
  });

  /// 兜底分类 ID，历史任务迁移时统一归入该分类。
  static const String otherId = 'other';

  final String id;
  final String name;
  final String? description;

  /// 图标标识，由 `CategoryIcons` 映射到具体 [IconData]。
  final String icon;

  /// ARGB 颜色值。
  final int color;

  /// 默认提醒数量，配合 [defaultReminderUnit] 使用。
  final int? defaultReminderValue;
  final ReminderUnit defaultReminderUnit;

  /// 默认提醒时分（本地时间）。
  final int defaultReminderHour;
  final int defaultReminderMinute;

  /// 建议的提前提醒天数，仅用于续费/证书类任务的录入建议。
  final int? advanceReminderDays;

  final int sortOrder;

  /// 内置分类：不允许删除，可停用与修改策略。
  final bool isSystem;
  final bool isEnabled;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isOther => id == otherId;

  /// 是否配置了默认提醒策略。
  bool get hasDefaultStrategy =>
      defaultReminderUnit.isActive && (defaultReminderValue ?? 0) > 0;

  /// 策略描述，例如「3 个月后 · 09:00」或「手动选择提醒时间」。
  String get strategyLabel {
    if (!hasDefaultStrategy) return '手动选择提醒时间';
    final strategy = defaultReminderUnit.describe(defaultReminderValue!);
    return '$strategy · $reminderTimeLabel';
  }

  /// 默认提醒时分，例如 `09:00`。
  String get reminderTimeLabel {
    final hour = defaultReminderHour.toString().padLeft(2, '0');
    final minute = defaultReminderMinute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  TaskCategory copyWith({
    String? name,
    String? Function()? description,
    String? icon,
    int? color,
    int? Function()? defaultReminderValue,
    ReminderUnit? defaultReminderUnit,
    int? defaultReminderHour,
    int? defaultReminderMinute,
    int? Function()? advanceReminderDays,
    int? sortOrder,
    bool? isEnabled,
    DateTime? updatedAt,
  }) {
    return TaskCategory(
      id: id,
      name: name ?? this.name,
      description: description != null ? description() : this.description,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      defaultReminderValue: defaultReminderValue != null
          ? defaultReminderValue()
          : this.defaultReminderValue,
      defaultReminderUnit: defaultReminderUnit ?? this.defaultReminderUnit,
      defaultReminderHour: defaultReminderHour ?? this.defaultReminderHour,
      defaultReminderMinute:
          defaultReminderMinute ?? this.defaultReminderMinute,
      advanceReminderDays: advanceReminderDays != null
          ? advanceReminderDays()
          : this.advanceReminderDays,
      sortOrder: sortOrder ?? this.sortOrder,
      isSystem: isSystem,
      isEnabled: isEnabled ?? this.isEnabled,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'description': description,
      'icon': icon,
      'color': color,
      'default_reminder_value': defaultReminderValue,
      'default_reminder_unit': defaultReminderUnit.wire,
      'default_reminder_hour': defaultReminderHour,
      'default_reminder_minute': defaultReminderMinute,
      'advance_reminder_days': advanceReminderDays,
      'sort_order': sortOrder,
      'is_system': isSystem ? 1 : 0,
      'is_enabled': isEnabled ? 1 : 0,
      'created_at': DateTimeUtils.toUtcMs(createdAt),
      'updated_at': DateTimeUtils.toUtcMs(updatedAt),
    };
  }

  factory TaskCategory.fromMap(Map<String, Object?> map) {
    return TaskCategory(
      id: map['id'] as String,
      name: map['name'] as String,
      description: map['description'] as String?,
      icon: (map['icon'] as String?) ?? 'other',
      color: (map['color'] as int?) ?? 0xFF5F6368,
      defaultReminderValue: map['default_reminder_value'] as int?,
      defaultReminderUnit: ReminderUnit.fromWire(
        map['default_reminder_unit'] as String?,
      ),
      defaultReminderHour: (map['default_reminder_hour'] as int?) ?? 9,
      defaultReminderMinute: (map['default_reminder_minute'] as int?) ?? 0,
      advanceReminderDays: map['advance_reminder_days'] as int?,
      sortOrder: (map['sort_order'] as int?) ?? 0,
      isSystem: (map['is_system'] as int? ?? 0) == 1,
      isEnabled: (map['is_enabled'] as int? ?? 1) == 1,
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
    );
  }
}
