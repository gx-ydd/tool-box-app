# 数据库设计

数据库文件：应用文档目录下 `zodiac_ops.db`，当前 schema 版本 `7`（V3.3.1 引入，V3.3.2 未变更）。

> 品牌更名为「工具匣」不改变数据库文件名与存储目录，避免系统把应用识别为全新安装。

- 引擎：SQLite（`sqflite`）
- 外键：`PRAGMA foreign_keys = ON`（在 `onConfigure` 中开启）
- 所有时间字段：**UTC 毫秒时间戳（INTEGER）**，展示前转换为设备本地时间
- 所有 SQL 使用参数绑定，不做字符串拼接

## 0. 代码位置（V3.3.2）

数据库结构定义已从 `app_database.dart` 拆出，**修改结构时按下列文件顺序处理**：

| 文件 | 内容 |
| --- | --- |
| `lib/core/database/app_database.dart` | 打开/关闭与 `onCreate`/`onUpgrade`/`onDowngrade` 装配（94 行） |
| `lib/core/database/schema/latest_schema.dart` | 全新安装的完整表结构 + 内置分类种子 |
| `lib/core/database/schema/asset_schema.dart` | `assets` / `asset_import_batches` / `asset_task_links` 共享 DDL |
| `lib/core/database/migrations/migration_registry.dart` | 版本 → 脚本登记与「缺脚本立即失败」 |
| `lib/core/database/migrations/migration_v2..v7.dart` | 历史迁移（**不可改行为**） |
| `lib/core/database/schema_v5/v6/v7.dart` | 各版本新增结构（既有实现，保持不变） |

新增版本：`AppConstants.databaseVersion` +1 → 新建 `migration_vN.dart` →
登记 registry → 同步 `latest_schema.dart` → 登记备份策略 → 补迁移测试。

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

- 版本号：`AppConstants.databaseVersion`（当前 `6`）。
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

V3.3.1（v7）只重建 `backup_records` 一张本地记录表：

- 新增 `notification_status`（pending/synced/failed/skipped）、`notification_error`、`result_json`；
- `status` 约束扩展为 `pending/processing/success/partial_success/failed/cancelled`；
- 历史记录全部保留，业务表零改动；备份策略清单新增 `knowledge_category_favorites`；
- 降级安装旧版本会被**拒绝打开**，不再删除数据库。

详见 [V3.3.1_DATABASE_COMPATIBILITY.md](V3.3.1_DATABASE_COMPATIBILITY.md)。

V3.3.0（v6）只新增一张关系表，未改动任何既有表结构：

| 版本 | 新增内容 |
|---|---|
| 2 | 分类体系、到期时间、任务链、AI 操作记录 |
| 3 | IT 资产、识别批次、资产任务关联 |
| 4 | 通知六态、失败重试与检查时间 |
| 5 | MFA、知识库、工具、SSL、备份（23 张表 + 字段扩展） |
| 6 | `knowledge_category_favorites`（知识库首页常用分类） |

---

# 附录：V3.2.0（schema v5）新增结构

> 迁移脚本：`lib/core/database/schema_v5.dart`，由 `AppDatabase._migrateToV5` 调用。
> 全部 DDL 使用 `IF NOT EXISTS`，字段扩展前用 `PRAGMA table_info` 检查，重复执行安全。
> 新增列全部可空或带默认值，历史数据语义保持不变。

## A. MFA 相关表

### A.1 mfa_categories（MFA 分类）

| 字段 | 类型 | NULL | 默认 | 说明 |
| --- | --- | --- | --- | --- |
| id | TEXT | 否 | — | 主键，稳定业务标识（如 `mfa_cloud`） |
| name | TEXT | 否 | — | 分类名称 |
| normalized_name | TEXT | 否 | — | 规范化名称，UNIQUE |
| description | TEXT | 是 | NULL | 说明 |
| icon_key | TEXT | 是 | NULL | 图标标识 |
| color | TEXT | 是 | NULL | 颜色 |
| sort_order | INTEGER | 否 | 0 | 同级排序 |
| is_system | INTEGER | 否 | 0 | CHECK (0,1) |
| is_enabled | INTEGER | 否 | 1 | CHECK (0,1)；`mfa_other` 不允许停用 |
| created_at / updated_at | INTEGER | 否 | — | UTC 毫秒 |

