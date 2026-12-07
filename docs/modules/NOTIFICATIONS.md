# 模块：通知（NOTIFICATIONS）

## 职责

把任务执行记录投影成系统一次性通知，并在启动、回前台、任务变更、手动刷新时
对账。**数据库是唯一事实来源，系统通知只是投影。**

## 组成

| 类 | 路径 | 职责 |
| --- | --- | --- |
| `NotificationService` | `core/services/notification_service.dart` | 唯一原生插件入口：初始化、调度、取消、权限、点击回调、测试通知、逾期汇总 |
| `ReminderScheduler` | `features/tasks/domain/services/reminder_scheduler.dart` | 单条记录 → 系统通知，结果回写状态 |
| `NotificationReconcileService` | 同目录 `notification_reconcile_service.dart` | 对账：补注册、清残留/重复、漂移重排、逾期标记 |
| `TaskNotificationCoordinator` | 同目录 `task_notification_coordinator.dart` | 业务侧唯一调用点（事务提交后） |
| `NotificationCoordinator` | `app/presentation/notification_coordinator.dart` | 通知点击 → 路由到任务详情 |

## 状态机（`task_instances.notification_status`）

| 状态 | 含义 |
| --- | --- |
| `pending` | 未处理调度 |
| `scheduled` | 已注册（精确） |
| `deferred` | 已注册但系统降级为非精确 |
| `failed` | 注册失败，`error_message` + `retry_count` 供重试 |
| `cancelled` | 已取消 |
| `expired` | 提醒时间已过，未注册 |

`scheduled` **不等于**已送达，UI 文案不得宣称「已送达」。

## 关键规则

1. 只用 `flutter_local_notifications` 系统调度，禁止 Dart Timer 轮询。
2. 只在数据库事务提交后动通知；失败只写状态，不回滚业务数据。
3. 复用通知 ID 时先 `cancel` 再 `schedule`。
4. 对账只写通知列，不修改 `updated_at`。
5. 单次调度窗口与条数受 `AppConstants` 限制（≤40 条一次性提醒）。
6. 渠道 ID `ops_task_reminder` 不得修改（用户已有通知渠道绑定）。
7. 无法检测的厂商/电池限制显示「未知」，不伪造。

## 权限与降级

- 普通通知权限与精确闹钟权限分别检查
  （`permissionStatus` / `canScheduleExactNotifications`）；
- 未授权精确闹钟 → 注册为非精确并标记 `deferred`，页面提示可能延后；
- 点击通知进入任务详情，payload 为 `task_instances.id`。

## 页面

`NotificationHealthPage`（`/settings/notifications`）：权限状态、待注册数量、
一键对账、发送测试通知、跳转系统设置。

## 测试

`test/notification_reconcile_test.dart`（补注册/清残留/漂移/逾期）、
`test/task_service_test.dart`（调度失败不阻断业务）。
