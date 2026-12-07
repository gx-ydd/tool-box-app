import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/services/timezone_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../tasks/data/dao/task_action_log_dao.dart';
import '../../../tasks/data/dao/task_dao.dart';
import '../../../tasks/data/dao/task_instance_dao.dart';
import '../../../tasks/data/models/repeat_type.dart';
import '../../../tasks/data/models/snooze_option.dart';
import '../../../tasks/data/models/task_action_log.dart';
import '../../../tasks/data/models/task_category.dart';
import '../../../tasks/data/models/task_definition.dart';
import '../../../tasks/data/models/task_instance.dart';
import '../../../tasks/data/repositories/task_repository.dart';
import '../../../tasks/domain/services/task_category_service.dart';
import '../../../tasks/domain/services/task_change_notifier.dart';
import '../../../tasks/domain/services/task_generation_service.dart';
import '../../../tasks/domain/services/task_notification_coordinator.dart';
import '../../../tasks/domain/services/task_service.dart';
import '../../data/models/ai_task_operation.dart';
import 'ai_operation_payload.dart';

/// 任务类 AI 操作的执行器。
///
/// 边界（见 `docs/modules/AI_ASSISTANT.md`）：
/// - 单条操作**必须**复用 [TaskService]，不重复实现任务业务规则；
/// - 批量操作在**一个事务**内写入，事务外先完成全部校验；
/// - 通知统一走 [TaskNotificationCoordinator]，事务提交后才注册/取消；
/// - 不直接修改 MFA 数据、不直接拼 SQL。
class TaskOperationHandler {
  TaskOperationHandler({
    required AppDatabase database,
    required TaskService taskService,
    required TaskGenerationService generationService,
    required TaskRepository repository,
    required TaskCategoryService categoryService,
    required TaskDao taskDao,
    required TaskInstanceDao instanceDao,
    required TaskActionLogDao logDao,
    required TaskNotificationCoordinator notifications,
    required TaskChangeNotifier changeNotifier,
    required TimezoneService timezoneService,
  }) : _database = database,
       _taskService = taskService,
       _generationService = generationService,
       _repository = repository,
       _categoryService = categoryService,
       _taskDao = taskDao,
       _instanceDao = instanceDao,
       _logDao = logDao,
       _notifications = notifications,
       _changeNotifier = changeNotifier,
       _timezoneService = timezoneService;

  final AppDatabase _database;
  final TaskService _taskService;
  final TaskGenerationService _generationService;
  final TaskRepository _repository;
  final TaskCategoryService _categoryService;
  final TaskDao _taskDao;
  final TaskInstanceDao _instanceDao;
  final TaskActionLogDao _logDao;
  final TaskNotificationCoordinator _notifications;
  final TaskChangeNotifier _changeNotifier;
  final TimezoneService _timezoneService;

  /// 分发给具体操作；未知类型返回 `null` 交给上层拒绝。
  Future<Map<String, dynamic>> execute(AiTaskOperation operation) async {
    switch (operation.type) {
      case AiOperationType.createTask:
        return _create(operation.requestPayload);
      case AiOperationType.updateTask:
        return _update(operation.requestPayload);
      case AiOperationType.deleteTask:
        return _delete(operation.requestPayload);
      case AiOperationType.completeTask:
        return _complete(operation.requestPayload);
      case AiOperationType.snoozeTask:
        return _snooze(operation.requestPayload);
      case AiOperationType.createNextTask:
        return _next(operation.requestPayload, completeSource: false);
      case AiOperationType.completeAndCreateNext:
        return _next(operation.requestPayload, completeSource: true);
      case AiOperationType.batchCreateTasks:
        return _batchCreate(operation.requestPayload);
      case AiOperationType.batchDeleteTasks:
        return _batchDelete(operation.requestPayload);
      default:
        throw AppException(
          AppErrorType.validation,
          '不支持的任务操作类型：${operation.type.wire}',
        );
    }
  }

  // ------------------------------------------------------------ 单任务

  Future<Map<String, dynamic>> _create(Map<String, dynamic> payload) async {
    final categoryId =
        (payload['category_id'] as String?) ?? TaskCategory.otherId;
    final category = await _categoryService.find(categoryId);
    if (category == null || !category.isEnabled) {
      throw const AppException(AppErrorType.validation, '分类已不存在或已停用');
    }
    final repeatType = RepeatType.fromWire(payload['repeat_type'] as String?);
    final definition = await _taskService.createTask(
      title: (payload['title'] as String?) ?? '',
      description: payload['description'] as String?,
      reminderAt: AiOperationPayload.parseTime(payload['reminder_at']),
      repeatType: repeatType,
      repeatRule: AiOperationPayload.ruleOf(repeatType, payload['repeat_rule']),
      categoryId: categoryId,
      expiresAt: AiOperationPayload.parseNullableTime(payload['expires_at']),
      advanceReminderDays: AiOperationPayload.intOf(
        payload['advance_reminder_days'],
      ),
    );
    _changeNotifier.notify(TaskChangeType.taskCreated);
    return <String, dynamic>{
      'task_id': definition.id,
      'title': definition.title,
      'reminder_text': DateTimeUtils.formatDateTime(
        definition.initialReminderAt,
      ),
      'message': '任务已创建',
    };
  }

