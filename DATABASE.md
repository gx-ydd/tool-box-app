# 数据库设计

数据库文件：应用文档目录下 `zodiac_ops.db`，当前版本 `4`。

- 引擎：SQLite（`sqflite`）
- 外键：`PRAGMA foreign_keys = ON`（在 `onConfigure` 中开启）
- 所有时间字段：**UTC 毫秒时间戳（INTEGER）**，展示前转换为设备本地时间
- 所有 SQL 使用参数绑定，不做字符串拼接

## 1. 表关系

```text
task_categories (1) ────< (N) tasks (1) ────< (N) task_instances (1) ────< (N) task_action_logs
chat_sessions (1) ────< (N) chat_messages
                              chat_messages (1) ────< (N) ai_task_operations
tasks (自关联) ─── source_task_id / task_chain_id

assets (1) ────< (N) asset_task_links >──── (1) tasks      -- 资产续费提醒等关联
asset_import_batches (1) ────< (N) assets.last_import_id   -- 仅记录来源批次，无物理外键
```

- `task_categories` 与 `tasks` 之间**未建立物理外键**（`ALTER TABLE` 无法追加外键），
  由 `TaskCategoryService` 在写入前校验分类存在且启用。
- 删除任务定义采用软删除，历史执行记录与日志保留。
- 「生成下次待办」产生的任务通过 `source_task_id` / `task_chain_id` 关联，
  删除来源任务**不会**级联删除后续任务。
- 任务删除是**软删除**：`tasks.deleted_at` / `is_active = 0`，执行记录仍在库中。
  所有面向列表与统计的查询都必须带 `JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL`，
  只有按 `task_id` 回溯历史的方法才使用不过滤的查询（见 `TaskInstanceDao` 的两个基础 SELECT）。
- `asset_task_links` 对 `assets.id` 有外键（`ON DELETE CASCADE`），对 `tasks.id` 无外键：
  任务采用软删除，关联记录需要保留历史。
- `assets.identity_key` 是去重键（`provider|账号|地域|externalId`），
  仅在存在外部实例 ID 时生成，并建立**部分唯一索引**。

## 2. task_categories：任务分类（v2 新增）

```sql
CREATE TABLE task_categories (
  id                      TEXT PRIMARY KEY,      -- 稳定业务标识，如 ssl_certificate
  name                    TEXT NOT NULL,
  description             TEXT,
  icon                    TEXT NOT NULL DEFAULT 'other',
  color                   INTEGER NOT NULL,      -- ARGB
  default_reminder_value  INTEGER,               -- 数量，如 3
  default_reminder_unit   TEXT NOT NULL DEFAULT 'none', -- day/week/month/year/none
  default_reminder_hour   INTEGER NOT NULL DEFAULT 9,
  default_reminder_minute INTEGER NOT NULL DEFAULT 0,
  advance_reminder_days   INTEGER,               -- 建议提前提醒天数
  sort_order              INTEGER NOT NULL DEFAULT 0,
  is_system               INTEGER NOT NULL DEFAULT 0,
  is_enabled              INTEGER NOT NULL DEFAULT 1,
  created_at              INTEGER NOT NULL,
  updated_at              INTEGER NOT NULL
);

CREATE INDEX idx_categories_sort ON task_categories(is_enabled, sort_order);
```

- 内置 19 个分类（含兜底分类 `other`）由 `BuiltinCategories` 提供，
  在 `onCreate` 与 v2 迁移中通过 `INSERT OR IGNORE` 写入，**重复初始化不会产生重复数据**。
- 分类改名不影响历史任务：执行记录保存 `category_name_snapshot`。
- 内置分类可停用、可改策略，但不可删除；`other` 必须保持启用。
- 分类默认提醒只是**录入建议**，不等于真实到期时间。

## 3. tasks：任务定义

