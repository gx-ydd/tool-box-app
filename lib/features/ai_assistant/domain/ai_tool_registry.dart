import 'dart:convert';

import '../../../core/exceptions/app_exception.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../core/utils/logger_utils.dart';
import '../data/models/ai_task_operation.dart';
import 'knowledge/ai_knowledge_query_service.dart';
import 'knowledge/ai_knowledge_validator.dart';
import 'local_task_query_service.dart';
import 'services/ai_operation_validator.dart';
import 'services/ai_task_operation_service.dart';

/// 一次 AI 对话绑定的上下文（用于把操作计划关联到具体消息）。
class AiToolContext {
  const AiToolContext({required this.sessionId, required this.messageId});

  final String sessionId;
  final String messageId;
}

/// 供 AI 调用的本地工具注册表。
///
/// 两类工具：
/// - 查询类：只读取 SQLite，返回当前问题需要的结构化数据；
/// - `prepare_*` 计划类：只生成待确认的操作计划，绝不直接写库。
class AiToolRegistry {
  AiToolRegistry({
    required LocalTaskQueryService queryService,
    required AiOperationValidator validator,
    required AiTaskOperationService operationService,
    AiKnowledgeQueryService? knowledgeQueryService,
    AiKnowledgeValidator? knowledgeValidator,
  }) : _queryService = queryService,
       _validator = validator,
       _operationService = operationService,
       _knowledgeQueryService = knowledgeQueryService,
       _knowledgeValidator = knowledgeValidator;

  final LocalTaskQueryService _queryService;
  final AiOperationValidator _validator;
  final AiTaskOperationService _operationService;
  final AiKnowledgeQueryService? _knowledgeQueryService;
  final AiKnowledgeValidator? _knowledgeValidator;

  AiToolContext? _context;

  /// 每轮对话开始前由 [AiChatEngine] 绑定。
  void bindContext(AiToolContext? context) {
    _context = context;
  }

  static const String getNameCurrentDatetime = 'get_current_datetime';
  static const String getTodayTasks = 'get_today_tasks';
  static const String getTasksByDate = 'get_tasks_by_date';
  static const String getTasksByDateRange = 'get_tasks_by_date_range';
  static const String getOverdueTasks = 'get_overdue_tasks';
  static const String getPendingTasks = 'get_pending_tasks';
  static const String searchTasks = 'search_tasks';
  static const String getTaskStatistics = 'get_task_statistics';
  static const String getPlannedRecurringTasks = 'get_planned_recurring_tasks';
  static const String getTaskDetails = 'get_task_details';
  static const String getTaskCategories = 'get_task_categories';
  static const String getCategoryDetails = 'get_category_details';
  static const String getCategoryDefaultReminder =
      'get_category_default_reminder';

  static const String prepareCreateTask = 'prepare_create_task';
  static const String prepareUpdateTask = 'prepare_update_task';
  static const String prepareDeleteTask = 'prepare_delete_task';
  static const String prepareCompleteTask = 'prepare_complete_task';
  static const String prepareSnoozeTask = 'prepare_snooze_task';
  static const String prepareCreateNextTask = 'prepare_create_next_task';
  static const String prepareCompleteAndCreateNext =
      'prepare_complete_and_create_next_task';
  static const String prepareBatchCreateTasks = 'prepare_batch_create_tasks';
  static const String prepareBatchDeleteTasks = 'prepare_batch_delete_tasks';

  // 知识库查询工具
  static const String getKnowledgeCategories = 'get_knowledge_categories';
  static const String searchKnowledge = 'search_knowledge';
  static const String getKnowledgeDocument = 'get_knowledge_document';
  static const String getRelatedKnowledge = 'get_related_knowledge';
  static const String getAssetRelatedKnowledge = 'get_asset_related_knowledge';
  static const String getTaskRelatedKnowledge = 'get_task_related_knowledge';

  // 知识库写入预览工具
  static const String prepareCreateKnowledge = 'prepare_create_knowledge';
  static const String prepareUpdateKnowledge = 'prepare_update_knowledge';
  static const String prepareDeleteKnowledge = 'prepare_delete_knowledge';
  static const String prepareCreateTaskFromKnowledge =
      'prepare_create_task_from_knowledge';
  static const String prepareLinkKnowledgeToAsset =
      'prepare_link_knowledge_to_asset';
  static const String prepareLinkKnowledgeToTask =
      'prepare_link_knowledge_to_task';