索引：`idx_mfa_categories_sort(is_enabled, sort_order)`。

### A.2 mfa_accounts（MFA 账号元数据）

| 字段 | 类型 | NULL | 默认 | 说明 |
| --- | --- | --- | --- | --- |
| id | TEXT | 否 | — | 主键 |
| category_id | TEXT | 否 | — | FK → mfa_categories(id) ON DELETE RESTRICT |
| issuer | TEXT | 否 | '' | 发行方 |
| account_name | TEXT | 否 | — | CHECK(length>0) |
| display_name | TEXT | 否 | — | 显示名称 |
| secret_ref | TEXT | 否 | — | UNIQUE，安全存储引用 `mfa.secret.v1.{id}` |
| otp_type | TEXT | 否 | 'totp' | CHECK 仅 totp |
| algorithm | TEXT | 否 | 'SHA1' | CHECK SHA1/SHA256/SHA512 |
| digits | INTEGER | 否 | 6 | CHECK 6 或 8 |
| period_seconds | INTEGER | 否 | 30 | CHECK 10~600 |
| icon_key / color | TEXT | 是 | NULL | 展示属性 |
| notes | TEXT | 是 | NULL | 非敏感备注 |
| is_favorite | INTEGER | 否 | 0 | CHECK (0,1) |
| sort_order | INTEGER | 否 | 0 | 排序 |
| source_type | TEXT | 否 | 'manual' | manual/camera_qr/gallery_qr/uri_import/encrypted_backup |
| storage_status | TEXT | 否 | 'pending' | pending/active/missing/deleting/error |
| last_used_at | INTEGER | 是 | NULL | 最近使用时间 |
| created_at / updated_at | INTEGER | 否 | — | UTC 毫秒 |

索引：`idx_mfa_accounts_category`、`idx_mfa_accounts_favorite`、
`idx_mfa_accounts_issuer`、`idx_mfa_accounts_last_used`。

**禁止字段**：`secret`、`secret_key`、`otp_code`、`raw_otpauth_uri`、`qr_content`。
**不设置** `issuer + account_name` 唯一约束（同一服务允许多个合法密钥）。

### A.3 asset_mfa_relations（资产 ↔ MFA）

| 字段 | 类型 | NULL | 默认 | 说明 |
| --- | --- | --- | --- | --- |
| id | TEXT | 否 | — | 主键 |
| asset_id | TEXT | 否 | — | FK → assets(id) ON DELETE CASCADE |
| mfa_account_id | TEXT | 否 | — | FK → mfa_accounts(id) ON DELETE CASCADE |
| relation_type | TEXT | 否 | 'login' | login/administrator/cloud_account/maintenance/other |
| description | TEXT | 是 | NULL | 非敏感说明 |
| created_at / updated_at | INTEGER | 否 | — | UTC 毫秒 |

唯一约束 `UNIQUE(asset_id, mfa_account_id)`；索引 `idx_asset_mfa_asset`、`idx_asset_mfa_account`。

## B. 知识库相关表

### B.1 knowledge_categories（多级分类，邻接表）

| 字段 | 类型 | NULL | 默认 | 说明 |
| --- | --- | --- | --- | --- |
| id | TEXT | 否 | — | 主键 |
| parent_id | TEXT | 是 | NULL | FK → 自身 ON DELETE RESTRICT；CHECK(parent_id <> id) |
| name | TEXT | 否 | — | 名称 |
| normalized_name | TEXT | 否 | — | 规范化名称 |
| description / icon_key / color | TEXT | 是 | NULL | 展示属性 |
| sort_order | INTEGER | 否 | 0 | 同级排序 |
| is_system / is_enabled | INTEGER | 否 | 0 / 1 | CHECK (0,1) |
| created_at / updated_at | INTEGER | 否 | — | UTC 毫秒 |

索引：
- `idx_knowledge_categories_parent_name(parent_id, normalized_name) WHERE parent_id IS NOT NULL`（UNIQUE）
- `idx_knowledge_categories_root_name(normalized_name) WHERE parent_id IS NULL`（UNIQUE，
  规避 SQLite 对 NULL 的唯一性语义）