```sql
CREATE TABLE tasks (
  id                      TEXT PRIMARY KEY,
  title                   TEXT NOT NULL,
  description             TEXT,
  category_id             TEXT NOT NULL DEFAULT 'other',  -- v2
  repeat_type             TEXT NOT NULL,
  repeat_rule             TEXT,
  initial_reminder_at     INTEGER NOT NULL,
  timezone                TEXT NOT NULL,
  expires_at              INTEGER,                        -- v2 真实到期时间
  advance_reminder_days   INTEGER,                        -- v2 提前提醒天数
  source_task_id          TEXT,                           -- v2 来源任务定义
  source_task_instance_id TEXT,                           -- v2 来源执行记录
  task_chain_id           TEXT,                           -- v2 关联链
  generation_index        INTEGER NOT NULL DEFAULT 0,     -- v2 链中代数
  is_active               INTEGER NOT NULL DEFAULT 1,
  created_at              INTEGER NOT NULL,
  updated_at              INTEGER NOT NULL,
  deleted_at              INTEGER
);

CREATE INDEX idx_tasks_active   ON tasks(is_active, deleted_at);
CREATE INDEX idx_tasks_category ON tasks(category_id);
CREATE INDEX idx_tasks_source   ON tasks(source_task_id);
CREATE INDEX idx_tasks_chain    ON tasks(task_chain_id);
```

| 字段 | 说明 |
| --- | --- |
| `repeat_type` | `none` / `weekly` / `monthly` |
| `repeat_rule` | 每周 `{"weekday": 1..7}`；每月 `{"day": 1..31}` |
| `expires_at` | 真实到期时间（证书有效期、服务到期日），与提醒时间分离 |
| `source_task_id` | 「生成下次待办」的来源任务；根任务为空 |
| `task_chain_id` | 同一系列运维任务的关联 ID；根任务为自身 `id` |
| `generation_index` | 链中代数，根任务为 `0` |

## 4. task_instances：任务执行记录

```sql
CREATE TABLE task_instances (
  id                    TEXT PRIMARY KEY,
  task_id               TEXT NOT NULL,
  title_snapshot        TEXT NOT NULL,
  description_snapshot  TEXT,
  category_id           TEXT NOT NULL DEFAULT 'other',  -- v2
  category_name_snapshot TEXT,                          -- v2
  scheduled_at          INTEGER NOT NULL,
  reminder_at           INTEGER NOT NULL,
  expires_at            INTEGER,                        -- v2 本次执行的到期时间
  status                TEXT NOT NULL,
  notification_id       INTEGER,
  notification_state    TEXT NOT NULL DEFAULT 'none', -- v3 旧字段，仅兼容读取
  notification_status   TEXT NOT NULL DEFAULT 'pending', -- v4 六态状态
  notification_scheduled_at INTEGER,                  -- v4 注册时对应的提醒时间
  notification_error    TEXT,                         -- v4 失败/降级原因
  notification_retry_count INTEGER NOT NULL DEFAULT 0,-- v4 连续失败次数
  notification_last_checked_at INTEGER,               -- v4 最近检查时间
  snooze_count          INTEGER NOT NULL DEFAULT 0,
  completed_at          INTEGER,
  created_at            INTEGER NOT NULL,
  updated_at            INTEGER NOT NULL,
  FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE
);

CREATE UNIQUE INDEX idx_instances_task_scheduled ON task_instances(task_id, scheduled_at);
CREATE INDEX idx_instances_status     ON task_instances(status);
CREATE INDEX idx_instances_reminder   ON task_instances(reminder_at);
CREATE INDEX idx_instances_task       ON task_instances(task_id);
CREATE INDEX idx_instances_completed  ON task_instances(completed_at);
CREATE INDEX idx_instances_category   ON task_instances(category_id);
CREATE INDEX idx_instances_notification_status ON task_instances(notification_status);
```

| 字段 | 说明 |
| --- | --- |
| `scheduled_at` | 周期推导基准，延迟**不会**修改它 |
| `reminder_at` | 实际提醒时间，延迟/改期只改这里 |
| `category_name_snapshot` | 执行当时的分类名称，分类改名不破坏历史 |
| `expires_at` | 单次任务才继承到期时间；周期任务不继承同一到期日 |
| `notification_status` | `pending`/`scheduled`/`deferred`/`failed`/`cancelled`/`expired`，语义见 `NOTIFICATION.md` |
| `notification_scheduled_at` | 注册通知时对应的 `reminder_at`，用于检测时间漂移 |
| `notification_error` / `notification_retry_count` | 失败或降级原因与重试次数，供健康检查页展示 |

**唯一索引** `(task_id, scheduled_at)` 是周期记录去重的最终保障。

