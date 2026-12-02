import 'package:intl/intl.dart';

/// 日期时间工具。
///
/// 约定：数据库统一存储 UTC 毫秒时间戳，展示前必须调用 [toLocal] 转换；
/// 所有涉及"自然月"的计算都按本地日历语义处理（1 月 31 日 + 1 个月 = 2 月最后一天）。
class DateTimeUtils {
  DateTimeUtils._();

  static const List<String> _weekdayNames = <String>[
    '周一',
    '周二',
    '周三',
    '周四',
    '周五',
    '周六',
    '周日',
  ];

  static final DateFormat _dateTimeFormatter = DateFormat('yyyy年M月d日 HH:mm');
  static final DateFormat _dateFormatter = DateFormat('yyyy-MM-dd');
  static final DateFormat _shortDateTimeFormatter = DateFormat('MM-dd HH:mm');
  static final DateFormat _timeFormatter = DateFormat('HH:mm');
  static final DateFormat _isoFormatter = DateFormat("yyyy-MM-dd'T'HH:mm:ss");

  /// 星期中文名，[weekday] 取 1(周一) ~ 7(周日)。
  static String weekdayLabel(int weekday) {
    final index = weekday.clamp(1, 7) - 1;
    return _weekdayNames[index];
  }

  /// 星期短标签，用于每周重复规则选择器。
  static String weekdayShortLabel(int weekday) =>
      weekdayLabel(weekday).substring(1);

  static String formatDateTime(DateTime value) =>
      _dateTimeFormatter.format(value.toLocal());

  static String formatShortDateTime(DateTime value) =>
      _shortDateTimeFormatter.format(value.toLocal());

  static String formatDate(DateTime value) =>
      _dateFormatter.format(value.toLocal());

  static String formatTime(DateTime value) =>
      _timeFormatter.format(value.toLocal());

  static String formatIsoLocal(DateTime value) =>
      _isoFormatter.format(value.toLocal());

  static DateTime startOfDay(DateTime value) {
    final local = value.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  static DateTime endOfDay(DateTime value) {
    final local = value.toLocal();
    return DateTime(local.year, local.month, local.day, 23, 59, 59, 999);
  }

  static bool isSameDay(DateTime a, DateTime b) {
    final left = a.toLocal();
    final right = b.toLocal();
    return left.year == right.year &&
        left.month == right.month &&
        left.day == right.day;
  }

  /// 指定年月的天数，兼容闰年与跨年。
  static int daysInMonth(int year, int month) {
    final normalizedYear = year + (month - 1) ~/ 12;
    final normalizedMonth = (month - 1) % 12 + 1;
    return DateTime(normalizedYear, normalizedMonth + 1, 0).day;
  }

  /// 自然月加法，日期不存在时收敛到当月最后一天。
  ///
  /// 例如：1 月 31 日 + 1 个月 = 2 月 28/29 日；3 月 31 日 + 3 个月 = 6 月 30 日。
  static DateTime addMonths(DateTime base, int months) {
    final totalMonth = base.month - 1 + months;
    final year = base.year + (totalMonth - totalMonth % 12) ~/ 12;
    final month = totalMonth % 12 + 1;
    final lastDay = daysInMonth(year, month);
    final day = base.day.clamp(1, lastDay);
    return DateTime(
      year,
      month,
      day,
      base.hour,
      base.minute,
      base.second,
      base.millisecond,
    );
  }

  /// 自然日加法（保留时分秒），按本地日历推进，跨夏令时不会漂移小时。
  static DateTime addDays(DateTime base, int days) {
    final local = base.toLocal();
    return DateTime(
      local.year,
      local.month,
      local.day + days,
      local.hour,
      local.minute,
      local.second,
      local.millisecond,
    );
  }

  /// 自然年加法，2 月 29 日 + 1 年收敛到 2 月 28 日。
  static DateTime addYears(DateTime base, int years) =>
      addMonths(base, years * 12);

  /// 本地自然日的稳定键值，例如 `2026-12-01`，用于分组与折叠状态记录。
  static String dateKey(DateTime value) => formatDate(value);

  /// 两个时间之间的自然日差值（以本地日历为准，忽略时分）。
  static int daysBetween(DateTime from, DateTime to) {
    final start = startOfDay(from);
    final end = startOfDay(to);
    // 用 UTC 构造同一天，避免夏令时导致相差不足 24 小时被截断。
    final startUtc = DateTime.utc(start.year, start.month, start.day);
    final endUtc = DateTime.utc(end.year, end.month, end.day);
    return endUtc.difference(startUtc).inDays;
  }

  /// 将时间设置为当天的指定时分（秒、毫秒归零）。
  static DateTime atTime(DateTime day, int hour, int minute) {
    final local = day.toLocal();
    return DateTime(local.year, local.month, local.day, hour, minute);
  }

  /// 人性化相对时间描述，例如「逾期 2 小时 15 分钟」「3 小时后」。
  static String relativeLabel(DateTime target, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final diff = target.difference(current);
    final isPast = diff.isNegative;
    final abs = diff.abs();
    final text = durationLabel(abs);
    if (text.isEmpty) return '刚刚';
    return isPast ? '逾期 $text' : '$text后';
  }

  /// 将时长格式化为中文描述。
  static String durationLabel(Duration duration) {
    final abs = duration.abs();
    if (abs.inMinutes < 1) return '不到 1 分钟';
    if (abs.inHours < 1) return '${abs.inMinutes} 分钟';
    if (abs.inDays < 1) {
      final hours = abs.inHours;
      final minutes = abs.inMinutes % 60;
      return minutes == 0 ? '$hours 小时' : '$hours 小时 $minutes 分钟';
    }
    final days = abs.inDays;
    final hours = abs.inHours % 24;
    if (hours == 0) return '$days 天';
    return '$days 天 $hours 小时';
  }

  /// UTC 毫秒时间戳。
  static int toUtcMs(DateTime value) => value.toUtc().millisecondsSinceEpoch;

  /// 从 UTC 毫秒时间戳还原为 UTC [DateTime]。
  static DateTime fromUtcMs(int value) =>
      DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
}
