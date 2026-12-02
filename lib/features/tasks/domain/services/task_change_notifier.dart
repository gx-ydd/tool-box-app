import 'dart:async';

/// 任务变更类型，用于跨页面同步。
enum TaskChangeType {
  taskCreated('taskCreated'),
  taskUpdated('taskUpdated'),
  taskDeleted('taskDeleted'),
  taskCompleted('taskCompleted'),
  taskSnoozed('taskSnoozed'),
  nextTaskCreated('nextTaskCreated'),
  categoryUpdated('categoryUpdated'),
  batchChanged('batchChanged');

  const TaskChangeType(this.wire);

  final String wire;
}

/// 一次任务变更事件。
class TaskChangeEvent {
  const TaskChangeEvent({
    required this.type,
    required this.at,
    this.instanceIds = const <String>{},
  });

  final TaskChangeType type;
  final DateTime at;

  /// 受影响的执行记录 ID，便于页面做局部更新。
  final Set<String> instanceIds;
}

/// 全局任务变更通知器。
///
/// SQLite 是唯一事实来源，页面通过监听本通知器重新查询数据库，
/// 避免各页面维护独立的任务数据副本。后台通知回调由 App 恢复时的
/// 数据检查兜底（见 `NotificationCoordinator`）。
class TaskChangeNotifier {
  final StreamController<TaskChangeEvent> _controller =
      StreamController<TaskChangeEvent>.broadcast();

  Stream<TaskChangeEvent> get changes => _controller.stream;

  bool _disposed = false;

  void notify(
    TaskChangeType type, {
    Set<String> instanceIds = const <String>{},
  }) {
    if (_disposed) return;
    _controller.add(
      TaskChangeEvent(type: type, at: DateTime.now(), instanceIds: instanceIds),
    );
  }

  void dispose() {
    _disposed = true;
    _controller.close();
  }
}
