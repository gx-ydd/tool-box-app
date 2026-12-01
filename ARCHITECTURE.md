# 架构说明

## 1. 总体分层

```text
Presentation（Page / Widget / Provider）
        ↓
Domain（TaskService / RecurrenceService / ReminderScheduler / AiChatEngine）
        ↓
Data（Repository / DAO / Model）
        ↓
Core（Database / Notification / Storage / Utils / Widgets）
```

依赖方向单向向下：UI 不直接访问 SQLite，`core` 不依赖任何业务模块。

| 层 | 位置 | 职责 |
| --- | --- | --- |
| Presentation | `features/*/presentation` | 页面渲染、交互、状态订阅。`providers` 持有不可变状态对象 |
| Domain | `features/tasks/domain`、`features/ai_assistant/domain` | 业务规则：周期计算、滚动生成、通知调度、AI 工具编排 |
| Data | `features/*/data` | 模型、SQL、仓储；只做数据存取与映射 |
| Core | `lib/core` | 数据库初始化、通知/时区/存储服务、工具函数、通用组件 |

## 2. 关键模块

### 2.1 任务数据模型

- `TaskDefinition`：任务定义（标题、描述、重复类型、重复规则、首次提醒时间、时区、是否活跃）。
- `TaskInstance`：执行记录（计划时间 `scheduledAt`、当前提醒时间 `reminderAt`、状态、通知 ID、延迟次数、完成时间、标题/描述快照）。
- `TaskActionLog`：操作日志（创建、修改、完成、延迟、取消、停止重复、删除、通知失败）。

**为什么拆成两张表**：周期任务需要保留每一次历史执行记录。若只用一张表反复更新提醒时间，历史会被覆盖，无法统计完成率、也无法在详情页回溯。拆分后，修改任务只影响未来的执行记录，历史快照不受影响。

### 2.2 周期计算（`RecurrenceService`）

- 输入：上次计划时间（UTC）、重复类型、规则、任务时区。
- 输出：下一次计划时间（UTC）。
- 使用 `timezone` 包在任务时区内计算，避免设备换时区或夏令时导致时间漂移。
- 每月规则：日期不存在时收敛到当月最后一天；之后再按原始日期计算（1 月 31 日 → 2 月 28 日 → 3 月 31 日）。
- `occurrencesInRange` 用于 AI 推算未来尚未生成记录的计划。

### 2.3 业务服务（`TaskService`）

负责所有写操作，并保证：

- 「执行记录 + 操作日志」在同一事务内提交；
- 通知调度在事务之后执行，失败只记录状态，不阻断业务；
- 完成操作幂等（重复点击不会产生重复日志或重复生成）；
- 删除为软删除，历史记录保留。

`rollForward` 负责向前滚动生成执行记录：

1. 取该任务最新的执行记录作为游标；
2. 按周期计算下一次计划时间，直到超过「当前时间 + 30 天」窗口；
3. 跳过 30 天以前的陈旧周期点，避免长时间未打开 App 时一次补齐大量历史；
4. 单次最多生成 8 条，`task_id + scheduled_at` 唯一索引兜底去重。

### 2.4 通知调度（`ReminderScheduler`）

- 只注册一次性通知（`zonedSchedule`，不设置 `matchDateTimeComponents`），由业务层滚动维护，避免无限重复通知。
- 单次最多注册 40 条（iOS 系统上限 64，预留余量）。
- `syncAll` 做三件事：取消已完成/已取消任务残留的通知、为遗漏的未来提醒补注册、按提醒时间优先注册最近的记录。
- 调度失败时写入 `notification_state = failed` 并记录日志，下次启动自动重试。

### 2.5 AI 助手

```text
ChatNotifier → AiChatEngine → OpenAiClient（SSE）
                    ↓
              AiToolRegistry → LocalTaskQueryService → SQLite
```

- `OpenAiClient`：端点归一化（自动补 `/v1`）、流式解析、异常映射（401/402/404/429/5xx/超时/取消）。
- `AiToolRegistry`：9 个只读工具，标准 OpenAI `tools` 声明；工具执行失败返回 JSON 错误而不是抛出，保证对话可继续。
- `AiChatEngine`：最多 4 轮工具调用；若模型不支持 tools（400 且提示与 tool 相关），自动降级为把本地任务摘要注入系统提示词。
- `ChatNotifier`：消息持久化、流式增量更新、停止/重新生成、会话管理。

## 3. 状态管理约定

- 统一使用 `Notifier` + 不可变状态类；状态类提供 `copyWith`，可空字段使用 `T? Function()?` 形式以便显式清空。
- 异步加载完成后必须检查 `ref.mounted` 再写 `state`。
- 列表页状态包含 `isLoading / isLoadingMore / errorMessage / items / query / hasMore`，分页只在数据库层做。
- 错误统一为 `AppException`，UI 只展示 `message`，`detail` 仅用于日志（并脱敏）。

## 4. 路由

`go_router` + `StatefulShellRoute.indexedStack`：

- `/pending`、`/all`、`/assistant`：三个 Tab，各自保留导航栈与滚动位置。
- `/task/new`、`/task/:id`、`/task/:id/edit`、`/settings`、`/settings/ai`：挂在根导航器上，覆盖底部导航。

通知点击通过 `GoRouter.push` 直接跳转，不依赖 `BuildContext`。

## 5. 启动与生命周期

`main()` 顺序：日志 → 本地化 → 数据库 → 时区 → 配置存储 → 安全存储 → 通知服务 → `runApp`。任一基础设施失败时展示兜底错误页，不白屏。

`NotificationCoordinator`（在 `MaterialApp.router` 的 builder 内）：

- 监听通知点击/按钮事件；
- 冷启动时消费 `getNotificationAppLaunchDetails` 的 payload；
- 回到前台时执行 `recoverOnStartup()`（补齐记录 + 校准通知）并刷新列表。

## 6. 扩展指引

**新增一个页面**

1. 在 `features/<模块>/presentation/pages` 新建页面；
2. 在 `app/router/route_path.dart` 增加路径常量；
3. 在 `app/router/app_router.dart` 注册路由（Tab 内页面放进对应 branch）。

**新增一次数据库迁移**

1. `AppConstants.databaseVersion` +1；
2. 在 `AppDatabase._migrations` 中加入 `目标版本: 脚本`；
3. 更新 `DATABASE.md`。

**新增一个 AI 工具**

1. 在 `LocalTaskQueryService` 增加查询方法；
2. 在 `AiToolRegistry` 增加 schema 与 `execute` 分支；
3. 在 `ChatNotifier._toolLabel` 增加中文状态文案；
4. 在 `test/ai_assistant_test.dart` 覆盖参数解析与返回结构。