- `idx_knowledge_categories_parent(parent_id, sort_order)`
- `idx_knowledge_categories_enabled(is_enabled)`

### B.2 knowledge_documents（文档主表）

| 字段 | 类型 | NULL | 默认 | 说明 |
| --- | --- | --- | --- | --- |
| id | TEXT | 否 | — | 主键 |
| category_id | TEXT | 否 | — | FK → knowledge_categories(id) ON DELETE RESTRICT |
| title | TEXT | 否 | — | CHECK(length>0) |
| summary | TEXT | 是 | NULL | 摘要 |
| content | TEXT | 否 | '' | Markdown 正文 |
| document_type | TEXT | 否 | 'note' | note/command/script/runbook/incident/tutorial/reference/checklist |
| content_format | TEXT | 否 | 'markdown' | 内容格式 |
| code_language | TEXT | 是 | NULL | 主要代码语言 |
| metadata_json | TEXT | 否 | '{}' | 结构化字段 |
| source_type | TEXT | 否 | 'manual' | manual/ai_generated/ai_message/markdown_import/text_import/restored_backup |
| source_session_id / source_message_id / source_url | TEXT | 是 | NULL | 来源 |
| revision | INTEGER | 否 | 1 | CHECK(revision>0)，与最新版本号一致 |
| content_hash | TEXT | 是 | NULL | 标题+正文 SHA256 |
| is_favorite / is_pinned | INTEGER | 否 | 0 | CHECK (0,1) |
| ai_access_enabled | INTEGER | 否 | 0 | CHECK (0,1)，默认禁止 AI 读取 |
| is_archived | INTEGER | 否 | 0 | CHECK (0,1) |
| sort_order | INTEGER | 否 | 0 | 自定义排序 |
| view_count | INTEGER | 否 | 0 | CHECK(>=0) |
| last_viewed_at | INTEGER | 是 | NULL | 最近阅读（不改 updated_at） |
| created_at / updated_at | INTEGER | 否 | — | UTC 毫秒 |
| deleted_at | INTEGER | 是 | NULL | 软删除 |

索引：`idx_knowledge_documents_category`、`_type`、`_favorite`、`_pinned`、
`_viewed`、`_updated`、`_ai`（详见 schema_v5.dart）。

### B.3 knowledge_tags / knowledge_document_tags

- `knowledge_tags(id PK, name, normalized_name UNIQUE, color, description, created_at, updated_at)`
- `knowledge_document_tags(document_id, tag_id, created_at)`，联合主键，
  双向外键 CASCADE，索引 `idx_knowledge_document_tags_tag(tag_id)`。

### B.4 knowledge_document_versions（历史版本）

| 字段 | 类型 | NULL | 默认 |
| --- | --- | --- | --- |
| id | TEXT | 否 | — |
| document_id | TEXT | 否 | — | FK → knowledge_documents(id) ON DELETE CASCADE |
| version_number | INTEGER | 否 | — | UNIQUE(document_id, version_number) |
| title_snapshot / content_snapshot | TEXT | 否 | — |
| summary_snapshot | TEXT | 是 | NULL |
| document_type_snapshot / content_format_snapshot | TEXT | 否 | — |
| code_language_snapshot | TEXT | 是 | NULL |
| category_id_snapshot / category_name_snapshot | TEXT | 是 | NULL |
| tags_snapshot_json | TEXT | 否 | '[]' |
| metadata_snapshot_json | TEXT | 否 | '{}' |
| attachments_snapshot_json | TEXT | 否 | '[]' |
| content_hash | TEXT | 是 | NULL |
| change_summary | TEXT | 是 | NULL |
| source_type | TEXT | 否 | 'manual' | CHECK manual/ai_update/restore/import |
| restored_from_version_id | TEXT | 是 | NULL |
| created_at | INTEGER | 否 | — |

索引：`idx_knowledge_versions_document(document_id, version_number)`。

### B.5 knowledge_drafts（编辑草稿）

字段：`id`、`document_id`（FK CASCADE）、`base_revision`、`category_id`、`title`、
`summary`、`content`、`document_type`、`metadata_json`、`tags_json`、
`attachments_json`、`created_at`、`updated_at`。

