import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/storage_keys.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/dao/task_instance_dao.dart';
import '../../data/models/task_instance.dart';
import 'reminder_scheduler.dart';

/// 一次通知对账的结果。
class NotificationReconcileResult {
  const NotificationReconcileResult({
    required this.checkedAt,
    this.registered = 0,
    this.deferred = 0,
    this.cancelled = 0,
    this.expired = 0,
    this.failed = 0,
    this.healthy = 0,
    this.waiting = 0,
    this.overdue = 0,
  });

  final DateTime checkedAt;

  /// 本次新注册（含重新注册）的精确通知数。
  final int registered;

  /// 本次注册但被系统降级为非精确的通知数。
  final int deferred;

  /// 清理的残留 / 重复通知数。
  final int cancelled;

  /// 本次标记为逾期的记录数。
  final int expired;

  /// 注册失败数。
  final int failed;

  /// 已与系统一致、无需处理的记录数。
  final int healthy;

  /// 超出滚动窗口、等待后续调度的记录数。
  final int waiting;

  /// 当前仍未处理的逾期任务总数。
  final int overdue;

  bool get hasFailure => failed > 0;

  int get total =>
      registered + deferred + cancelled + expired + failed + healthy + waiting;

  /// 供健康检查页展示的一行摘要。
  String get summary =>
      '注册 $registered · 降级 $deferred · 清理 $cancelled · '
      '逾期 $expired · 等待 $waiting · 失败 $failed';
}

/// 通知对账与修复服务。
///
/// SQLite 是唯一事实来源，本服务负责在以下时机把「数据库期望的通知」
/// 与「系统里真实存在的待调度通知」对齐：
/// 应用启动、回到前台、任务变更、手动刷新、健康检查手动手动修复。
///
/// 处理范围：
/// 1. 已完成 / 已取消 / 已删除任务残留的通知 → 取消；
/// 2. 同一条记录被重复注册 → 只保留一个；
/// 3. 缺失的通知 → 补注册；
/// 4. 提醒时间已变化（本地记录的 `notification_scheduled_at` 与 `reminder_at` 不一致）
///    → 取消后按新时间重注册；
/// 5. 提醒时间已过 → 标记 `expired`，不补弹历史通知，只发一条逾期汇总；
/// 6. 超出滚动窗口（默认 60 条）→ 保持 `pending`，等待后续对账。
///
/// 注意：插件返回的待调度列表只能说明"已注册"，**不能证明用户一定收到**。
class NotificationReconcileService {
  NotificationReconcileService({
    required TaskInstanceDao instanceDao,
    required ReminderScheduler scheduler,
    required NotificationService notificationService,
    required StorageService storageService,
    DateTime Function()? clock,
    int maxScheduledNotifications = AppConstants.maxScheduledNotifications,
  }) : _instanceDao = instanceDao,
       _scheduler = scheduler,
       _notificationService = notificationService,
       _storageService = storageService,
       _clock = clock ?? DateTime.now,
       _maxScheduled = maxScheduledNotifications;

  final TaskInstanceDao _instanceDao;
  final ReminderScheduler _scheduler;
  final NotificationService _notificationService;
  final StorageService _storageService;
  final DateTime Function() _clock;
  final int _maxScheduled;

  bool _running = false;

  /// 最近一次对账结果（内存缓存，供页面即时展示）。
  NotificationReconcileResult? lastResult;

  /// 最近一次对账时间（持久化在 shared_preferences，重启后仍可展示）。
  DateTime? get lastReconcileAt {
    final ms = _storageService.getInt(StorageKeys.notificationLastReconcileAt);
    return ms == null ? null : DateTimeUtils.fromUtcMs(ms);
  }

  /// 最近一次对账的摘要文本（持久化，重启后仍可展示）。
  String? get lastSummaryText {
    final raw = _storageService.getString(
      StorageKeys.notificationLastReconcileSummary,
    );
    return raw == null || raw.isEmpty ? null : raw;
  }

