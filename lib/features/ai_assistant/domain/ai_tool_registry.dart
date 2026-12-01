import 'dart:convert';

import '../../../core/utils/logger_utils.dart';
import 'local_task_query_service.dart';

/// 供 AI 调用的本地工具注册表。
///
/// 每个工具只访问本地 SQLite，且仅返回当前问题需要的数据；
/// 模型通过标准 OpenAI Tool Calling 协议发起调用。
class AiToolRegistry {
  AiToolRegistry({required LocalTaskQueryService queryService})
    : _queryService = queryService;

  final LocalTaskQueryService _queryService;

  static const String getNameCurrentDatetime = 'get_current_datetime';
  static const String getTodayTasks = 'get_today_tasks';
  static const String getTasksByDate = 'get_tasks_by_date';
  static const String getTasksByDateRange = 'get_tasks_by_date_range';
  static const String getOverdueTasks = 'get_overdue_tasks';
  static const String getPendingTasks = 'get_pending_tasks';
  static const String searchTasks = 'search_tasks';
  static const String getTaskStatistics = 'get_task_statistics';
  static const String getPlannedRecurringTasks = 'get_planned_recurring_tasks';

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
      '统计任务数量与完成情况。可选参数 start / end（yyyy-MM-dd）限定日期区间，不传则为全部数据。',
      <String, dynamic>{
        'start': _stringProperty('开始日期，格式 yyyy-MM-dd，可选'),
        'end': _stringProperty('结束日期，格式 yyyy-MM-dd，可选'),
      },
    ),
    _tool(
      getPlannedRecurringTasks,
      '按重复规则推算指定区间内尚未生成执行记录的周期任务计划（planned_only=true）。'
      '用于回答"下个月有哪些周期性任务"这类问题。',
      <String, dynamic>{
        'start': _stringProperty('开始日期，格式 yyyy-MM-dd'),
        'end': _stringProperty('结束日期，格式 yyyy-MM-dd'),
      },
      required: <String>['start', 'end'],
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
          final date = _requireString(args, 'date');
          return _taskList(await _queryService.tasksByDate(date));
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
        default:
          return jsonEncode(<String, dynamic>{'error': '不支持的工具：$name'});
      }
    } on Object catch (error, stackTrace) {
      LoggerUtils.w('工具调用失败 $name：$error', stackTrace: stackTrace);
      return jsonEncode(<String, dynamic>{
        'error': '工具执行失败',
        'detail': error.toString(),
      });
    }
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
}
