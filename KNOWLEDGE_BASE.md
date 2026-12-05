# 运维知识库（KNOWLEDGE_BASE）

V3.2.0 新增的个人运维知识库：多级分类、标签、Markdown 文档、全文搜索、
收藏置顶、最近阅读、历史版本、草稿、附件、资产/任务关联与 AI 检索。

## 1. 分类

邻接表结构（`knowledge_categories.parent_id`），不写死「一级/二级」字段。

- 内置 15 个一级分类（Linux 运维、Docker、Kubernetes、数据库、Web 服务、云计算、
  网络技术、安全运维、CI/CD、监控告警、备份与灾备、开发技术、故障案例、运维规范、其他）
  及 50+ 二级分类，ID 稳定（如 `linux`、`linux.permission`、`web.nginx`）。
- 默认最多 5 级，由 `KnowledgeCategoryService` 校验。
- 同级名称唯一：数据库使用部分唯一索引（`parent_id IS NULL` 单独一条），
  业务层再做一次友好提示。
- 禁止自引用与循环引用：移动前检查目标是否在自己的子树内。
- 删除分类：
  - 有文档或子分类时必须选择迁移目标；
  - 文档迁移到目标分类，子分类挂到目标分类下；
  - 「其他」不能删除，内置分类需为空才可删除。
- 文档数量通过聚合查询获得，不持久化计数字段。

## 2. 文档

`knowledge_documents` 关键字段：

| 字段 | 说明 |
| --- | --- |
| `document_type` | note / command / script / runbook / incident / tutorial / reference / checklist |
| `content` | Markdown 正文 |
| `metadata_json` | 结构化字段（故障案例、操作手册、检查清单） |
| `revision` | 当前版本号，与最新版本号一致 |
| `content_hash` | 标题+正文的 SHA256 |
| `ai_access_enabled` | 默认 0，用户显式开启后 AI 才能读取 |
| `is_favorite` / `is_pinned` | 收藏 / 置顶 |
| `deleted_at` | 软删除，历史版本保留 |

文档类型与分类相互独立（例如「Nginx 配置检查」属于 `web.nginx`，类型为 `command`）。

### 结构化模板

- `incident`：故障发生/恢复时间、影响范围、现象、排查过程、根因、解决方案、后续优化；
- `runbook`：操作目的、适用环境、前置条件、步骤、验证方式、风险、回滚方案；
- `checklist`：逐项检查清单。

编辑页可一键「生成正文」，把结构化字段渲染为 Markdown（`buildStructuredMarkdown`）。

## 3. 版本与草稿

- 正式保存时**主表与版本表在同一事务内写入**，`revision == version_number`。
- 保存前校验 `base_revision`，不一致直接报冲突，避免覆盖他人修改。
- 默认保留最近 20 个正式版本（设置项 `knowledge.version_retention`，可选 10/20/30/50）。
- 恢复历史版本：写入一个**新版本**（`source_type = restore`），不覆盖、不删除旧版本；
  恢复不会自动开启 AI 读取权限；原分类不存在时回落到「其他」。
- 草稿（`knowledge_drafts`）：
  - 同一正式文档只保留一条草稿（部分唯一索引）；
  - 新建文档可使用独立草稿；
  - 编辑页按 `knowledge.auto_save_seconds`（默认 5 秒）自动保存；
  - 正式保存成功后删除草稿；
  - 打开编辑页若发现草稿，提示「恢复 / 放弃」；
  - 草稿不参与 AI 检索。

## 4. 标签

- `knowledge_tags` 全局唯一（规范化为小写去空白）；
- `knowledge_document_tags` 多对多；
- 编辑时输入逗号分隔标签，保存时自动创建不存在的标签；
- 单文档标签上限 20 个；
- 支持按标签筛选与标签云（带文档使用次数）。

## 5. 搜索

`KnowledgeSearchService` 的策略：

1. 启动时尝试创建 FTS5 虚拟表 `knowledge_search_fts`：
   - 优先 `tokenize='trigram'`（支持中文子串匹配）；
   - 退化到 `unicode61`；
   - 都不支持则记录「不支持 FTS5」。
2. 所有列表与 AI 检索都**走主表查询**（参数化 `LIKE` + 标签 `EXISTS` 子查询），
   保证访问控制、软删除、归档过滤不会被索引策略绕过。
3. 中文按子串匹配，不依赖英文分词；英文关键词同样可用。
4. 支持标题 / 摘要 / 正文 / 标签检索，分类与文档类型筛选，收藏/置顶/最近阅读范围，
   按更新时间/创建时间/阅读时间/标题排序，分页加载。
5. 设置页展示当前索引模式（`FTS5 (trigram)` 或 `LIKE 降级`）。

## 6. Markdown 渲染安全

`KnowledgeMarkdownView`：

