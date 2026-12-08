import 'package:intl/intl.dart';

import '../../l10n/generated/app_localizations.dart';
import '../localization/app_l10n.dart';

/// 日期时间工具。
///
/// 约定：数据库统一存储 UTC 毫秒时间戳，展示前必须调用 [toLocal] 转换；
/// 所有涉及"自然月"的计算都按本地日历语义处理（1 月 31 日 + 1 个月 = 2 月最后一天）。
///
/// 格式化按当前生效语言输出：
/// - 中文：`2026年12月8日 星期二`；
/// - 英文：`Dec 8, 2026 Tuesday`。
/// 12/24 小时制**跟随系统设置**（[use24HourFormat]），不按语言硬编码。
/// 数据库存储的时间、时区、TOTP 计算一律不受影响，这里只影响展示。
class DateTimeUtils {
  DateTimeUtils._();

  /// 系统是否使用 24 小时制。
  ///
  /// 由 `MaterialApp.builder` 从 `MediaQuery.alwaysUse24HourFormat` 同步，
  /// 避免各处重复读取，也避免测试环境缺少 MediaQuery 时报错。
  static bool use24HourFormat = true;

  /// 技术场景固定格式（备份文件名、ISO 文本），与语言无关。
  static final DateFormat _isoFormatter = DateFormat("yyyy-MM-dd'T'HH:mm:ss");

  /// 自然日身份键：**必须是稳定格式**，不能跟随语言变化，
  /// 否则分组折叠状态、去重逻辑会随语言切换而失效。
  static final DateFormat _dayKeyFormatter = DateFormat('yyyy-MM-dd');

  static final Map<String, DateFormat> _cache = <String, DateFormat>{};

  /// intl 的 locale 名称。
  ///
  /// 英文固定用 `en_US`：intl 内置其日期数据，无需初始化，
  /// 服务层（通知、日志、AI 提示）在纯 Dart 环境也能安全格式化；
  /// 中文用 `zh_CN`，由 `main()` 在启动时预加载。
  static String get _localeName =>
      AppL10n.locale.toLanguageTag().startsWith('zh') ? 'zh_CN' : 'en_US';

  /// 取得（并缓存）日期格式化器。
  ///
  /// 中文模式全部是数字与固定汉字，不依赖 intl 的语言数据；
  /// 英文模式使用 `en_US`（intl 内置数据），因此在纯 Dart 服务层、
  /// 单元测试与后台通知里都不会抛 `LocaleDataException`。
  static DateFormat _format(String pattern, {bool needsLocaleText = false}) {
    // 中文的日期/时间模式只含数字与固定汉字，不需要 intl 的中文语言数据；
    // 只有出现 AM/PM 之类语言相关文本时才必须带 locale。
    final useLocale = _localeName != 'zh_CN' || needsLocaleText;
    final locale = useLocale ? _localeName : null;
    final key = '${locale ?? 'default'}|$pattern';
    return _cache.putIfAbsent(
      key,
      () => locale == null ? DateFormat(pattern) : DateFormat(pattern, locale),
    );
  }

  static String _datePattern(String localeName) =>
      localeName == 'zh_CN' ? 'yyyy年M月d日' : 'MMM d, yyyy';

  static String _shortDatePattern(String localeName) =>
      localeName == 'zh_CN' ? 'M月d日' : 'MMM d';

  /// 取文案资源：Widget 内显式传入 `context.l10n` 可保证随语言即时刷新；
  /// 服务层/通知不传，回退到当前生效语言。
  static AppLocalizations _strings(AppLocalizations? l10n) =>
      l10n ?? AppL10n.strings;

  static String _localeNameOf(AppLocalizations strings) =>
      strings.localeName.startsWith('zh') ? 'zh_CN' : 'en_US';

  /// 星期全名，[weekday] 取 1(周一) ~ 7(周日)：`星期二` / `Tuesday`。
  ///
  /// 名称来自 ARB 资源而不是 intl 的 locale 数据：服务层与单元测试
  /// 不需要提前 `initializeDateFormatting`，也不会因缺数据抛异常。
  static String weekdayLabel(int weekday, {AppLocalizations? l10n}) {
    final strings = _strings(l10n);
    switch (weekday.clamp(1, 7)) {
      case DateTime.monday:
        return strings.weekdayMonday;
      case DateTime.tuesday:
        return strings.weekdayTuesday;
      case DateTime.wednesday:
        return strings.weekdayWednesday;
      case DateTime.thursday:
        return strings.weekdayThursday;
      case DateTime.friday:
        return strings.weekdayFriday;
      case DateTime.saturday:
        return strings.weekdaySaturday;
      default:
        return strings.weekdaySunday;
    }
  }