  Future<Map<String, dynamic>> _update(Map<String, dynamic> payload) async {
    final instance = await _requireInstance(payload);
    AiOperationPayload.assertInstanceUnchanged(instance, payload);

    final changes = payload['changes'];
    if (changes is! Map<String, dynamic>) {
      throw const AppException(AppErrorType.validation, '修改内容缺失');
    }
    final scope = (payload['scope'] as String?) ?? 'instance';

    if (scope == 'instance') {
      final reminder = AiOperationPayload.parseNullableTime(
        changes['reminder_at'],
      );
      if (reminder == null) {
        throw const AppException(AppErrorType.validation, '缺少新的提醒时间');
      }
      await _taskService.rescheduleInstance(instance.id, reminderAt: reminder);
      _changeNotifier.notify(
        TaskChangeType.taskUpdated,
        instanceIds: <String>{instance.id},
      );
      return <String, dynamic>{
        'instance_id': instance.id,
        'reminder_text': DateTimeUtils.formatDateTime(reminder),
        'message': '提醒时间已更新',
      };
    }

    final definition = await _repository.findDefinition(instance.taskId);
    if (definition == null) {
      throw const AppException(AppErrorType.validation, '任务定义不存在');
    }
    // 修改整个周期会覆盖任务定义，必须同时校验定义版本。
    AiOperationPayload.assertDefinitionUnchanged(definition, payload);

    final repeatType = changes.containsKey('repeat_type')
        ? RepeatType.fromWire(changes['repeat_type'] as String?)
        : definition.repeatType;
    final reminderAt =
        AiOperationPayload.parseNullableTime(changes['reminder_at']) ??
        definition.initialReminderAt.toLocal();

    await _taskService.updateTask(
      taskId: definition.id,
      title: (changes['title'] as String?) ?? definition.title,
      description: changes.containsKey('description')
          ? changes['description'] as String?
          : definition.description,
      reminderAt: reminderAt,
      repeatType: repeatType,
      repeatRule: changes.containsKey('repeat_type')
          ? AiOperationPayload.ruleOf(repeatType, changes['repeat_rule'])
          : definition.repeatRule,
      categoryId: (changes['category_id'] as String?) ?? definition.categoryId,
      expiresAt: changes.containsKey('expires_at')
          ? AiOperationPayload.parseNullableTime(changes['expires_at'])
          : definition.expiresAt?.toLocal(),
      advanceReminderDays: changes.containsKey('advance_reminder_days')
          ? AiOperationPayload.intOf(changes['advance_reminder_days'])
          : definition.advanceReminderDays,
    );
    _changeNotifier.notify(TaskChangeType.taskUpdated);
    return <String, dynamic>{'task_id': definition.id, 'message': '任务已更新'};
  }

  Future<Map<String, dynamic>> _delete(Map<String, dynamic> payload) async {
    final instance = await _requireInstance(payload);
    AiOperationPayload.assertInstanceUnchanged(instance, payload);
    final mode = (payload['mode'] as String?) ?? 'cancel';

    if (mode == 'stop_repeat') {
      AiOperationPayload.assertDefinitionUnchanged(
        await _requireDefinition(instance.taskId),
        payload,
      );
      await _taskService.stopRepeat(instance.taskId);
    } else if (mode == 'soft_delete') {
      AiOperationPayload.assertDefinitionUnchanged(
        await _requireDefinition(instance.taskId),
        payload,
      );
      await _taskService.deleteTask(instance.taskId);
    } else {
      await _taskService.cancelInstance(instance.id);
    }
    _changeNotifier.notify(TaskChangeType.taskDeleted);
    return <String, dynamic>{
      'instance_id': instance.id,
      'mode': mode,
      'message': '已按所选方式处理',
    };
  }

  Future<Map<String, dynamic>> _complete(Map<String, dynamic> payload) async {
    final instance = await _requireInstance(payload);
    AiOperationPayload.assertInstanceUnchanged(instance, payload);
    await _taskService.completeInstance(instance.id);
    _changeNotifier.notify(
      TaskChangeType.taskCompleted,
      instanceIds: <String>{instance.id},
    );
    return <String, dynamic>{'instance_id': instance.id, 'message': '任务已标记完成'};
  }

