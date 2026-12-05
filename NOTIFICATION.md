# 通知机制、对账与平台限制（V3.1）

本文件描述提醒链路的真实实现、可靠性边界与真机测试方法。
**所有提醒都依赖操作系统本地通知调度，不使用 Dart Timer、后台轮询或定时查询 SQLite。**

## 1. 组件与职责

| 组件 | 文件 | 职责 |
| --- | --- | --- |
| `NotificationService` | `core/services/notification_service.dart` | 初始化、权限查询/申请、注册/取消通知、测试通知、逾期汇总、点击事件流 |
| `ReminderScheduler` | `features/tasks/domain/services/reminder_scheduler.dart` | 单条记录调度：注册、取消、把结果写回 SQLite |
| `NotificationReconcileService` | `features/tasks/domain/services/notification_reconcile_service.dart` | 全量对账：缺失补注册、漂移重排、残留清理、逾期标记、滚动窗口 |
| `TaskService` | `features/tasks/domain/services/task_service.dart` | 业务写操作（新增/修改/完成/延迟/删除）+ 启动修复入口 |
| `NotificationCoordinator` | `app/presentation/notification_coordinator.dart` | 点击处理、冷启动、回前台恢复、任务变更去抖对账 |
| `SystemSettingsService` | `core/services/system_settings_service.dart` | 打开通知设置、电池优化与后台限制检测（原生 MethodChannel） |
| 提醒健康检查页 | `features/settings/presentation/pages/notification_health_page.dart` | 诊断与手动修复入口 |

- 插件：`flutter_local_notifications` 23.x
- 时区：`timezone` + `flutter_timezone`，`tz.local` 指向设备时区
- 渠道：`ops_task_reminder`（importance/priority max/high）
- iOS 类别：`ops_task_actions`

## 2. 调度模型

1. 任务定义按周期滚动生成 `task_instances`（未来 30 天窗口，单次最多 8 条）；
2. 每条未来记录注册**一次性**通知（`zonedSchedule`），**不使用** `matchDateTimeComponents`；
3. 同时最多注册 **60 条**（iOS 上限 64，保留 4 条余量给测试通知与逾期汇总）；
4. 超出窗口的记录保留 `notification_status = pending`，由后续对账递补；
5. 通知 ID 从 `1 ~ 2^31-2` 随机分配并持久化，重排时复用原 ID，避免 ID 膨胀。

选择滚动调度而非系统重复通知的原因：

- 每条通知与一条执行记录一一对应，完成/延迟/取消可精确取消；
- 「停止重复」后不会继续触发；
- 规避 iOS 64 条上限导致的静默丢弃。

## 3. 通知状态（SQLite）

`task_instances` 上新增六个字段，SQLite 是唯一事实来源：

| 字段 | 说明 |
| --- | --- |
| `notification_id` | 系统通知 ID |
| `notification_status` | `pending` / `scheduled` / `deferred` / `failed` / `cancelled` / `expired` |
| `notification_scheduled_at` | 注册时对应的提醒时间（UTC），用于检测"提醒时间已变化" |
| `notification_error` | 最近一次失败/降级原因（用户可读） |
| `notification_retry_count` | 连续失败次数 |
| `notification_last_checked_at` | 最近一次检查时间（UTC） |

语义：

- `pending`：尚未注册，包含"超出滚动窗口、等待后续调度"；
- `scheduled`：已用精确闹钟注册，**不代表用户已收到**；
- `deferred`：已注册，但系统只能按非精确模式投递（缺少精确闹钟权限）；
- `failed`：注册失败，下一次对账自动重试；
- `cancelled`：任务结束/时间变更后主动取消；
- `expired`：提醒时间已过且未送达，由对账标记。

## 4. 对账（`NotificationReconcileService`）

### 4.1 触发时机

