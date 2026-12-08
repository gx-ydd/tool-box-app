import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/task_definition.dart';
import 'package:zodiac/features/tasks/domain/services/recurrence_service.dart';
import 'package:flutter/widgets.dart';
import 'package:zodiac/core/localization/app_l10n.dart';

void main() {
  // 断言针对中文文案：显式固定生效语言（默认回退英文）。
  setUp(() => AppL10n.debugLocale = const Locale('zh'));
  const service = RecurrenceService();
  const zone = 'Asia/Shanghai';

  setUpAll(() {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation(zone));
  });

  /// 构造指定本地时间对应的 UTC 时间。
  DateTime local(int year, int month, int day, [int hour = 9, int minute = 0]) {
    return tz.TZDateTime(
      tz.getLocation(zone),
      year,
      month,
      day,
      hour,
      minute,
    ).toUtc();
  }

  group('每周重复', () {
    test('从周二计算下一个周一', () {
      final after = local(2026, 12, 1, 9, 0); // 周二
      final next = service.nextOccurrence(
        after: after,
        type: RepeatType.weekly,
        rule: const RepeatRule.weekly(1),
        timezone: zone,
      );
      expect(next, local(2026, 12, 7, 9, 0));
      expect(next!.toLocal().weekday, 1);
    });

    test('同一天同一时间应顺延一周', () {
      final after = local(2026, 12, 7, 9, 0); // 周一 09:00
      final next = service.nextOccurrence(
        after: after,
        type: RepeatType.weekly,
        rule: const RepeatRule.weekly(1),
        timezone: zone,
      );
      expect(next, local(2026, 12, 14, 9, 0));
    });

    test('周日到周一的跨周计算', () {
      final after = local(2026, 12, 6, 9, 0); // 周日
      final next = service.nextOccurrence(
        after: after,
        type: RepeatType.weekly,
        rule: const RepeatRule.weekly(1),
        timezone: zone,
      );
      expect(next, local(2026, 12, 7, 9, 0));
    });

    test('非周期任务返回 null', () {
      expect(
        service.nextOccurrence(
          after: local(2026, 12, 1),
          type: RepeatType.none,
          rule: null,
          timezone: zone,
        ),
        isNull,
      );
    });
  });

  group('每月重复', () {
    test('每月 15 日：从月末计算下个月 15 日', () {
      final after = local(2026, 11, 30, 9, 0);
      final next = service.nextOccurrence(
        after: after,
        type: RepeatType.monthly,
        rule: const RepeatRule.monthly(15),
        timezone: zone,
      );
      expect(next, local(2026, 12, 15, 9, 0));
    });

    test('每月 31 日：平年 2 月收敛到 28 日，3 月恢复 31 日', () {
      final jan = local(2026, 1, 31, 9, 0);
      final feb = service.nextOccurrence(
        after: jan,
        type: RepeatType.monthly,
        rule: const RepeatRule.monthly(31),
        timezone: zone,
      );
      expect(feb, local(2026, 2, 28, 9, 0));

      final march = service.nextOccurrence(
        after: feb!,
        type: RepeatType.monthly,
        rule: const RepeatRule.monthly(31),
        timezone: zone,
      );
      expect(march, local(2026, 3, 31, 9, 0));
    });

    test('每月 31 日：闰年 2 月为 29 日', () {
      final jan = local(2024, 1, 31, 9, 0);
      final feb = service.nextOccurrence(
        after: jan,
        type: RepeatType.monthly,
        rule: const RepeatRule.monthly(31),
        timezone: zone,
      );
      expect(feb, local(2024, 2, 29, 9, 0));
    });

    test('每月 29 日：平年 2 月收敛到 28 日', () {
      final jan = local(2026, 1, 29, 9, 0);
      final feb = service.nextOccurrence(
        after: jan,
        type: RepeatType.monthly,
        rule: const RepeatRule.monthly(29),
        timezone: zone,
      );
      expect(feb, local(2026, 2, 28, 9, 0));
    });
  });

  group('规则解析', () {
    test('每周规则 JSON 往返', () {
      const rule = RepeatRule.weekly(3);
      expect(
        RepeatRule.tryParse(rule.toJsonString(), RepeatType.weekly)?.weekday,
        3,
      );
      expect(rule.describe(RepeatType.weekly), '每周三');
    });

    test('每月规则描述', () {
      const rule = RepeatRule.monthly(15);
      expect(rule.describe(RepeatType.monthly), '每月 15 日');
    });

    test('非法 JSON 返回 null', () {
      expect(RepeatRule.tryParse('not-json', RepeatType.monthly), isNull);
      expect(RepeatRule.tryParse('{"day": 99}', RepeatType.monthly), isNull);
      expect(RepeatRule.tryParse(null, RepeatType.weekly), isNull);
    });
  });

  group('区间计划推算', () {
    test('每周任务在区间内推算多次计划', () {
      final definition = TaskDefinition(
        id: 'task-1',
        title: '巡检',
        repeatType: RepeatType.weekly,
        repeatRule: const RepeatRule.weekly(1),
        initialReminderAt: local(2026, 12, 7, 9, 0),
        timezone: zone,
        isActive: true,
        createdAt: local(2026, 12, 1),
        updatedAt: local(2026, 12, 1),
      );

      final occurrences = service.occurrencesInRange(
        task: definition,
        fromUtc: local(2026, 12, 1),
        toUtc: local(2026, 12, 31),
      );

      expect(occurrences.length, 4);
      expect(occurrences.first, local(2026, 12, 7, 9, 0));
      expect(occurrences.last, local(2026, 12, 28, 9, 0));
    });

    test('非周期任务只在区间内返回一次', () {
      final definition = TaskDefinition(
        id: 'task-2',
        title: '一次性',
        repeatType: RepeatType.none,
        initialReminderAt: local(2026, 12, 10, 9, 0),
        timezone: zone,
        isActive: true,
        createdAt: local(2026, 12, 1),
        updatedAt: local(2026, 12, 1),
      );

      expect(
        service
            .occurrencesInRange(
              task: definition,
              fromUtc: local(2026, 12, 1),
              toUtc: local(2026, 12, 31),
            )
            .length,
        1,
      );
      expect(
        service.occurrencesInRange(
          task: definition,
          fromUtc: local(2026, 12, 20),
          toUtc: local(2026, 12, 31),
        ),
        isEmpty,
      );
    });
  });
}
