import '../../../../core/database/app_database.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/services/timezone_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../data/dao/task_action_log_dao.dart';
import '../../data/dao/task_dao.dart';
import '../../data/dao/task_instance_dao.dart';
import '../../data/models/repeat_type.dart';
import '../../data/models/task_action_log.dart';
import '../../data/models/task_category.dart';
import '../../data/models/task_definition.dart';
import '../../data/models/task_instance.dart';
import 'task_category_service.dart';
import 'task_notification_coordinator.dart';
import 'task_occurrence_service.dart';
import 'task_rules.dart';

/// 任务定义（`tasks` 表）的写操作。
///
/// 这里是「任务模板」层：新建、修改、软删除、停止重复。
/// 单次执行记录的状态流转属于 `TaskExecutionService`，
/// 本类不处理完成/延迟/取消某一次记录。
///
/// 事务约定：定义与执行记录的快照同步必须在同一事务内完成，
/// 事务提交后才动系统通知（见 `TaskNotificationCoordinator`）。
class TaskDefinitionService {
  TaskDefinitionService({
    required AppDatabase database,
    required TaskDao taskDao,
    required TaskInstanceDao instanceDao,
    required TaskActionLogDao logDao,
    required TimezoneService timezoneService,
    required TaskCategoryService categoryService,
    required TaskOccurrenceService occurrenceService,
    required TaskNotificationCoordinator notifications,
  }) : _database = database,
       _taskDao = taskDao,
       _instanceDao = instanceDao,
       _logDao = logDao,
       _timezoneService = timezoneService,
       _categoryService = categoryService,
       _occurrenceService = occurrenceService,
       _notifications = notifications;

  final AppDatabase _database;
  final TaskDao _taskDao;
  final TaskInstanceDao _instanceDao;
  final TaskActionLogDao _logDao;
  final TimezoneService _timezoneService;
  final TaskCategoryService _categoryService;
  final TaskOccurrenceService _occurrenceService;
  final TaskNotificationCoordinator _notifications;

  /// 创建任务，并生成第一条执行记录与通知。
  Future<TaskDefinition> createTask({
    required String title,
    String? description,
    required DateTime reminderAt,
    required RepeatType repeatType,
    RepeatRule? repeatRule,
    String categoryId = TaskCategory.otherId,
    DateTime? expiresAt,
    int? advanceReminderDays,
  }) async {
    final normalizedTitle = TaskRules.normalizeTitle(title);
    TaskRules.requireFutureReminder(reminderAt);
    TaskRules.validateRepeatRule(repeatType, repeatRule);
    TaskRules.validateExpiry(expiresAt, advanceReminderDays);

    final category = await _categoryService.requireEnabled(categoryId);
    final now = DateTime.now();
    final taskId = IdUtils.next();
    final definition = TaskDefinition(
      id: taskId,
      title: normalizedTitle,
      description: TaskRules.normalizeDescription(description),
      categoryId: category.id,
      repeatType: repeatType,
      repeatRule: repeatType.isRecurring ? repeatRule : null,
      initialReminderAt: reminderAt.toUtc(),
      timezone: _timezoneService.name,
      expiresAt: expiresAt?.toUtc(),
      advanceReminderDays: advanceReminderDays,
      taskChainId: taskId,
      generationIndex: 0,
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );

    final instance = _occurrenceService.buildInstance(
      definition,
      definition.initialReminderAt,
      now,
      categoryName: category.name,
    );

    await _database.db.transaction((txn) async {
      await _taskDao.insertIn(txn, definition);
      await _instanceDao.insertIn(txn, instance);
      await _logDao.insert(
        TaskActionLog(
          id: IdUtils.next(),
          taskInstanceId: instance.id,
          actionType: TaskActionType.created,
          newValue: '${category.name}｜${definition.repeatLabel}',
          createdAt: now,
        ),
        executor: txn,
      );
    });

    await _notifications.schedule(instance);
    await _occurrenceService.rollForward(taskId: definition.id);
    return definition;
  }

