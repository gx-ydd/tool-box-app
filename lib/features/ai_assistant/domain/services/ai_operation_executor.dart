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
import '../../../tasks/domain/services/reminder_scheduler.dart';
import '../../../tasks/domain/services/task_category_service.dart';
import '../../../tasks/domain/services/task_change_notifier.dart';
import '../../../tasks/domain/services/task_generation_service.dart';
import '../../../knowledge_base/data/dao/knowledge_relation_dao.dart';
import '../../../knowledge_base/data/models/knowledge_document.dart';
import '../../../knowledge_base/domain/services/knowledge_document_service.dart';
import '../../../tasks/domain/services/task_service.dart';
import '../../data/models/ai_task_operation.dart';

/// 执行用户确认后的 AI 任务操作。
///
/// 所有写操作复用现有业务服务（`TaskService` / `TaskGenerationService`），
/// 批量写入在单个事务内完成；通知调度在事务成功后执行。
class AiOperationExecutor {
  AiOperationExecutor({
    required AppDatabase database,
    required TaskService taskService,
    required TaskGenerationService generationService,
    required TaskRepository repository,
    required TaskCategoryService categoryService,
    required TaskDao taskDao,
    required TaskInstanceDao instanceDao,
    required TaskActionLogDao logDao,
    required ReminderScheduler reminderScheduler,
    required TaskChangeNotifier changeNotifier,
    required TimezoneService timezoneService,
    required KnowledgeDocumentService knowledgeDocumentService,
    required KnowledgeRelationDao knowledgeRelationDao,
  }) : _database = database,
       _taskService = taskService,
       _generationService = generationService,
       _repository = repository,
       _categoryService = categoryService,
       _taskDao = taskDao,
       _instanceDao = instanceDao,
       _logDao = logDao,
       _reminderScheduler = reminderScheduler,
       _changeNotifier = changeNotifier,
       _timezoneService = timezoneService,
       _knowledgeDocumentService = knowledgeDocumentService,
       _knowledgeRelationDao = knowledgeRelationDao;

  final AppDatabase _database;
  final TaskService _taskService;
  final TaskGenerationService _generationService;
  final TaskRepository _repository;
  final TaskCategoryService _categoryService;
  final TaskDao _taskDao;
  final TaskInstanceDao _instanceDao;
  final TaskActionLogDao _logDao;
  final ReminderScheduler _reminderScheduler;
  final TaskChangeNotifier _changeNotifier;
  final TimezoneService _timezoneService;
  final KnowledgeDocumentService _knowledgeDocumentService;
  final KnowledgeRelationDao _knowledgeRelationDao;

  /// 执行计划，返回结果摘要；失败抛出 [AppException] 由调用方记录。
  Future<Map<String, dynamic>> execute(AiTaskOperation operation) async {
    switch (operation.type) {
      case AiOperationType.createTask:
        return _executeCreate(operation.requestPayload);
      case AiOperationType.updateTask:
        return _executeUpdate(operation.requestPayload);
      case AiOperationType.deleteTask:
        return _executeDelete(operation.requestPayload);
      case AiOperationType.completeTask:
        return _executeComplete(operation.requestPayload);
      case AiOperationType.snoozeTask:
        return _executeSnooze(operation.requestPayload);
      case AiOperationType.createNextTask:
        return _executeNext(operation.requestPayload, completeSource: false);
      case AiOperationType.completeAndCreateNext:
        return _executeNext(operation.requestPayload, completeSource: true);
      case AiOperationType.batchCreateTasks:
        return _executeBatchCreate(operation.requestPayload);
      case AiOperationType.batchDeleteTasks:
        return _executeBatchDelete(operation.requestPayload);
      case AiOperationType.createKnowledge:
        return _executeCreateKnowledge(operation.requestPayload);
      case AiOperationType.updateKnowledge:
        return _executeUpdateKnowledge(operation.requestPayload);
      case AiOperationType.deleteKnowledge:
        return _executeDeleteKnowledge(operation.requestPayload);
      case AiOperationType.createTaskFromKnowledge:
        return _executeTaskFromKnowledge(operation.requestPayload);
      case AiOperationType.linkKnowledgeToAsset:
        return _executeLinkKnowledgeToAsset(operation.requestPayload);
      case AiOperationType.linkKnowledgeToTask:
        return _executeLinkKnowledgeToTask(operation.requestPayload);
    }
  }

