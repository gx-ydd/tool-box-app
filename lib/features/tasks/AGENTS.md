# AGENTS.md（任务模块专用）

> 全局规则见根目录 `AGENTS.md`，此处只写本模块的特殊约束。

## 只能通过 `TaskService` 写任务

页面、AI、资产、备份一律调用 `TaskService`；子服务
（`TaskDefinitionService` / `TaskExecutionService` / `TaskOccurrenceService`）
只在 `TaskService` 内部使用。

## 事务边界

- 定义 + 执行记录 + 操作日志必须在同一事务；
- 通知只能在事务提交后经 `TaskNotificationCoordinator` 处理；
- 禁止在已开启事务中再开连接或嵌套事务。

## 四种语义不可混淆

`snooze`（改本次 `reminder_at`）、周期滚动（新增执行记录）、
生成下次待办（新任务）、完成并生成（完成 + 新任务，单事务）。

## 改周期/时间的影响

必须重排**所有未完成**记录：保留一条载体改期，其余删除并取消通知；
已完成/已取消历史不动。改期前清理同 `(task_id, scheduled_at)` 的重复行。

## 软删除

删除任务写 `tasks.deleted_at`；查询必须过滤（`TaskRepository._baseSelect`）。
按 `task_id` 回溯历史才可用 `_baseSelectWithDeleted`。

## 改代码后必跑

```bash
flutter test test/task_service_test.dart test/task_generation_test.dart \
  test/recurrence_service_test.dart test/notification_reconcile_test.dart
```

禁止改 `RecurrenceService` 的日期语义而不补测试。