约束：`idx_knowledge_drafts_document(document_id) WHERE document_id IS NOT NULL`（UNIQUE，
同一正式文档只保留一条草稿）；索引 `idx_knowledge_drafts_updated(updated_at)`。

### B.6 knowledge_files（附件文件）

字段：`id`、`storage_path`（UNIQUE，相对沙盒路径）、`original_name`、
`mime_type`、`extension`、`file_size_bytes`（CHECK>=0）、`sha256`、
`is_sensitive`、`storage_status`（pending/available/missing/deleting/error）、
`created_at`、`updated_at`。

索引：`idx_knowledge_files_hash(sha256, file_size_bytes)`、`idx_knowledge_files_status`。

### B.7 附件与版本附件关联

- `knowledge_document_attachments(id PK, document_id, file_id, display_name,
  sort_order, created_at)`，`UNIQUE(document_id, file_id)`，
  文档 CASCADE / 文件 RESTRICT。
- `knowledge_version_attachments(version_id, file_id, sort_order, created_at)`，
  联合主键，版本 CASCADE / 文件 RESTRICT。

### B.8 知识与资产/任务/实例关联

| 表 | 关键字段 | 唯一约束 | 外键 |
| --- | --- | --- | --- |
| knowledge_asset_relations | id, document_id, asset_id, relation_type, description, created_at, updated_at | UNIQUE(document_id, asset_id) | 双 CASCADE |
| knowledge_task_relations | id, document_id, task_id, relation_type, description, created_at | UNIQUE(document_id, task_id) | 双 CASCADE |
| knowledge_task_instance_relations | id, document_id, task_instance_id, relation_type, description, created_at | UNIQUE(document_id, task_instance_id) | 双 CASCADE |

`relation_type` 取值：reference / maintenance / deployment / incident / runbook / other
（任务侧另有 runbook / incident / follow_up / other）。

### B.9 knowledge_document_links（文档互链）

`id`、`source_document_id`、`target_document_id`、`relation_type`
（related/reference/prerequisite/follow_up）、`created_at`；
`CHECK(source <> target)`、`UNIQUE(source, target, relation_type)`、双向 CASCADE。

### B.10 knowledge_search_fts（FTS5 虚拟表，可选）

仅当 SQLite 支持 FTS5 时创建：

```sql
CREATE VIRTUAL TABLE knowledge_search_fts USING fts5(
  document_id UNINDEXED, title, summary, content, tags_text,
  tokenize='trigram'   -- 不支持时退化为 unicode61
);
```

属于可重建索引，不是业务事实来源；业务检索始终回主表做权限过滤。

## C. 工具与检测/备份表

| 表 | 字段 | 约束/索引 |
| --- | --- | --- |
| tool_favorites | module_id PK, sort_order, created_at, updated_at | `idx_tool_favorites_sort` |
| knowledge_category_favorites | category_id PK, sort_order, created_at, updated_at | `idx_knowledge_category_favorites_sort` |
| tool_usage_stats | module_id PK, usage_count(>=0), first_used_at, last_used_at | `idx_tool_usage_recent` |
| tool_module_preferences | module_id PK, is_hidden, sort_order, updated_at | — |
| ssl_check_records | id, asset_id(FK SET NULL), hostname, port(CHECK 1~65535), resolved_ip, subject, common_name, issuer, serial_number, fingerprint_sha256, san_json, valid_from, valid_until, hostname_match, chain_trusted, tls_version, certificate_chain_json, check_status, validity_status, elapsed_ms(>=0), error_code, error_message, checked_at | `idx_ssl_records_asset/host/fingerprint` |
| network_check_records | id, asset_id(FK SET NULL), tool_type(dns/tcp/http), target, port, request_method, query_type, result_summary_json, status, http_status_code, elapsed_ms, error_code, error_message, checked_at | `idx_network_records_type/asset` |
| backup_records | id, operation_type(export/restore), backup_type(business_data/knowledge/mfa_encrypted), backup_format_version, database_schema_version, app_version, file_name, file_size_bytes, file_sha256, is_encrypted, item_count_json, status(pending/processing/success/failed/cancelled), error_message, started_at, completed_at | `idx_backup_records_type/status` |
| asset_renewal_records | id, asset_id(FK RESTRICT), task_instance_id(FK SET NULL), previous_expires_at, new_expires_at, amount_minor, currency_code, renewed_at, source_type, notes, created_at, updated_at | `idx_asset_renewal_asset/date` |