| 时机 | 入口 |
| --- | --- |
| App 启动 | `NotificationCoordinator` 首帧 → `TaskService.recoverOnStartup()` |
| 回到前台 | `didChangeAppLifecycleState(resumed)` |
| 任务变更 | `TaskChangeNotifier` 广播 → 去抖 2 秒后对账 |
| 手动刷新 | 待处理页刷新 / 健康检查页「立即修复」 |

启动流程固定为：`rollForward()`（补齐周期记录）→ `reconcile()`（校准通知）。

### 4.2 对账步骤

```text
读取插件待调度通知（id + payload）
读取 SQLite 全部未处理记录（pending/snoozed）
  ├─ payload 不在未处理集合 → 取消（已完成/已取消/已删除的残留）
  ├─ 同一 payload 多条 → 只保留与数据库一致的一条，其余取消
  ├─ reminder_at <= now → 取消 + 标记 expired（不补弹历史提醒）
  └─ reminder_at > now → 按时间排序，保留最近 60 条
        ├─ 已注册且 scheduled_at == reminder_at → healthy
        ├─ 已注册但时间不一致 → 取消后用原 ID 重注册
        ├─ 数据库有 ID 但系统没有 → 补注册
        └─ 超出 60 条 → 取消并标记 pending（等待调度）
写入最近同步时间与结果摘要（shared_preferences）
```

补充规则：

- 对账只更新通知元数据列，**不修改 `updated_at`**，避免干扰 AI 操作的并发修改检测；
- 同一时刻只允许一个对账任务运行（防重入）；
- 插件返回的待调度列表只能证明"已注册"，不能证明"已送达"；
- 对账幂等：重复执行不会重复注册或重复弹通知。

### 4.3 逾期汇总补提醒

长时间未打开 App 后可能累积多条逾期记录。对账不会逐条补弹，而是：

- 把逾期记录标记为 `expired`（清理可能迟到的通知）；
- 若本次确实有"曾经注册过但已错过"的记录，发送**一条**汇总通知
  （固定 ID `900001`）：`有 N 个运维任务已逾期`；
- 再次对账不会重复发送（状态已是 `expired`）。

任务详情与列表仍按逾期状态展示，用户可逐条处理。

## 5. 通知交互

| 按钮 | actionId | 行为 |
| --- | --- | --- |
| 已处理 | `complete` | 标记完成（幂等）、取消通知、周期任务继续生成下一条 |
| 稍后提醒 | `snooze` | 打开任务详情并弹出延迟选项：10 分钟 / 1 小时 / 1 星期 / 1 个月 / 3 个月（自然月计算） |
| 查看任务 | `open` | 打开任务详情 |

- 受平台通知按钮数量限制，不直接放置 5 个延迟按钮，而是通过「稍后提醒」进入选择页；
- 所有按钮设置为**打开界面**（Android `showsUserInterface = true`、iOS `foreground`），
  业务写库在 App 前台完成，保证幂等并避免后台 isolate 插件注册/并发写库风险；
- 冷启动由 `getNotificationAppLaunchDetails` 接管，先初始化数据库与 Riverpod 容器再处理；
- 连续点击同一按钮 1.5 秒内只处理一次（协调器去重），`completeInstance` 本身也幂等。

## 6. Android 配置

### 6.1 权限（`AndroidManifest.xml`）

| 权限 | 用途 |
| --- | --- |
| `POST_NOTIFICATIONS` | Android 13+ 通知权限（运行时申请） |
| `SCHEDULE_EXACT_ALARM` | Android 12+ 精确闹钟（需用户主动授权） |
| `RECEIVE_BOOT_COMPLETED` | 重启后恢复通知 |
| `VIBRATE` / `WAKE_LOCK` | 震动与唤醒 |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | 健康检查页跳转电池优化白名单 |

### 6.2 组件

