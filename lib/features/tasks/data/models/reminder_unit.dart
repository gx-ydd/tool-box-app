import '../../../../core/utils/date_time_utils.dart';

/// 分类默认提醒策略的时间单位。
///
/// 所有计算都基于本地日历语义：1 个月 = 自然月，1 年 = 自然年，
/// 遇到月末/闰年时由 [DateTimeUtils] 收敛到当月最后一天。
enum ReminderUnit {
  day('day', '天'),
  week('week', '星期'),
  month('month', '个月'),
  year('year', '年'),
  none('none', '不设置');

  const ReminderUnit(this.wire, this.label);

  /// 持久化字符串。
  final String wire;

  /// 界面展示文案。
  final String label;

  static ReminderUnit fromWire(String? value) {
    return ReminderUnit.values.firstWhere(
      (unit) => unit.wire == value,
      orElse: () => ReminderUnit.none,
    );
  }

  /// 是否配置了默认提醒。
  bool get isActive => this != ReminderUnit.none;

  /// 以 [base] 为基准计算偏移后的时间；未配置策略时返回 `null`。
  DateTime? apply(DateTime base, int value) {
    if (!isActive || value <= 0) return null;
    switch (this) {
      case ReminderUnit.day:
        return DateTimeUtils.addDays(base, value);
      case ReminderUnit.week:
        return DateTimeUtils.addDays(base, value * 7);
      case ReminderUnit.month:
        return DateTimeUtils.addMonths(base, value);
      case ReminderUnit.year:
        return DateTimeUtils.addYears(base, value);
      case ReminderUnit.none:
        return null;
    }
  }

  /// 策略描述，例如「3 个月后」。
  String describe(int value) {
    if (!isActive) return '手动选择提醒时间';
    return '$value $label后';
  }
}
