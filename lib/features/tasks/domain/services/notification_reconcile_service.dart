import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/storage_keys.dart';
import '../../../../core/localization/app_l10n.dart';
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
    this.rerun = false,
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

  /// 本次结果之后是否又因并发触发补跑了一轮对账。
  final bool rerun;

  bool get hasFailure => failed > 0;

  int get total =>
      registered + deferred + cancelled + expired + failed + healthy + waiting;

  /// 供健康检查页展示的一行摘要。
  ///
  /// 按当前语言生成：摘要会被持久化，因此语言切换后要等下一次对账
  /// 才会显示为新语言（系统通知本身也无法回溯改写）。
  String get summary => AppL10n.strings.notifReconcileSummary(
    registered,
    deferred,
    cancelled,
    expired,
    waiting,
    failed,
  );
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
/// V3.4.1（R10）把三种语义彻底分开，不再共用一个 `findOpen(limit: 1000)`：
/// - **调度窗口**：只取未来最近的 N 条（`findPendingNotifications`）；
/// - **有效任务存在性**：按通知 payload 主键精确查询（`findOpenByIds`），
///   不受总条数限制，因此不会把第 1001 条之后的有效任务误判为残留；
/// - **已注册通知对应的真实状态**：只为「提醒时间已过且仍挂着通知」的记录
///   做逾期清理（`findOverdueWithNotification`）。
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

  /// 正在执行的对账任务。
  ///
  /// V3.4.2（F07）：并发调用不再返回 `lastResult`（那是**上一轮**的结果，
  /// 会让调用方以为本次请求已经完成），而是等待同一轮的真实结果。
  Future<NotificationReconcileResult>? _inFlight;

  /// 对账进行中又有新的触发（启动/回前台/任务变更几乎同时发生）。
  ///
  /// 直接返回旧结果会丢掉这次触发所对应的数据变化，导致「刚改完提醒时间
  /// 却没有重新注册」；因此记为待补跑，本轮结束后立刻再跑一次。
  bool _rerunRequested = false;

  /// 单次调用最多补跑轮数。
  ///
  /// 语言与任务可能在两轮之间反复变化，补跑必须有上限，
  /// 否则调用方会陷入「永远跑不完」的循环（F07-4）。
  static const int maxRerunRounds = 3;

  /// 最近一次对账结果（内存缓存，供页面即时展示）。
  ///
  /// 注意：它只用于**展示**，不得作为并发请求的返回值。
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
  ///
  /// 并发语义（F07）：
  /// - 已有对账在跑时，本次触发只登记「待补跑」，调用方等待**同一轮**的
  ///   真实结果，而不是拿到上一轮的 `lastResult`；
  /// - 补跑会重新读取时钟与任务状态，不会复用第一次调用的时间快照；
  /// - 补跑轮数有上限，避免语言/任务反复变化导致无限循环。
  Future<NotificationReconcileResult> reconcile({
    DateTime? now,
    bool catchUp = true,
  }) {
    final running = _inFlight;
    if (running != null) {
      _rerunRequested = true;
      return running;
    }
    final future = _runReconcileLoop(now: now, catchUp: catchUp);
    _inFlight = future;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
  }

  Future<NotificationReconcileResult> _runReconcileLoop({
    DateTime? now,
    required bool catchUp,
  }) async {
    var rerun = false;
    var rounds = 0;
    var result = NotificationReconcileResult(checkedAt: now ?? _clock());
    try {
      while (true) {
        _rerunRequested = false;
        rounds++;
        // 每轮重新取时间：补跑必须基于「现在」，而不是第一次调用的快照。
        result = await _reconcileOnce(
          current: now ?? _clock(),
          catchUp: catchUp,
        );
        if (!_rerunRequested) break;
        rerun = true;
        if (rounds >= maxRerunRounds) {
          LoggerUtils.w('通知对账连续补跑 $rounds 轮，已达上限，剩余变更留待下次触发');
          break;
        }
      }
      return rerun ? _copyWithRerun(result) : result;
    } finally {
      // 提前释放，避免「结果已算完、whenComplete 还没跑」的窗口里
      // 新请求被丢弃。
      _inFlight = null;
    }
  }

  NotificationReconcileResult _copyWithRerun(
    NotificationReconcileResult result,
  ) {
    return NotificationReconcileResult(
      checkedAt: result.checkedAt,
      registered: result.registered,
      deferred: result.deferred,
      cancelled: result.cancelled,
      expired: result.expired,
      failed: result.failed,
      healthy: result.healthy,
      waiting: result.waiting,
      overdue: result.overdue,
      rerun: true,
    );
  }

  Future<NotificationReconcileResult> _reconcileOnce({
    required DateTime current,
    required bool catchUp,
  }) async {
    // 1) 系统侧真实存在的待调度通知，按 payload（执行记录 ID）归组。
    final pending = await _notificationService.pendingNotifications();
    final pendingByPayload = <String, List<ScheduledNotificationInfo>>{};
    for (final item in pending) {
      final payload = item.payload;
      if (payload == null || payload.isEmpty) continue;
      pendingByPayload
          .putIfAbsent(payload, () => <ScheduledNotificationInfo>[])
          .add(item);
    }

    // 2) 调度窗口（只取未来最近的 N 条）。
    final window = await _instanceDao.findPendingNotifications(
      from: current,
      limit: _maxScheduled,
    );
    final windowById = <String, TaskInstance>{
      for (final instance in window) instance.id: instance,
    };

    // 3) 逾期且仍挂通知的记录（不按总条数截断）。
    final overdueList = await _instanceDao.findOverdueWithNotification(
      now: current,
    );
    final overdueById = <String, TaskInstance>{
      for (final instance in overdueList) instance.id: instance,
    };

    var cancelled = 0;
    var registered = 0;
    var deferred = 0;
    var failed = 0;
    var expired = 0;
    var healthy = 0;
    var missed = 0;

    // 4) 判定其余 payload 的真实状态：主键精确查询，不受列表条数影响。
    final unresolvedIds = pendingByPayload.keys
        .where(
          (id) => !windowById.containsKey(id) && !overdueById.containsKey(id),
        )
        .toList(growable: false);
    final aliveById = await _instanceDao.findOpenByIds(unresolvedIds);

    for (final entry in pendingByPayload.entries) {
      final id = entry.key;
      // 窗口内与逾期记录各有专门处理分支，这里不重复动它们。
      if (windowById.containsKey(id) || overdueById.containsKey(id)) continue;

      final instance = aliveById[id];
      for (final item in entry.value) {
        await _notificationService.cancel(item.id);
        cancelled++;
      }
      if (instance == null) {
        // 记录不存在 / 任务已删除 / 已结束 → 真正的残留通知。
        continue;
      }
      // 记录仍有效，但它的提醒时间在滚动窗口之外：清理系统通知、标记等待。
      // 不能因为「不在窗口内」就当成残留取消后不管，必须写回 pending 状态。
      if (instance.notificationId != null ||
          instance.notificationStatus.isRegistered) {
        await _markWaiting(instance, current);
      }
    }

    // 5) 逾期：取消可能迟到的通知并标记 expired，不补弹历史提醒。
    for (final instance in overdueList) {
      final pendingList = pendingByPayload[instance.id];
      if (pendingList != null) {
        for (final item in pendingList) {
          await _notificationService.cancel(item.id);
          cancelled++;
        }
      }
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

    // 6) 未来记录：只保留最近 N 条。
    // 精确闹钟权限可能在两次对账之间变化：
    // - 由无变有：deferred 需要升级为精确注册；
    // - 由有变无：scheduled 需要降级重排，避免状态与实际投递方式不符。
    //
    // 语言切换也要重排：已注册通知的标题/正文/按钮文字由系统侧渲染，
    // 数据库里没有副本，无法就地翻译。策略是「同一轮内取消后立即重注册」，
    // 既不会留下旧语言通知，也不会出现重复注册。
    final exactAllowed = await _notificationService
        .canScheduleExactNotifications();
    // 本轮语言快照：同一轮内所有判断都以它为准，避免前半段按旧语言、
    // 后半段按新语言注册（F06-3）。
    final roundLocaleTag = AppL10n.locale.toLanguageTag();
    final storedLocaleTag = _storageService.getString(
      StorageKeys.notificationLocaleTag,
    );
    // 关键修复（F06-1）：旧版本没有语言标记（`null`）时必须视为「需要同步」。
    // 否则升级后系统里已注册的旧语言通知永远不会被重排。
    final languageChanged = storedLocaleTag != roundLocaleTag;
    for (
      var index = 0;
      index < window.length && index < _maxScheduled;
      index++
    ) {
      final instance = window[index];
      final pendingList = pendingByPayload[instance.id];
      final existing = pendingList == null || pendingList.isEmpty
          ? null
          : _preferred(pendingList, instance.notificationId);
      // 同一记录的多余通知：只保留系统里优先的那一个。
      if (pendingList != null) {
        for (final item in pendingList) {
          if (existing != null && item.id == existing.id) continue;
          await _notificationService.cancel(item.id);
          cancelled++;
        }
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
          !needsDowngrade &&
          !languageChanged;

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

    // 7) 统计：全部来自 COUNT 查询，与列表分页无关。
    final openTotal = await _instanceDao.countOpen();
    final futureTotal = await _instanceDao.countOpenFuture(after: current);
    final overdue = openTotal > futureTotal ? openTotal - futureTotal : 0;
    // 「等待」= 有效未来记录中超出滚动窗口的数量。
    final waiting = futureTotal > _maxScheduled
        ? futureTotal - _maxScheduled
        : 0;

    // 本轮结束后再确认语言是否稳定（F06-4）：
    // - 期间又切换了语言 → 不能把这一轮标记为「已按当前语言同步」，
    //   请求补跑，让下一轮用新的稳定语言重排；
    // - 本轮有注册失败 → 同样不写标记，下一轮会重新尝试（F06-5/10）。
    //
    // 原生限制：通知标题/正文/按钮在**注册时**就固化了，因此这里只重排
    // 「未来的、尚未投递」的通知；Android 通知渠道名（`channelId` 对应的
    // 渠道显示名）在渠道创建后无法改写，iOS 已投递通知也无法回溯翻译。
    final finalLocaleTag = AppL10n.locale.toLanguageTag();
    final languageStable = finalLocaleTag == roundLocaleTag;
    if (!languageStable) {
      _rerunRequested = true;
      LoggerUtils.i('通知对账期间语言发生变化，安排补跑');
    } else if (storedLocaleTag != roundLocaleTag && failed == 0) {
      await _storageService.setString(
        StorageKeys.notificationLocaleTag,
        roundLocaleTag,
      );
    } else if (failed > 0) {
      LoggerUtils.w('通知注册仍有失败，保留语言标记以便下一轮重新同步');
    }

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