## D. 既有表字段扩展（v5）

| 表 | 新增字段 | 默认 | 说明 |
| --- | --- | --- | --- |
| assets | purchase_price_minor, renewal_price_minor, currency_code, billing_cycle_unit, billing_cycle_value, auto_renew_enabled, last_renewed_at, last_checked_at, health_status, expiry_source, expiry_verified_at | health_status='unknown'，其余 NULL | 金额使用最小货币单位整数，未知用 NULL 而非 0 |
| tasks | source_type, priority, asset_id | 'manual', 'normal', NULL | 历史任务统一回填 manual |
| chat_sessions | session_type, context_type, context_id, is_pinned, is_archived, last_message_at | 'general', NULL, NULL, 0, 0, NULL | 迁移时用最后消息时间回填 |
| chat_messages | message_type, metadata_json, input_tokens, output_tokens, finish_reason, error_code | 'text'，其余 NULL | Token 仅记录服务端真实 usage |
| ai_task_operations | target_type, target_id, base_revision, context_json | 'task'，其余 NULL | 支持知识文档等新目标类型 |

新增索引：`idx_tasks_asset`、`idx_tasks_source_type`、`idx_assets_health`。

## E. 迁移与兼容

1. `_migrateToV5` 顺序：建新表 → 扩展既有表字段（跳过缺失表/列）→ 建索引 → 写入内置分类
   → 回填历史默认值 → 尝试创建 FTS5。
2. 整个迁移在 sqflite 提供的升级事务内执行，失败自动回滚。
3. 历史数据不变：任务 ID、资产 ID、状态、提醒时间、周期规则、OCR 批次、聊天记录、
   AI 配置、用户任务分类全部保留。
4. 通知同步在迁移后依然幂等（`recoverOnStartup` 重新对账）。
5. 测试：`test/schema_v5_migration_test.dart` 用 v4 结构建库 → 升级 → 校验表/字段/内置数据；
   `test/database_migration_test.dart`、`test/asset_migration_test.dart` 覆盖 v1/v2 升级路径。

## F. 已知取舍

- `task_categories`、`tasks` 之间没有物理外键（历史 `ALTER TABLE` 限制），
  由 `TaskCategoryService` 在写入前校验。
- `knowledge_categories` 的深度限制由业务层保证（SQLite 无法声明递归约束）。
- FTS5 不可用时自动降级为参数化 LIKE，中文按子串匹配。

## 附录：V3.3.0（schema v6）

### knowledge_category_favorites（知识库首页常用分类）

```sql
CREATE TABLE IF NOT EXISTS knowledge_category_favorites (
    category_id TEXT PRIMARY KEY NOT NULL,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    FOREIGN KEY (category_id)
        REFERENCES knowledge_categories(id)
        ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_knowledge_category_favorites_sort
ON knowledge_category_favorites (sort_order, category_id);
```

约定：

- 主键即分类 ID，一个分类只允许添加一次；
- 不复制分类名称、图标与文档数量，查询时关联 `knowledge_categories` 取实时数据，
  因此分类改名 / 移动后首页入口自动显示最新名称与路径；
- 分类删除时由 `ON DELETE CASCADE` 清理入口；分类**停用**只影响首页是否展示，
  快捷关系保留，重新启用后自动恢复；
- 移除入口只删除关联关系，不删除分类、子分类与文档；
- 首页查询固定 3 条 SQL（入口顺序、分类全表、文档计数聚合），
  子树文档总量在内存中一次遍历汇总，避免 N+1；
- 默认常用分类（Linux 运维 / Docker / 数据库 / Web 服务）由
  `KnowledgeShortcutService.ensureInitialized()` 在数据库就绪后一次性写入，
  写入成功后才记录 `knowledge.shortcuts_initialized`，用户清空后不再写入。
