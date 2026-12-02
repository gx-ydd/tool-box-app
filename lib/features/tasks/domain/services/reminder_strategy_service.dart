import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../data/models/task_category.dart';

/// 提醒策略服务：把「分类默认策略 / 真实到期时间」换算为具体提醒时间。
///
/// 约定：
/// - 基准时间使用本地时间，结果也是本地时间，调用方入库前统一转 UTC；
/// - 自然月/自然年计算全部委托给 [DateTimeUtils]，正确处理月末与闰年；
/// - 分类默认提醒只是录入建议，绝不等于真实到期时间。
class ReminderStrategyService {
  const ReminderStrategyService();

  /// 根据分类策略计算提醒时间；未配置策略时返回 `null`（需要用户手动选择）。
  DateTime? defaultReminderAt(TaskCategory? category, {DateTime? base}) {
    if (category == null) return null;
    if (!category.hasDefaultStrategy) return null;
    final from = base ?? DateTime.now();
    final shifted = category.defaultReminderUnit.apply(
      from,
      category.defaultReminderValue!,
    );
    if (shifted == null) return null;
    return DateTimeUtils.atTime(
      shifted,
      category.defaultReminderHour,
      category.defaultReminderMinute,
    );
  }

  /// 与 [defaultReminderAt] 相同，但没有策略时抛出可直接展示的校验错误。
  DateTime requireDefaultReminderAt(TaskCategory? category, {DateTime? base}) {
    final reminder = defaultReminderAt(category, base: base);
    if (reminder == null) {
      throw AppException(
        AppErrorType.validation,
        '分类「${category?.name ?? '未分类'}」没有默认提醒策略，请手动选择提醒时间',
      );
    }
    return reminder;
  }

  /// 根据真实到期时间与提前天数计算提醒时间。
  ///
  /// 例如到期 2027-03-01、提前 7 天、09:00 → 2027-02-22 09:00。
  DateTime reminderForExpiry({
    required DateTime expiresAt,
    required int advanceDays,
    int hour = 9,
    int minute = 0,
  }) {
    final advanced = DateTimeUtils.addDays(expiresAt, -advanceDays.abs());
    return DateTimeUtils.atTime(advanced, hour, minute);
  }

  /// 「生成下次待办」使用的下一次提醒时间。
  ///
  /// [base] 为计算基准（本次完成时间或当前操作时间）。
  DateTime nextReminder({
    required TaskCategory? category,
    required DateTime base,
  }) {
    return requireDefaultReminderAt(category, base: base);
  }
}
