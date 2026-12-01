# 数据库设计

数据库文件：应用文档目录下 `zodiac_ops.db`，当前版本 `1`。

- 引擎：SQLite（`sqflite`）
- 外键：`PRAGMA foreign_keys = ON`（在 `onConfigure` 中开启）
- 所有时间字段：**UTC 毫秒时间戳（INTEGER）**，展示前转换为设备本地时间
- 所有 SQL 使用参数绑定，不做字符串拼接

## 1. 表关系

```text
tasks (1) ────< (N) task_instances (1) ────< (N) task_action_logs
chat_sessions (1) ────< (N) chat_messages
```

删除任务定义采用软删除，历史执行记录与日志保留。

## 2. tasks：任务定义

```sql
CREATE TABLE tasks (
  id                  TEXT PRIMARY KEY,
  title               TEXT NOT NULL,
  description         TEXT,
  repeat_type         TEXT NOT NULL,           -- none / weekly / monthly
  repeat_rule         TEXT,                    -- JSON: {"weekday":1} 或 {"day":15}
  initial_reminder_at INTEGER NOT NULL,        -- 首次提醒时间（UTC ms）
  timezone            TEXT NOT NULL,           -- 创建时设备时区，如 Asia/Shanghai
  is_active           INTEGER NOT NULL DEFAULT 1,
  created_at          INTEGER NOT NULL,
  updated_at          INTEGER NOT NULL,
  deleted_at          INTEGER
);

CREATE INDEX idx_tasks_active ON tasks(is_active, deleted_at);
```

| 字段 | 说明 |
| --- | --- |
| `repeat_type` | `none` / `weekly` / `monthly`，与 Dart 枚举 `RepeatType` 的 `wire` 值一致 |
| `repeat_rule` | 每周 `{"weekday": 1..7}`（1=周一）；每月 `{"day": 1..31}` |
| `timezone` | 周期计算使用的时区；用户换时区后备不影响既有任务的本地时间语义 |
| `is_active` | `0` 表示停止重复；历史记录保留 |
| `deleted_at` | 软删除时间；非空即视为已删除 |

## 3. task_instances：任务执行记录

```sql
CREATE TABLE task_instances (
  id                   TEXT PRIMARY KEY,
  task_id              TEXT NOT NULL,
  title_snapshot       TEXT NOT NULL,
  description_snapshot TEXT,
  scheduled_at         INTEGER NOT NULL,       -- 原始计划时间（UTC ms）
  reminder_at          INTEGER NOT NULL,       -- 当前提醒时间（UTC ms），延迟会修改此字段
  status               TEXT NOT NULL,          -- pending / snoozed / completed / cancelled
  notification_id      INTEGER,
  notification_state   TEXT NOT NULL DEFAULT 'none',  -- none / scheduled / cancelled / failed
  snooze_count         INTEGER NOT NULL DEFAULT 0,
  completed_at         INTEGER,
  created_at           INTEGER NOT NULL,
  updated_at           INTEGER NOT NULL,
  FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE
);

CREATE UNIQUE INDEX idx_instances_task_scheduled ON task_instances(task_id, scheduled_at);
CREATE INDEX idx_instances_status     ON task_instances(status);
CREATE INDEX idx_instances_reminder   ON task_instances(reminder_at);
CREATE INDEX idx_instances_task       ON task_instances(task_id);
CREATE INDEX idx_instances_completed  ON task_instances(completed_at);
```

| 字段 | 说明 |
| --- | --- |
| `scheduled_at` | 周期推导的基准，延迟操作**不会**修改它，保证下次周期不受影响 |
| `reminder_at` | 实际提醒时间，延迟只改这里 |
| `title_snapshot` / `description_snapshot` | 生成时的文本快照，修改任务定义不影响历史记录 |
| `notification_id` | 系统通知 ID（32 位正整数），用于取消/更新通知 |
| `notification_state` | 调度状态。需求要求「失败可重试」，因此独立于任务状态记录 |
| `snooze_count` | 本次记录被延迟的次数 |

**唯一索引** `(task_id, scheduled_at)` 是周期记录去重的最终保障：即使滚动生成逻辑被重复调用，也不会插入重复记录（`INSERT OR IGNORE`）。

## 4. task_action_logs：操作日志

```sql
CREATE TABLE task_action_logs (
  id               TEXT PRIMARY KEY,
  task_instance_id TEXT NOT NULL,
  action_type      TEXT NOT NULL,
  old_value        TEXT,
  new_value        TEXT,
  created_at       INTEGER NOT NULL,
  FOREIGN KEY (task_instance_id) REFERENCES task_instances(id) ON DELETE CASCADE
);

CREATE INDEX idx_logs_instance ON task_action_logs(task_instance_id, created_at);
```

`action_type` 取值：`created`、`updated`、`completed`、`snoozed`、`cancelled`、`repeat_stopped`、`deleted`、`notification_failed`、`notification_restored`。

## 5. chat_sessions / chat_messages：AI 会话

```sql
CREATE TABLE chat_sessions (
  id         TEXT PRIMARY KEY,
  title      TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE chat_messages (
  id         TEXT PRIMARY KEY,
  session_id TEXT NOT NULL,
  role       TEXT NOT NULL,        -- user / assistant / system / tool
  content    TEXT NOT NULL,
  model      TEXT,
  status     TEXT,                 -- sending / streaming / done / failed / stopped
  created_at INTEGER NOT NULL,
  FOREIGN KEY (session_id) REFERENCES chat_sessions(id) ON DELETE CASCADE
);

CREATE INDEX idx_sessions_updated ON chat_sessions(updated_at);
CREATE INDEX idx_messages_session ON chat_messages(session_id, created_at);
```

API Key **不落库**，只保存在系统安全存储（Keychain / Keystore）。

## 6. 分页与筛选查询

全部任务列表使用数据库分页，禁止先全量查询再在 UI 层截断：

```sql
SELECT i.*, t.repeat_type AS repeat_type
FROM task_instances i
JOIN tasks t ON t.id = i.task_id
WHERE (i.title_snapshot LIKE :kw ESCAPE '\'
       OR IFNULL(i.description_snapshot,'') LIKE :kw ESCAPE '\')
  AND i.status IN (:status1, :status2)
  AND i.scheduled_at BETWEEN :from AND :to
  AND t.repeat_type = :repeatType
ORDER BY i.scheduled_at DESC
LIMIT :limit OFFSET :offset;
```

- `LIMIT/OFFSET` 参数绑定，`OFFSET = 已加载条数`。
- 总数单独 `COUNT(*)`，用于判断是否还有下一页。
- 关键词中的 `%`、`_`、`\` 会被转义，避免用户输入通配符导致全表匹配。

## 7. 时间处理约定

1. 写入：`DateTime.toUtc().millisecondsSinceEpoch`。
2. 读取：`DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)`。
3. 展示：`toLocal()` 后格式化（`DateTimeUtils`）。
4. 周期计算：在任务 `timezone` 对应的时区内进行，再转回 UTC。
5. 自然月运算（延迟一个月）：以本地日历语义计算，1 月 31 日 + 1 月 = 2 月最后一天。

## 8. 版本与迁移

- 版本号：`AppConstants.databaseVersion`。
- 建表：`AppDatabase._createSchemaV1`。
- 升级：`AppDatabase._migrations`（`目标版本 -> 迁移脚本`），`onUpgrade` 按版本顺序执行。
- 降级：`onDatabaseDowngradeDelete`（开发期策略，正式环境应改为显式迁移）。

新增版本步骤：递增版本号 → 在 `_migrations` 中追加脚本 → 更新本文档与 `CHANGELOG.md`。
