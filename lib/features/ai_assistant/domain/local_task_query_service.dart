import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/services/timezone_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../tasks/data/models/task_definition.dart';
import '../../tasks/data/models/task_instance.dart';
import '../../tasks/data/models/task_query.dart';
import '../../tasks/data/repositories/task_repository.dart';
import '../../tasks/domain/services/recurrence_service.dart';

/// 本地任务查询服务。
///
/// 为 AI 提供"只读"的任务数据访问能力：
/// - 只返回当前问题所需的结构化数据，不发送整库内容；
/// - 未来尚未生成执行记录的周期任务通过重复规则实时推导。
class LocalTaskQueryService {
  LocalTaskQueryService({
    required TaskRepository repository,
    required RecurrenceService recurrenceService,
    required TimezoneService timezoneService,
  }) : _repository = repository,
       _recurrenceService = recurrenceService,
       _timezoneService = timezoneService;

  final TaskRepository _repository;
  final RecurrenceService _recurrenceService;
  final TimezoneService _timezoneService;

  Future<Map<String, dynamic>> currentDateTime() async {
    final now = DateTime.now();
    return <String, dynamic>{
      'now': DateTimeUtils.formatDateTime(now),
      'date': DateTimeUtils.formatDate(now),
      'time': DateTimeUtils.formatTime(now),
      'weekday': DateTimeUtils.weekdayLabel(now.weekday),
      'timezone': _timezoneService.name,
      'utc_offset_minutes': now.timeZoneOffset.inMinutes,
    };
  }

  Future<List<Map<String, dynamic>>> todayTasks() async {
    final now = DateTime.now();
    return _tasksBetween(
      DateTimeUtils.startOfDay(now),
      DateTimeUtils.endOfDay(now),
    );
  }

  Future<List<Map<String, dynamic>>> tasksByDate(String date) async {
    final parsed = _parseDate(date);
    final dayStart = DateTime(parsed.year, parsed.month, parsed.day);
    final dayEnd = DateTime(
      parsed.year,
      parsed.month,
      parsed.day,
      23,
      59,
      59,
      999,
    );
    return _tasksBetween(dayStart, dayEnd);
  }

  Future<List<Map<String, dynamic>>> tasksInRange(
    String start,
    String end,
  ) async {
    final from = _parseDate(start);
    final to = _parseDate(end);
    if (to.isBefore(from)) {
      throw const AppException(AppErrorType.validation, '结束日期不能早于开始日期');
    }
    final toEnd = DateTime(to.year, to.month, to.day, 23, 59, 59, 999);
    return _tasksBetween(DateTime(from.year, from.month, from.day), toEnd);
  }

