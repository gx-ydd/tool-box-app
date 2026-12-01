import 'package:timezone/timezone.dart' as tz;

import '../../../../core/utils/logger_utils.dart';
import '../../data/models/repeat_type.dart';
import '../../data/models/task_definition.dart';

/// 周期任务时间计算服务。
///
/// 设计要点：
/// - 所有规则按任务创建时的时区计算，避免跨时区/夏令时导致时间漂移；
/// - 每月重复遇到不存在的日期时收敛到当月最后一天，后续月份仍按原始设定日期计算；
/// - 返回值统一为 UTC 时间。
class RecurrenceService {
  const RecurrenceService();

  /// 根据时区标识获取 [tz.Location]，非法时区回退到设备本地时区。
  tz.Location locationOf(String timezone) {
    try {
      return tz.getLocation(timezone);
    } on tz.LocationNotFoundException {
      LoggerUtils.w('未知时区 $timezone，回退到设备本地时区');
      return tz.local;
    }
  }

  /// 计算严格晚于 [after] 的下一次计划时间。
  ///
  /// 非周期任务或规则非法时返回 `null`。
  DateTime? nextOccurrence({
    required DateTime after,
    required RepeatType type,
    required RepeatRule? rule,
    required String timezone,
  }) {
    if (!type.isRecurring) return null;
    if (rule == null || !rule.isValid) return null;

    final location = locationOf(timezone);
    final current = tz.TZDateTime.from(after.toUtc(), location);

    switch (type) {
      case RepeatType.weekly:
        return _nextWeekly(current, rule.weekday!).toUtc();
      case RepeatType.monthly:
        return _nextMonthly(current, rule.dayOfMonth!).toUtc();
      case RepeatType.none:
        return null;
    }
  }

  tz.TZDateTime _nextWeekly(tz.TZDateTime current, int weekday) {
    var delta = (weekday - current.weekday) % 7;
    if (delta == 0) delta = 7;
    var candidate = tz.TZDateTime(
      current.location,
      current.year,
      current.month,
      current.day + delta,
      current.hour,
      current.minute,
    );
    // 夏令时切换可能导致候选时间早于当前时间，兜底再推一周。
    if (!candidate.isAfter(current)) {
      candidate = candidate.add(const Duration(days: 7));
    }
    return candidate;
  }

  tz.TZDateTime _nextMonthly(tz.TZDateTime current, int dayOfMonth) {
    for (var offset = 0; offset <= 24; offset++) {
      final candidate = monthlyCandidateAt(current, offset, dayOfMonth);
      if (candidate.isAfter(current)) return candidate;
    }
    // 理论上不会到达这里，兜底防止死循环影响调用方。
    return tz.TZDateTime(
      current.location,
      current.year + 2,
      current.month,
      current.day,
      current.hour,
      current.minute,
    );
  }

  /// 以 [base] 的年月为基准偏移 [monthOffset] 个月，并取当月第 [dayOfMonth] 天。
  ///
  /// 当月份不存在该日期时取当月最后一天，但不会影响后续月份的原始设定日期。
  tz.TZDateTime monthlyCandidateAt(
    tz.TZDateTime base,
    int monthOffset,
    int dayOfMonth,
  ) {
    final totalMonth = base.month - 1 + monthOffset;
    final year = base.year + (totalMonth - totalMonth % 12) ~/ 12;
    final month = totalMonth % 12 + 1;
    final lastDay = _daysInMonth(year, month);
    final day = dayOfMonth.clamp(1, lastDay);
    return tz.TZDateTime(
      base.location,
      year,
      month,
      day,
      base.hour,
      base.minute,
    );
  }

  /// 计算指定时间区间内的所有计划执行时间（含 [from]，含 [to]）。
  ///
  /// 用于 AI 查询"未来尚未生成执行记录的周期任务"。
  List<DateTime> occurrencesInRange({
    required TaskDefinition task,
    required DateTime fromUtc,
    required DateTime toUtc,
    int limit = 200,
  }) {
    final result = <DateTime>[];
    if (toUtc.isBefore(fromUtc)) return result;

    if (!task.isRecurring) {
      final start = task.initialReminderAt.toUtc();
      if (!start.isBefore(fromUtc) && !start.isAfter(toUtc)) {
        result.add(start);
      }
      return result;
    }

    var cursor = task.initialReminderAt.toUtc();
    var guard = 0;
    while (!cursor.isAfter(toUtc) && guard < limit) {
      guard++;
      if (!cursor.isBefore(fromUtc)) {
        result.add(cursor);
      }
      final next = nextOccurrence(
        after: cursor,
        type: task.repeatType,
        rule: task.repeatRule,
        timezone: task.timezone,
      );
      if (next == null) break;
      cursor = next;
    }
    return result;
  }

  static int _daysInMonth(int year, int month) {
    final normalizedYear = year + (month - 1) ~/ 12;
    final normalizedMonth = (month - 1) % 12 + 1;
    final firstOfNext = tz.TZDateTime.utc(
      normalizedYear,
      normalizedMonth + 1,
      1,
    );
    return firstOfNext.subtract(const Duration(days: 1)).day;
  }
}
