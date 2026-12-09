import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/localization/app_l10n.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/dao/task_action_log_dao.dart';
import '../../data/dao/task_instance_dao.dart';
import '../../data/models/task_action_log.dart';
import '../../data/models/task_instance.dart';

/// 单条执行记录的调度结果。
enum ReminderScheduleOutcome {
  /// 已用精确模式注册。
  scheduled,

  /// 已注册，但系统只能按非精确模式投递（缺少精确闹钟权限）。
  deferred,

  /// 已逾期或任务已结束，不注册。
  skipped,

  /// 注册失败。
  failed,
}

/// 提醒调度服务（单条粒度）。
///
/// 负责一件事：把一条执行记录注册为系统一次性通知，并把结果写回数据库。
/// 「哪些该注册、哪些该取消」由 `NotificationReconcileService` 统一对账，
/// 避免本类与业务服务各自维护一套同步逻辑。
class ReminderScheduler {
  ReminderScheduler({
    required TaskInstanceDao instanceDao,
    required TaskActionLogDao logDao,
    required NotificationService notificationService,
  }) : _instanceDao = instanceDao,
       _logDao = logDao,
       _notificationService = notificationService;

  final TaskInstanceDao _instanceDao;
  final TaskActionLogDao _logDao;
  final NotificationService _notificationService;

  /// 为单条执行记录注册通知，并把状态写回 SQLite。
  ///
  /// - 已结束的任务：清理通知并标记 `cancelled`；
  /// - 提醒时间已过：清理通知并标记 `expired`，不再注册（避免启动时补弹历史提醒）；
  /// - 注册成功：`scheduled`（精确）或 `deferred`（降级为非精确）；
  /// - 注册失败：`failed` + 失败原因 + 重试次数 +1，由下一次对账重试。
  Future<ReminderScheduleOutcome> scheduleFor(
    TaskInstance instance, {
    DateTime? now,
    int? notificationId,
  }) async {
    final current = now ?? DateTime.now();

    if (!instance.isOpen) {
      await cancelFor(instance, now: current);
      return ReminderScheduleOutcome.skipped;
    }

    if (!instance.reminderAt.isAfter(current)) {
      if (instance.notificationId != null) {
        await _notificationService.cancel(instance.notificationId!);
      }
      await _writeState(
        instance,
        status: NotificationStatus.expired,
        notificationId: null,
        scheduledAt: null,
        error: null,
        retryCount: instance.notificationRetryCount,
        checkedAt: current,
      );
      return ReminderScheduleOutcome.skipped;
    }

    final id =
        notificationId ?? instance.notificationId ?? IdUtils.notificationId();

    try {
      final exact = await _notificationService.schedule(
        id: id,
        when: instance.reminderAt,
        title: instance.titleSnapshot,
        body: buildNotificationBody(instance),
        instanceId: instance.id,
      );
      await _writeState(
        instance,
        status: exact
            ? NotificationStatus.scheduled
            : NotificationStatus.deferred,
        notificationId: id,
        scheduledAt: instance.reminderAt,
        // 降级原因会写进 notification_error 并在健康检查页展示，
        // 因此按当前界面语言生成；写入后语言切换不会改写历史记录。
        error: exact ? null : AppL10n.strings.notifErrorExactAlarmDegraded,
        retryCount: 0,
        checkedAt: current,
      );
      return exact
          ? ReminderScheduleOutcome.scheduled
          : ReminderScheduleOutcome.deferred;
    } on AppException catch (error) {
      LoggerUtils.w('注册通知失败：${error.message}');
      final retry = instance.notificationRetryCount + 1;
      await _writeState(
        instance,
        status: NotificationStatus.failed,
        notificationId: id,
        scheduledAt: null,
        error: error.message,
        retryCount: retry,
        checkedAt: current,
      );
      // 只在前几次失败时写日志，避免长期失败造成日志与列表噪音。
      if (retry <= 3) {
        await _logDao.insert(
          TaskActionLog(
            id: IdUtils.next(),
            taskInstanceId: instance.id,
            actionType: TaskActionType.notificationFailed,
            newValue: '第 $retry 次失败：${error.message}',
            createdAt: current,
          ),
        );
      }
      return ReminderScheduleOutcome.failed;
    }
  }

  /// 取消某条执行记录的通知并更新状态。
  ///
  /// 默认标记 `cancelled`；对账服务清理过期提醒时可传入 `expired`。
  Future<void> cancelFor(
    TaskInstance instance, {
    DateTime? now,
    NotificationStatus status = NotificationStatus.cancelled,
  }) async {
    final id = instance.notificationId;
    if (id != null) {
      await _notificationService.cancel(id);
    }
    await _writeState(
      instance,
      status: status,
      notificationId: null,
      scheduledAt: null,
      error: null,
      retryCount: instance.notificationRetryCount,
      checkedAt: now ?? DateTime.now(),
    );
  }

  Future<void> _writeState(
    TaskInstance instance, {
    required NotificationStatus status,
    required int? notificationId,
    required DateTime? scheduledAt,
    required String? error,
    required int retryCount,
    required DateTime checkedAt,
  }) async {
    await _instanceDao.updateNotificationStatus(
      instance.id,
      status: status,
      notificationId: notificationId,
      scheduledAt: scheduledAt,
      error: error,
      retryCount: retryCount,
      checkedAt: checkedAt,
    );
  }

  /// 通知正文：任务描述摘要 + 计划处理时间。
  ///
  /// 没有 `BuildContext`：本地通知在系统侧渲染，只能走 [AppL10n]。
  static String buildNotificationBody(TaskInstance instance) {
    final time = AppL10n.strings.notifPlannedAt(
      DateTimeUtils.formatDateTime(instance.scheduledAt),
    );
    final description = instance.descriptionSnapshot?.trim();
    if (description == null || description.isEmpty) return time;
    final summary = description.length > 60
        ? '${description.substring(0, 60)}…'
        : description;
    return '$summary\n$time';
  }
}
