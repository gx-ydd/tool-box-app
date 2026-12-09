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
  bool _recovering = false;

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
  Future<void> _recover() async {
    if (_recovering || !mounted) return;
    _recovering = true;
    try {
      if (!_attachmentRecoveryDone) {
        _attachmentRecoveryDone = true;
        // 数据库已提交但附件没写完（恢复过程中被杀掉）：按暂存清单续写。
        // 失败不影响通知对账，只在日志里留痕。
        await ref
            .read(businessBackupServiceProvider)
            .recoverInterruptedAttachments();
      }
      await ref.read(taskServiceProvider).recoverOnStartup();
      // App 可能已在恢复过程中退出：此时再 invalidate / refresh 会把已失活的
      // 订阅者标记为脏，触发「dirty widget in the wrong build scope」。
      if (!mounted) return;
      ref.invalidate(notificationStatusProvider);
      await ref.read(pendingTasksProvider.notifier).refresh();
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('恢复通知调度失败', error: error, stackTrace: stackTrace);
    } finally {
      _recovering = false;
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
