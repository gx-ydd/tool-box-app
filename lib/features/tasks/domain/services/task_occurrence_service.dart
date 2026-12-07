import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/id_utils.dart';
import '../../data/dao/task_dao.dart';
import '../../data/dao/task_instance_dao.dart';
import '../../data/models/task_definition.dart';
import '../../data/models/task_instance.dart';
import 'recurrence_service.dart';
import 'task_category_service.dart';
import 'task_notification_coordinator.dart';

/// 周期执行记录的滚动生成。
///
/// 职责单一：给定任务定义，按重复规则把「未来 30 天窗口」内的执行记录补齐。
/// - 不修改任务定义本身；
/// - 不写操作日志（补齐是系统行为，不是用户操作）；
/// - 记录已存在时跳过（`insertIfAbsent` + `(task_id, scheduled_at)` 唯一索引），
///   因此重复调用是幂等的。
class TaskOccurrenceService {
  TaskOccurrenceService({
    required TaskDao taskDao,
    required TaskInstanceDao instanceDao,
    required RecurrenceService recurrenceService,
    required TaskCategoryService categoryService,
    required TaskNotificationCoordinator notifications,
  }) : _taskDao = taskDao,
       _instanceDao = instanceDao,
       _recurrenceService = recurrenceService,
       _categoryService = categoryService,
       _notifications = notifications;

  final TaskDao _taskDao;
  final TaskInstanceDao _instanceDao;
  final RecurrenceService _recurrenceService;
  final TaskCategoryService _categoryService;
  final TaskNotificationCoordinator _notifications;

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
      final first = buildInstance(
        definition,
        definition.initialReminderAt,
        now,
        categoryName: await _categoryService.nameOf(definition.categoryId),
      );
      final inserted = await _instanceDao.insertIfAbsent(first);
      if (inserted) {
        await _notifications.schedule(first, now: now);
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
      final instance = buildInstance(
        definition,
        cursor,
        now,
        categoryName: categoryName,
      );
      final inserted = await _instanceDao.insertIfAbsent(instance);
      if (!inserted) continue;

      created++;
      await _notifications.schedule(instance, now: now);
      if (created >= AppConstants.maxInstancesPerRoll) break;
    }
    return created;
  }

  /// 由任务定义生成一条待处理执行记录。
  ///
  /// 标题/描述/分类名使用快照：之后修改任务定义不会改写历史记录。
  TaskInstance buildInstance(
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
      expiresAt: normalizeInstanceExpiry(definition),
      status: TaskStatus.pending,
      snoozeCount: 0,
      createdAt: createdAt,
      updatedAt: createdAt,
      repeatType: definition.repeatType,
    );
  }

  /// 只有单次任务才把到期时间带入执行记录，
  /// 避免周期任务的所有记录错误继承同一个到期日。
  DateTime? normalizeInstanceExpiry(TaskDefinition definition) {
    if (definition.isRecurring) return null;
    return definition.expiresAt;
  }
}