  Future<List<Map<String, dynamic>>> overdueTasks() async {
    final now = DateTime.now();
    final open = await _repository.openInstances();
    return open
        .where((instance) => instance.isOverdue(now: now))
        .map(_serialize)
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> pendingTasks() async {
    final open = await _repository.openInstances();
    return open.map(_serialize).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> searchTasks(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return const <Map<String, dynamic>>[];
    final results = await _repository.search(trimmed, limit: 50);
    return results.map(_serialize).toList(growable: false);
  }

  /// 任务统计：数量、完成率等。
  Future<Map<String, dynamic>> statistics({String? start, String? end}) async {
    final from = start == null ? null : _parseDate(start);
    final to = end == null ? null : _parseDate(end);
    final counts = await _repository.countByStatus(
      from: from,
      to: to == null ? null : DateTimeUtils.endOfDay(to),
    );
    final stats = await _repository.stats();

    final completed = counts[TaskStatus.completed.wire] ?? 0;
    final cancelled = counts[TaskStatus.cancelled.wire] ?? 0;
    final pending =
        (counts[TaskStatus.pending.wire] ?? 0) +
        (counts[TaskStatus.snoozed.wire] ?? 0);
    final effectiveTotal = completed + pending;

    return <String, dynamic>{
      'range': <String, dynamic>{
        'start': start == null ? null : DateTimeUtils.formatDate(from!),
        'end': end == null ? null : DateTimeUtils.formatDate(to!),
      },
      'total_instances': counts.values.fold<int>(
        0,
        (sum, value) => sum + value,
      ),
      'pending': pending,
      'completed': completed,
      'cancelled': cancelled,
      'completion_rate': effectiveTotal == 0
          ? 0
          : double.parse((completed / effectiveTotal).toStringAsFixed(2)),
      'today': <String, dynamic>{
        'pending': stats.pendingToday,
        'overdue': stats.overdue,
        'completed': stats.completedToday,
      },
    };
  }

  /// 未来尚未生成执行记录的周期任务。
  ///
  /// 用于回答"下个月有哪些周期性任务"之类的问题，
  /// 计算结果会标注 `planned_only: true`，提醒模型不要当作已生成记录。
  Future<Map<String, dynamic>> plannedOccurrences({
    required String start,
    required String end,
  }) async {
    final fromDay = _parseDate(start);
    final toDay = _parseDate(end);
    final from = DateTime(fromDay.year, fromDay.month, fromDay.day);
    final to = DateTime(toDay.year, toDay.month, toDay.day, 23, 59, 59, 999);

    final definitions = await _repository.activeRecurringDefinitions();
    final now = DateTime.now();
    final planned = <Map<String, dynamic>>[];

    // 一次性取出区间内已有记录，避免逐个任务重复查询。
    final existing = await _repository.between(
      from.subtract(const Duration(days: 1)),
      to.add(const Duration(days: 1)),
    );
    final existingByTask = <String, Set<int>>{};
    for (final instance in existing) {
      existingByTask
          .putIfAbsent(instance.taskId, () => <int>{})
          .add(DateTimeUtils.toUtcMs(instance.scheduledAt));
    }

    for (final definition in definitions) {
      final existingKeys = existingByTask[definition.id] ?? const <int>{};

      final occurrences = _recurrenceService.occurrencesInRange(
        task: definition,
        fromUtc: from.toUtc(),
        toUtc: to.toUtc(),
      );

      for (final occurrence in occurrences) {
        if (occurrence.isBefore(now)) continue;
        if (existingKeys.contains(DateTimeUtils.toUtcMs(occurrence))) continue;
        planned.add(<String, dynamic>{
          'task_id': definition.id,
          'title': definition.title,
          'planned_at': DateTimeUtils.formatDateTime(occurrence),
          'repeat_type': definition.repeatType.wire,
          'repeat_label': definition.repeatLabel,
          'planned_only': true,
        });
      }
    }

    planned.sort(
      (a, b) =>
          (a['planned_at'] as String).compareTo(b['planned_at'] as String),
    );
    return <String, dynamic>{
      'range': <String, dynamic>{
        'start': DateTimeUtils.formatDate(from),
        'end': DateTimeUtils.formatDate(to),
      },
      'planned_tasks': planned,
      'note': 'planned_only 为按重复规则推算、尚未生成执行记录的计划任务',
    };
  }

  /// 降级方案使用的本地任务上下文摘要。
  ///
  /// 当模型不支持 Tool Calling 时，将本摘要注入系统提示词。
  Future<String> buildContextSummary() async {
    final now = DateTime.now();
    final today = await todayTasks();
    final overdue = await overdueTasks();
    final stats = await _repository.stats();

    final buffer = StringBuffer()
      ..writeln(
        '当前时间：${DateTimeUtils.formatDateTime(now)} '
        '(${DateTimeUtils.weekdayLabel(now.weekday)}，时区 ${_timezoneService.name})',
      )
      ..writeln(
        '今日待处理 ${stats.pendingToday} 条，逾期 ${stats.overdue} 条，'
        '今日已完成 ${stats.completedToday} 条。',
      );

    buffer.writeln('今日任务（含已完成）：');
    if (today.isEmpty) {
      buffer.writeln('- 无');
    } else {
      for (final item in today) {
        buffer.writeln(
          '- ${item['remind_at']} | ${item['title']} | ${item['status_label']}'
          '${item['repeat_type'] == 'none' ? '' : ' | 重复:${item['repeat_type']}'}',
        );
      }
    }

    buffer.writeln('逾期任务：');
    if (overdue.isEmpty) {
      buffer.writeln('- 无');
    } else {
      for (final item in overdue.take(20)) {
        buffer.writeln('- ${item['remind_at']} | ${item['title']}');
      }
    }

    buffer.writeln('说明：以上为本地数据库中的真实任务，未列出的任务即不存在。');
    return buffer.toString();
  }

  Future<List<Map<String, dynamic>>> _tasksBetween(
    DateTime from,
    DateTime to,
  ) async {
    final instances = await _repository.between(from, to, limit: 200);
    return instances.map(_serialize).toList(growable: false);
  }

  Map<String, dynamic> _serialize(TaskInstance instance) {
    return <String, dynamic>{
      'instance_id': instance.id,
      'task_id': instance.taskId,
      'title': instance.titleSnapshot,
      'description': instance.descriptionSnapshot,
      'planned_at': DateTimeUtils.formatDateTime(instance.scheduledAt),
      'remind_at': DateTimeUtils.formatDateTime(instance.reminderAt),
      'status': instance.status.wire,
      'status_label': instance.status.label,
      'repeat_type': instance.repeatType.wire,
      'snooze_count': instance.snoozeCount,
      'completed_at': instance.completedAt == null
          ? null
          : DateTimeUtils.formatDateTime(instance.completedAt!),
      'overdue': instance.isOverdue(),
    };
  }

  DateTime _parseDate(String raw) {
    final parsed = DateTime.tryParse(raw.trim());
    if (parsed == null) {
      throw AppException(
        AppErrorType.validation,
        '日期格式不正确（应为 yyyy-MM-dd）：$raw',
      );
    }
    return parsed.toLocal();
  }

  /// 供 UI 直接复用：活跃任务定义（含周期规则）。
  Future<List<TaskDefinition>> activeDefinitions() =>
      _repository.activeDefinitions();

  /// 供 UI 复用：全部任务统计。
  Future<TaskStats> stats() => _repository.stats();
}
