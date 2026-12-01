import 'dart:convert';

import '../../../../core/utils/date_time_utils.dart';

/// 重复类型。
enum RepeatType {
  none('none', '不重复'),
  weekly('weekly', '每周'),
  monthly('monthly', '每月');

  const RepeatType(this.wire, this.label);

  /// 持久化到数据库的字符串值。
  final String wire;

  /// UI 展示文案。
  final String label;

  static RepeatType fromWire(String? value) {
    return RepeatType.values.firstWhere(
      (type) => type.wire == value,
      orElse: () => RepeatType.none,
    );
  }

  bool get isRecurring => this != RepeatType.none;
}

/// 重复规则。
///
/// 使用结构化 JSON 持久化，便于后续扩展（例如每季度、每年）。
/// - 每周：`{"weekday": 1}`，1 表示周一。
/// - 每月：`{"day": 15}`，表示每月 15 日；当月份不存在该日期时收敛到当月最后一天。
class RepeatRule {
  const RepeatRule.weekly(int this.weekday) : dayOfMonth = null;

  const RepeatRule.monthly(int this.dayOfMonth) : weekday = null;

  final int? weekday;
  final int? dayOfMonth;

  bool get isValid {
    final w = weekday;
    final d = dayOfMonth;
    if (w != null) return w >= 1 && w <= 7;
    if (d != null) return d >= 1 && d <= 31;
    return false;
  }

  Map<String, dynamic> toJson() {
    if (weekday != null) return <String, dynamic>{'weekday': weekday};
    return <String, dynamic>{'day': dayOfMonth};
  }

  String toJsonString() => jsonEncode(toJson());

  /// 解析数据库中的规则 JSON；解析失败返回 `null`，由调用方决定降级策略。
  static RepeatRule? tryParse(String? raw, RepeatType type) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      switch (type) {
        case RepeatType.weekly:
          final weekday = decoded['weekday'];
          if (weekday is int && weekday >= 1 && weekday <= 7) {
            return RepeatRule.weekly(weekday);
          }
          return null;
        case RepeatType.monthly:
          final day = decoded['day'];
          if (day is int && day >= 1 && day <= 31) {
            return RepeatRule.monthly(day);
          }
          return null;
        case RepeatType.none:
          return null;
      }
    } on FormatException {
      return null;
    }
  }

  /// 规则的中文描述，例如「每周一」「每月 15 日」。
  String describe(RepeatType type) {
    switch (type) {
      case RepeatType.weekly:
        final w = weekday;
        return w == null ? '每周' : '每${DateTimeUtils.weekdayLabel(w)}';
      case RepeatType.monthly:
        final d = dayOfMonth;
        return d == null ? '每月' : '每月 $d 日';
      case RepeatType.none:
        return '不重复';
    }
  }
}
