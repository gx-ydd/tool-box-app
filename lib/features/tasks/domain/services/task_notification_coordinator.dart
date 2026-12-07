import '../../../../core/utils/logger_utils.dart';
import '../../data/models/task_instance.dart';
import 'reminder_scheduler.dart';

/// 任务业务与系统通知之间的唯一协调点。
///
/// 约定（见 `docs/modules/NOTIFICATIONS.md`）：
/// - 数据库是事实来源，通知只是投影：**事务提交成功后**才调用这里；
/// - 通知注册/取消失败不抛给业务层，由 [ReminderScheduler] 写入
///   `notification_status=failed` 交给对账重试，绝不影响任务本身的状态；
/// - 「复用通知 ID」时必须是先取消旧闹钟、再按新时间注册，
///   否则系统里会残留指向同一 ID 的旧触发时间；
/// - 所有子服务都通过本类操作通知，禁止各自直接调用 `ReminderScheduler`。
class TaskNotificationCoordinator {
  TaskNotificationCoordinator({required ReminderScheduler scheduler})
    : _scheduler = scheduler;

  final ReminderScheduler _scheduler;

  /// 为一条执行记录注册提醒。
  Future<void> schedule(TaskInstance instance, {DateTime? now}) async {
    await _guard(
      actionName: '注册提醒',
      instanceId: instance.id,
      action: () => _scheduler.scheduleFor(instance, now: now),
    );
  }

  /// 取消一条执行记录的提醒。
  Future<void> cancel(TaskInstance instance, {DateTime? now}) async {
    await _guard(
      actionName: '取消提醒',
      instanceId: instance.id,
      action: () => _scheduler.cancelFor(instance, now: now),
    );
  }

  /// 批量取消（删除任务、停止重复、重排残留记录）。
  Future<void> cancelAll(Iterable<TaskInstance> instances) async {
    for (final instance in instances) {
      await cancel(instance);
    }
  }

  /// 同一条执行记录改期：先用旧通知 ID 取消，再按新时间注册。
  Future<void> reschedule(
    TaskInstance previous,
    TaskInstance updated, {
    DateTime? now,
  }) async {
    await cancel(previous, now: now);
    await schedule(updated, now: now);
  }

  Future<void> _guard({
    required Future<Object?> Function() action,
    required String actionName,
    required String instanceId,
  }) async {
    try {
      await action();
    } on Object catch (error) {
      // 调度器内部已把可预期的 AppException 写入 notification_status；
      // 这里只兜住意外异常，避免通知层的 bug 让已提交的任务写入被误判为失败。
      LoggerUtils.w('$actionName 出现意外异常 instance=$instanceId: $error');
    }
  }
}