  /// 星期窄标签，用于每周重复规则选择器：`二` / `Tue`。
  static String weekdayShortLabel(int weekday, {AppLocalizations? l10n}) {
    final strings = _strings(l10n);
    switch (weekday.clamp(1, 7)) {
      case DateTime.monday:
        return strings.weekdayMondayShort;
      case DateTime.tuesday:
        return strings.weekdayTuesdayShort;
      case DateTime.wednesday:
        return strings.weekdayWednesdayShort;
      case DateTime.thursday:
        return strings.weekdayThursdayShort;
      case DateTime.friday:
        return strings.weekdayFridayShort;
      case DateTime.saturday:
        return strings.weekdaySaturdayShort;
      default:
        return strings.weekdaySundayShort;
    }
  }

  static String formatDateTime(DateTime value, {AppLocalizations? l10n}) {
    final strings = _strings(l10n);
    final local = value.toLocal();
    return '${_format(_datePattern(_localeNameOf(strings))).format(local)} '
        '${formatTime(local)}';
  }

  static String formatShortDateTime(DateTime value, {AppLocalizations? l10n}) {
    final strings = _strings(l10n);
    final local = value.toLocal();
    return '${_format(_shortDatePattern(_localeNameOf(strings))).format(local)} '
        '${formatTime(local)}';
  }

  static String formatDate(DateTime value, {AppLocalizations? l10n}) => _format(
    _datePattern(_localeNameOf(_strings(l10n))),
  ).format(value.toLocal());

  /// 月日（不含年份）：`12月1日` / `Dec 1`。
  static String formatMonthDay(DateTime value, {AppLocalizations? l10n}) =>
      _format(
        _shortDatePattern(_localeNameOf(_strings(l10n))),
      ).format(value.toLocal());

  static String formatTime(DateTime value) {
    final local = value.toLocal();
    // 12 小时制的 AM/PM 属于语言相关文本，中文走 intl 的中文数据
    // （运行时已由 main 预加载），其余语言使用 en_US 内置数据。
    return _format(
      use24HourFormat ? 'HH:mm' : 'h:mm a',
      needsLocaleText: !use24HourFormat,
    ).format(local);
  }

  /// 技术用 ISO 文本（本地时区），用于 AI 提示与诊断，不做本地化。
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
  static String dateKey(DateTime value) =>
      _dayKeyFormatter.format(value.toLocal());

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
  ///
  /// 语言取当前生效语言（[AppL10n]），因此通知、卡片、详情页共用一套规则。
  static String relativeLabel(DateTime target, {DateTime? now}) {
    final l10n = AppL10n.strings;
    final current = now ?? DateTime.now();
    final diff = target.difference(current);
    final isPast = diff.isNegative;
    final abs = diff.abs();
    final text = durationLabel(abs);
    if (text.isEmpty) return l10n.relativeJustNow;
    return isPast ? l10n.relativeOverdue(text) : l10n.relativeAfter(text);
  }

  /// 将时长格式化为可读描述（数量与单位由 ARB 资源决定）。
  static String durationLabel(Duration duration) {
    final l10n = AppL10n.strings;
    final abs = duration.abs();
    if (abs.inMinutes < 1) return l10n.durationLessThanMinute;
    if (abs.inHours < 1) return l10n.durationMinutes(abs.inMinutes);
    if (abs.inDays < 1) {
      final hours = abs.inHours;
      final minutes = abs.inMinutes % 60;
      return minutes == 0
          ? l10n.durationHours(hours)
          : l10n.durationHoursMinutes(hours, minutes);
    }
    final days = abs.inDays;
    final hours = abs.inHours % 24;
    if (hours == 0) return l10n.durationDays(days);
    return l10n.durationDaysHours(days, hours);
  }

  /// UTC 毫秒时间戳。
  static int toUtcMs(DateTime value) => value.toUtc().millisecondsSinceEpoch;

  /// 从 UTC 毫秒时间戳还原为 UTC [DateTime]。
  static DateTime fromUtcMs(int value) =>
      DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
}
