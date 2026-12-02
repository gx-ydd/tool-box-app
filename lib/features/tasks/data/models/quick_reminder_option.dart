import '../../../../core/utils/date_time_utils.dart';

/// 任务录入与「生成下次待办」共用的快捷提醒选项。
///
/// 时间基准为执行操作时的当前时间；月/年按自然月、自然年计算。
enum QuickReminderOption {
  tomorrow('明天', 1, 0),
  oneWeek('1 星期后', 0, 1),
  oneMonth('1 个月后', 0, 1),
  threeMonths('3 个月后', 0, 3),
  sixMonths('6 个月后', 0, 6),
  oneYear('1 年后', 0, 12);

  const QuickReminderOption(this.label, this.days, this.months);

  final String label;
  final int days;
  final int months;

  /// 以 [from] 为基准计算提醒时间（保留运行时时分）。
  DateTime resolve(DateTime from) {
    final base = from.toLocal();
    if (days > 0) return DateTimeUtils.addDays(base, days);
    return DateTimeUtils.addMonths(base, months);
  }
}