  Future<Map<String, dynamic>> _snooze(Map<String, dynamic> payload) async {
    final instance = await _requireInstance(payload);
    AiOperationPayload.assertInstanceUnchanged(instance, payload);
    final option = SnoozeOption.values.firstWhere(
      (item) => item.name == payload['option'],
      orElse: () => SnoozeOption.tenMinutes,
    );
    await _taskService.snoozeInstance(instance.id, option);
    _changeNotifier.notify(
      TaskChangeType.taskSnoozed,
      instanceIds: <String>{instance.id},
    );
    return <String, dynamic>{
      'instance_id': instance.id,
      'message': '已设置${option.label}提醒',
    };
  }

  Future<Map<String, dynamic>> _next(
    Map<String, dynamic> payload, {
    required bool completeSource,
  }) async {
    final instance = await _requireInstance(payload);
    AiOperationPayload.assertInstanceUnchanged(instance, payload);
    // 「生成下次待办」会读取任务定义的重复规则与提醒策略，需校验定义版本。
    final definition = await _repository.findDefinition(instance.taskId);
    if (definition == null) {
      throw const AppException(AppErrorType.validation, '任务定义不存在或已被删除');
    }
    AiOperationPayload.assertDefinitionUnchanged(definition, payload);
    final reminder = AiOperationPayload.parseNullableTime(
      payload['reminder_at'],
    );
    if (reminder == null) {
      throw const AppException(AppErrorType.validation, '缺少下一次提醒时间');
    }
    final result = await _generationService.generate(
      sourceInstanceId: instance.id,
      reminderAt: reminder,
      expiresAt: AiOperationPayload.parseNullableTime(payload['expires_at']),
      advanceReminderDays: AiOperationPayload.intOf(
        payload['advance_reminder_days'],
      ),
      completeSource: completeSource,
      // AI 计划已经过用户确认，允许在存在周期规则时创建。
      allowDuplicate: true,
    );
    _changeNotifier.notify(
      completeSource
          ? TaskChangeType.taskCompleted
          : TaskChangeType.nextTaskCreated,
      instanceIds: <String>{instance.id, result.instance.id},
    );
    return <String, dynamic>{
      'source_instance_id': instance.id,
      'new_task_id': result.definition.id,
      'new_instance_id': result.instance.id,
      'reminder_text': DateTimeUtils.formatDateTime(result.instance.reminderAt),
      'message': completeSource ? '已完成并生成下次待办' : '已生成下次待办',
    };
  }

  // ------------------------------------------------------------ 批量

  Future<Map<String, dynamic>> _batchCreate(
    Map<String, dynamic> payload,
  ) async {
    final raw = payload['tasks'];
    if (raw is! List || raw.isEmpty) {
      throw const AppException(AppErrorType.validation, '批量任务为空');
    }
    if (raw.length > AppConstants.maxBatchOperations) {
      throw AppException(
        AppErrorType.validation,
        '单次批量操作最多 ${AppConstants.maxBatchOperations} 条任务',
      );
    }

    final now = DateTime.now();
    // 先在事务外完成全部校验，避免在事务中执行额外查询，
    // 也保证「任一条不合法则整体不写入」。
    final prepared = <({TaskDefinition definition, TaskInstance instance})>[];
    for (final item in raw) {
      if (item is! Map<String, dynamic>) {
        throw const AppException(AppErrorType.validation, '批量任务参数格式不正确');
      }
      final title = (item['title'] as String?)?.trim() ?? '';
      if (title.isEmpty) {
        throw const AppException(AppErrorType.validation, '批量任务存在空标题');
      }
      final categoryId =
          (item['category_id'] as String?) ?? TaskCategory.otherId;
      final category = await _categoryService.find(categoryId);
      if (category == null || !category.isEnabled) {
        throw AppException(
          AppErrorType.validation,
          '分类「$categoryId」不存在或已停用，批量操作已取消',
        );
      }
      final reminder = AiOperationPayload.parseTime(item['reminder_at']);
      if (!reminder.isAfter(now)) {
        throw const AppException(
          AppErrorType.validation,
          '批量任务中存在已过去的提醒时间，操作已取消',
        );
      }
      final repeatType = RepeatType.fromWire(item['repeat_type'] as String?);
      final taskId = IdUtils.next();
      final definition = TaskDefinition(
        id: taskId,
        title: title,
        description: (item['description'] as String?)?.trim(),
        categoryId: categoryId,
        repeatType: repeatType,
        repeatRule: AiOperationPayload.ruleOf(repeatType, item['repeat_rule']),
        initialReminderAt: reminder.toUtc(),
        timezone: _timezoneService.name,
        expiresAt: AiOperationPayload.parseNullableTime(
          item['expires_at'],
        )?.toUtc(),
        advanceReminderDays: AiOperationPayload.intOf(
          item['advance_reminder_days'],
        ),
        taskChainId: taskId,
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );
      final instance = TaskInstance(
        id: IdUtils.next(),
        taskId: taskId,
        titleSnapshot: definition.title,
        descriptionSnapshot: definition.description,
        categoryId: categoryId,
        categoryNameSnapshot: category.name,
        scheduledAt: reminder.toUtc(),
        reminderAt: reminder.toUtc(),
        expiresAt: definition.expiresAt,
        status: TaskStatus.pending,
        snoozeCount: 0,
        createdAt: now,
        updatedAt: now,
        repeatType: repeatType,
      );
      prepared.add((definition: definition, instance: instance));
    }

    await _database.db.transaction((txn) async {
      for (final entry in prepared) {
        await _taskDao.insertIn(txn, entry.definition);
        await _instanceDao.insertIn(txn, entry.instance);
        await _logDao.insert(
          TaskActionLog(
            id: IdUtils.next(),
            taskInstanceId: entry.instance.id,
            actionType: TaskActionType.created,
            newValue: '${entry.instance.categoryNameSnapshot}｜AI 批量新增',
            createdAt: now,
          ),
          executor: txn,
        );
      }
    });

    for (final entry in prepared) {
      await _notifications.schedule(entry.instance);
    }
    _changeNotifier.notify(TaskChangeType.batchChanged);
    return <String, dynamic>{
      'count': prepared.length,
      'task_ids': prepared.map((item) => item.definition.id).toList(),
      'message': '已创建 ${prepared.length} 条任务',
    };
  }

