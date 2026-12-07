import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../tasks/data/models/repeat_type.dart';
import '../../../tasks/data/models/task_definition.dart';
import '../../../tasks/data/models/task_instance.dart';

/// AI 操作计划 `requestPayload` 的解析与并发校验。
///
/// 所有 `prepare_*` 工具写入的 payload 都是纯 JSON（Map），这里集中做：
/// - 时间/整数/周期规则的类型转换（旧的字符串时间也要继续支持）；
/// - 执行前的版本快照比对（`target_updated_at` / `target_task_updated_at`）。
///
/// 版本校验是 V3.3.1 的并发保护：缺少快照**不再静默跳过**，而是直接拒绝，
/// 由操作计划服务把该计划标记为过期，用户需要重新查询后再确认。
class AiOperationPayload {
  AiOperationPayload._();

  static DateTime parseTime(Object? raw) {
    final parsed = parseNullableTime(raw);
    if (parsed == null) {
      throw const AppException(AppErrorType.validation, '缺少时间参数');
    }
    return parsed;
  }

  static DateTime? parseNullableTime(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(raw.trim().replaceAll(' ', 'T'));
    if (parsed == null) return null;
    return parsed.isUtc ? parsed.toLocal() : parsed;
  }

  static int? intOf(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  /// 从 payload 的 `repeat_rule` 解析周期规则；非周期任务返回 `null`。
  static RepeatRule? ruleOf(RepeatType type, Object? raw) {
    if (!type.isRecurring) return null;
    if (raw is! Map) return null;
    if (type == RepeatType.weekly) {
      final weekday = intOf(raw['weekday']);
      return weekday == null ? null : RepeatRule.weekly(weekday);
    }
    final day = intOf(raw['day']);
    return day == null ? null : RepeatRule.monthly(day);
  }

  /// 校验任务执行记录在准备计划之后是否被修改。
  static void assertInstanceUnchanged(
    TaskInstance instance,
    Map<String, dynamic> payload,
  ) {
    final snapshot = payload['target_updated_at'];
    if (snapshot is! int) {
      throw const AppException(
        AppErrorType.validation,
        '操作计划缺少任务版本信息（可能由旧版本生成），请重新让 AI 查询任务后再确认',
      );
    }
    if (DateTimeUtils.toUtcMs(instance.updatedAt) != snapshot) {
      throw const AppException(
        AppErrorType.validation,
        '任务数据已发生变化，请重新查询后再确认操作',
      );
    }
  }

  /// 校验任务定义（标题、周期、分类、到期时间）在准备计划之后是否被修改。
  static void assertDefinitionUnchanged(
    TaskDefinition definition,
    Map<String, dynamic> payload,
  ) {
    final snapshot = payload['target_task_updated_at'];
    if (snapshot is! int) {
      throw const AppException(
        AppErrorType.validation,
        '操作计划缺少任务定义版本信息，请重新让 AI 查询任务后再确认',
      );
    }
    if (DateTimeUtils.toUtcMs(definition.updatedAt) != snapshot) {
      throw const AppException(
        AppErrorType.validation,
        '任务定义已被修改（标题、周期或分类可能变化），请重新查询后再确认操作',
      );
    }
  }
}
