import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/utils/date_time_utils.dart';
import 'package:flutter/widgets.dart';
import 'package:zodiac/core/localization/app_l10n.dart';

void main() {
  // 断言针对中文文案：显式固定生效语言（默认回退英文）。
  setUp(() => AppL10n.debugLocale = const Locale('zh'));
  group('DateTimeUtils.daysInMonth', () {
    test('平年二月为 28 天', () {
      expect(DateTimeUtils.daysInMonth(2023, 2), 28);
      expect(DateTimeUtils.daysInMonth(2026, 2), 28);
    });

    test('闰年二月为 29 天', () {
      expect(DateTimeUtils.daysInMonth(2024, 2), 29);
      expect(DateTimeUtils.daysInMonth(2000, 2), 29);
      expect(DateTimeUtils.daysInMonth(1900, 2), 28);
    });

    test('跨年月份归一化', () {
      expect(DateTimeUtils.daysInMonth(2026, 13), 31);
      expect(DateTimeUtils.daysInMonth(2026, 0), 31);
    });
  });

  group('DateTimeUtils.addMonths（自然月）', () {
    test('1 月 31 日 + 1 个月收敛到 2 月最后一天', () {
      final base = DateTime(2023, 1, 31, 9, 30);
      final result = DateTimeUtils.addMonths(base, 1);
      expect(result, DateTime(2023, 2, 28, 9, 30));
    });

    test('闰年 1 月 31 日 + 1 个月为 2 月 29 日', () {
      final base = DateTime(2024, 1, 31, 9, 30);
      expect(DateTimeUtils.addMonths(base, 1), DateTime(2024, 2, 29, 9, 30));
    });

    test('3 月 31 日 + 3 个月为 6 月 30 日', () {
      final base = DateTime(2026, 3, 31, 8, 0);
      expect(DateTimeUtils.addMonths(base, 3), DateTime(2026, 6, 30, 8, 0));
    });

    test('12 月 31 日 + 2 个月跨年到 2 月', () {
      final base = DateTime(2026, 12, 31, 18, 45);
      expect(DateTimeUtils.addMonths(base, 2), DateTime(2027, 2, 28, 18, 45));
    });

    test('保留时分秒', () {
      final base = DateTime(2026, 11, 30, 23, 59, 30);
      final result = DateTimeUtils.addMonths(base, 1);
      expect(result.hour, 23);
      expect(result.minute, 59);
      expect(result.second, 30);
    });
  });

  group('DateTimeUtils 其他工具', () {
    test('startOfDay / endOfDay', () {
      final value = DateTime(2026, 12, 1, 13, 24, 35);
      expect(DateTimeUtils.startOfDay(value), DateTime(2026, 12, 1));
      expect(
        DateTimeUtils.endOfDay(value),
        DateTime(2026, 12, 1, 23, 59, 59, 999),
      );
    });

    test('isSameDay 忽略时间', () {
      expect(
        DateTimeUtils.isSameDay(
          DateTime(2026, 12, 1, 1),
          DateTime(2026, 12, 1, 23),
        ),
        isTrue,
      );
      expect(
        DateTimeUtils.isSameDay(DateTime(2026, 12, 1), DateTime(2026, 12, 2)),
        isFalse,
      );
    });

    test('相对时间描述', () {
      final now = DateTime(2026, 12, 1, 10, 0);
      expect(
        DateTimeUtils.relativeLabel(DateTime(2026, 12, 1, 12, 0), now: now),
        '2 小时后',
      );
      expect(
        DateTimeUtils.relativeLabel(DateTime(2026, 12, 1, 8, 30), now: now),
        '逾期 1 小时 30 分钟',
      );
    });

    test('UTC 毫秒时间戳往返转换', () {
      final value = DateTime.utc(2026, 12, 1, 2, 30);
      final ms = DateTimeUtils.toUtcMs(value);
      expect(DateTimeUtils.fromUtcMs(ms).isUtc, isTrue);
      expect(DateTimeUtils.fromUtcMs(ms), value);
    });
  });
}
