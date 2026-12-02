# 通知机制与平台限制

## 1. 实现概览

| 组件 | 文件 | 职责 |
| --- | --- | --- |
| `NotificationService` | `lib/core/services/notification_service.dart` | 初始化、权限申请、注册/取消通知、事件回调 |
| `ReminderScheduler` | `features/tasks/domain/services/reminder_scheduler.dart` | 单条记录调度、全量同步与修复、失败记录 |
| `TaskService.rollForward` | `features/tasks/domain/services/task_service.dart` | 滚动生成执行记录 |
| `NotificationCoordinator` | `app/presentation/notification_coordinator.dart` | 监听点击、冷启动处理、前台恢复 |
| `TaskGenerationService` | `features/tasks/domain/services/task_generation_service.dart` | 生成下次待办后注册新通知、完成原任务后取消旧通知 |

- 插件：`flutter_local_notifications` 23.x
- 时区：`timezone` + `flutter_timezone`（设备时区，初始化后 `tz.local` 指向本地时区）
- 通知渠道：`ops_task_reminder`（重要性/优先级 `max/high`，用于提醒场景）
- iOS 类别：`ops_task_actions`，含三个前台动作

## 2. 调度策略：滚动调度

不使用插件的 `matchDateTimeComponents` 注册"无限重复"通知，而是：

1. 任务定义按周期滚动生成 `task_instances`（未来 30 天窗口，单次最多 8 条）；
2. 每条未来记录注册一条**一次性**通知（`zonedSchedule`）；
3. 同时注册上限 40 条（iOS 待调度通知上限为 64，预留余量）；
4. App 启动、回到前台、任务变更后调用 `syncAll()` 校准。

这样做的原因：

- 每条通知与一条执行记录一一对应，完成/延迟/取消时可以精确取消，不会出现"任务已完成但通知仍在"；
- 避免周期通知在用户停止重复后继续触发；
- 规避 iOS 64 条上限导致的静默丢弃。

**通知 ID**：从 `1 ~ 2^31-2` 随机分配并持久化到 `task_instances.notification_id`；延迟时复用原 ID 重新注册。

## 3. 通知内容与交互

标题：任务标题快照。
正文：描述摘要（截断 60 字）+ 计划时间。

| 按钮 | actionId | 行为 |
| --- | --- | --- |
| 已处理 | `complete` | 标记本次记录完成、取消通知、周期任务继续生成下一条 |
| 稍后提醒 | `snooze` | 打开任务详情并自动弹出延迟选项（10 分钟 / 1 小时 / 1 星期 / 1 个月 / 3 个月） |
| 查看任务 | `open` | 打开任务详情 |

实现选择：**所有按钮都配置为打开界面**（Android `showsUserInterface = true`，iOS `DarwinNotificationActionOption.foreground`）。

原因：后台 isolate 写 SQLite 需要额外注册插件、并存在与主 isolate 并发写库的风险。统一在前台处理可以保证：

- 操作幂等（先读状态再写，重复点击不会重复完成）；
- 写库、取消通知、刷新列表在同一流程内完成；
- 不需要维护第二套"后台专用"数据访问逻辑。

代价：点击按钮会先把 App 拉到前台（符合需求中"点击稍后提醒后可进入专用弹窗"的描述）。

## 4. 权限

### Android

| 权限 | 用途 | 申请方式 |
| --- | --- | --- |
| `POST_NOTIFICATIONS` | Android 13+ 发送通知 | `requestNotificationsPermission()`，首页横幅/设置页触发 |
| `SCHEDULE_EXACT_ALARM` | Android 12+ 精确提醒 | `requestExactAlarmsPermission()` 跳转系统设置 |
| `USE_EXACT_ALARM` | 系统可直接授予精确闹钟 | 清单声明 |
| `RECEIVE_BOOT_COMPLETED` | 重启后恢复已注册通知 | 清单声明 + 插件 BootReceiver |
| `VIBRATE` / `WAKE_LOCK` | 提醒震动与唤醒 | 清单声明 |

未获得精确闹钟权限时，自动降级为 `inexactAllowWhileIdle`（可能延后几分钟），并在首页横幅提示。

### iOS

- 首次调用 `requestPermissions(alert/badge/sound)` 时由系统弹窗；
- `AppDelegate` 设置 `UNUserNotificationCenter.current().delegate = self`，保证前台也展示横幅并回调按钮事件；
- 无精确闹钟概念；待调度通知上限 64 条，已在业务层限制为 40 条。

## 4.1「生成下次待办」的通知处理