  // ------------------------------------------------------------ 单任务

  Future<Map<String, dynamic>> _executeCreate(
    Map<String, dynamic> payload,
  ) async {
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
      reminderAt: _parseTime(payload['reminder_at']),
      repeatType: repeatType,
      repeatRule: _ruleFromPayload(repeatType, payload['repeat_rule']),
      categoryId: categoryId,
      expiresAt: _parseNullableTime(payload['expires_at']),
      advanceReminderDays: _intOf(payload['advance_reminder_days']),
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

  Future<Map<String, dynamic>> _executeUpdate(
    Map<String, dynamic> payload,
  ) async {
    final instanceId = payload['instance_id'] as String;
    final instance = await _repository.findInstance(instanceId);
    if (instance == null) {
      throw const AppException(AppErrorType.validation, '任务已不存在，请重新查询');
    }
    _assertInstanceUnchanged(instance, payload);

    final changes = payload['changes'];
    if (changes is! Map<String, dynamic>) {
      throw const AppException(AppErrorType.validation, '修改内容缺失');
    }
    final scope = (payload['scope'] as String?) ?? 'instance';

    if (scope == 'instance') {
      final reminder = _parseNullableTime(changes['reminder_at']);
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
    _assertDefinitionUnchanged(definition, payload);

    final repeatType = changes.containsKey('repeat_type')
        ? RepeatType.fromWire(changes['repeat_type'] as String?)
        : definition.repeatType;
    final reminderAt =
        _parseNullableTime(changes['reminder_at']) ??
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
          ? _ruleFromPayload(repeatType, changes['repeat_rule'])
          : definition.repeatRule,
      categoryId: (changes['category_id'] as String?) ?? definition.categoryId,
      expiresAt: changes.containsKey('expires_at')
          ? _parseNullableTime(changes['expires_at'])
          : definition.expiresAt?.toLocal(),
      advanceReminderDays: changes.containsKey('advance_reminder_days')
          ? _intOf(changes['advance_reminder_days'])
          : definition.advanceReminderDays,
    );
    _changeNotifier.notify(TaskChangeType.taskUpdated);
    return <String, dynamic>{'task_id': definition.id, 'message': '任务已更新'};
  }

  Future<Map<String, dynamic>> _executeDelete(
    Map<String, dynamic> payload,
  ) async {
    final instanceId = payload['instance_id'] as String;
    final instance = await _repository.findInstance(instanceId);
    if (instance == null) {
      throw const AppException(AppErrorType.validation, '任务已不存在，请重新查询');
    }
    _assertInstanceUnchanged(instance, payload);
    final mode = (payload['mode'] as String?) ?? 'cancel';

    if (mode == 'stop_repeat') {
      _assertDefinitionUnchanged(
        await _requireDefinition(instance.taskId),
        payload,
      );
      await _taskService.stopRepeat(instance.taskId);
    } else if (mode == 'soft_delete') {
      _assertDefinitionUnchanged(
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

  Future<Map<String, dynamic>> _executeComplete(
    Map<String, dynamic> payload,
  ) async {
    final instanceId = payload['instance_id'] as String;
    final instance = await _repository.findInstance(instanceId);
    if (instance == null) {
      throw const AppException(AppErrorType.validation, '任务已不存在，请重新查询');
    }
    _assertInstanceUnchanged(instance, payload);
    await _taskService.completeInstance(instance.id);
    _changeNotifier.notify(
      TaskChangeType.taskCompleted,
      instanceIds: <String>{instance.id},
    );
    return <String, dynamic>{'instance_id': instance.id, 'message': '任务已标记完成'};
  }

  Future<Map<String, dynamic>> _executeSnooze(
    Map<String, dynamic> payload,
  ) async {
    final instanceId = payload['instance_id'] as String;
    final instance = await _repository.findInstance(instanceId);
    if (instance == null) {
      throw const AppException(AppErrorType.validation, '任务已不存在，请重新查询');
    }
    _assertInstanceUnchanged(instance, payload);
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

  Future<Map<String, dynamic>> _executeNext(
    Map<String, dynamic> payload, {
    required bool completeSource,
  }) async {
    final instanceId = payload['instance_id'] as String;
    final instance = await _repository.findInstance(instanceId);
    if (instance == null) {
      throw const AppException(AppErrorType.validation, '任务已不存在，请重新查询');
    }
    _assertInstanceUnchanged(instance, payload);
    // 「生成下次待办」会读取任务定义的重复规则与提醒策略，需校验定义版本。
    final definition = await _repository.findDefinition(instance.taskId);
    if (definition == null) {
      throw const AppException(AppErrorType.validation, '任务定义不存在或已被删除');
    }
    _assertDefinitionUnchanged(definition, payload);
    final reminder = _parseNullableTime(payload['reminder_at']);
    if (reminder == null) {
      throw const AppException(AppErrorType.validation, '缺少下一次提醒时间');
    }
    final result = await _generationService.generate(
      sourceInstanceId: instance.id,
      reminderAt: reminder,
      expiresAt: _parseNullableTime(payload['expires_at']),
      advanceReminderDays: _intOf(payload['advance_reminder_days']),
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

  Future<Map<String, dynamic>> _executeBatchCreate(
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
      final reminder = _parseTime(item['reminder_at']);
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
        repeatRule: _ruleFromPayload(repeatType, item['repeat_rule']),
        initialReminderAt: reminder.toUtc(),
        timezone: _timezoneService.name,
        expiresAt: _parseNullableTime(item['expires_at'])?.toUtc(),
        advanceReminderDays: _intOf(item['advance_reminder_days']),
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
      await _reminderScheduler.scheduleFor(entry.instance);
    }
    _changeNotifier.notify(TaskChangeType.batchChanged);
    return <String, dynamic>{
      'count': prepared.length,
      'task_ids': prepared.map((item) => item.definition.id).toList(),
      'message': '已创建 ${prepared.length} 条任务',
    };
  }

  Future<Map<String, dynamic>> _executeBatchDelete(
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
      _assertInstanceUnchanged(instance, item);
      final definition = mode == 'soft_delete'
          ? await _repository.findDefinition(instance.taskId)
          : null;
      if (mode == 'soft_delete') {
        if (definition == null) {
          throw const AppException(AppErrorType.validation, '任务定义不存在或已被删除');
        }
        _assertDefinitionUnchanged(definition, item);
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
      await _reminderScheduler.cancelFor(target.instance);
    }
    _changeNotifier.notify(TaskChangeType.batchChanged);
    return <String, dynamic>{
      'count': targets.length,
      'mode': mode,
      'message': '已处理 ${targets.length} 条任务',
    };
  }

  // ------------------------------------------------------------ 工具

  /// 读取任务定义；不存在时抛出明确错误。
  Future<TaskDefinition> _requireDefinition(String taskId) async {
    final definition = await _repository.findDefinition(taskId);
    if (definition == null) {
      throw const AppException(AppErrorType.validation, '任务定义不存在或已被删除');
    }
    return definition;
  }

  /// 校验任务执行记录在准备计划之后是否被修改。
  ///
  /// 计划保存的是准备时刻的 `updated_at`（毫秒时间戳），与数据库当前值比较。
  ///
  /// 关键修复（V3.3.1）：**缺少快照时不再静默跳过**。
  /// 旧实现 `if (snapshot is! int) return;` 等于对旧计划完全放弃并发校验，
  /// 现在直接拒绝并提示重新查询，由操作计划服务统一把这类计划标记为过期。
  void _assertInstanceUnchanged(
    TaskInstance instance,
    Map<String, dynamic> payload,
  ) {
    final snapshot = payload['target_updated_at'];
    if (snapshot is! int) {
      throw const AppException(
        AppErrorType.validation,
        '操作计划缺少任务版本信息（可能由旧版本生成），请重新让 AI 查询任务后再确认',
      );
    }
    if (DateTimeUtils.toUtcMs(instance.updatedAt) != snapshot) {
      throw const AppException(
        AppErrorType.validation,
        '任务数据已发生变化，请重新查询后再确认操作',
      );
    }
  }

  /// 校验任务定义（标题、周期、分类、到期时间）在准备计划之后是否被修改。
  void _assertDefinitionUnchanged(
    TaskDefinition definition,
    Map<String, dynamic> payload,
  ) {
    final snapshot = payload['target_task_updated_at'];
    if (snapshot is! int) {
      throw const AppException(
        AppErrorType.validation,
        '操作计划缺少任务定义版本信息，请重新让 AI 查询任务后再确认',
      );
    }
    if (DateTimeUtils.toUtcMs(definition.updatedAt) != snapshot) {
      throw const AppException(
        AppErrorType.validation,
        '任务定义已被修改（标题、周期或分类可能变化），请重新查询后再确认操作',
      );
    }
  }

  // ------------------------------------------------------------ 知识库

  Future<Map<String, dynamic>> _executeCreateKnowledge(
    Map<String, dynamic> payload,
  ) async {
    final preview =
        (payload['preview'] as Map?)?.cast<String, dynamic>() ?? payload;
    final document = await _knowledgeDocumentService.create(
      KnowledgeDocumentInput(
        title: (preview['title'] as String?) ?? '',
        categoryId:
            (preview['category_id'] as String?) ??
            (payload['category_id'] as String?) ??
            'other',
        summary: preview['summary'] as String?,
        content: (preview['content'] as String?) ?? '',
        documentType: KnowledgeDocumentType.fromWire(
          preview['document_type'] as String? ??
              payload['document_type'] as String?,
        ),
        codeLanguage: preview['code_language'] as String?,
        tagNames:
            (preview['tags'] as List?)
                ?.map((item) => '$item')
                .toList(growable: false) ??
            const <String>[],
        aiAccessEnabled: preview['ai_access_enabled'] == true,
        sourceType: KnowledgeSourceType.aiGenerated,
      ),
    );
    return <String, dynamic>{
      'document_id': document.id,
      'title': document.title,
      'revision': document.revision,
      'message': '知识文档已创建',
    };
  }

  Future<Map<String, dynamic>> _executeUpdateKnowledge(
    Map<String, dynamic> payload,
  ) async {
    final documentId = (payload['document_id'] as String?) ?? '';
    final document = await _knowledgeDocumentService.findById(documentId);
    if (document == null) {
      throw const AppException(AppErrorType.validation, '目标文档不存在或已删除');
    }
    final baseRevision = _intOf(payload['base_revision']);
    if (baseRevision != null && baseRevision != document.revision) {
      throw const AppException(AppErrorType.validation, '文档已被修改，请重新读取后再确认修改');
    }
    final preview =
        (payload['preview'] as Map?)?.cast<String, dynamic>() ?? payload;
    final updated = await _knowledgeDocumentService.update(
      document: document,
      baseRevision: document.revision,
      input: KnowledgeDocumentInput(
        title: (preview['title'] as String?) ?? document.title,
        categoryId: (preview['category_id'] as String?) ?? document.categoryId,
        summary: preview['summary'] as String?,
        content: (preview['content'] as String?) ?? document.content,
        documentType: document.documentType,
        codeLanguage: document.codeLanguage,
        metadata: document.metadata,
        tagNames:
            (preview['tags'] as List?)
                ?.map((item) => '$item')
                .toList(growable: false) ??
            const <String>[],
        isFavorite: document.isFavorite,
        isPinned: document.isPinned,
        aiAccessEnabled: document.aiAccessEnabled,
        sourceType: KnowledgeSourceType.aiGenerated,
        changeSummary: 'AI 修改',
      ),
    );
    return <String, dynamic>{
      'document_id': updated.id,
      'title': updated.title,
      'revision': updated.revision,
      'message': '知识文档已更新，并生成新的历史版本',
    };
  }

  Future<Map<String, dynamic>> _executeDeleteKnowledge(
    Map<String, dynamic> payload,
  ) async {
    final documentId = (payload['document_id'] as String?) ?? '';
    final document = await _knowledgeDocumentService.findById(documentId);
    if (document == null) {
      throw const AppException(AppErrorType.validation, '目标文档不存在或已删除');
    }
    await _knowledgeDocumentService.delete(document.id);
    return <String, dynamic>{
      'document_id': document.id,
      'title': document.title,
      'message': '知识文档已删除（软删除，历史版本保留）',
    };
  }

  Future<Map<String, dynamic>> _executeTaskFromKnowledge(
    Map<String, dynamic> payload,
  ) async {
    final documentId = (payload['document_id'] as String?) ?? '';
    final document = await _knowledgeDocumentService.findById(documentId);
    if (document == null) {
      throw const AppException(AppErrorType.validation, '来源文档不存在或已删除');
    }
    final definition = await _taskService.createTask(
      title: (payload['title'] as String?) ?? '执行：${document.title}',
      description: payload['description'] as String?,
      reminderAt: _parseTime(payload['reminder_at']),
      repeatType: RepeatType.none,
      categoryId: (payload['category_id'] as String?) ?? TaskCategory.otherId,
    );
    await _knowledgeRelationDao.upsertTask(
      documentId: document.id,
      taskId: definition.id,
      relationType: 'runbook',
    );
    _changeNotifier.notify(TaskChangeType.taskCreated);
    return <String, dynamic>{
      'task_id': definition.id,
      'title': definition.title,
      'document_id': document.id,
      'reminder_text': DateTimeUtils.formatDateTime(
        definition.initialReminderAt,
      ),
      'message': '已从知识文档创建运维任务',
    };
  }

  Future<Map<String, dynamic>> _executeLinkKnowledgeToAsset(
    Map<String, dynamic> payload,
  ) async {
    final documentId = (payload['document_id'] as String?) ?? '';
    final assetId = (payload['asset_id'] as String?) ?? '';
    await _knowledgeRelationDao.upsertAsset(
      documentId: documentId,
      assetId: assetId,
      relationType: (payload['relation_type'] as String?) ?? 'reference',
      description: payload['description'] as String?,
    );
    return <String, dynamic>{
      'document_id': documentId,
      'asset_id': assetId,
      'message': '已建立知识与资产关联',
    };
  }

  Future<Map<String, dynamic>> _executeLinkKnowledgeToTask(
    Map<String, dynamic> payload,
  ) async {
    final documentId = (payload['document_id'] as String?) ?? '';
    final taskId = (payload['task_id'] as String?) ?? '';
    await _knowledgeRelationDao.upsertTask(
      documentId: documentId,
      taskId: taskId,
      relationType: (payload['relation_type'] as String?) ?? 'reference',
      description: payload['description'] as String?,
    );
    return <String, dynamic>{
      'document_id': documentId,
      'task_id': taskId,
      'message': '已建立知识与任务关联',
    };
  }

  DateTime _parseTime(Object? raw) {
    final parsed = _parseNullableTime(raw);
    if (parsed == null) {
      throw const AppException(AppErrorType.validation, '缺少时间参数');
    }
    return parsed;
  }

  DateTime? _parseNullableTime(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(raw.trim().replaceAll(' ', 'T'));
    if (parsed == null) return null;
    return parsed.isUtc ? parsed.toLocal() : parsed;
  }

  int? _intOf(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  RepeatRule? _ruleFromPayload(RepeatType type, Object? raw) {
    if (!type.isRecurring) return null;
    if (raw is! Map) return null;
    if (type == RepeatType.weekly) {
      final weekday = _intOf(raw['weekday']);
      return weekday == null ? null : RepeatRule.weekly(weekday);
    }
    final day = _intOf(raw['day']);
    return day == null ? null : RepeatRule.monthly(day);
  }
}
