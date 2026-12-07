import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/notification_service.dart';
import '../../features/tasks/domain/services/notification_reconcile_service.dart';
import '../../features/tasks/domain/services/reminder_scheduler.dart';
import 'core_providers.dart';
import 'database_providers.dart';

/// 通知能力装配。
///
/// 职责划分（见 `docs/modules/NOTIFICATIONS.md`）：
/// - [notificationServiceProvider]：唯一原生插件入口（调度/取消/权限/回调）；
/// - [reminderSchedulerProvider]：把一条执行记录投影成系统通知；
/// - [notificationReconcileServiceProvider]：启动、回前台、手动刷新时对账。
///
/// 业务服务不得直接调用 flutter_local_notifications。
final Provider<NotificationService> notificationServiceProvider =
    Provider<NotificationService>(
      (ref) => throw StateError('notificationServiceProvider 必须在 main 中注入'),
    );

/// 当前通知权限状态，供首页横幅与设置页展示。
final FutureProvider<NotificationPermissionStatus> notificationStatusProvider =
    FutureProvider<NotificationPermissionStatus>(
      (ref) => ref.watch(notificationServiceProvider).permissionStatus(),
    );

final Provider<ReminderScheduler> reminderSchedulerProvider =
    Provider<ReminderScheduler>(
      (ref) => ReminderScheduler(
        instanceDao: ref.watch(taskInstanceDaoProvider),
        logDao: ref.watch(taskActionLogDaoProvider),
        notificationService: ref.watch(notificationServiceProvider),
      ),
    );

/// 通知对账服务：启动、回前台、任务变更与手动刷新时校准系统通知。
final Provider<NotificationReconcileService>
notificationReconcileServiceProvider = Provider<NotificationReconcileService>(
  (ref) => NotificationReconcileService(
    instanceDao: ref.watch(taskInstanceDaoProvider),
    scheduler: ref.watch(reminderSchedulerProvider),
    notificationService: ref.watch(notificationServiceProvider),
    storageService: ref.watch(storageServiceProvider),
  ),
);