| 组件 | 作用 |
| --- | --- |
| `ScheduledNotificationReceiver` | 到时投递通知（插件要求） |
| `ScheduledNotificationBootReceiver` | 接收 `BOOT_COMPLETED` 与 `MY_PACKAGE_REPLACED`，插件据此重排已注册通知（应用更新后同样生效） |
| `ActionBroadcastReceiver` | 非界面型通知动作的兜底回调；本应用按钮均为界面型，后台回调不写库 |

### 6.3 精确闹钟授权流程

**不声明 `USE_EXACT_ALARM`**。该权限会被系统自动授予，导致
`canScheduleExactAlarms()` 恒为 true、系统授权页不再弹出（点按钮"没反应"），
且 Google Play 仅允许闹钟/日历类应用使用。应用统一走 `SCHEDULE_EXACT_ALARM`
的用户主动授权流程。

状态判断与申请：

| 场景 | 行为 |
| --- | --- |
| Android 12 以下（API < 31） | 显示「当前系统无需额外授权」，不展示申请按钮 |
| API ≥ 31 且已授权 | 显示「已授权」，按钮禁用，不重复跳转 |
| API ≥ 31 未授权 | 显示「申请闹钟授权」，点击后打开系统特殊访问授权页 |
| 权限查询失败 | 显示「检查失败，请重试」，不使用缓存的授权状态 |

申请链路：

```text
按钮 → NotificationService.requestExactAlarmPermission()
 ├─ 读取 androidInfo（SDK/targetSdk/包名）并写日志
 ├─ 已授权 → 直接返回 alreadyGranted（不打开页面）
 ├─ 插件实例为空 / 抛 PlatformException / MissingPluginException
 │    → 原生通道 openExactAlarmSettings() 兜底：
 │       ACTION_REQUEST_SCHEDULE_EXACT_ALARM(package) →
 │       同上（无 data）→ ACTION_APPLICATION_DETAILS_SETTINGS →
 │       全部失败则提示手动路径
 └─ 插件正常 → 打开系统页并等待返回
      → 重新查询 canScheduleExactAlarms()（不以插件返回值判断）
      → granted / notGranted / openedSettings 三种结果均有明确提示
```

返回应用后的刷新：

- 健康检查页监听 `AppLifecycleState.resumed`，重新查询通知权限与精确闹钟权限、
  刷新 Riverpod Provider 与按钮状态；
- 若检测到「由未授权变为已授权」，立即调用 `NotificationReconcileService.reconcile()`；
- 对账会把 `deferred`（非精确）记录取消并按 `exactAllowWhileIdle` 重新注册，
  状态回到 `scheduled`；权限被撤销时反向降级为 `deferred`；
- 系统强制停止、授权页被 OEM 移除等情况无法自动恢复，界面给出手动路径，不静默失败。

所有关键节点（点击、SDK 版本、插件可用性、授权前后状态、Intent action、异常堆栈）
都会写入 Debug 日志；原生侧使用 `ZodiacSystemSettings` 标签输出 `Log.i/w/e`。

### 6.4 调度模式

- 有精确闹钟权限：`exactAllowWhileIdle`；
- 无权限：自动降级 `inexactAllowWhileIdle`，状态记为 `deferred`，
  健康检查页与首页横幅提示"可能延后"；不会静默失败。

### 6.5 强制停止

用户在系统设置中「强行停止」后，Android 会清除所有闹钟与广播，
**在用户再次手动打开 App 前无法送达任何提醒**，这是系统行为，App 无法绕过。
再次打开 App 时对账会补齐后续通知。

## 7. iOS 配置

- `Info.plist` 已配置通知类别动作由 `NotificationService.initialize()` 注册；
- `AppDelegate` 设置 `UNUserNotificationCenter.current().delegate = self`，前台也展示横幅；
- 权限由 `requestPermissions(alert/badge/sound)` 申请，`checkPermissions()` 查询；
- 无精确闹钟概念，`exactAlarmAllowed` 恒为 `true`；
- 不使用 BGTask / 后台任务做定时提醒，完全依赖 `UNUserNotificationCenter`；
- **待调度上限 64 条**：业务层限制 60 条，长期不打开 App 时超出窗口的提醒不会注册，
  回前台后由对账递补（这也意味着"第 61 条之后的提醒"在长期不打开 App 时不会送达）。

