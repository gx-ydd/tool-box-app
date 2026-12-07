import '../../../../core/database/app_database.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../data/dao/task_action_log_dao.dart';
import '../../data/dao/task_instance_dao.dart';
import '../../data/models/snooze_option.dart';
import '../../data/models/task_action_log.dart';
import '../../data/models/task_instance.dart';
import 'task_notification_coordinator.dart';
import 'task_occurrence_service.dart';

/// 单次执行记录（`task_instances` 表）的状态流转。
///
/// 必须区分「任务定义」与「执行实例」：
/// 完成一次周期任务只结束**这一次**记录，任务定义继续保持活跃，
/// 由 [TaskOccurrenceService] 按原周期规则生成后续记录。
///
/// 事务约定：状态更新与操作日志在同一事务内提交；通知在提交后处理。
class TaskExecutionService {
  TaskExecutionService({
    required AppDatabase database,
    required TaskInstanceDao instanceDao,
    required TaskActionLogDao logDao,
    required TaskOccurrenceService occurrenceService,
    required TaskNotificationCoordinator notifications,
  }) : _database = database,
       _instanceDao = instanceDao,
       _logDao = logDao,
       _occurrenceService = occurrenceService,
       _notifications = notifications;

  final AppDatabase _database;
  final TaskInstanceDao _instanceDao;
  final TaskActionLogDao _logDao;
  final TaskOccurrenceService _occurrenceService;
  final TaskNotificationCoordinator _notifications;

  /// 标记某次执行记录为已完成。
  ///
  /// 幂等：重复操作直接返回，不会产生重复日志或通知。
  Future<void> completeInstance(String instanceId, {DateTime? now}) async {
    final instance = await _requireInstance(instanceId);
    if (instance.isCompleted) return;
    if (instance.status == TaskStatus.cancelled) {
      throw const AppException(AppErrorType.validation, '该任务已取消，无需再次处理');
    }

    final current = now ?? DateTime.now();
    final updated = instance.copyWith(
      status: TaskStatus.completed,
      completedAt: () => current,
      updatedAt: current,
    );

    await _writeWithLog(
      updated,
      actionType: TaskActionType.completed,
      oldValue: instance.status.wire,
      newValue: TaskStatus.completed.wire,
      now: current,
    );

    await _notifications.cancel(instance);
    // 周期任务继续按原规则产生后续记录。
    await _occurrenceService.rollForward(taskId: instance.taskId, now: current);
  }

  /// 延迟提醒。
  ///
  /// 只修改当前执行记录的 [TaskInstance.reminderAt]，
  /// 不影响任务定义的周期规则与后续执行记录的计划时间。
  Future<void> snoozeInstance(
    String instanceId,
    SnoozeOption option, {
    DateTime? now,
  }) async {
    final instance = await _requireInstance(instanceId);
    if (!instance.isOpen) {
      throw const AppException(AppErrorType.validation, '该任务已结束，无法延迟');
    }

    final current = now ?? DateTime.now();
    final newReminder = option.resolve(current).toUtc();

    final updated = instance.copyWith(
      reminderAt: newReminder,
      status: TaskStatus.snoozed,
      snoozeCount: instance.snoozeCount + 1,
      notificationStatus: NotificationStatus.cancelled,
      updatedAt: current,
    );

    await _writeWithLog(
      updated,
      actionType: TaskActionType.snoozed,
      oldValue: DateTimeUtils.formatDateTime(instance.reminderAt),
      newValue: DateTimeUtils.formatDateTime(newReminder),
      now: current,
    );

    await _notifications.reschedule(instance, updated, now: current);
  }

  /// 修改某次执行记录的提醒时间（供编辑与 AI 操作复用）。
  Future<void> rescheduleInstance(
    String instanceId, {
    required DateTime reminderAt,
    DateTime? now,
  }) async {
    final instance = await _requireInstance(instanceId);
    if (!instance.isOpen) {
      throw const AppException(AppErrorType.validation, '该任务已结束，无法修改提醒时间');
    }
    final current = now ?? DateTime.now();
    if (!reminderAt.isAfter(current)) {
      throw const AppException(AppErrorType.validation, '提醒时间必须晚于当前时间');
    }

    final updated = instance.copyWith(
      reminderAt: reminderAt.toUtc(),
      status: TaskStatus.snoozed,
      notificationStatus: NotificationStatus.cancelled,
      updatedAt: current,
    );

    await _writeWithLog(
      updated,
      actionType: TaskActionType.updated,
      oldValue: DateTimeUtils.formatDateTime(instance.reminderAt),
      newValue: DateTimeUtils.formatDateTime(reminderAt),
      now: current,
    );

    await _notifications.reschedule(instance, updated, now: current);
  }

  /// 取消某次执行记录（不再提醒，也不计入完成）。
  Future<void> cancelInstance(String instanceId, {DateTime? now}) async {
    final instance = await _requireInstance(instanceId);
    if (instance.status == TaskStatus.cancelled) return;

    final current = now ?? DateTime.now();
    final updated = instance.copyWith(
      status: TaskStatus.cancelled,
      notificationStatus: NotificationStatus.cancelled,
      updatedAt: current,
    );

    await _writeWithLog(
      updated,
      actionType: TaskActionType.cancelled,
      oldValue: instance.status.wire,
      newValue: TaskStatus.cancelled.wire,
      now: current,
    );

    await _notifications.cancel(instance);
  }

  /// 更新执行记录并写一条操作日志（同一事务）。
  Future<void> _writeWithLog(
    TaskInstance updated, {
    required TaskActionType actionType,
    required String oldValue,
    required String newValue,
    required DateTime now,
  }) async {
    await _database.db.transaction((txn) async {
      await _instanceDao.updateIn(txn, updated);
      await _logDao.insert(
        TaskActionLog(
          id: IdUtils.next(),
          taskInstanceId: updated.id,
          actionType: actionType,
          oldValue: oldValue,
          newValue: newValue,
          createdAt: now,
        ),
        executor: txn,
      );
    });
  }

  Future<TaskInstance> _requireInstance(String instanceId) async {
    final instance = await _instanceDao.findById(instanceId);
    if (instance == null) {
      throw const AppException(AppErrorType.validation, '任务记录不存在');
    }
    return instance;
  }
}
