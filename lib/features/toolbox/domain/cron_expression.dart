import '../../../../core/exceptions/app_exception.dart';

/// Cron 字段定义。
class _CronField {
  _CronField(this.raw, this.values, this.isWildcard);

  final String raw;
  final Set<int> values;
  final bool isWildcard;

  bool matches(int value) {
    if (values.contains(value)) return true;
    // 星期 7 视同 0（周日）。
    if (value == 0 && values.contains(7)) return true;
    return false;
  }
}

/// 标准五字段 Cron 表达式。
///
/// 明确只支持 `分 时 日 月 周` 五字段：
/// - 支持 `*`、`*/n`、`a-b`、`a-b/n`、列表 `a,b,c`；
/// - 支持月份/星期英文缩写（JAN、MON 等）；
/// - 遇到 Quartz 六/七字段（含秒或年份）或 `L`/`W`/`#` 等扩展语法时明确报错，
///   不会静默按普通 Cron 解析。
class CronExpression {
  CronExpression._({
    required this.raw,
    required _CronField minute,
    required _CronField hour,
    required _CronField dayOfMonth,
    required _CronField month,
    required _CronField dayOfWeek,
  }) : _minute = minute,
       _hour = hour,
       _dayOfMonth = dayOfMonth,
       _month = month,
       _dayOfWeek = dayOfWeek;

  final String raw;
  final _CronField _minute;
  final _CronField _hour;
  final _CronField _dayOfMonth;
  final _CronField _month;
  final _CronField _dayOfWeek;

  static const Map<String, int> _monthNames = <String, int>{
    'JAN': 1,
    'FEB': 2,
    'MAR': 3,
    'APR': 4,
    'MAY': 5,
    'JUN': 6,
    'JUL': 7,
    'AUG': 8,
    'SEP': 9,
    'OCT': 10,
    'NOV': 11,
    'DEC': 12,
  };

  static const Map<String, int> _weekdayNames = <String, int>{
    'SUN': 0,
    'MON': 1,
    'TUE': 2,
    'WED': 3,
    'THU': 4,
    'FRI': 5,
    'SAT': 6,
  };

  static const Map<int, String> _weekdayLabels = <int, String>{
    0: '周日',
    1: '周一',
    2: '周二',
    3: '周三',
    4: '周四',
    5: '周五',
    6: '周六',
  };

  static CronExpression parse(String input) {
    final text = input.trim();
    if (text.isEmpty) {
      throw const AppException(AppErrorType.validation, 'Cron 表达式不能为空');
    }
    final fields = text.split(RegExp(r'\s+'));
    if (fields.length != 5) {
      if (fields.length == 6 || fields.length == 7) {
        throw AppException(
          AppErrorType.validation,
          '本工具只支持标准五字段（分 时 日 月 周）。'
          '当前表达式包含 ${fields.length} 个字段，可能是 Quartz 表达式（含秒/年），请先转换。',
        );
      }
      throw AppException(
        AppErrorType.validation,
        'Cron 表达式需要 5 个字段（分 时 日 月 周），当前为 ${fields.length} 个',
      );
    }
    if (text.toUpperCase().contains(RegExp(r'\bL\b|\bW\b|#'))) {
      throw const AppException(
        AppErrorType.validation,
        '不支持 Quartz 扩展语法（L / W / #），请使用标准五字段表达式',
      );
    }

    return CronExpression._(
      raw: text,
      minute: _parseField(fields[0], 0, 59, '分钟'),
      hour: _parseField(fields[1], 0, 23, '小时'),
      dayOfMonth: _parseField(fields[2], 1, 31, '日期'),
      month: _parseField(fields[3], 1, 12, '月份', names: _monthNames),
      dayOfWeek: _parseField(fields[4], 0, 7, '星期', names: _weekdayNames),
    );
  }

  /// 计算未来执行时间。
  ///
  /// [from] 为参考时间（默认当前），[utcOffset] 用于按指定时区解释表达式。
  List<DateTime> nextRuns({
    DateTime? from,
    int count = 5,
    Duration utcOffset = Duration.zero,
  }) {
    if (count < 1 || count > 20) {
      throw const AppException(AppErrorType.validation, '最多可计算 20 次执行时间');
    }
    final baseUtc = (from ?? DateTime.now()).toUtc().add(utcOffset);
    var cursor = DateTime.utc(
      baseUtc.year,
      baseUtc.month,
      baseUtc.day,
      baseUtc.hour,
      baseUtc.minute,
    ).add(const Duration(minutes: 1));

    final results = <DateTime>[];
    // 上限约 4 年，避免永远不满足的表达式（例如 2 月 30 日）造成卡死。
    const maxIterations = 2100000;
    for (var i = 0; i < maxIterations && results.length < count; i++) {
      if (_matches(cursor)) {
        results.add(cursor.subtract(utcOffset));
      }
      cursor = cursor.add(const Duration(minutes: 1));
    }
    return results;
  }

