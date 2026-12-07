# 模块：知识库（KNOWLEDGE_BASE）

## 职责

多级分类、标签、文档、草稿、历史版本、附件、全文搜索、资产/任务关联、
AI 读取授权、首页常用分类。

## 唯一保存入口

`KnowledgeDocumentService`（`features/knowledge_base/domain/services/knowledge_document_service.dart`）

| 方法 | 用途 |
| --- | --- |
| `create(KnowledgeDocumentInput)` | 手动新建、AI 确认后新建、Markdown 导入 |
| `update({document, baseRevision, input})` | 手动编辑、AI 确认后更新（冲突校验） |
| `updateFlags` | 收藏 / 置顶 / AI 访问开关 |
| `delete` | 软删除（历史版本保留） |
| `restoreDocument` / `restoreVersion` | 恢复 |
| `versions` | 历史版本列表 |

内部统一处理：校验 → 分类有效性 → 标签关联 → revision → 历史版本 →
正式保存 → 搜索索引同步 → 草稿清理。

**禁止**任何入口绕开它直接写 `knowledge_documents`。

## 数据表

`knowledge_categories`、`knowledge_category_favorites`、`knowledge_documents`、
`knowledge_tags`、`knowledge_document_tags`、`knowledge_document_versions`、
`knowledge_drafts`、`knowledge_files`、`knowledge_document_attachments`、
`knowledge_version_attachments`、`knowledge_asset_relations`、
`knowledge_task_relations`、`knowledge_task_instance_relations`、
`knowledge_document_links`、`knowledge_search_fts`（派生）

## 关键规则

1. `knowledge_documents` 是唯一事实来源；FTS 是可重建派生索引。
2. 修改必须带 `base_revision`，不一致直接拒绝。
3. 删除为软删除；恢复旧版本不扩大 AI 读取权限。
4. AI 查询必须过滤 `ai_access_enabled = 0` 与软删除（DAO 层强制）。
5. FTS 结果不能直接作为 AI 上下文，必须回表校验权限。
6. 附件只有确认无任何正式引用后才可清理；不得删除正在编辑的草稿附件。
7. 首页只渲染用户添加的常用分类（`knowledge_category_favorites`），
   移除常用 ≠ 删除分类。

## 页面

`/knowledge`（首页）、`/knowledge/list`、`/knowledge/search`、`/knowledge/new`、
`/knowledge/doc/:id`、`/knowledge/doc/:id/edit`、`/knowledge/doc/:id/versions`、
`/knowledge/categories`、`/knowledge/categories/browse`、
`/knowledge/category/:id`、`/knowledge/drafts`

## 分类树

递归查询、移动、循环引用判断统一在 `KnowledgeCategoryService`；
禁止在各 Widget 里各写一份递归逻辑。

## 测试

`test/knowledge_base_test.dart`、`test/knowledge_shortcuts_test.dart`