  /// 修改任务定义。
  ///
  /// - 若提醒时间或周期规则发生变化：未完成记录统一按新计划重排；
  /// - 标题/描述/分类：同步更新未完成记录的快照，历史记录保持原样。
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
  }) async {
    final definition = await _requireDefinition(taskId);
    final normalizedTitle = TaskRules.normalizeTitle(title);
    TaskRules.validateRepeatRule(repeatType, repeatRule);
    TaskRules.validateExpiry(expiresAt, advanceReminderDays);

    final targetCategoryId = categoryId ?? definition.categoryId;
    // 分类未变更时允许继续编辑已停用分类下的历史任务；变更分类时要求目标分类启用。
    final category = targetCategoryId == definition.categoryId
        ? (await _categoryService.find(targetCategoryId)) ??
              await _categoryService.requireEnabled(targetCategoryId)
        : await _categoryService.requireEnabled(targetCategoryId);

    final now = DateTime.now();
    final scheduleChanged =
        DateTimeUtils.toUtcMs(definition.initialReminderAt) !=
            DateTimeUtils.toUtcMs(reminderAt) ||
        definition.repeatType != repeatType ||
        definition.repeatRule?.toJsonString() !=
            (repeatType.isRecurring ? repeatRule?.toJsonString() : null);

    if (scheduleChanged) {
      TaskRules.requireFutureReminder(reminderAt);
    }

    final updatedDefinition = definition.copyWith(
      title: normalizedTitle,
      description: () => TaskRules.normalizeDescription(description),
      categoryId: category.id,
      repeatType: repeatType,
      repeatRule: () => repeatType.isRecurring ? repeatRule : null,
      initialReminderAt: reminderAt.toUtc(),
      expiresAt: () => expiresAt?.toUtc(),
      advanceReminderDays: () => advanceReminderDays,
      updatedAt: now,
    );

    final instances = await _instanceDao.findByTask(taskId);

    if (scheduleChanged) {
      await _rescheduleOpenInstances(
        definition: updatedDefinition,
        instances: instances,
        reminderAt: reminderAt,
        description: description,
        category: category,
        now: now,
      );
      return;
    }

    await _syncSnapshots(
      definition: definition,
      updatedDefinition: updatedDefinition,
      instances: instances,
      title: normalizedTitle,
      description: description,
      category: category,
      now: now,
    );
  }

  /// 提醒时间 / 周期变化：未完成记录统一按新计划重排。
  ///
  /// 之前只清理「计划时间在未来」的记录，逾期记录（时间已过但未处理）会
  /// 被原样留下，导致用户在待处理页改完时间后仍然看到旧时间。现在的规则：
  /// - 保留一条未完成记录作为载体（优先用户延迟过的、其次最新的一条），
  ///   把它的计划时间与提醒时间改成新的提醒时间，保留其操作日志；
  /// - 其余未完成记录属于旧计划的残留，删除并取消通知；
  /// - 已完成 / 已取消的历史记录保持不动。
  Future<void> _rescheduleOpenInstances({
    required TaskDefinition definition,
    required List<TaskInstance> instances,
    required DateTime reminderAt,
    required String? description,
    required TaskCategory category,
    required DateTime now,
  }) async {
    final openSorted = instances.where((item) => item.isOpen).toList()
      ..sort((a, b) {
        final aSnoozed = a.status == TaskStatus.snoozed ? 1 : 0;
        final bSnoozed = b.status == TaskStatus.snoozed ? 1 : 0;
        if (aSnoozed != bSnoozed) return bSnoozed.compareTo(aSnoozed);
        return b.scheduledAt.compareTo(a.scheduledAt);
      });
    final carrier = openSorted.firstOrNull;
    final staleOpen = openSorted.skip(1).toList(growable: false);

    final rescheduled = carrier?.copyWith(
      titleSnapshot: definition.title,
      descriptionSnapshot: () => TaskRules.normalizeDescription(description),
      categoryId: category.id,
      categoryNameSnapshot: () => category.name,
      scheduledAt: reminderAt.toUtc(),
      reminderAt: reminderAt.toUtc(),
      status: TaskStatus.pending,
      notificationStatus: NotificationStatus.cancelled,
      expiresAt: () => _occurrenceService.normalizeInstanceExpiry(definition),
      updatedAt: now,
    );

    await _database.db.transaction((txn) async {
      await _taskDao.updateIn(txn, definition);
      for (final instance in staleOpen) {
        await txn.delete(
          'task_instances',
          where: 'id = ?',
          whereArgs: <Object?>[instance.id],
        );
      }
      if (rescheduled != null) {
        // 表上有 (task_id, scheduled_at) 唯一索引：
        // 若新时间恰好与另一条记录重合（毫秒级重复），先清掉重复行，
        // 避免更新时抛 UNIQUE constraint failed。
        await txn.delete(
          'task_instances',
          where: 'task_id = ? AND scheduled_at = ? AND id <> ?',
          whereArgs: <Object?>[
            definition.id,
            DateTimeUtils.toUtcMs(rescheduled.scheduledAt),
            rescheduled.id,
          ],
        );
        await _instanceDao.updateIn(txn, rescheduled);
        await _logDao.insert(
          TaskActionLog(
            id: IdUtils.next(),
            taskInstanceId: rescheduled.id,
            actionType: TaskActionType.updated,
            oldValue: DateTimeUtils.formatDateTime(carrier!.reminderAt),
            newValue: DateTimeUtils.formatDateTime(reminderAt),
            createdAt: now,
          ),
          executor: txn,
        );
      }
    });

    await _notifications.cancelAll(staleOpen);
    if (rescheduled != null) {
      // 通知 ID 会被复用：先取消旧闹钟，再按新时间注册。
      await _notifications.reschedule(carrier!, rescheduled, now: now);
    }
    // 周期任务从新的提醒时间继续向后补齐窗口内的记录；
    // 没有未完成记录时保持原有「按规则滚动」的行为。
    await _occurrenceService.rollForward(taskId: definition.id);
  }

  /// 仅改标题/描述/分类：同步未完成记录快照，不重排时间。
  Future<void> _syncSnapshots({
    required TaskDefinition definition,
    required TaskDefinition updatedDefinition,
    required List<TaskInstance> instances,
    required String title,
    required String? description,
    required TaskCategory category,
    required DateTime now,
  }) async {
    final openInstances = instances
        .where((item) => item.isOpen)
        .toList(growable: false);
    await _database.db.transaction((txn) async {
      await _taskDao.updateIn(txn, updatedDefinition);
      for (final instance in openInstances) {
        final updated = instance.copyWith(
          titleSnapshot: title,
          descriptionSnapshot: () =>
              TaskRules.normalizeDescription(description),
          categoryId: category.id,
          categoryNameSnapshot: () => category.name,
          expiresAt: () =>
              _occurrenceService.normalizeInstanceExpiry(updatedDefinition),
          updatedAt: now,
        );
        await _instanceDao.updateIn(txn, updated);
      }
      if (openInstances.isNotEmpty) {
        await _logDao.insert(
          TaskActionLog(
            id: IdUtils.next(),
            taskInstanceId: openInstances.first.id,
            actionType: TaskActionType.updated,
            oldValue: definition.title,
            newValue: title,
            createdAt: now,
          ),
          executor: txn,
        );
      }
    });
  }

  /// 删除任务定义。
  ///
  /// 采用软删除：保留历史执行记录用于统计，同时取消所有未处理记录与残留通知。
  Future<void> deleteTask(String taskId, {DateTime? now}) async {
    final definition = await _requireDefinition(taskId);
    final current = now ?? DateTime.now();
    final instances = await _instanceDao.findByTask(taskId);
    final openInstances = instances
        .where((item) => item.isOpen)
        .toList(growable: false);

    await _database.db.transaction((txn) async {
      await _taskDao.updateIn(
        txn,
        definition.copyWith(
          isActive: false,
          deletedAt: () => current,
          updatedAt: current,
        ),
      );
      for (final instance in openInstances) {
        await _instanceDao.updateIn(
          txn,
          instance.copyWith(
            status: TaskStatus.cancelled,
            notificationStatus: NotificationStatus.cancelled,
            updatedAt: current,
          ),
        );
        await _logDao.insert(
          TaskActionLog(
            id: IdUtils.next(),
            taskInstanceId: instance.id,
            actionType: TaskActionType.deleted,
            oldValue: instance.status.wire,
            newValue: TaskStatus.cancelled.wire,
            createdAt: current,
          ),
          executor: txn,
        );
      }
    });

    await _notifications.cancelAll(openInstances);
  }

  /// 停止周期任务的后续重复。
  ///
  /// 保留最近一条待处理记录（用户仍可处理），取消其余未来的记录。
  Future<void> stopRepeat(String taskId, {DateTime? now}) async {
    final definition = await _requireDefinition(taskId);
    if (!definition.isRecurring) {
      throw const AppException(AppErrorType.validation, '该任务不是周期任务');
    }

    final current = now ?? DateTime.now();
    final instances = await _instanceDao.findByTask(taskId);
    final futureOpen =
        instances
            .where((item) => item.isOpen && item.scheduledAt.isAfter(current))
            .toList(growable: false)
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

    final keep = futureOpen.isNotEmpty ? futureOpen.first : null;
    final toCancel = keep == null
        ? const <TaskInstance>[]
        : futureOpen
              .where((item) => item.id != keep.id)
              .toList(growable: false);

    final logTarget = keep ?? (instances.isNotEmpty ? instances.first : null);

    await _database.db.transaction((txn) async {
      await _taskDao.updateIn(
        txn,
        definition.copyWith(isActive: false, updatedAt: current),
      );
      for (final instance in toCancel) {
        await _instanceDao.updateIn(
          txn,
          instance.copyWith(
            status: TaskStatus.cancelled,
            notificationStatus: NotificationStatus.cancelled,
            updatedAt: current,
          ),
        );
      }
      if (logTarget != null) {
        await _logDao.insert(
          TaskActionLog(
            id: IdUtils.next(),
            taskInstanceId: logTarget.id,
            actionType: TaskActionType.repeatStopped,
            oldValue: definition.repeatLabel,
            newValue: '停止重复',
            createdAt: current,
          ),
          executor: txn,
        );
      }
    });

    await _notifications.cancelAll(toCancel);
  }

  Future<TaskDefinition> _requireDefinition(String taskId) async {
    final definition = await _taskDao.findById(taskId);
    if (definition == null) {
      throw const AppException(AppErrorType.validation, '任务不存在或已被删除');
    }
    return definition;
  }
}