  /// OpenAI `tools` 字段所需的函数声明。
  List<Map<String, dynamic>> get schemas => <Map<String, dynamic>>[
    _tool(
      getNameCurrentDatetime,
      '获取当前本地日期、时间、星期与时区。回答任何与"今天/明天/本周"相关的问题前都应先调用。',
      <String, dynamic>{},
    ),
    _tool(getTodayTasks, '查询今天的全部运维任务执行记录（含已完成、已延迟、已取消）。', <String, dynamic>{}),
    _tool(
      getTasksByDate,
      '查询指定日期（yyyy-MM-dd）的任务执行记录。',
      <String, dynamic>{'date': _stringProperty('日期，格式 yyyy-MM-dd')},
      required: <String>['date'],
    ),
    _tool(
      getTasksByDateRange,
      '查询指定日期区间内的任务执行记录，起止日期格式均为 yyyy-MM-dd，包含首尾两天。',
      <String, dynamic>{
        'start': _stringProperty('开始日期，格式 yyyy-MM-dd'),
        'end': _stringProperty('结束日期，格式 yyyy-MM-dd'),
      },
      required: <String>['start', 'end'],
    ),
    _tool(getOverdueTasks, '查询当前已逾期且尚未处理的运维任务。', <String, dynamic>{}),
    _tool(getPendingTasks, '查询全部未处理（待处理或已延迟）的运维任务。', <String, dynamic>{}),
    _tool(
      searchTasks,
      '按关键词搜索任务标题或描述，返回匹配的历史与待处理任务。',
      <String, dynamic>{'keyword': _stringProperty('搜索关键词')},
      required: <String>['keyword'],
    ),
    _tool(
      getTaskStatistics,
      '统计任务数量与完成情况。可选参数 start / end（yyyy-MM-dd）限定日期区间。',
      <String, dynamic>{
        'start': _stringProperty('开始日期，格式 yyyy-MM-dd，可选'),
        'end': _stringProperty('结束日期，格式 yyyy-MM-dd，可选'),
      },
    ),
    _tool(
      getPlannedRecurringTasks,
      '按重复规则推算指定区间内尚未生成执行记录的周期任务计划（planned_only=true）。',
      <String, dynamic>{
        'start': _stringProperty('开始日期，格式 yyyy-MM-dd'),
        'end': _stringProperty('结束日期，格式 yyyy-MM-dd'),
      },
      required: <String>['start', 'end'],
    ),
    _tool(
      getTaskDetails,
      '查询单条任务执行记录的详细字段（instance_id 由查询类工具返回）。'
      '修改、删除、完成、延迟前必须先调用本工具确认任务真实存在。',
      <String, dynamic>{'instance_id': _stringProperty('执行记录 ID')},
      required: <String>['instance_id'],
    ),
    _tool(
      getTaskCategories,
      '查询全部任务分类及其默认提醒策略。新增任务前应调用，用于匹配分类与计算默认提醒时间。',
      <String, dynamic>{},
    ),
    _tool(
      getCategoryDetails,
      '按分类 ID 或名称查询分类详情。',
      <String, dynamic>{'id_or_name': _stringProperty('分类 ID 或名称')},
      required: <String>['id_or_name'],
    ),
    _tool(
      getCategoryDefaultReminder,
      '以当前时间为基准，计算分类的默认提醒时间；无策略时返回 has_default_strategy=false。',
      <String, dynamic>{'id_or_name': _stringProperty('分类 ID 或名称')},
      required: <String>['id_or_name'],
    ),
    _tool(
      prepareCreateTask,
      '准备「新增任务」操作计划。用户未指定时间时自动使用分类默认策略；'
      '本工具只生成待确认计划，不会直接创建任务。',
      <String, dynamic>{
        'title': _stringProperty('任务标题'),
        'description': _stringProperty('任务描述，可选'),
        'category_id': _stringProperty('分类 ID，可选'),
        'category_name': _stringProperty('分类名称，可选'),
        'reminder_at': _stringProperty('提醒时间 yyyy-MM-dd HH:mm，用户明确指定时填写'),
        'repeat_type': _enumProperty(<String>[
          'none',
          'weekly',
          'monthly',
        ], '重复类型'),
        'repeat_rule': _objectProperty('重复规则：每周 {"weekday":1}，每月 {"day":15}'),
        'expires_at': _stringProperty('实际到期日期 yyyy-MM-dd，可选'),
        'advance_reminder_days': _integerProperty('提前提醒天数，可选'),
      },
      required: <String>['title'],
    ),
    _tool(
      prepareUpdateTask,
      '准备「修改任务」操作计划。scope=instance 仅改本次提醒时间；'
      'scope=series 修改任务定义（标题、描述、分类、重复规则等）。',
      <String, dynamic>{
        'instance_id': _stringProperty('执行记录 ID'),
        'title': _stringProperty('新标题，可选'),
        'description': _stringProperty('新描述，可选'),
        'category_id': _stringProperty('新分类 ID，可选'),
        'category_name': _stringProperty('新分类名称，可选'),
        'reminder_at': _stringProperty('新提醒时间 yyyy-MM-dd HH:mm，可选'),
        'repeat_type': _enumProperty(<String>[
          'none',
          'weekly',
          'monthly',
        ], '重复类型'),
        'repeat_rule': _objectProperty('重复规则：每周 {"weekday":1}，每月 {"day":15}'),
        'expires_at': _stringProperty('新的实际到期日期 yyyy-MM-dd，可选'),
        'advance_reminder_days': _integerProperty('新的提前提醒天数，可选'),
        'scope': _enumProperty(<String>['instance', 'series'], '修改范围'),
      },
      required: <String>['instance_id'],
    ),
    _tool(
      prepareDeleteTask,
      '准备「删除任务」操作计划。mode=cancel 取消本次、stop_repeat 停止后续周期、'
      'soft_delete 软删除任务并保留历史。',
      <String, dynamic>{
        'instance_id': _stringProperty('执行记录 ID'),
        'mode': _enumProperty(<String>[
          'cancel',
          'stop_repeat',
          'soft_delete',
        ], '删除方式'),
      },
      required: <String>['instance_id'],
    ),
    _tool(
      prepareCompleteTask,
      '准备「标记完成」操作计划。',
      <String, dynamic>{'instance_id': _stringProperty('执行记录 ID')},
      required: <String>['instance_id'],
    ),
    _tool(
      prepareSnoozeTask,
      '准备「延迟提醒」操作计划。option 支持 10m / 1h / 1w / 1month / 3month。',
      <String, dynamic>{
        'instance_id': _stringProperty('执行记录 ID'),
        'option': _enumProperty(<String>[
          '10m',
          '1h',
          '1w',
          '1month',
          '3month',
        ], '延迟选项'),
        'minutes': _integerProperty('以分钟表示的自定义延迟，可选'),
      },
      required: <String>['instance_id'],
    ),
    _tool(
      prepareCreateNextTask,
      '准备「生成下次待办」操作计划：创建一条独立的后续任务，不改变原任务状态。',
      <String, dynamic>{
        'instance_id': _stringProperty('执行记录 ID'),
        'reminder_at': _stringProperty('下一次提醒时间，可选（默认按分类策略计算）'),
        'expires_at': _stringProperty('新的实际到期日期，可选'),
        'advance_reminder_days': _integerProperty('提前提醒天数，可选'),
      },
      required: <String>['instance_id'],
    ),
    _tool(
      prepareCompleteAndCreateNext,
      '准备「完成并生成下次待办」组合操作计划，两个动作在同一事务内执行。',
      <String, dynamic>{
        'instance_id': _stringProperty('执行记录 ID'),
        'reminder_at': _stringProperty('下一次提醒时间，可选（默认按分类策略计算）'),
        'expires_at': _stringProperty('新的实际到期日期，可选'),
        'advance_reminder_days': _integerProperty('提前提醒天数，可选'),
      },
      required: <String>['instance_id'],
    ),
    _tool(
      prepareBatchCreateTasks,
      '准备批量新增任务计划，单次最多 20 条。tasks 为对象数组，字段同 prepare_create_task。',
      <String, dynamic>{
        'tasks': <String, dynamic>{
          'type': 'array',
          'description': '任务对象数组',
          'items': <String, dynamic>{
            'type': 'object',
            'properties': <String, dynamic>{
              'title': _stringProperty('任务标题'),
              'description': _stringProperty('任务描述，可选'),
              'category_id': _stringProperty('分类 ID，可选'),
              'category_name': _stringProperty('分类名称，可选'),
              'reminder_at': _stringProperty('提醒时间，可选'),
              'repeat_type': _enumProperty(<String>[
                'none',
                'weekly',
                'monthly',
              ], '重复类型'),
              'repeat_rule': _objectProperty('重复规则'),
            },
            'required': <String>['title'],
          },
        },
      },
      required: <String>['tasks'],
    ),
    _tool(
      prepareBatchDeleteTasks,
      '准备批量删除任务计划，单次最多 20 条。',
      <String, dynamic>{
        'instance_ids': <String, dynamic>{
          'type': 'array',
          'description': '执行记录 ID 列表',
          'items': <String, dynamic>{'type': 'string'},
        },
        'mode': _enumProperty(<String>[
          'cancel',
          'stop_repeat',
          'soft_delete',
        ], '删除方式'),
      },
      required: <String>['instance_ids'],
    ),
    _tool(
      getKnowledgeCategories,
      '查询运维知识库的分类树（含文档数量）。返回的分类 ID 可用于 search_knowledge 与 prepare_create_knowledge。',
      <String, dynamic>{},
    ),
    _tool(
      searchKnowledge,
      '搜索允许 AI 读取的知识文档，返回标题与摘要。只能检索用户明确开启「允许 AI 读取」的文档。',
      <String, dynamic>{
        'keyword': _stringProperty('关键词，可为空表示按分类浏览'),
        'category_id': _stringProperty('分类 ID，可选'),
        'document_type': _enumProperty(<String>[
          'note',
          'command',
          'script',
          'runbook',
          'incident',
          'tutorial',
          'reference',
          'checklist',
        ], '文档类型，可选'),
        'limit': _integerProperty('返回条数，最多 20'),
      },
    ),
    _tool(
      getKnowledgeDocument,
      '读取单篇允许 AI 读取的知识文档内容。若文档未开启 AI 读取，工具会返回错误，必须如实告知用户。',
      <String, dynamic>{'document_id': _stringProperty('文档 ID')},
      required: <String>['document_id'],
    ),
    _tool(
      getRelatedKnowledge,
      '查询与指定文档存在内部引用关系的其他可读文档。',
      <String, dynamic>{
        'document_id': _stringProperty('文档 ID'),
        'limit': _integerProperty('返回条数，默认 5'),
      },
      required: <String>['document_id'],
    ),
    _tool(
      getAssetRelatedKnowledge,
      '查询与某个 IT 资产关联且允许 AI 读取的知识文档。',
      <String, dynamic>{
        'asset_id': _stringProperty('资产 ID'),
        'limit': _integerProperty('返回条数，默认 5'),
      },
      required: <String>['asset_id'],
    ),
    _tool(
      getTaskRelatedKnowledge,
      '查询与某个任务关联且允许 AI 读取的知识文档。',
      <String, dynamic>{
        'task_id': _stringProperty('任务定义 ID'),
        'limit': _integerProperty('返回条数，默认 5'),
      },
      required: <String>['task_id'],
    ),
    _tool(
      prepareCreateKnowledge,
      '准备新增知识文档的操作计划。分类 ID 为空时归入「其他」；默认不允许 AI 读取。',
      <String, dynamic>{
        'title': _stringProperty('文档标题'),
        'content': _stringProperty('Markdown 正文'),
        'category_id': _stringProperty('分类 ID，可选'),
        'document_type': _enumProperty(<String>[
          'note',
          'command',
          'script',
          'runbook',
          'incident',
          'tutorial',
          'reference',
          'checklist',
        ], '文档类型，默认 note'),
        'summary': _stringProperty('摘要，可选'),
        'tags': <String, dynamic>{
          'type': 'array',
          'description': '标签列表，可选',
          'items': <String, dynamic>{'type': 'string'},
        },
        'ai_access_enabled': <String, dynamic>{
          'type': 'boolean',
          'description': '是否允许 AI 读取，默认 false',
        },
        'code_language': _stringProperty('代码语言，可选'),
      },
      required: <String>['title', 'content'],
    ),
    _tool(
      prepareUpdateKnowledge,
      '准备修改知识文档的操作计划。修改会生成新的历史版本。',
      <String, dynamic>{
        'document_id': _stringProperty('文档 ID'),
        'title': _stringProperty('新标题，可选'),
        'content': _stringProperty('新正文，可选'),
        'summary': _stringProperty('新摘要，可选'),
        'category_id': _stringProperty('新分类 ID，可选'),
        'tags': <String, dynamic>{
          'type': 'array',
          'description': '新标签列表，可选',
          'items': <String, dynamic>{'type': 'string'},
        },
      },
      required: <String>['document_id'],
    ),
    _tool(
      prepareDeleteKnowledge,
      '准备删除知识文档的操作计划（软删除，历史版本保留）。',
      <String, dynamic>{'document_id': _stringProperty('文档 ID')},
      required: <String>['document_id'],
    ),
    _tool(
      prepareCreateTaskFromKnowledge,
      '准备「根据知识文档创建运维任务」的操作计划，创建后自动建立任务关联。',
      <String, dynamic>{
        'document_id': _stringProperty('文档 ID'),
        'title': _stringProperty('任务标题，可选'),
        'description': _stringProperty('任务描述，可选'),
        'reminder_at': _stringProperty('提醒时间（ISO 格式），可选，默认明天同一时间'),
      },
      required: <String>['document_id'],
    ),
    _tool(
      prepareLinkKnowledgeToAsset,
      '准备「知识关联资产」的操作计划。relation_type 支持 reference / maintenance / deployment / incident / runbook / other。',
      <String, dynamic>{
        'document_id': _stringProperty('文档 ID'),
        'asset_id': _stringProperty('资产 ID'),
        'relation_type': _stringProperty('关联类型，可选'),
        'description': _stringProperty('关联说明，可选'),
      },
      required: <String>['document_id', 'asset_id'],
    ),
    _tool(
      prepareLinkKnowledgeToTask,
      '准备「知识关联任务」的操作计划。relation_type 支持 reference / runbook / incident / follow_up / other。',
      <String, dynamic>{
        'document_id': _stringProperty('文档 ID'),
        'task_id': _stringProperty('任务定义 ID'),
        'relation_type': _stringProperty('关联类型，可选'),
        'description': _stringProperty('关联说明，可选'),
      },
      required: <String>['document_id', 'task_id'],
    ),
  ];