  Future<Map<String, dynamic>> _batchDelete(
    Map<String, dynamic> payload,
  ) async {
    final raw = payload['items'];
    if (raw is! List || raw.isEmpty) {
      throw const AppException(AppErrorType.validation, '批量删除为空');
    }
    final mode = (payload['mode'] as String?) ?? 'cancel';
    final now = DateTime.now();

    // 事务外读取全部目标与任务定义，避免事务内嵌套查询。
    // 每个目标都必须校验各自的版本，不能只校验第一条。
    final targets = <({TaskInstance instance, TaskDefinition? definition})>[];
    for (final item in raw) {
      if (item is! Map<String, dynamic>) continue;
      final instanceId = item['instance_id'] as String?;
      if (instanceId == null) continue;
      final instance = await _repository.findInstance(instanceId);
      if (instance == null || !instance.isOpen) continue;
      AiOperationPayload.assertInstanceUnchanged(instance, item);
      final definition = mode == 'soft_delete'
          ? await _repository.findDefinition(instance.taskId)
          : null;
      if (mode == 'soft_delete') {
        if (definition == null) {
          throw const AppException(AppErrorType.validation, '任务定义不存在或已被删除');
        }
        AiOperationPayload.assertDefinitionUnchanged(definition, item);
      }
      targets.add((instance: instance, definition: definition));
    }
    if (targets.isEmpty) {
      throw const AppException(AppErrorType.validation, '没有可处理的任务');
    }

    await _database.db.transaction((txn) async {
      for (final target in targets) {
        final instance = target.instance;
        if (mode == 'soft_delete' && target.definition != null) {
          await _taskDao.updateIn(
            txn,
            target.definition!.copyWith(
              isActive: false,
              deletedAt: () => now,
              updatedAt: now,
            ),
          );
        }
        await _instanceDao.updateIn(
          txn,
          instance.copyWith(
            status: TaskStatus.cancelled,
            notificationStatus: NotificationStatus.cancelled,
            updatedAt: now,
          ),
        );
        await _logDao.insert(
          TaskActionLog(
            id: IdUtils.next(),
            taskInstanceId: instance.id,
            actionType: TaskActionType.deleted,
            oldValue: instance.status.wire,
            newValue: TaskStatus.cancelled.wire,
            createdAt: now,
          ),
          executor: txn,
        );
      }
    });

    for (final target in targets) {
      await _notifications.cancel(target.instance);
    }
    _changeNotifier.notify(TaskChangeType.batchChanged);
    return <String, dynamic>{
      'count': targets.length,
      'mode': mode,
      'message': '已处理 ${targets.length} 条任务',
    };
  }

  // ------------------------------------------------------------ 工具

  Future<TaskInstance> _requireInstance(Map<String, dynamic> payload) async {
    final instanceId = payload['instance_id'] as String;
    final instance = await _repository.findInstance(instanceId);
    if (instance == null) {
      throw const AppException(AppErrorType.validation, '任务已不存在，请重新查询');
    }
    return instance;
  }

  /// 读取任务定义；不存在时抛出明确错误。
  Future<TaskDefinition> _requireDefinition(String taskId) async {
    final definition = await _repository.findDefinition(taskId);
    if (definition == null) {
      throw const AppException(AppErrorType.validation, '任务定义不存在或已被删除');
    }
    return definition;
  }
}