  /// 执行一次完整对账。
  ///
  /// [catchUp] 为 `true` 时，若本次发现有提醒已错过，会发送一条逾期汇总通知
  /// （固定 ID，最多一条），避免启动时弹出大量历史提醒。
  Future<NotificationReconcileResult> reconcile({
    DateTime? now,
    bool catchUp = true,
  }) async {
    final current = now ?? _clock();
    // 防重入：启动、恢复前台、任务变更可能几乎同时触发。
    if (_running) {
      return lastResult ?? NotificationReconcileResult(checkedAt: current);
    }
    _running = true;

    try {
      final pending = await _notificationService.pendingNotifications();
      final open = await _instanceDao.findOpen(limit: 1000);
      final openById = <String, TaskInstance>{
        for (final instance in open) instance.id: instance,
      };

      // 按 payload 归组：payload 即执行记录 ID。
      final pendingByPayload = <String, List<ScheduledNotificationInfo>>{};
      for (final item in pending) {
        final payload = item.payload;
        if (payload == null || payload.isEmpty) continue;
        final bucket = pendingByPayload.putIfAbsent(
          payload,
          () => <ScheduledNotificationInfo>[],
        );
        bucket.add(item);
      }

      var cancelled = 0;
      var registered = 0;
      var deferred = 0;
      var failed = 0;
      var expired = 0;
      var healthy = 0;
      var waiting = 0;
      var missed = 0;

      // 1) 清理不属于任何未处理任务的残留通知，并处理同一 payload 的重复注册。
      for (final entry in pendingByPayload.entries) {
        final instance = openById[entry.key];
        if (instance == null) {
          for (final item in entry.value) {
            await _notificationService.cancel(item.id);
            cancelled++;
          }
          continue;
        }
        final preferred = _preferred(entry.value, instance.notificationId);
        for (final item in entry.value) {
          if (item.id == preferred.id) continue;
          await _notificationService.cancel(item.id);
          cancelled++;
        }
      }

      // 2) 逾期记录：取消可能迟到的通知，标记 expired，不补弹历史提醒。
      final future = <TaskInstance>[];
      for (final instance in open) {
        if (instance.reminderAt.isAfter(current)) {
          future.add(instance);
          continue;
        }

        final pendingList = pendingByPayload[instance.id];
        if (pendingList != null) {
          for (final item in pendingList) {
            await _notificationService.cancel(item.id);
            cancelled++;
          }
        }

        if (instance.notificationStatus != NotificationStatus.expired ||
            instance.notificationId != null) {
          final wasRegistered =
              instance.notificationStatus.isRegistered ||
              instance.notificationStatus == NotificationStatus.failed;
          await _scheduler.cancelFor(
            instance,
            now: current,
            status: NotificationStatus.expired,
          );
          expired++;
          if (wasRegistered) missed++;
        }
      }

      // 3) 未来记录：只保留最近 N 条，其余排队等待。
      // 精确闹钟权限可能在两次对账之间变化：
      // - 由无变有：deferred 需要升级为精确注册；
      // - 由有变无：scheduled 需要降级重排，避免状态与实际投递方式不符。
      final exactAllowed = await _notificationService
          .canScheduleExactNotifications();
      future.sort((a, b) => a.reminderAt.compareTo(b.reminderAt));
      for (var index = 0; index < future.length; index++) {
        final instance = future[index];
        final pendingList = pendingByPayload[instance.id];
        final existing = pendingList == null || pendingList.isEmpty
            ? null
            : _preferred(pendingList, instance.notificationId);

        if (index >= _maxScheduled) {
          if (existing != null) {
            await _notificationService.cancel(existing.id);
            cancelled++;
          }
          if (instance.notificationId != null ||
              instance.notificationStatus.isRegistered) {
            await _markWaiting(instance, current);
          }
          waiting++;
          continue;
        }

        final scheduledAt = instance.notificationScheduledAt;
        final drift =
            scheduledAt == null ||
            DateTimeUtils.toUtcMs(scheduledAt) !=
                DateTimeUtils.toUtcMs(instance.reminderAt);
        final needsUpgrade =
            exactAllowed &&
            instance.notificationStatus == NotificationStatus.deferred;
        final needsDowngrade =
            !exactAllowed &&
            instance.notificationStatus == NotificationStatus.scheduled;
        final isHealthy =
            existing != null &&
            !drift &&
            instance.notificationStatus.isRegistered &&
            !needsUpgrade &&
            !needsDowngrade;

        if (isHealthy) {
          healthy++;
          if (instance.notificationId != existing.id) {
            // 数据库 ID 与系统不一致时以系统为准，避免重复注册。
            await _instanceDao.updateNotificationStatus(
              instance.id,
              status: instance.notificationStatus,
              notificationId: existing.id,
              scheduledAt: scheduledAt,
              error: instance.notificationError,
              retryCount: instance.notificationRetryCount,
              checkedAt: current,
            );
          }
          continue;
        }

        if (existing != null) {
          await _notificationService.cancel(existing.id);
          cancelled++;
        }

        final outcome = await _scheduler.scheduleFor(
          instance,
          now: current,
          notificationId: existing?.id,
        );
        switch (outcome) {
          case ReminderScheduleOutcome.scheduled:
            registered++;
          case ReminderScheduleOutcome.deferred:
            deferred++;
          case ReminderScheduleOutcome.failed:
            failed++;
          case ReminderScheduleOutcome.skipped:
            expired++;
        }
      }

      final overdue = open
          .where((item) => !item.reminderAt.isAfter(current))
          .length;

      if (catchUp && missed > 0 && overdue > 0) {
        await _notificationService.showOverdueSummary(count: overdue);
      }

      final result = NotificationReconcileResult(
        checkedAt: current,
        registered: registered,
        deferred: deferred,
        cancelled: cancelled,
        expired: expired,
        failed: failed,
        healthy: healthy,
        waiting: waiting,
        overdue: overdue,
      );

      lastResult = result;
      await _persist(result);

      if (result.total > 0) {
        LoggerUtils.i('通知对账完成：${result.summary}');
      }
      return result;
    } finally {
      _running = false;
    }
  }

  /// 同一条记录可能因历史原因存在多个通知，优先选择数据库记录的那个 ID。
  ScheduledNotificationInfo _preferred(
    List<ScheduledNotificationInfo> items,
    int? preferredId,
  ) {
    if (preferredId != null) {
      for (final item in items) {
        if (item.id == preferredId) return item;
      }
    }
    return items.first;
  }

  Future<void> _markWaiting(TaskInstance instance, DateTime current) {
    return _instanceDao.updateNotificationStatus(
      instance.id,
      status: NotificationStatus.pending,
      notificationId: null,
      scheduledAt: null,
      error: null,
      retryCount: instance.notificationRetryCount,
      checkedAt: current,
    );
  }

  Future<void> _persist(NotificationReconcileResult result) async {
    await _storageService.setInt(
      StorageKeys.notificationLastReconcileAt,
      DateTimeUtils.toUtcMs(result.checkedAt),
    );
    await _storageService.setString(
      StorageKeys.notificationLastReconcileSummary,
      result.summary,
    );
  }
}
