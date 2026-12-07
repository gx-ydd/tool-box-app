# 模块：任务（TASKS）

## 职责

任务模板（`tasks`）与执行记录（`task_instances`）的创建、修改、完成、延迟、
取消、周期滚动，以及分类（`task_categories`）与操作日志（`task_action_logs`）。

## 对外入口

`TaskService`（`lib/features/tasks/domain/services/task_service.dart`）——
页面、AI 操作执行器、资产续费提醒、备份恢复都只依赖它。

| 方法 | 语义 |
| --- | --- |
| `createTask` | 建定义 + 第一条执行记录 + 日志（单事务），随后注册通知、补窗口 |
| `updateTask` | 改定义；时间/周期变化时重排未完成记录 |
| `deleteTask` | 软删除（`deleted_at`），取消未完成记录与通知 |
| `stopRepeat` | 停止后续重复，保留最近一条待处理 |
| `completeInstance` | 完成单次记录（幂等） |
| `snoozeInstance` | 延迟：只改 `reminder_at` |
| `rescheduleInstance` | 改单次提醒时间（编辑与 AI 共用） |
| `cancelInstance` | 取消单次记录 |
| `rollForward` | 补齐未来 30 天窗口的周期记录 |
| `recoverOnStartup` | 启动/回前台：补齐 + 通知对账 |

## 内部拆分（V3.3.2）

```text
task_service.dart              门面（保持原有公开 API）
task_definition_service.dart   定义增删改、停止重复、快照同步
task_execution_service.dart    单次记录状态流转
task_occurrence_service.dart   周期记录滚动（幂等）
task_notification_coordinator.dart  事务后通知注册/取消/改期
task_rules.dart                标题/描述/时间/周期校验（纯函数）
task_generation_service.dart   生成下次待办 / 完成并生成
recurrence_service.dart        纯日期计算
```

## 主要页面

- `PendingTasksPage`（`/pending`）待处理分组
- `AllTasksPage`（`/all`）全部/历史
- `TaskDetailPage`（`/task/:id`）、`TaskEditPage`（`/task/new`、`/task/:id/edit`）
- `OperationsCalendarPage`（`/calendar`）

## 数据表

`tasks`、`task_instances`、`task_action_logs`、`task_categories`

## 关键规则

1. 定义与执行记录必须区分：完成一次周期任务**不**结束定义。
2. `scheduled_at`（计划）与 `reminder_at`（实际提醒）分离；延迟只改后者。
3. 标题/描述/分类名在实例上是快照，改定义不改历史。
4. 查询必须过滤 `tasks.deleted_at IS NULL`（`TaskRepository._baseSelect`）。
5. 「完成并生成下次待办」在同一事务；新任务独立（`repeat=none`）。
6. 编辑重排：保留一条载体记录并改期，其余未完成记录删除并取消通知。
7. `(task_id, scheduled_at)` 有唯一索引，改期前先清重复行。

## 禁止

- 直接写 `tasks` / `task_instances`（必须经 `TaskService`）。
- 把「延迟」实现为新建记录。
- 修改 `RecurrenceService` 的日期语义（月末、闰年、跨时区已有测试锁定）。

## 测试

`test/task_service_test.dart`、`test/task_generation_test.dart`、
`test/recurrence_service_test.dart`、`test/task_category_test.dart`、
`test/pending_grouper_test.dart`、`test/refactor_structure_test.dart`