  /// 执行工具调用，返回 JSON 字符串作为 `tool` 消息内容。
  Future<String> execute(String name, String rawArguments) async {
    try {
      final args = _decodeArguments(rawArguments);
      switch (name) {
        case getNameCurrentDatetime:
          return jsonEncode(await _queryService.currentDateTime());
        case getTodayTasks:
          return _taskList(await _queryService.todayTasks());
        case getTasksByDate:
          return _taskList(
            await _queryService.tasksByDate(_requireString(args, 'date')),
          );
        case getTasksByDateRange:
          return _taskList(
            await _queryService.tasksInRange(
              _requireString(args, 'start'),
              _requireString(args, 'end'),
            ),
          );
        case getOverdueTasks:
          return _taskList(await _queryService.overdueTasks());
        case getPendingTasks:
          return _taskList(await _queryService.pendingTasks());
        case searchTasks:
          return _taskList(
            await _queryService.searchTasks(_requireString(args, 'keyword')),
          );
        case getTaskStatistics:
          return jsonEncode(
            await _queryService.statistics(
              start: _optionalString(args, 'start'),
              end: _optionalString(args, 'end'),
            ),
          );
        case getPlannedRecurringTasks:
          return jsonEncode(
            await _queryService.plannedOccurrences(
              start: _requireString(args, 'start'),
              end: _requireString(args, 'end'),
            ),
          );
        case getTaskDetails:
          return jsonEncode(
            await _queryService.taskDetails(
              _requireString(args, 'instance_id'),
            ),
          );
        case getTaskCategories:
          return jsonEncode(await _queryService.categories());
        case getCategoryDetails:
          return jsonEncode(
            await _queryService.categoryDetails(
              _requireString(args, 'id_or_name'),
            ),
          );
        case getCategoryDefaultReminder:
          return jsonEncode(
            await _queryService.categoryDefaultReminder(
              _requireString(args, 'id_or_name'),
            ),
          );
        case prepareCreateTask:
          return await _prepare(
            AiOperationType.createTask,
            args,
            _validator.createTask,
          );
        case prepareUpdateTask:
          return await _prepare(
            AiOperationType.updateTask,
            args,
            _validator.updateTask,
          );
        case prepareDeleteTask:
          return await _prepare(
            AiOperationType.deleteTask,
            args,
            _validator.deleteTask,
          );
        case prepareCompleteTask:
          return await _prepare(
            AiOperationType.completeTask,
            args,
            _validator.completeTask,
          );
        case prepareSnoozeTask:
          return await _prepare(
            AiOperationType.snoozeTask,
            args,
            _validator.snoozeTask,
          );
        case prepareCreateNextTask:
          return await _prepare(
            AiOperationType.createNextTask,
            args,
            _validator.createNextTask,
          );
        case prepareCompleteAndCreateNext:
          return await _prepare(
            AiOperationType.completeAndCreateNext,
            args,
            _validator.completeAndCreateNext,
          );
        case prepareBatchCreateTasks:
          return await _prepare(
            AiOperationType.batchCreateTasks,
            args,
            _validator.batchCreateTasks,
          );
        case prepareBatchDeleteTasks:
          return await _prepare(
            AiOperationType.batchDeleteTasks,
            args,
            _validator.batchDeleteTasks,
          );
        case getKnowledgeCategories:
          return jsonEncode(await _requireKnowledgeQuery().categories());
        case searchKnowledge:
          return jsonEncode(
            await _requireKnowledgeQuery().search(
              keyword: _optionalString(args, 'keyword') ?? '',
              categoryId: _optionalString(args, 'category_id'),
              documentType: _optionalString(args, 'document_type'),
              limit: _optionalInt(args['limit']) ?? 8,
            ),
          );
        case getKnowledgeDocument:
          return jsonEncode(
            await _requireKnowledgeQuery().document(
              _requireString(args, 'document_id'),
            ),
          );
        case getRelatedKnowledge:
          return jsonEncode(
            await _requireKnowledgeQuery().related(
              _requireString(args, 'document_id'),
              limit: _optionalInt(args['limit']) ?? 5,
            ),
          );
        case getAssetRelatedKnowledge:
          return jsonEncode(
            await _requireKnowledgeQuery().forAsset(
              _requireString(args, 'asset_id'),
              limit: _optionalInt(args['limit']) ?? 5,
            ),
          );
        case getTaskRelatedKnowledge:
          return jsonEncode(
            await _requireKnowledgeQuery().forTask(
              _requireString(args, 'task_id'),
              limit: _optionalInt(args['limit']) ?? 5,
            ),
          );
        case prepareCreateKnowledge:
          return await _prepareKnowledge(
            AiOperationType.createKnowledge,
            args,
            _requireKnowledgeValidator().createKnowledge,
          );
        case prepareUpdateKnowledge:
          return await _prepareKnowledge(
            AiOperationType.updateKnowledge,
            args,
            _requireKnowledgeValidator().updateKnowledge,
          );
        case prepareDeleteKnowledge:
          return await _prepareKnowledge(
            AiOperationType.deleteKnowledge,
            args,
            _requireKnowledgeValidator().deleteKnowledge,
          );
        case prepareCreateTaskFromKnowledge:
          return await _prepareKnowledge(
            AiOperationType.createTaskFromKnowledge,
            args,
            _requireKnowledgeValidator().createTaskFromKnowledge,
          );
        case prepareLinkKnowledgeToAsset:
          return await _prepareKnowledge(
            AiOperationType.linkKnowledgeToAsset,
            args,
            _requireKnowledgeValidator().linkToAsset,
          );
        case prepareLinkKnowledgeToTask:
          return await _prepareKnowledge(
            AiOperationType.linkKnowledgeToTask,
            args,
            _requireKnowledgeValidator().linkToTask,
          );
        default:
          return jsonEncode(<String, dynamic>{'error': '不支持的工具：$name'});
      }
    } on AppException catch (error) {
      return jsonEncode(<String, dynamic>{
        'error': error.message,
        'detail': error.detail,
      });
    } on Object catch (error, stackTrace) {
      LoggerUtils.w('工具调用失败 $name：$error', stackTrace: stackTrace);
      return jsonEncode(<String, dynamic>{
        'error': '工具执行失败',
        'detail': error.toString(),
      });
    }
  }

