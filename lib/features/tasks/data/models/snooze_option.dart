import '../../../../core/utils/date_time_utils.dart';

/// 延迟提醒选项。
///
/// 延迟时间以用户执行延迟操作的实际时间为基准；
/// 1 个月 / 3 个月按自然月计算（例如 1 月 31 日 + 1 个月 = 2 月最后一天），
/// 而不是固定 30 / 90 天。
enum SnoozeOption {
  tenMinutes('10 分钟后', Duration(minutes: 10)),
  oneHour('1 小时后', Duration(hours: 1)),
  oneWeek('1 星期后', Duration(days: 7)),
  oneMonth('1 个月后', null),
  threeMonths('3 个月后', null);

  const SnoozeOption(this.label, this.fixedDuration);

  final String label;

  /// 固定时长；按月延迟时为 `null`，由 [resolve] 单独计算。
  final Duration? fixedDuration;

  /// 计算延迟后的提醒时间。
  DateTime resolve(DateTime from) {
    final base = from.toLocal();
    switch (this) {
      case SnoozeOption.tenMinutes:
      case SnoozeOption.oneHour:
      case SnoozeOption.oneWeek:
        return base.add(fixedDuration!);
      case SnoozeOption.oneMonth:
        return DateTimeUtils.addMonths(base, 1);
      case SnoozeOption.threeMonths:
        return DateTimeUtils.addMonths(base, 3);
    }
  }
}
