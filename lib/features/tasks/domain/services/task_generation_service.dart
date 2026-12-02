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
import 'reminder_scheduler.dart';
import 'reminder_strategy_service.dart';
import 'task_category_service.dart';

/// 「生成下次待办」的预览信息。
class NextTaskPreview {
  const NextTaskPreview({
    required this.source,
    required this.definition,
    required this.category,
    required this.baseAt,
    required this.reminderAt,
    required this.existing,
  });

  final TaskInstance source;
  final TaskDefinition definition;
  final TaskCategory? category;

  /// 计算基准时间（完成时间或当前操作时间）。
  final DateTime baseAt;

  /// 根据分类策略计算出的提醒时间；无策略时为 `null`。
  final DateTime? reminderAt;

  /// 已存在的同源后续任务，用于重复提示。
  final List<TaskInstance> existing;

  bool get isRecurringSource => definition.isRecurring;

  String get strategyLabel => category?.strategyLabel ?? '该分类没有默认提醒策略，请手动选择';

  /// 确认后展示的成功提示文案。
  String successMessage(DateTime at) =>
      '已生成下次待办，将于 ${DateTimeUtils.formatDateTime(at)} 提醒。';
}

/// 「生成下次待办」的执行结果。
class GeneratedTaskResult {
  const GeneratedTaskResult({
    required this.definition,
    required this.instance,
    required this.sourceCompleted,
  });

  final TaskDefinition definition;
  final TaskInstance instance;
  final bool sourceCompleted;
}

/// 生成下次待办服务。
///
/// 业务定位：为「重复发生但时间不固定」的运维任务快速复用一条新任务，
/// 与周期重复规则相互独立。
class TaskGenerationService {
  TaskGenerationService({
    required AppDatabase database,
    required TaskDao taskDao,
    required TaskInstanceDao instanceDao,
    required TaskActionLogDao logDao,
    required ReminderScheduler reminderScheduler,
    required TaskCategoryService categoryService,
    required ReminderStrategyService reminderStrategy,
    required TimezoneService timezoneService,
  }) : _database = database,
       _taskDao = taskDao,
       _instanceDao = instanceDao,
       _logDao = logDao,
       _reminderScheduler = reminderScheduler,
       _categoryService = categoryService,
       _reminderStrategy = reminderStrategy,
       _timezoneService = timezoneService;

  final AppDatabase _database;
  final TaskDao _taskDao;
  final TaskInstanceDao _instanceDao;
  final TaskActionLogDao _logDao;
  final ReminderScheduler _reminderScheduler;
  final TaskCategoryService _categoryService;
  final ReminderStrategyService _reminderStrategy;
  final TimezoneService _timezoneService;

  /// 计算下一次提醒时间并返回预览。
  ///
  /// 基准时间规则：
  /// - 已完成任务：使用实际完成时间；
  /// - 未完成任务：使用当前操作时间。
  Future<NextTaskPreview> preview(String instanceId, {DateTime? now}) async {
    final source = await _requireInstance(instanceId);
    final definition = await _requireDefinition(source.taskId);
    final category = await _categoryService.find(definition.categoryId);
    final base = source.completedAt ?? now ?? DateTime.now();
    final reminder = _reminderStrategy.defaultReminderAt(category, base: base);
    final existing = await _instanceDao.findGeneratedFrom(source.id);

    return NextTaskPreview(
      source: source,
      definition: definition,
      category: category,
      baseAt: base,
      reminderAt: reminder,
      existing: existing,
    );
  }