- 「生成下次待办」不改变原任务状态，因此**不会**取消原通知；只有新任务注册新通知。
- 「完成并生成下次待办」在数据库事务中同时完成原任务并创建新任务；
  事务提交后再取消原通知、注册新通知（外部副作用不参与事务）。
- 调度失败仍然只记录 `notification_state = failed` 与操作日志，不影响任务数据；
  下一次 App 启动 / 回到前台由 `syncAll()` 重试。
- 新旧任务的通知 ID 完全独立，避免互相覆盖。

## 5. 可靠性设计

| 场景 | 处理 |
| --- | --- |
| App 在前台 | 通知照常展示（iOS 由 delegate 控制），按钮事件走前台回调 |
| App 在后台 / 进程被回收 | 由系统闹钟触发，`zonedSchedule` 已持久化 |
| 手机重启 | 插件 `ScheduledNotificationBootReceiver` 恢复；App 启动后 `syncAll` 再次校准 |
| 用户修改系统时间 | 下次启动/回前台时按 `reminder_at` 重新评估；已逾期的记录不再注册通知，直接在列表展示 |
| 用户修改设备时区 | 通知按任务创建时区计算；展示始终用设备当前时区 |
| 通知权限被关闭 | 首页横幅与设置页显示"未开启"，点击可跳转申请；不静默失败 |
| Android 电池优化 | 可能延迟；无法绕过，属平台限制 |
| 重复点击通知按钮 | `completeInstance` 幂等：已完成直接返回；`cancelInstance` 同理 |
| 任务已删除但仍有通知 | `deleteTask` 取消全部未处理通知；`syncAll` 还会清理 payload 已不在未处理集合中的残留通知 |
| AI 批量删除 / 完成 / 延迟 | 复用同一业务服务与调度器，批量事务提交后统一取消受影响的旧通知 |
| 页面刷新 | 只重新查询数据库与校准通知，**不会**重复生成执行记录或重复注册通知（唯一索引 + `syncAll` 幂等） |
| 调度失败 | 写 `notification_state = failed` + 操作日志；下次启动/前台自动重试 |

## 6. 时序示例：创建每周任务

```text
createTask
 ├─ 事务：insert tasks + insert task_instances(第一条) + insert log
 ├─ scheduleFor(第一条)：zonedSchedule(id=随机, when=reminder_at)
 └─ rollForward：按周期生成未来 30 天记录（≤8 条），逐条注册通知

用户点"已处理"
 ├─ 事务：status=completed, completed_at=now, insert log
 ├─ cancel(notification_id)
 └─ rollForward：确保下一条周期记录存在并已注册通知
```

## 7. 真机测试步骤

前置：使用 Android 12+ 与 iOS 15+ 各一台设备，`flutter run` 安装。

1. **基础提醒**：新建任务，提醒时间设为 3 分钟后 → 退到桌面等待 → 通知按时到达，标题/正文/计划时间正确。
2. **已完成不再提醒**：点击通知"已处理" → 打开 App 弹出"已标记为完成" → 再次等待原时间点，无重复通知。
3. **延迟**：新建任务，通知到达后点"稍后提醒" → 选择"10 分钟后" → 详情页提醒时间更新、状态为"已延迟" → 10 分钟后再次提醒。
4. **周期不变量**：每周任务延迟 1 小时后，检查任务详情"计划时间"未变，下一次周期时间仍为原规则。
5. **重启恢复**：注册一条 10 分钟后的提醒 → 重启手机 → 通知仍能到达。
6. **权限关闭**：系统设置关闭通知权限 → 回到 App，首页顶部出现提示横幅；重新开启后横幅消失。
7. **精确闹钟（Android 12+）**：关闭"闹钟和提醒"权限 → 设置页显示"未允许精确提醒"，提醒仍会到达但可能延迟。
8. **进程杀死**：从最近任务中划掉 App → 等待提醒 → 通知仍到达（受厂商后台策略影响）。
9. **删除清理**：删除一个待处理任务 → 到原提醒时间不再收到该任务通知。
10. **冷启动跳转**：杀掉 App 后点击通知 → App 启动并直接进入对应任务详情。

## 8. 已知无法保证的情况

- 用户在系统设置中"强行停止"应用（Android）：所有闹钟被清除，直到用户再次手动打开 App。
- 部分厂商的省电策略会限制后台闹钟（需用户将应用加入白名单）。
- 未授予精确闹钟权限时，系统可能将提醒推迟数分钟。
- iOS 用户手动关闭"允许通知"后，App 无法主动恢复，只能提示用户前往系统设置。

因此本文档与 README 均不承诺 100% 准时送达，只保证在系统允许的前提下尽可能准时。
