import '../../../../core/utils/date_time_utils.dart';

/// 任务操作类型。
enum TaskActionType {
  created('created', '创建任务'),
  updated('updated', '修改任务'),
  completed('completed', '标记完成'),
  snoozed('snoozed', '延迟提醒'),
  cancelled('cancelled', '取消任务'),
  repeatStopped('repeat_stopped', '停止重复'),
  deleted('deleted', '删除任务'),
  nextTaskCreated('next_task_created', '生成下次待办'),
  completedWithNext('completed_with_next', '完成并生成下次待办'),
  notificationFailed('notification_failed', '通知调度失败'),
  notificationRestored('notification_restored', '通知已恢复');

  const TaskActionType(this.wire, this.label);

  final String wire;
  final String label;

  static TaskActionType fromWire(String? value) {
    return TaskActionType.values.firstWhere(
      (type) => type.wire == value,
      orElse: () => TaskActionType.updated,
    );
  }
}

/// 任务操作日志，用于任务详情页展示历史轨迹。
class TaskActionLog {
  const TaskActionLog({
    required this.id,
    required this.taskInstanceId,
    required this.actionType,
    required this.createdAt,
    this.oldValue,
    this.newValue,
  });

  final String id;
  final String taskInstanceId;
  final TaskActionType actionType;
  final String? oldValue;
  final String? newValue;
  final DateTime createdAt;

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'task_instance_id': taskInstanceId,
      'action_type': actionType.wire,
      'old_value': oldValue,
      'new_value': newValue,
      'created_at': DateTimeUtils.toUtcMs(createdAt),
    };
  }

  factory TaskActionLog.fromMap(Map<String, Object?> map) {
    return TaskActionLog(
      id: map['id'] as String,
      taskInstanceId: map['task_instance_id'] as String,
      actionType: TaskActionType.fromWire(map['action_type'] as String?),
      oldValue: map['old_value'] as String?,
      newValue: map['new_value'] as String?,
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
    );
  }
}