## 5. task_action_logs：操作日志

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
```

`action_type` 取值：`created`、`updated`、`completed`、`snoozed`、`cancelled`、
`repeat_stopped`、`deleted`、`next_task_created`、`completed_with_next`、
`notification_failed`、`notification_restored`。

## 6. chat_sessions / chat_messages：AI 会话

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
  role       TEXT NOT NULL,
  content    TEXT NOT NULL,
  model      TEXT,
  status     TEXT,
  created_at INTEGER NOT NULL,
  FOREIGN KEY (session_id) REFERENCES chat_sessions(id) ON DELETE CASCADE
);
```

API Key **不落库**，只保存在系统安全存储（Keychain / Keystore）。

## 7. ai_task_operations：AI 操作计划（v2 新增）

```sql
CREATE TABLE ai_task_operations (
  id                       TEXT PRIMARY KEY,
  session_id               TEXT,
  message_id               TEXT,
  operation_type           TEXT NOT NULL,   -- create_task / update_task / ...
  request_payload          TEXT NOT NULL,   -- JSON 结构化参数
  result_payload           TEXT,            -- JSON 执行结果
  status                   TEXT NOT NULL,   -- pending_confirmation / executing / success / failed / cancelled / expired
  target_task_id           TEXT,
  target_task_instance_id  TEXT,
  error_message            TEXT,
  created_at               INTEGER NOT NULL,
  confirmed_at             INTEGER,
  executed_at              INTEGER,
  expires_at               INTEGER NOT NULL  -- 默认 30 分钟有效
);

CREATE INDEX idx_ai_ops_message ON ai_task_operations(message_id, created_at);
CREATE INDEX idx_ai_ops_status  ON ai_task_operations(status, expires_at);
```

- 只保存结构化计划，**不保存模型输出的 Markdown**，确认卡片由本地数据渲染。
- 记录中不包含 API Key 等敏感信息。
- 历史卡片执行后状态为终态，无法重复执行。

## 8. assets：IT 资产（v3 新增）

```sql
CREATE TABLE assets (
  id                    TEXT PRIMARY KEY,
  name                  TEXT NOT NULL,
  asset_type            TEXT NOT NULL,           -- cloud_server / ssl_certificate / domain / ...
  provider              TEXT,                    -- aliyun / tencentcloud / aws / ...
  account_key           TEXT NOT NULL DEFAULT '',-- 同厂商多账号区分
  external_id           TEXT,                    -- 云平台实例 ID
  region                TEXT,
  public_ip             TEXT,
  private_ip            TEXT,
  billing_type          TEXT,                    -- 包年包月 / 按量付费
  expires_at            INTEGER,                 -- 真实到期时间（UTC）
  advance_reminder_days INTEGER NOT NULL DEFAULT 7,
  attributes_json       TEXT NOT NULL DEFAULT '{}', -- 类型相关扩展字段
  identity_key          TEXT,                    -- provider|账号|地域|externalId
  source                TEXT NOT NULL DEFAULT 'manual', -- manual / ocr
  status                TEXT NOT NULL DEFAULT 'active', -- active / archived
  last_import_id        TEXT,                    -- 来源识别批次
  created_at            INTEGER NOT NULL,
  updated_at            INTEGER NOT NULL,
  deleted_at            INTEGER
);

CREATE UNIQUE INDEX idx_assets_identity ON assets(identity_key) WHERE identity_key IS NOT NULL;
CREATE INDEX idx_assets_type    ON assets(asset_type, status);
CREATE INDEX idx_assets_expires ON assets(expires_at);
CREATE INDEX idx_assets_provider ON assets(provider);
```

- 采用公共字段 + `attributes_json` 扩展：服务器存 CPU/内存，证书存签发机构，
  避免为每种资产建一张表。
- 去重**只依据** `identity_key`；仅有名称或 IP 相同只会提示「疑似重复」，不自动合并。
- 删除为软删除（写 `deleted_at`），关联任务与历史仍可追溯。

## 9. asset_import_batches：资产识别批次（v3 新增）

```sql
CREATE TABLE asset_import_batches (
  id             TEXT PRIMARY KEY,
  source         TEXT NOT NULL,        -- camera / gallery
  ocr_engine     TEXT NOT NULL,        -- mlkit_zh
  token_count    INTEGER NOT NULL DEFAULT 0,
  row_count      INTEGER NOT NULL DEFAULT 0,
  asset_count    INTEGER NOT NULL DEFAULT 0,
  imported_count INTEGER NOT NULL DEFAULT 0,
  status         TEXT NOT NULL,        -- draft / imported / cancelled
  warnings       TEXT,                 -- 换行分隔的提示
  created_at     INTEGER NOT NULL,
  updated_at     INTEGER NOT NULL
);
```