  /// 生成待确认的操作计划。
  Future<String> _prepare(
    AiOperationType type,
    Map<String, dynamic> args,
    Future<Map<String, dynamic>> Function(Map<String, dynamic>) build,
  ) async {
    final context = _context;
    if (context == null) {
      throw const AppException(
        AppErrorType.validation,
        '当前对话未绑定操作上下文，无法生成操作计划',
      );
    }
    final payload = await build(args);
    final operation = await _operationService.createPlan(
      type: type,
      payload: payload,
      sessionId: context.sessionId,
      messageId: context.messageId,
    );
    return jsonEncode(<String, dynamic>{
      'operation_id': operation.id,
      'operation_type': type.wire,
      'operation_label': type.label,
      'status': operation.status.wire,
      'expires_at': DateTimeUtils.formatDateTime(operation.expiresAt),
      'preview': payload,
      'note': '已生成待确认操作计划，必须等待用户在界面点击确认后才会执行，禁止声称已完成',
    });
  }

  Future<String> _prepareKnowledge(
    AiOperationType type,
    Map<String, dynamic> args,
    Future<Map<String, dynamic>> Function(Map<String, dynamic>) build,
  ) async {
    final context = _context;
    if (context == null) {
      throw const AppException(
        AppErrorType.validation,
        '当前对话未绑定操作上下文，无法生成操作计划',
      );
    }
    final payload = await build(args);
    final operation = await _operationService.createPlan(
      type: type,
      payload: payload,
      sessionId: context.sessionId,
      messageId: context.messageId,
    );
    return jsonEncode(<String, dynamic>{
      'operation_id': operation.id,
      'operation_type': type.wire,
      'operation_label': type.label,
      'status': operation.status.wire,
      'expires_at': DateTimeUtils.formatDateTime(operation.expiresAt),
      'preview': payload['preview'] ?? payload,
      'note': '已生成待确认操作计划，必须等待用户在界面点击确认后才会写入知识库',
    });
  }

