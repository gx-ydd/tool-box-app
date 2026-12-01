import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/dao/task_action_log_dao.dart';
import '../../data/dao/task_instance_dao.dart';
import '../../data/models/task_action_log.dart';
import '../../data/models/task_instance.dart';

/// 通知同步结果。
class ReminderSyncResult {
  const ReminderSyncResult({
    this.scheduled = 0,
    this.cancelled = 0,
    this.failed = 0,
  });

  /// 本次新注册的通知数量。
  final int scheduled;

  /// 因任务已完成/取消/删除而清理掉的通知数量。
  final int cancelled;

  /// 调度失败数量。
  final int failed;

  bool get hasFailure => failed > 0;

  int get total => scheduled + cancelled + failed;
}

/// 提醒调度服务。
///
/// 采用"滚动调度"：只为未来有限条执行记录注册一次性通知，
/// App 启动、回到前台、任务变更后都会调用 [syncAll] 进行校验与修复。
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

  /// 为单条执行记录注册通知，失败时记录失败状态并返回 `false`。
  Future<bool> scheduleFor(TaskInstance instance, {DateTime? now}) async {
    final current = now ?? DateTime.now();
    if (!instance.isOpen) return false;
    if (!instance.reminderAt.isAfter(current)) {
      // 已逾期，不再注册通知，交由列表展示。
      return false;
    }

    final notificationId = instance.notificationId ?? IdUtils.notificationId();
    try {
      await _notificationService.schedule(
        id: notificationId,
        when: instance.reminderAt,
        title: instance.titleSnapshot,
        body: buildNotificationBody(instance),
        instanceId: instance.id,
      );
      await _instanceDao.updateNotificationState(
        instance.id,
        notificationId: notificationId,
        state: NotificationState.scheduled,
        updatedAt: current,
      );
      return true;
    } on AppException catch (error) {
      LoggerUtils.w('注册通知失败：${error.message}');
      await _instanceDao.updateNotificationState(
        instance.id,
        notificationId: notificationId,
        state: NotificationState.failed,
        updatedAt: current,
      );
      await _logDao.insert(
        TaskActionLog(
          id: IdUtils.next(),
          taskInstanceId: instance.id,
          actionType: TaskActionType.notificationFailed,
          newValue: error.message,
          createdAt: current,
        ),
      );
      return false;
    }
  }

  /// 取消某条执行记录的通知。
  Future<void> cancelFor(TaskInstance instance) async {
    final notificationId = instance.notificationId;
    if (notificationId != null) {
      await _notificationService.cancel(notificationId);
    }
  }

  /// 校准系统通知与本地数据的一致性。
  ///
  /// 处理三类问题：
  /// 1. 已完成/已取消/已删除任务残留的通知 → 取消；
  /// 2. 遗漏注册的未来提醒 → 补注册；
  /// 3. 通知数量超过上限 → 由时间顺序优先注册最近的提醒。
  Future<ReminderSyncResult> syncAll({DateTime? now}) async {
    final current = now ?? DateTime.now();
    final openInstances = await _instanceDao.findOpen();
    final pending = await _notificationService.pendingNotifications();
    final pendingIds = pending.map((item) => item.id).toSet();
    final openIds = openInstances.map((item) => item.id).toSet();

    var cancelled = 0;
    for (final item in pending) {
      final payload = item.payload;
      if (payload == null || payload.isEmpty) continue;
      if (openIds.contains(payload)) continue;
      await _notificationService.cancel(item.id);
      cancelled++;
    }

    final futureInstances =
        openInstances
            .where((instance) => instance.reminderAt.isAfter(current))
            .toList(growable: false)
          ..sort((a, b) => a.reminderAt.compareTo(b.reminderAt));

    var scheduled = 0;
    var failed = 0;
    final targets = futureInstances.take(
      AppConstants.maxScheduledNotifications,
    );
    for (final instance in targets) {
      final existingId = instance.notificationId;
      if (existingId != null && pendingIds.contains(existingId)) continue;
      final ok = await scheduleFor(instance, now: current);
      if (ok) {
        scheduled++;
      } else {
        failed++;
      }
    }

    if (scheduled > 0 || cancelled > 0 || failed > 0) {
      LoggerUtils.i('通知同步完成：新增 $scheduled，清理 $cancelled，失败 $failed');
    }
    return ReminderSyncResult(
      scheduled: scheduled,
      cancelled: cancelled,
      failed: failed,
    );
  }

  /// 通知正文：任务描述摘要 + 计划处理时间。
  static String buildNotificationBody(TaskInstance instance) {
    final time = '计划时间：${DateTimeUtils.formatDateTime(instance.scheduledAt)}';
    final description = instance.descriptionSnapshot?.trim();
    if (description == null || description.isEmpty) return time;
    final summary = description.length > 60
        ? '${description.substring(0, 60)}…'
        : description;
    return '$summary\n$time';
  }
}