  bool _matches(DateTime time) {
    if (!_minute.matches(time.minute)) return false;
    if (!_hour.matches(time.hour)) return false;
    if (!_month.matches(time.month)) return false;

    final dayOfMonthOk = _dayOfMonth.matches(time.day);
    final dayOfWeekOk = _dayOfWeek.matches(time.weekday % 7);
    // 经典 Cron 语义：日与周都被限定时取「或」，否则取被限定的那个。
    if (_dayOfMonth.isWildcard && _dayOfWeek.isWildcard) return true;
    if (_dayOfMonth.isWildcard) return dayOfWeekOk;
    if (_dayOfWeek.isWildcard) return dayOfMonthOk;
    return dayOfMonthOk || dayOfWeekOk;
  }

  /// 中文语义描述。
  String describe() {
    final buffer = StringBuffer();
    buffer.write(_describeTime());

    if (_dayOfMonth.isWildcard && _dayOfWeek.isWildcard) {
      buffer.write('，每天');
    } else if (!_dayOfMonth.isWildcard) {
      buffer.write('，${_describeNumbers(_dayOfMonth.values, '日')}');
    }
    if (!_dayOfWeek.isWildcard) {
      final labels = _dayOfWeek.values
          .map((value) => _weekdayLabels[value % 7] ?? '$value')
          .toSet()
          .toList();
      buffer.write('，${labels.join('、')}');
    }
    if (!_month.isWildcard) {
      final months = _month.values.toList()..sort();
      buffer.write('，仅在 ${months.join('、')} 月');
    }
    return buffer.toString();
  }

  String _describeTime() {
    if (_minute.isWildcard && _hour.isWildcard) return '每分钟';
    if (_hour.isWildcard) {
      if (_minute.values.length == 1) {
        return '每小时第 ${_minute.values.first} 分钟';
      }
      return '每小时的第 ${_sortedList(_minute.values)} 分钟';
    }
    final hours = _sortedList(_hour.values);
    if (_minute.isWildcard) {
      return '$hours 点的每一分钟';
    }
    final minutes = _sortedList(_minute.values);
    return '$hours 点 $minutes 分';
  }

  String _describeNumbers(Set<int> values, String unit) {
    if (values.length == 1) return '每月 ${values.first} $unit';
    return '每月 ${_sortedList(values)} $unit';
  }

  String _sortedList(Set<int> values) {
    final list = values.toList()..sort();
    return list.join('、');
  }

  static _CronField _parseField(
    String raw,
    int min,
    int max,
    String label, {
    Map<String, int> names = const <String, int>{},
  }) {
    final isWildcard = raw == '*';
    final values = <int>{};
    for (final part in raw.split(',')) {
      if (part.isEmpty) {
        throw AppException(AppErrorType.validation, '$label 字段包含空的列表项');
      }
      var rangePart = part;
      var step = 1;
      final stepIndex = part.indexOf('/');
      if (stepIndex >= 0) {
        rangePart = part.substring(0, stepIndex);
        final stepText = part.substring(stepIndex + 1);
        step = int.tryParse(stepText) ?? -1;
        if (step <= 0) {
          throw AppException(
            AppErrorType.validation,
            '$label 字段的步长「$stepText」不合法',
          );
        }
      }

      int start;
      int end;
      if (rangePart == '*' || rangePart.isEmpty) {
        start = min;
        end = max;
      } else if (rangePart.contains('-')) {
        final segments = rangePart.split('-');
        if (segments.length != 2) {
          throw AppException(
            AppErrorType.validation,
            '$label 字段的范围「$rangePart」不合法',
          );
        }
        start = _parseValue(segments[0], min, max, label, names);
        end = _parseValue(segments[1], min, max, label, names);
        if (start > end) {
          throw AppException(
            AppErrorType.validation,
            '$label 字段范围起点大于终点：$rangePart',
          );
        }
      } else {
        start = _parseValue(rangePart, min, max, label, names);
        end = stepIndex >= 0 ? max : start;
      }

      for (var value = start; value <= end; value += step) {
        values.add(value);
      }
    }
    if (values.isEmpty) {
      throw AppException(AppErrorType.validation, '$label 字段解析后没有任何有效值');
    }
    return _CronField(raw, values, isWildcard);
  }

  static int _parseValue(
    String text,
    int min,
    int max,
    String label,
    Map<String, int> names,
  ) {
    final upper = text.trim().toUpperCase();
    if (names.containsKey(upper)) {
      return names[upper]!;
    }
    final value = int.tryParse(upper);
    if (value == null) {
      throw AppException(AppErrorType.validation, '$label 字段包含非法值「$text」');
    }
    if (value < min || value > max) {
      throw AppException(
        AppErrorType.validation,
        '$label 字段取值 $value 超出 $min ~ $max',
      );
    }
    return value;
  }
}