## 8. 权限申请与引导

| 场景 | 入口 |
| --- | --- |
| 首次使用 | 首页横幅「去开启」→ 申请通知权限；失败时继续引导精确闹钟 |
| 精确闹钟被撤销 | 首页横幅显示「去开启精确」；健康检查页可再次跳转 |
| 通知设置 | 健康检查页「打开通知设置」（Android 原生跳转；iOS 不支持自动跳转时给出路径提示） |
| 电池优化 | 健康检查页「电池优化白名单」（Android） |
| 权限关闭 | 不静默失败：横幅 + 健康页红色标记 |

## 9. 提醒健康检查页

路径：设置 → 提醒健康检查（`/settings/notifications`）。

展示内容：

- 通知权限、精确闹钟（仅 Android）、电池优化（无法检测显示「未知」）、后台限制（未知不伪造）；
- 设备时区、通知服务是否初始化；
- 待提醒任务数、已注册通知数、等待调度数、降级数、失败数；
- 最近一次同步时间与结果摘要、下一次计划提醒时间；
- 调度异常记录（标题、提醒时间、失败次数、原因）。

操作：申请通知权限、申请精确闹钟、电池优化白名单、打开通知设置、发送测试通知、
立即修复通知、查看异常记录。

「已注册通知数」来自插件 `pendingNotificationRequests()`；
「等待调度数」= 未来待提醒数 − 已注册数（下限 0）。

## 10. 真机测试清单

测试环境：Android 12+ 与 iOS 15+ 各一台真机。

| # | 场景 | 预期 | 状态 |
| --- | --- | --- | --- |
| 1 | App 前台 | 通知按系统能力展示，按钮可用 | 未测试（需真机） |
| 2 | App 退到后台 | 到时收到通知 | 未测试 |
| 3 | 从最近任务划掉 App | 到时收到通知（受厂商策略影响） | 未测试 |
| 4 | 进程被系统回收 | 到时收到通知 | 未测试 |
| 5 | Android 强制停止 | **无法送达**，需手动打开 App 后恢复 | 平台限制 |
| 6 | 手机锁屏 | 到时收到通知 | 未测试 |
| 7 | 手机重启 | 已注册通知由 BootReceiver 重排；打开 App 后对账补齐 | 未测试 |
| 8 | 手机断网 | 本地通知不受影响 | 未测试 |
| 9 | 开启省电模式 | 可能延后；健康页显示电池优化状态 | 未测试 |
| 10 | 通知权限被关闭 | 横幅提示；通知不送达；健康页标红 | 未测试 |
| 11 | 精确闹钟被撤销 | 降级为非精确，状态 `deferred`，横幅提示 | 未测试 |
| 12 | 修改系统时间/时区 | 回前台对账按 `reminder_at` 重排；逾期标记 `expired` | 未测试 |
| 13 | 超过 64 条待提醒 | 只注册最近 60 条，其余 `pending`，回前台递补 | 未测试 |
| 14 | 通知操作重复点击 | 完成/延迟只执行一次 | 未测试（逻辑已幂等） |
| 15 | AI 新增/修改/删除任务 | 任务变更后 2 秒内对账，通知与数据一致 | 未测试 |

**说明**：上表"未测试"表示当前开发环境缺少 Android/iOS 构建与真机条件，
不代表功能未实现；逻辑部分已由单元测试覆盖（见第 12 节）。
本应用**不承诺**通知在所有情况下 100% 准时送达。

## 10.1 ADB 排查（真机）

