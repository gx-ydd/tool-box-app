import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers/app_providers.dart';
import '../../app/router/app_router.dart';
import '../../app/router/route_path.dart';
import '../../core/constants/app_strings.dart';
import '../../core/services/notification_service.dart';
import '../../core/utils/logger_utils.dart';
import '../../core/widgets/app_dialogs.dart';
import '../../features/tasks/domain/services/task_change_notifier.dart';
import '../../features/tasks/presentation/providers/task_list_providers.dart';

/// 通知与生命周期协调器。
///
/// 职责：
/// - 监听通知点击/按钮操作并跳转到对应任务；
/// - App 回到前台时修复通知调度、刷新列表；
/// - 处理冷启动时由通知拉起的场景。
class NotificationCoordinator extends ConsumerStatefulWidget {
  const NotificationCoordinator({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<NotificationCoordinator> createState() =>
      _NotificationCoordinatorState();
}

class _NotificationCoordinatorState
    extends ConsumerState<NotificationCoordinator>
    with WidgetsBindingObserver {
  StreamSubscription<NotificationTap>? _subscription;
  StreamSubscription<TaskChangeEvent>? _changeSubscription;
  Timer? _reconcileTimer;

  /// 正在执行的恢复任务（含补跑）。
  ///
  /// V3.4.2（F07）：恢复期间收到的新请求不再被丢弃，而是登记待补跑；
  /// 等待结果的调用方拿到的是**本次**这一轮的真实状态，而不是旧结果。
  Future<void>? _recoveryTask;

  /// 恢复期间又收到了新触发（任务变更 / 回前台 / 通知点击）。
  bool _recoveryQueued = false;

  /// 单次恢复最多补跑轮数，避免任务高频变化导致无限循环（F07-4）。
  static const int _maxRecoveryRounds = 3;

  /// 中断附件续写只需在本次进程内做一次（幂等，但没必要每次回前台都扫盘）。
  bool _attachmentRecoveryDone = false;

  /// 通知按钮可能被连点，短时间内相同操作只处理一次。
  String? _lastTapKey;
  DateTime? _lastTapAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final notificationService = ref.read(notificationServiceProvider);
    _subscription = notificationService.taps.listen(_handleTap);

    // 任何业务写操作（手动、AI、资产联动）完成后都对账一次系统通知，
    // 去抖 2 秒避免批量操作触发多次全量同步。
    _changeSubscription = ref
        .read(taskChangeNotifierProvider)
        .changes
        .listen((_) => _scheduleReconcile());

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final launchTap = notificationService.consumeLaunchTap();
      if (launchTap != null) {
        _handleTap(launchTap);
      }
      unawaited(_recover());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reconcileTimer?.cancel();
    _changeSubscription?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  void _scheduleReconcile() {
    _reconcileTimer?.cancel();
    _reconcileTimer = Timer(const Duration(seconds: 2), () {
      unawaited(_recover());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(notificationStatusProvider);
      unawaited(_recover());
    }
  }

  /// 补齐执行记录并校准系统通知。
  ///
  /// 并发语义（F07）：
  /// - 已有恢复在跑时，新请求**登记为待补跑**而不是直接返回；
  /// - 本轮结束后若还有待处理请求，立即按最新时间与任务状态再跑一轮；
  /// - 补跑有轮数上限，`_recoveryQueued` 的变更不会无限放大；
  /// - 等待方得到的是同一轮的真实完成状态，不会用旧 `lastResult` 冒充。
  Future<void> _recover() {
    final running = _recoveryTask;
    if (running != null) {
      _recoveryQueued = true;
      return running;
    }
    final future = _runRecoveryLoop();
    _recoveryTask = future;
    return future.whenComplete(() {
      if (identical(_recoveryTask, future)) _recoveryTask = null;
    });
  }

  Future<void> _runRecoveryLoop() async {
    var rounds = 0;
    try {
      while (true) {
        _recoveryQueued = false;
        rounds++;
        await _recoverOnce();
        if (!_recoveryQueued || !mounted) break;
        if (rounds >= _maxRecoveryRounds) {
          LoggerUtils.w('通知恢复连续补跑 $rounds 轮，已达上限，剩余变更留待下次触发');
          break;
        }
        // 补跑不重新去抖：变更已经发生，延迟只会让状态更旧。
      }
    } finally {
      _recoveryTask = null;
    }
  }

  Future<void> _recoverOnce() async {
    try {
      if (!_attachmentRecoveryDone) {
        _attachmentRecoveryDone = true;
        // 数据库已提交但附件没写完（恢复过程中被杀掉）：按暂存清单续写。
        // 失败不影响通知对账，只在日志里留痕。
        await ref
            .read(businessBackupServiceProvider)
            .recoverInterruptedAttachments();
      }
      // 每一轮都重新读取当前时间与任务状态：补跑不能复用上一轮的快照。
      await ref.read(taskServiceProvider).recoverOnStartup();
      // App 可能已在恢复过程中退出：此时再 invalidate / refresh 会把已失活的
      // 订阅者标记为脏，触发「dirty widget in the wrong build scope」。
      if (!mounted) return;
      ref.invalidate(notificationStatusProvider);
      await ref.read(pendingTasksProvider.notifier).refresh();
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('恢复通知调度失败', error: error, stackTrace: stackTrace);
    }
  }

  Future<void> _handleTap(NotificationTap tap) async {
    if (!mounted) return;
    // 幂等保护：同一记录的同一种操作在 1.5 秒内只执行一次。
    final key = '${tap.instanceId}:${tap.actionId}';
    final now = DateTime.now();
    final lastAt = _lastTapAt;
    if (key == _lastTapKey &&
        lastAt != null &&
        now.difference(lastAt) < const Duration(milliseconds: 1500)) {
      return;
    }
    _lastTapKey = key;
    _lastTapAt = now;

    final router = ref.read(routerProvider);
    try {
      if (tap.isComplete) {
        await ref.read(taskServiceProvider).completeInstance(tap.instanceId);
        await ref.read(pendingTasksProvider.notifier).refresh();
        ref.invalidate(allTasksProvider);
        _showMessage(AppStrings.taskCompleted);
        return;
      }

      if (tap.isSnooze) {
        router.push('${RoutePath.taskDetailOf(tap.instanceId)}?snooze=1');
        return;
      }

      router.push(RoutePath.taskDetailOf(tap.instanceId));
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('处理通知操作失败', error: error, stackTrace: stackTrace);
      // 记录不存在（可能已删除）时，退化为打开详情页由页面提示。
      router.push(RoutePath.taskDetailOf(tap.instanceId));
    }
  }

  void _showMessage(String message) {
    final context = AppRouter.rootNavigatorKey.currentContext;
    if (context == null) return;
    showAppSnack(context, message);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