  AiKnowledgeQueryService _requireKnowledgeQuery() {
    final service = _knowledgeQueryService;
    if (service == null) {
      throw const AppException(AppErrorType.validation, '知识库查询服务不可用');
    }
    return service;
  }

  AiKnowledgeValidator _requireKnowledgeValidator() {
    final validator = _knowledgeValidator;
    if (validator == null) {
      throw const AppException(AppErrorType.validation, '知识库写入服务不可用');
    }
    return validator;
  }

  int? _optionalInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  String _taskList(List<Map<String, dynamic>> tasks) {
    return jsonEncode(<String, dynamic>{'count': tasks.length, 'tasks': tasks});
  }

  Map<String, dynamic> _decodeArguments(String raw) {
    if (raw.trim().isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) return decoded;
    return <String, dynamic>{};
  }

  String _requireString(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
    throw ArgumentError('缺少参数 $key');
  }

  String? _optionalString(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
    return null;
  }

  static Map<String, dynamic> _tool(
    String name,
    String description,
    Map<String, dynamic> properties, {
    List<String> required = const <String>[],
  }) {
    return <String, dynamic>{
      'type': 'function',
      'function': <String, dynamic>{
        'name': name,
        'description': description,
        'parameters': <String, dynamic>{
          'type': 'object',
          'properties': properties,
          'required': required,
          'additionalProperties': false,
        },
      },
    };
  }

  static Map<String, dynamic> _stringProperty(String description) {
    return <String, dynamic>{'type': 'string', 'description': description};
  }

  static Map<String, dynamic> _integerProperty(String description) {
    return <String, dynamic>{'type': 'integer', 'description': description};
  }

  static Map<String, dynamic> _enumProperty(
    List<String> values,
    String description,
  ) {
    return <String, dynamic>{
      'type': 'string',
      'enum': values,
      'description': description,
    };
  }

  static Map<String, dynamic> _objectProperty(String description) {
    return <String, dynamic>{
      'type': 'object',
      'description': description,
      'additionalProperties': true,
    };
  }
}
