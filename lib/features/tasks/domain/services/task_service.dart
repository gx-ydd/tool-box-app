import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/services/timezone_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/dao/task_action_log_dao.dart';
import '../../data/dao/task_dao.dart';
import '../../data/dao/task_instance_dao.dart';
import '../../data/models/repeat_type.dart';
import '../../data/models/snooze_option.dart';
import '../../data/models/task_action_log.dart';
import '../../data/models/task_category.dart';
import '../../data/models/task_definition.dart';
import '../../data/models/task_instance.dart';
import 'recurrence_service.dart';
import 'notification_reconcile_service.dart';
import 'reminder_scheduler.dart';
import 'task_category_service.dart';

/// 任务业务服务：负责任务的创建、修改、完成、延迟、删除与周期记录生成。
///
/// 约定：
/// - 所有写操作通过事务保证"执行记录 + 操作日志"一致；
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
  }) : _database = database,
       _taskDao = taskDao,
       _instanceDao = instanceDao,
       _logDao = logDao,
       _recurrenceService = recurrenceService,
       _reminderScheduler = reminderScheduler,
       _reconcileService = reconcileService,
       _timezoneService = timezoneService,
       _categoryService = categoryService;

  final AppDatabase _database;
  final TaskDao _taskDao;
  final TaskInstanceDao _instanceDao;
  final TaskActionLogDao _logDao;
  final RecurrenceService _recurrenceService;
  final ReminderScheduler _reminderScheduler;
  final NotificationReconcileService _reconcileService;
  final TimezoneService _timezoneService;
  final TaskCategoryService _categoryService;

  // ---------------------------------------------------------------- 创建任务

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
    final normalizedTitle = title.trim();
    _validateTitle(normalizedTitle);
    _validateFutureReminder(reminderAt);
    _validateRepeatRule(repeatType, repeatRule);
    _validateExpiry(expiresAt, advanceReminderDays);

    final category = await _categoryService.requireEnabled(categoryId);
    final now = DateTime.now();
    final taskId = IdUtils.next();
    final definition = TaskDefinition(
      id: taskId,
      title: normalizedTitle,
      description: _normalizeDescription(description),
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

    final instance = _buildInstance(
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

    await _reminderScheduler.scheduleFor(instance);
    await rollForward(taskId: definition.id);
    return definition;
  }

  // ---------------------------------------------------------------- 修改任务

  /// 修改任务定义。
  ///
  /// - 若提醒时间或周期规则发生变化：清理尚未触发的执行记录并重新滚动生成；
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
    final normalizedTitle = title.trim();
    _validateTitle(normalizedTitle);
    _validateRepeatRule(repeatType, repeatRule);
    _validateExpiry(expiresAt, advanceReminderDays);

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
      _validateFutureReminder(reminderAt);
    }

    final updatedDefinition = definition.copyWith(
      title: normalizedTitle,
      description: () => _normalizeDescription(description),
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
      // 提醒时间 / 周期变化：未完成记录统一按新计划重排。
      //
      // 之前只清理「计划时间在未来」的记录，逾期记录（时间已过但未处理）会
      // 被原样留下，导致用户在待处理页改完时间后仍然看到旧时间。
      // 现在的规则：
      // - 保留一条未完成记录作为载体（优先用户延迟过的、其次最新的一条），
      //   把它的计划时间与提醒时间改成新的提醒时间，保留其操作日志；
      // - 其余未完成记录属于旧计划的残留，删除并取消通知；
      // - 已完成 / 已取消的历史记录保持不动。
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
        titleSnapshot: normalizedTitle,
        descriptionSnapshot: () => _normalizeDescription(description),
        categoryId: category.id,
        categoryNameSnapshot: () => category.name,
        scheduledAt: reminderAt.toUtc(),
        reminderAt: reminderAt.toUtc(),
        status: TaskStatus.pending,
        notificationStatus: NotificationStatus.cancelled,
        expiresAt: () => _normalizeInstanceExpiry(updatedDefinition),
        updatedAt: now,
      );

      await _database.db.transaction((txn) async {
        await _taskDao.updateIn(txn, updatedDefinition);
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
              taskId,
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

      for (final instance in staleOpen) {
        await _reminderScheduler.cancelFor(instance);
      }
      if (rescheduled != null) {
        // 通知 ID 会被复用：先取消旧闹钟，再按新时间注册。
        await _reminderScheduler.cancelFor(carrier!);
        await _reminderScheduler.scheduleFor(rescheduled, now: now);
      }
      // 周期任务从新的提醒时间继续向后补齐窗口内的记录；
      // 没有未完成记录时保持原有「按规则滚动」的行为。
      await rollForward(taskId: taskId);
      return;
    }

    final openInstances = instances
        .where((item) => item.isOpen)
        .toList(growable: false);
    await _database.db.transaction((txn) async {
      await _taskDao.updateIn(txn, updatedDefinition);
      for (final instance in openInstances) {
        final updated = instance.copyWith(
          titleSnapshot: normalizedTitle,
          descriptionSnapshot: () => _normalizeDescription(description),
          categoryId: category.id,
          categoryNameSnapshot: () => category.name,
          expiresAt: () => _normalizeInstanceExpiry(updatedDefinition),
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
            newValue: normalizedTitle,
            createdAt: now,
          ),
          executor: txn,
        );
      }
    });
  }

  // ---------------------------------------------------------------- 完成/取消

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

    await _database.db.transaction((txn) async {
      await _instanceDao.updateIn(txn, updated);
      await _logDao.insert(
        TaskActionLog(
          id: IdUtils.next(),
          taskInstanceId: instance.id,
          actionType: TaskActionType.completed,
          oldValue: instance.status.wire,
          newValue: TaskStatus.completed.wire,
          createdAt: current,
        ),
        executor: txn,
      );
    });

    await _reminderScheduler.cancelFor(instance);
    // 周期任务继续按原规则产生后续记录。
    await rollForward(taskId: instance.taskId, now: current);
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

    await _database.db.transaction((txn) async {
      await _instanceDao.updateIn(txn, updated);
      await _logDao.insert(
        TaskActionLog(
          id: IdUtils.next(),
          taskInstanceId: instance.id,
          actionType: TaskActionType.snoozed,
          oldValue: DateTimeUtils.formatDateTime(instance.reminderAt),
          newValue: DateTimeUtils.formatDateTime(newReminder),
          createdAt: current,
        ),
        executor: txn,
      );
    });

    await _reminderScheduler.cancelFor(instance);
    await _reminderScheduler.scheduleFor(updated, now: current);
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

    await _database.db.transaction((txn) async {
      await _instanceDao.updateIn(txn, updated);
      await _logDao.insert(
        TaskActionLog(
          id: IdUtils.next(),
          taskInstanceId: instance.id,
          actionType: TaskActionType.updated,
          oldValue: DateTimeUtils.formatDateTime(instance.reminderAt),
          newValue: DateTimeUtils.formatDateTime(reminderAt),
          createdAt: current,
        ),
        executor: txn,
      );
    });

    await _reminderScheduler.cancelFor(instance);
    await _reminderScheduler.scheduleFor(updated, now: current);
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

    await _database.db.transaction((txn) async {
      await _instanceDao.updateIn(txn, updated);
      await _logDao.insert(
        TaskActionLog(
          id: IdUtils.next(),
          taskInstanceId: instance.id,
          actionType: TaskActionType.cancelled,
          oldValue: instance.status.wire,
          newValue: TaskStatus.cancelled.wire,
          createdAt: current,
        ),
        executor: txn,
      );
    });

    await _reminderScheduler.cancelFor(instance);
  }

  // ---------------------------------------------------------------- 删除/停止重复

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

    for (final instance in openInstances) {
      await _reminderScheduler.cancelFor(instance);
    }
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

    for (final instance in toCancel) {
      await _reminderScheduler.cancelFor(instance);
    }
  }

  // ---------------------------------------------------------------- 周期滚动

  /// 为活跃任务补齐未来执行记录。
  ///
  /// [taskId] 为空时处理全部活跃任务；返回本次新建的记录数。
  Future<int> rollForward({String? taskId, DateTime? now}) async {
    final current = (now ?? DateTime.now()).toUtc();
    final horizon = current.add(
      const Duration(days: AppConstants.instanceHorizonDays),
    );

    final List<TaskDefinition> definitions;
    if (taskId == null) {
      definitions = await _taskDao.findActive();
    } else {
      final definition = await _taskDao.findById(taskId);
      definitions = definition == null
          ? const <TaskDefinition>[]
          : <TaskDefinition>[definition];
    }

    var created = 0;
    for (final definition in definitions) {
      if (definition.isDeleted || !definition.isActive) continue;
      created += await _rollOne(definition, current, horizon);
    }
    return created;
  }

  Future<int> _rollOne(
    TaskDefinition definition,
    DateTime now,
    DateTime horizon,
  ) async {
    final latest = await _instanceDao.findLatestByTask(definition.id);
    if (latest == null) {
      final first = _buildInstance(
        definition,
        definition.initialReminderAt,
        now,
        categoryName: await _categoryService.nameOf(definition.categoryId),
      );
      final inserted = await _instanceDao.insertIfAbsent(first);
      if (inserted) {
        await _reminderScheduler.scheduleFor(first, now: now);
        return 1;
      }
      return 0;
    }

    if (!definition.isRecurring) return 0;

    final staleThreshold = now.subtract(
      const Duration(days: AppConstants.instanceHorizonDays),
    );
    var cursor = latest.scheduledAt.toUtc();
    var created = 0;
    var guard = 0;
    String? categoryName;

    while (guard < 400) {
      guard++;
      final next = _recurrenceService.nextOccurrence(
        after: cursor,
        type: definition.repeatType,
        rule: definition.repeatRule,
        timezone: definition.timezone,
      );
      if (next == null) break;
      cursor = next;
      if (cursor.isAfter(horizon)) break;
      // 长时间未打开 App 时跳过过于久远的周期点，避免一次补齐大量历史记录。
      if (cursor.isBefore(staleThreshold)) continue;

      final existing = await _instanceDao.findByTaskAndScheduled(
        definition.id,
        cursor,
      );
      if (existing != null) continue;

      categoryName ??= await _categoryService.nameOf(definition.categoryId);
      final instance = _buildInstance(
        definition,
        cursor,
        now,
        categoryName: categoryName,
      );
      final inserted = await _instanceDao.insertIfAbsent(instance);
      if (!inserted) continue;

      created++;
      await _reminderScheduler.scheduleFor(instance, now: now);
      if (created >= AppConstants.maxInstancesPerRoll) break;
    }
    return created;
  }

  // ---------------------------------------------------------------- 内部工具

  TaskInstance _buildInstance(
    TaskDefinition definition,
    DateTime scheduledAt,
    DateTime createdAt, {
    required String categoryName,
  }) {
    return TaskInstance(
      id: IdUtils.next(),
      taskId: definition.id,
      titleSnapshot: definition.title,
      descriptionSnapshot: definition.description,
      categoryId: definition.categoryId,
      categoryNameSnapshot: categoryName,
      scheduledAt: scheduledAt.toUtc(),
      reminderAt: scheduledAt.toUtc(),
      expiresAt: _normalizeInstanceExpiry(definition),
      status: TaskStatus.pending,
      snoozeCount: 0,
      createdAt: createdAt,
      updatedAt: createdAt,
      repeatType: definition.repeatType,
    );
  }

  /// 只有单次任务才把到期时间带入执行记录，避免周期任务错误继承同一个到期日。
  DateTime? _normalizeInstanceExpiry(TaskDefinition definition) {
    if (definition.isRecurring) return null;
    return definition.expiresAt;
  }

  Future<TaskDefinition> _requireDefinition(String taskId) async {
    final definition = await _taskDao.findById(taskId);
    if (definition == null) {
      throw const AppException(AppErrorType.validation, '任务不存在或已被删除');
    }
    return definition;
  }

  Future<TaskInstance> _requireInstance(String instanceId) async {
    final instance = await _instanceDao.findById(instanceId);
    if (instance == null) {
      throw const AppException(AppErrorType.validation, '任务记录不存在');
    }
    return instance;
  }

  void _validateTitle(String title) {
    if (title.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入任务标题');
    }
    if (title.length > AppConstants.maxTitleLength) {
      throw const AppException(
        AppErrorType.validation,
        '任务标题过长（最多 ${AppConstants.maxTitleLength} 个字符）',
      );
    }
  }

  void _validateFutureReminder(DateTime reminderAt) {
    if (!reminderAt.isAfter(DateTime.now())) {
      throw const AppException(AppErrorType.validation, '提醒时间必须晚于当前时间');
    }
  }

  void _validateRepeatRule(RepeatType repeatType, RepeatRule? rule) {
    if (!repeatType.isRecurring) return;
    if (rule == null || !rule.isValid) {
      throw AppException(
        AppErrorType.validation,
        repeatType == RepeatType.weekly ? '请选择星期几' : '请选择每月日期',
      );
    }
  }

  void _validateExpiry(DateTime? expiresAt, int? advanceDays) {
    if (advanceDays != null && (advanceDays < 0 || advanceDays > 365)) {
      throw const AppException(AppErrorType.validation, '提前提醒天数需在 0 ~ 365 之间');
    }
    if (expiresAt == null) return;
    if (expiresAt.isBefore(DateTime(2000))) {
      throw const AppException(AppErrorType.validation, '到期时间不合法');
    }
  }

  String? _normalizeDescription(String? description) {
    final trimmed = description?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.length > AppConstants.maxDescriptionLength) {
      throw const AppException(
        AppErrorType.validation,
        '任务描述过长（最多 ${AppConstants.maxDescriptionLength} 个字符）',
      );
    }
    return trimmed;
  }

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
