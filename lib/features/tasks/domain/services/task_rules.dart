import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../data/models/repeat_type.dart';

/// 任务定义的业务校验规则（纯函数，无 IO）。
///
/// 单独抽出是为了让「新建」与「修改」共用同一套规则：
/// 以前两处各写一份，改动标题长度上限时容易漏改其中一个。
/// 这里只做参数合法性判断，不访问数据库、不读系统时间以外的状态。
class TaskRules {
  TaskRules._();

  /// 标题：去空格后非空且不超过上限。
  static String normalizeTitle(String title) {
    final normalized = title.trim();
    if (normalized.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入任务标题');
    }
    if (normalized.length > AppConstants.maxTitleLength) {
      throw const AppException(
        AppErrorType.validation,
        '任务标题过长（最多 ${AppConstants.maxTitleLength} 个字符）',
      );
    }
    return normalized;
  }

  /// 描述：空串归一为 `null`，超长报错。
  static String? normalizeDescription(String? description) {
    final trimmed = description?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.length > AppConstants.maxDescriptionLength) {
      throw const AppException(
        AppErrorType.validation,
        '任务描述过长（最多 ${AppConstants.maxDescriptionLength} 个字符）',
      );
    }
    return trimmed;
  }

  /// 提醒时间必须晚于当前时间。
  ///
  /// 编辑任务时若提醒时间未变，不再校验（否则修改标题会被历史时间拦住）。
  static void requireFutureReminder(DateTime reminderAt) {
    if (!reminderAt.isAfter(DateTime.now())) {
      throw const AppException(AppErrorType.validation, '提醒时间必须晚于当前时间');
    }
  }

  /// 周期规则：周/月重复必须给出具体的星期或日期。
  static void validateRepeatRule(RepeatType repeatType, RepeatRule? rule) {
    if (!repeatType.isRecurring) return;
    if (rule == null || !rule.isValid) {
      throw AppException(
        AppErrorType.validation,
        repeatType == RepeatType.weekly ? '请选择星期几' : '请选择每月日期',
      );
    }
  }

  /// 到期时间与提前提醒天数。
  static void validateExpiry(DateTime? expiresAt, int? advanceDays) {
    if (advanceDays != null && (advanceDays < 0 || advanceDays > 365)) {
      throw const AppException(AppErrorType.validation, '提前提醒天数需在 0 ~ 365 之间');
    }
    if (expiresAt == null) return;
    if (expiresAt.isBefore(DateTime(2000))) {
      throw const AppException(AppErrorType.validation, '到期时间不合法');
    }
  }
}