- HTML 只作为普通文本渲染，不注入 WebView，不执行脚本；
- 远程图片**不自动加载**（避免泄露阅读行为与内网地址），显示占位并给出 URL；
- 外链不自动跳转，点击后弹窗确认并允许复制链接；
- 代码块支持一键复制（`showCodeCopySheet` 提取围栏代码块）。

应用**不会自动执行**知识库中记录的命令或脚本。

## 7. 附件

- 文件保存在应用私有目录 `zodiac_storage/knowledge_files/`；
- SQLite 只存相对路径、原始文件名、MIME、大小与 SHA256；
- 单文件默认上限 20MB（设置项），扩展名白名单校验，文件名清洗防路径穿越；
- 相同 SHA256 + 大小复用同一文件记录；
- `knowledge_files` 与 `knowledge_document_attachments`、`knowledge_version_attachments` 分离；
- 只有当前文档、历史版本与草稿都不再引用时才清理实体文件；
- 备份时附件以 Base64 一并打包（受总量上限约束）。

## 8. 关联

| 表 | 关系 |
| --- | --- |
| `knowledge_asset_relations` | 文档 ↔ IT 资产（reference / maintenance / deployment / incident / runbook / other） |
| `knowledge_task_relations` | 文档 ↔ 任务定义 |
| `knowledge_task_instance_relations` | 文档 ↔ 单次执行记录（区分周期任务的每一次执行） |
| `knowledge_document_links` | 文档 ↔ 文档（related / reference / prerequisite / follow_up） |

只保存内部 ID，不复制业务对象；软删除的资产/任务在列表查询中过滤，历史记录仍可查看。

## 9. AI 协作

查询工具（强制访问过滤）：

- `get_knowledge_categories`
- `search_knowledge`
- `get_knowledge_document`
- `get_related_knowledge`
- `get_asset_related_knowledge`
- `get_task_related_knowledge`

写入预览工具（只生成待确认计划）：

- `prepare_create_knowledge`
- `prepare_update_knowledge`
- `prepare_delete_knowledge`
- `prepare_create_task_from_knowledge`
- `prepare_link_knowledge_to_asset`
- `prepare_link_knowledge_to_task`

约束：

- 只检索 `ai_access_enabled = 1` 且未归档、未删除的文档；
- 单次检索最多 20 条，单篇正文最多返回 4000 字符（超出截断并标记）；
- 禁止把整个知识库发送给模型；
- AI 不能执行文档中的命令；
- 写入必须经过用户确认后由本地服务执行；
- 悬浮窗回答支持「存为知识」，默认归入「其他」且不允许 AI 读取。

## 10. 测试覆盖

`test/knowledge_base_test.dart`：

- 内置分类初始化、同级重名、循环引用、层级上限；
- 删除分类的迁移校验（文档与子分类）；
- 文档创建/更新/版本数量、并发 revision 冲突、软删除、版本恢复；
- 默认 AI 不可读、恢复版本不开启 AI；
- 结构化模板生成 Markdown；
- 草稿单条约束与保存后清理；
- 中英文子串搜索、标签/分类筛选、AI 检索权限过滤、AI 查询截断。

## 11. 首页常用分类（V3.3.0）

知识库首页不再展示全部分类树，只展示用户主动添加的「常用分类」：

- 数据表：`knowledge_category_favorites`（`category_id` 主键、`sort_order`，
  外键 `ON DELETE CASCADE`），只保存 ID 与排序；
- 展示内容实时关联：分类图标、名称、父级路径（同名分类可区分）、文档数量
  （含子分类总量，内存一次遍历汇总，不产生 N+1）；
- 支持任意层级（如 `数据库 / MySQL`），首页不展开子分类，点击进入分类详情；
- 分类改名 / 移动后入口自动显示最新名称与路径；分类删除自动清理入口；
  分类停用不在首页展示，但快捷关系保留，重新启用后恢复；
- 移除入口只删除关联关系，分类、子分类与文档全部保留；
- 默认常用分类（Linux 运维 / Docker / 数据库 / Web 服务）只初始化一次
  （`knowledge.shortcuts_initialized`），用户清空后不会再次写入。

相关页面：

| 页面 | 路由 | 说明 |
| --- | --- | --- |
| 知识库首页 | `/knowledge` | 快捷入口 + 常用分类 + 最近编辑（默认 5 篇） |
| 更多分类 | `/knowledge/categories/browse` | 搜索、默认折叠、添加/移除首页入口、进入分类管理 |
| 分类详情 | `/knowledge/category/:id` | 面包屑、直接子分类、当前分类文档（搜索/排序/分页/新增） |
| 草稿 | `/knowledge/drafts` | 自动保存的草稿列表，可继续编辑或删除 |

测试：`test/knowledge_shortcuts_test.dart`（13 例）、
`test/schema_v6_migration_test.dart`（迁移与外键级联）。