  /// 生成一条新的独立待办任务。
  ///
  /// [completeSource] 为 `true` 时在同一事务中完成原任务（完成并生成下次待办）。
  /// [allowDuplicate] 仅在用户明确确认「仍要创建」时为 `true`。
  Future<GeneratedTaskResult> generate({
    required String sourceInstanceId,
    required DateTime reminderAt,
    DateTime? expiresAt,
    int? advanceReminderDays,
    bool completeSource = false,
    bool allowDuplicate = false,
    DateTime? now,
  }) async {
    final current = now ?? DateTime.now();
    final source = await _requireInstance(sourceInstanceId);
    final definition = await _requireDefinition(source.taskId);

    if (source.status == TaskStatus.cancelled) {
      throw const AppException(AppErrorType.validation, '该任务已取消，无法生成下次待办');
    }
    if (completeSource && source.isCompleted) {
      throw const AppException(AppErrorType.validation, '该任务已完成，无需再次完成');
    }

    if (!reminderAt.isAfter(current)) {
      throw const AppException(AppErrorType.validation, '提醒时间必须晚于当前时间');
    }
    if (advanceReminderDays != null &&
        (advanceReminderDays < 0 || advanceReminderDays > 365)) {
      throw const AppException(AppErrorType.validation, '提前提醒天数需在 0 ~ 365 之间');
    }

    if (!allowDuplicate) {
      if (definition.isRecurring) {
        throw const AppException(
          AppErrorType.validation,
          '原任务已配置周期重复规则，会自动生成后续执行记录；如确需额外创建，请再次确认。',
        );
      }
      final existing = await _instanceDao.findGeneratedFrom(source.id);
      if (existing.isNotEmpty) {
        final first = existing.first;
        throw AppException(
          AppErrorType.validation,
          '该任务已生成下次待办（${DateTimeUtils.formatDateTime(first.reminderAt)}），'
          '请确认是否仍要重复创建。',
        );
      }
    }

    final category = await _categoryService.find(definition.categoryId);
    final categoryName = category?.name ?? '其他';
    final taskId = IdUtils.next();
    final chainId = definition.taskChainId ?? definition.id;
    final generationIndex = definition.generationIndex + 1;

    final newDefinition = TaskDefinition(
      id: taskId,
      title: definition.title,
      description: definition.description,
      categoryId: definition.categoryId,
      // 新任务默认是独立的单次任务，避免复制周期规则导致重复调度。
      repeatType: RepeatType.none,
      initialReminderAt: reminderAt.toUtc(),
      timezone: _timezoneService.name,
      expiresAt: expiresAt?.toUtc(),
      advanceReminderDays: advanceReminderDays,
      sourceTaskId: definition.id,
      sourceTaskInstanceId: source.id,
      taskChainId: chainId,
      generationIndex: generationIndex,
      isActive: true,
      createdAt: current,
      updatedAt: current,
    );

    final newInstance = TaskInstance(
      id: IdUtils.next(),
      taskId: taskId,
      titleSnapshot: definition.title,
      descriptionSnapshot: definition.description,
      categoryId: definition.categoryId,
      categoryNameSnapshot: categoryName,
      scheduledAt: reminderAt.toUtc(),
      reminderAt: reminderAt.toUtc(),
      expiresAt: expiresAt?.toUtc(),
      status: TaskStatus.pending,
      snoozeCount: 0,
      createdAt: current,
      updatedAt: current,
    );

    final updatedSource = completeSource
        ? source.copyWith(
            status: TaskStatus.completed,
            completedAt: () => current,
            notificationStatus: NotificationStatus.cancelled,
            updatedAt: current,
          )
        : null;

    await _database.db.transaction((txn) async {
      if (updatedSource != null) {
        await _instanceDao.updateIn(txn, updatedSource);
        await _logDao.insert(
          TaskActionLog(
            id: IdUtils.next(),
            taskInstanceId: source.id,
            actionType: TaskActionType.completed,
            oldValue: source.status.wire,
            newValue: TaskStatus.completed.wire,
            createdAt: current,
          ),
          executor: txn,
        );
      }
      await _taskDao.insertIn(txn, newDefinition);
      await _instanceDao.insertIn(txn, newInstance);
      await _logDao.insert(
        TaskActionLog(
          id: IdUtils.next(),
          taskInstanceId: source.id,
          actionType: completeSource
              ? TaskActionType.completedWithNext
              : TaskActionType.nextTaskCreated,
          newValue:
              '${DateTimeUtils.formatDateTime(reminderAt)}｜$categoryName｜第 ${generationIndex + 1} 次',
          createdAt: current,
        ),
        executor: txn,
      );
    });

    // 通知属于外部副作用，事务成功后再执行；失败由调度器记录失败状态。
    if (completeSource) {
      await _reminderScheduler.cancelFor(source);
    }
    await _reminderScheduler.scheduleFor(newInstance, now: current);

    return GeneratedTaskResult(
      definition: newDefinition,
      instance: newInstance,
      sourceCompleted: completeSource,
    );
  }

  /// 任务的关联链（用于详情页展示来源与后续任务）。
  Future<List<TaskDefinition>> chainOf(TaskDefinition definition) async {
    final chainId = definition.taskChainId ?? definition.id;
    final tasks = await _taskDao.findByChain(chainId);
    if (tasks.isEmpty) return <TaskDefinition>[definition];
    return tasks;
  }

  Future<TaskDefinition?> sourceOf(TaskDefinition definition) async {
    final sourceId = definition.sourceTaskId;
    if (sourceId == null) return null;
    return _taskDao.findById(sourceId);
  }

  Future<List<TaskDefinition>> successorsOf(String taskId) =>
      _taskDao.findBySource(taskId);

  Future<TaskInstance> _requireInstance(String instanceId) async {
    final instance = await _instanceDao.findById(instanceId);
    if (instance == null) {
      throw const AppException(AppErrorType.validation, '任务记录不存在');
    }
    return instance;
  }

  Future<TaskDefinition> _requireDefinition(String taskId) async {
    final definition = await _taskDao.findById(taskId);
    if (definition == null) {
      throw const AppException(AppErrorType.validation, '任务不存在或已被删除');
    }
    return definition;
  }
}
