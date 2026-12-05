# 数据库 ERD（DATABASE_ERD）

数据库：SQLite `zodiac_ops.db`，schema 版本 **6**（V3.3.0）。

## 1. 任务与资产

```text
task_categories (1) ──< (N) tasks (1) ──< (N) task_instances (1) ──< (N) task_action_logs
                                  │
                                  ├── source_task_id / task_chain_id（自关联，任务链）
                                  │
assets (1) ──< (N) asset_task_links >── (1) tasks
assets (1) ──< (N) asset_renewal_records >── (0..1) task_instances
assets (1) ──< (N) ssl_check_records
assets (1) ──< (N) network_check_records
asset_import_batches (1) ──< (N) assets.last_import_id（无物理外键）
```

- `tasks.deleted_at` 为软删除；列表查询必须过滤。
- `task_instances` 对 `tasks` 有外键（`ON DELETE CASCADE`），但业务删除用软删除，
  历史记录因此保留。
- `ssl_check_records.asset_id` 与 `network_check_records.asset_id` 为
  `ON DELETE SET NULL`：删除资产不影响历史检测记录。

## 2. MFA

```text
mfa_categories (1) ──< (N) mfa_accounts
mfa_accounts (1) ──< (N) asset_mfa_relations >── (1) assets
```

- `mfa_categories` `ON DELETE RESTRICT`：分类下有账号时不能删除。
- `asset_mfa_relations` 两侧均为 `ON DELETE CASCADE`：删除资产或账号都会清理关联，
  但**不会**由资产删除级联删除 MFA 账号（账号挂在分类下，不挂在资产下）。
- `mfa_accounts.secret_ref` 唯一，指向平台安全存储的 Key；表内没有任何密钥字段。

## 3. 知识库

```text
knowledge_categories
    ├── parent_id（自关联，最多 5 级，ON DELETE RESTRICT）
    └──< knowledge_documents
              ├──< knowledge_document_tags >── knowledge_tags
              ├──< knowledge_document_versions
              │        └──< knowledge_version_attachments >── knowledge_files
              ├──< knowledge_document_attachments >── knowledge_files
              ├──< knowledge_drafts（同一文档最多 1 条）
              ├──< knowledge_asset_relations >── assets
              ├──< knowledge_task_relations >── tasks
              ├──< knowledge_task_instance_relations >── task_instances
              └──< knowledge_document_links >── knowledge_documents（自关联）
```

- 版本表对文档 `ON DELETE CASCADE`，但文档删除是软删除，因此版本保留。
- 附件关联对 `knowledge_files` 为 `ON DELETE RESTRICT`：仍被引用时不能删文件记录。
- 草稿对文档 `ON DELETE CASCADE`；`document_id IS NOT NULL` 上有部分唯一索引。
- FTS5 虚拟表 `knowledge_search_fts` 只是可重建索引，不是事实来源。

## 4. 工具与配置

```text
FeatureRegistry（代码注册，非数据库）
    ├── tool_favorites（module_id 主键）
    ├── tool_usage_stats（module_id 主键，仅次数与时间）
    └── tool_module_preferences（module_id 主键，隐藏/排序）
```

三者都以 `module_id` 为主键，对应注册表中的稳定模块标识。
模块下线时由 `ToolPreferenceService.cleanupUnknownModules()` 清理无效记录。

## 5. AI

```text
chat_sessions (1) ──< (N) chat_messages
chat_messages (1) ──< (N) ai_task_operations
```

- `ai_task_operations.target_type` / `target_id` / `base_revision` / `context_json`
  使操作计划可扩展到知识文档与关联操作。
- 操作计划有 `expires_at`（30 分钟），过期后不可执行。
- 对话与操作记录进入普通业务备份；MFA 相关数据永远不会进入 AI 表。

## 6. 备份

```text
backup_records（仅元数据）
    ├── operation_type: export / restore
    ├── backup_type: business_data / knowledge / mfa_encrypted
    └── file_name / file_size_bytes / file_sha256 / item_count_json
```

备份文件本体在应用私有目录，数据库只记录操作元数据与校验摘要，
不保存备份密码、不保存解密后的内容。

## 7. 外键与级联总览

| 子表 | 父表 | 删除策略 |
| --- | --- | --- |
| task_instances | tasks | CASCADE |
| task_action_logs | task_instances | CASCADE |
| asset_task_links | assets | CASCADE |
| asset_mfa_relations | assets / mfa_accounts | CASCADE |
| mfa_accounts | mfa_categories | RESTRICT |
| knowledge_categories | knowledge_categories | RESTRICT |
| knowledge_documents | knowledge_categories | RESTRICT |
| knowledge_document_tags | knowledge_documents / knowledge_tags | CASCADE |
| knowledge_document_versions | knowledge_documents | CASCADE |
| knowledge_drafts | knowledge_documents | CASCADE |
| knowledge_document_attachments | knowledge_documents | CASCADE |
| knowledge_document_attachments | knowledge_files | RESTRICT |
| knowledge_version_attachments | versions / knowledge_files | CASCADE / RESTRICT |
| knowledge_asset_relations | knowledge_documents / assets | CASCADE |
| knowledge_task_relations | knowledge_documents / tasks | CASCADE |
| knowledge_task_instance_relations | knowledge_documents / task_instances | CASCADE |
| knowledge_document_links | knowledge_documents（双向） | CASCADE |
| ssl_check_records / network_check_records | assets | SET NULL |
| asset_renewal_records | assets / task_instances | RESTRICT / SET NULL |
| chat_messages | chat_sessions | CASCADE |
| backup_records | — | 无外键 |

## 7. 知识库首页常用分类（V3.3.0 / schema v6）

```text
knowledge_categories (1) ──< (N) knowledge_category_favorites
```

- 主键为 `category_id`，一个分类只能出现在首页一次；排序在 `sort_order`。
- `ON DELETE CASCADE`：删除分类时自动清理首页入口。
- 表内不存分类名称/图标/文档数量，展示时关联 `knowledge_categories` 与文档聚合，
  分类改名、移动、停用都不需要回写入口数据。
