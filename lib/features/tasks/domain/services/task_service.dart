import '../../../../core/database/app_database.dart';
import '../../../../core/services/timezone_service.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/dao/task_action_log_dao.dart';
import '../../data/dao/task_dao.dart';
import '../../data/dao/task_instance_dao.dart';
import '../../data/models/repeat_type.dart';
import '../../data/models/snooze_option.dart';
import '../../data/models/task_definition.dart';
import 'notification_reconcile_service.dart';
import 'recurrence_service.dart';
import 'reminder_scheduler.dart';
import 'task_category_service.dart';
import 'task_definition_service.dart';
import 'task_execution_service.dart';
import 'task_notification_coordinator.dart';
import 'task_occurrence_service.dart';

/// 任务业务门面（V3.3.2 拆分为按职责的内部服务）。
///
/// 对外仍然是**唯一**的任务业务入口：页面、AI 操作执行器、资产续费提醒、
/// 备份恢复都只依赖本类，避免各自拼装子服务导致事务边界失控。
///
/// | 关注点 | 内部服务 |
/// | --- | --- |
/// | 任务定义增删改、停止重复 | [TaskDefinitionService] |
/// | 单次记录完成/延迟/改期/取消 | [TaskExecutionService] |
/// | 周期记录滚动补齐 | [TaskOccurrenceService] |
/// | 通知注册与取消 | [TaskNotificationCoordinator] |
/// | 启动恢复与通知对账 | [NotificationReconcileService] |
///
/// 业务约定（重构前后保持一致）：
/// - 写操作通过事务保证「执行记录 + 操作日志」一致；
/// - 通知调度在事务之外执行，失败时记录状态但不阻断业务；
/// - 延迟只改变执行记录的提醒时间，不改变任务定义的周期规则。
class TaskService {
  TaskService({
    required AppDatabase database,
    required TaskDao taskDao,
    required TaskInstanceDao instanceDao,
    required TaskActionLogDao logDao,
    required RecurrenceService recurrenceService,
    required ReminderScheduler reminderScheduler,
    required NotificationReconcileService reconcileService,
    required TimezoneService timezoneService,
    required TaskCategoryService categoryService,
  }) : _reconcileService = reconcileService {
    final notifications = TaskNotificationCoordinator(
      scheduler: reminderScheduler,
    );
    final occurrence = TaskOccurrenceService(
      taskDao: taskDao,
      instanceDao: instanceDao,
      recurrenceService: recurrenceService,
      categoryService: categoryService,
      notifications: notifications,
    );
    _occurrence = occurrence;
    _definitions = TaskDefinitionService(
      database: database,
      taskDao: taskDao,
      instanceDao: instanceDao,
      logDao: logDao,
      timezoneService: timezoneService,
      categoryService: categoryService,
      occurrenceService: occurrence,
      notifications: notifications,
    );
    _executions = TaskExecutionService(
      database: database,
      instanceDao: instanceDao,
      logDao: logDao,
      occurrenceService: occurrence,
      notifications: notifications,
    );
  }

  final NotificationReconcileService _reconcileService;
  late final TaskOccurrenceService _occurrence;
  late final TaskDefinitionService _definitions;
  late final TaskExecutionService _executions;

  // ---------------------------------------------------------------- 任务定义

  /// 创建任务，并生成第一条执行记录与通知。
  Future<TaskDefinition> createTask({
    required String title,
    String? description,
    required DateTime reminderAt,
    required RepeatType repeatType,
    RepeatRule? repeatRule,
    String categoryId = 'other',
    DateTime? expiresAt,
    int? advanceReminderDays,
  }) => _definitions.createTask(
    title: title,
    description: description,
    reminderAt: reminderAt,
    repeatType: repeatType,
    repeatRule: repeatRule,
    categoryId: categoryId,
    expiresAt: expiresAt,
    advanceReminderDays: advanceReminderDays,
  );

  /// 修改任务定义（必要时重排未完成记录）。
  Future<void> updateTask({
    required String taskId,
    required String title,
    String? description,
    required DateTime reminderAt,
    required RepeatType repeatType,
    RepeatRule? repeatRule,
    String? categoryId,
    DateTime? expiresAt,
    int? advanceReminderDays,
  }) => _definitions.updateTask(
    taskId: taskId,
    title: title,
    description: description,
    reminderAt: reminderAt,
    repeatType: repeatType,
    repeatRule: repeatRule,
    categoryId: categoryId,
    expiresAt: expiresAt,
    advanceReminderDays: advanceReminderDays,
  );

  /// 删除任务定义（软删除，历史执行记录保留）。
  Future<void> deleteTask(String taskId, {DateTime? now}) =>
      _definitions.deleteTask(taskId, now: now);

  /// 停止周期任务的后续重复。
  Future<void> stopRepeat(String taskId, {DateTime? now}) =>
      _definitions.stopRepeat(taskId, now: now);

  // ---------------------------------------------------------------- 执行记录

  /// 标记某次执行记录为已完成（幂等）。
  Future<void> completeInstance(String instanceId, {DateTime? now}) =>
      _executions.completeInstance(instanceId, now: now);

  /// 延迟提醒（只改这一次记录的提醒时间）。
  Future<void> snoozeInstance(
    String instanceId,
    SnoozeOption option, {
    DateTime? now,
  }) => _executions.snoozeInstance(instanceId, option, now: now);

  /// 修改某次执行记录的提醒时间。
  Future<void> rescheduleInstance(
    String instanceId, {
    required DateTime reminderAt,
    DateTime? now,
  }) => _executions.rescheduleInstance(
    instanceId,
    reminderAt: reminderAt,
    now: now,
  );

  /// 取消某次执行记录。
  Future<void> cancelInstance(String instanceId, {DateTime? now}) =>
      _executions.cancelInstance(instanceId, now: now);

  // ---------------------------------------------------------------- 周期滚动

  /// 为活跃任务补齐未来执行记录（[taskId] 为空时处理全部活跃任务）。
  Future<int> rollForward({String? taskId, DateTime? now}) =>
      _occurrence.rollForward(taskId: taskId, now: now);

  // ---------------------------------------------------------------- 启动恢复

  /// 启动 / 恢复前台 / 手动刷新时的完整修复流程：
  /// 先补齐周期执行记录，再对账系统通知（缺失补注册、残留清理、逾期标记）。
  Future<NotificationReconcileResult> recoverOnStartup() async {
    try {
      final created = await rollForward();
      if (created > 0) {
        LoggerUtils.i('启动补齐执行记录 $created 条');
      }
      return await _reconcileService.reconcile();
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('启动恢复流程失败', error: error, stackTrace: stackTrace);
      return NotificationReconcileResult(checkedAt: DateTime.now(), failed: 1);
    }
  }
}