```bash
# 系统版本
adb shell getprop ro.build.version.sdk

# 应用实际权限（把 com.example.zodiac 换成 applicationId）
adb shell dumpsys package com.example.zodiac | grep -A2 -E "SCHEDULE_EXACT_ALARM|POST_NOTIFICATIONS"

# 精确闹钟 AppOps 状态
adb shell appops get com.example.zodiac SCHEDULE_EXACT_ALARM

# 直接打开系统授权页（验证系统入口是否可用）
adb shell am start -a android.settings.REQUEST_SCHEDULE_EXACT_ALARM \
  -d package:com.example.zodiac

# 查看已注册闹钟与日志
adb shell dumpsys alarm | grep -A3 com.example.zodiac
adb logcat | grep -E "ZodiacSystemSettings|flutter"
```

注意：不要用 `adb shell appops set ... allow` 强制授权来掩盖应用自身流程问题；
它只能用于确认"授权后通知是否能恢复"。

## 11. 已知平台限制

- **强制停止**（Android）：所有闹钟被清除，无法绕过；
- **厂商后台策略**：部分 ROM 需手动允许自启动/后台运行，无统一检测 API，健康页显示「未知」；
- **电池优化**：未加入白名单时，Doze 可能延后非精确通知；
- **精确闹钟**：未授权时系统可能延迟数分钟；
- **iOS 64 条上限**：超出窗口的提醒需回 App 后递补；
- **用户关闭通知权限**：App 无法主动恢复，只能引导；
- **系统时间被手动调整**：已注册通知按原时间点触发，回前台对账后会重排未来提醒。

## 12. 自动化测试覆盖

`test/notification_reconcile_test.dart`（10 个用例）：

- 系统通知缺失 → 补注册并写回 `scheduled`；
- 已完成任务的残留通知 → 取消；
- 提醒时间变化 → 取消旧通知并按新时间重注册；
- 逾期 → 标记 `expired`、只发一条汇总且不重复；
- 超过 60 条 → 取消超出部分并标记 `pending`；
- 调度失败 → 记录原因与重试次数，下次对账自动重试成功；
- 精确闹钟缺失 → `deferred`，对账视为健康；
- 重复注册 → 只保留一条；
- 同步时间与摘要持久化；
- 重复对账幂等。

另有 `test/task_service_test.dart`、`test/asset_import_test.dart` 等覆盖任务写操作与
资产续费提醒的通知联动；`test/database_migration_test.dart`、`test/asset_migration_test.dart`
覆盖 v1/v2 → v4 的迁移与历史状态回填。

## 13. 时序示例：创建每周任务

```text
createTask
 ├─ 事务：insert tasks + insert task_instances + insert log
 ├─ scheduleFor：zonedSchedule(精确或降级) → notification_status/ scheduled_at
 └─ rollForward：补齐未来 30 天记录（≤8 条），逐条注册

点击「已处理」
 ├─ 前台：事务 status=completed + 日志
 ├─ cancel(notification_id) → notification_status=cancelled
 ├─ rollForward：确保下一条周期记录存在
 └─ TaskChangeNotifier → 2 秒后对账（幂等）

启动 / 回前台
 ├─ rollForward
 └─ reconcile：补注册 / 清残留 / 重排漂移 / 标记逾期 / 汇总提醒
```

---

## V3.2.0 补充

- 通知机制本身未改动：仍由 `flutter_local_notifications` 系统调度，SQLite 为唯一事实来源，
  六态状态、对账服务与 60 条窗口全部沿用。
- 数据库升级到 v5 后，`task_instances` 的通知字段保持不变，迁移完成后
  `recoverOnStartup()` 会重新对账，保证升级用户不会丢提醒。
- **备份恢复后必须重新注册通知**：`BusinessBackupService` 在恢复事务提交后调用
  `TaskService.recoverOnStartup()`，不沿用旧设备的系统通知注册状态。
- 工作台「提醒健康检查」入口保留，同时可从工作台的运维管理分组进入。