- 只记录「这次识别识别出多少、导入多少」，**不保存原始图片与完整 OCR 文本**，
  避免把敏感信息长期留在数据库。

## 10. asset_task_links：资产与任务关联（v3 新增）

```sql
CREATE TABLE asset_task_links (
  id         TEXT PRIMARY KEY,
  asset_id   TEXT NOT NULL,
  task_id    TEXT NOT NULL,
  link_type  TEXT NOT NULL,   -- renewal
  created_at INTEGER NOT NULL,
  FOREIGN KEY (asset_id) REFERENCES assets(id) ON DELETE CASCADE
);

CREATE UNIQUE INDEX idx_asset_links_unique ON asset_task_links(asset_id, task_id);
CREATE INDEX idx_asset_links_task ON asset_task_links(task_id);
```

- 一个资产可关联多个任务（续费、巡检等），因此使用独立关联表而非在任务表加字段。
- 唯一索引保证同一资产同一任务只关联一次。

## 11. 分页与筛选查询

```sql
SELECT i.*, t.repeat_type AS repeat_type
FROM task_instances i
JOIN tasks t ON t.id = i.task_id
WHERE (i.title_snapshot LIKE :kw ESCAPE '\'
       OR IFNULL(i.description_snapshot,'') LIKE :kw ESCAPE '\')
  AND i.status IN (:status1, :status2)
  AND i.category_id IN (:category1, :category2)
  AND i.scheduled_at BETWEEN :from AND :to
  AND t.repeat_type = :repeatType
ORDER BY i.scheduled_at DESC
LIMIT :limit OFFSET :offset;
```

- `LIMIT/OFFSET` 参数绑定，`OFFSET = 已加载条数`；总数单独 `COUNT(*)`。
- 待处理页日期分组的数量来自
  `strftime('%Y-%m-%d', reminder_at/1000, 'unixepoch', 'localtime')` 分组统计，
  不使用当前已加载的数据量。

## 12. 时间处理约定

1. 写入：`DateTime.toUtc().millisecondsSinceEpoch`。
2. 读取：`DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)`。
3. 展示/自然日分组：`toLocal()` 后按本地日历计算（`DateTimeUtils`）。
4. 周期计算：在任务 `timezone` 对应的时区内进行，再转回 UTC。
5. 自然月/自然年：1 月 31 日 + 1 个月 = 2 月最后一天；闰年 2 月 29 日。

## 13. 版本与迁移

- 版本号：`AppConstants.databaseVersion`（当前 `4`）。
- 建表：`AppDatabase._createLatestSchema`（全新安装直接建 v4 结构）。
- 升级：`AppDatabase._migrations`（`目标版本 -> 迁移脚本`），`onUpgrade` 按版本顺序执行，
  每个脚本在 sqflite 提供的同一事务内执行，失败整体回滚。
- v1 → v2 迁移内容：新增 `task_categories`、`ai_task_operations`；
  `tasks` / `task_instances` 追加列；历史任务统一归入 `other`；
  执行记录补齐分类名称快照；写入内置分类；补充索引。
- v2 → v3 迁移内容：只新增 `assets`、`asset_import_batches`、`asset_task_links`
  三张表及索引，**不修改任何已有表与数据**；表定义与全新安装路径复用同一份 SQL，
  迁移语句全部 `IF NOT EXISTS`，重复执行安全。
- v3 → v4 迁移内容：`task_instances` 追加通知状态五列与
  `idx_instances_notification_status` 索引；旧 `notification_state`
  按 `scheduled/failed/cancelled/其他 → pending` 回填六态；
  已注册但缺少计划时间的记录用 `reminder_at` 补齐 `notification_scheduled_at`。
- 迁移测试：`test/database_migration_test.dart`（v1 → 最新）、
  `test/asset_migration_test.dart`（v2 → 最新，含历史任务保留、唯一索引与通知状态回填）。
- 降级：`onDatabaseDowngradeDelete`（开发期策略，正式环境应改为显式迁移）。

新增版本步骤：递增版本号 → 在 `_migrations` 中追加脚本 → 更新本文档与 `CHANGELOG.md`。
