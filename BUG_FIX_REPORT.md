# 异常修复报告（V3.3.0）

说明：本次共确认并修复 7 个问题。所有「修复结果」均有静态分析、自动化测试或
Widget 测试输出作为证据；无法在真机复现的项已标注。
未在代码中找到证据的猜测性问题（例如「某些页面点进去白屏」）不会写入本报告并标记为已解决。

---

## BUG-3301 页面把异常原文直接展示给用户

- **问题描述**：工作页与知识库首页的数据加载失败时，`AsyncValue.error` 分支直接渲染
  `Text('加载失败：$error')`（工作页分组区块、知识库树/统计/最近编辑区块），
  用户会看到类似 `AppException(unknown): ...` 或 Dart 运行时字符串。
- **复现步骤**：让任一数据源抛异常（例如测试中让 `AssetRepository.count()` 抛错），
  进入工作页或知识库首页即可看到原始异常文本。
- **异常/证据**：`lib/features/workspace/presentation/pages/workspace_page.dart`
  原 `error: (error, _) => Text('加载失败：$error')`、
  `lib/features/knowledge_base/presentation/pages/knowledge_home_page.dart`
  原 `error: (error, _) => Text('加载失败：$error')`。
- **根本原因**：错误分支把 `Object error` 直接插值到界面，缺少统一的「用户可见文案」转换。
- **修复文件**：
  - `lib/core/exceptions/app_exception.dart`：新增 `userMessageOf(error, fallback:)`，
    只有 `AppException.message` 允许展示，其余返回兜底文案。
  - `lib/features/workspace/presentation/pages/workspace_page.dart`
  - `lib/features/knowledge_base/presentation/pages/knowledge_home_page.dart`
  - `lib/features/settings/presentation/pages/notification_health_page.dart`
  - `lib/app/shell/ai_floating_overlay.dart`
- **修复方式**：错误态统一改为 `ErrorState(message: userMessageOf(...), onRetry: ...)`；
  Snackbar 同样走 `userMessageOf`。原始异常继续由日志记录，不进界面。
- **回归测试**：`page_layout_test.dart` 断言页面渲染无异常；`grep` 复查
  `lib/` 中已无 `'加载失败：$error'` 形式的用户可见插值（仅日志保留）。
- **当前状态**：已修复。

---

## BUG-3302 小屏 + 字体放大导致工具宫格 / 分类卡片溢出

- **问题描述**：320×568 屏幕、系统字体 1.4x 时，工作页工具格子与知识库分类卡片出现
  `RenderFlex overflowed by 5.0 pixels on the bottom`，内容被裁切并显示黄黑条纹。
- **复现步骤**：`test/page_layout_test.dart` 中「小屏幕 + 字体放大时工作页不溢出」用例，
  使用 320×568 + `TextScaler.linear(1.4)` 渲染 `WorkspacePage`。
- **异常堆栈**（修复前实际输出，节选）：

```text
══╡ EXCEPTION CAUGHT BY RENDERING LIBRARY ╞════════════════════════════════════════
The following assertion was thrown during layout:
A RenderFlex overflowed by 5.0 pixels on the bottom.

The relevant error-causing widget was:
  Column
  Column:file:///.../lib/features/workspace/presentation/pages/workspace_page.dart:363:20
  constraints: BoxConstraints(w=54.0, h=59.0)
  direction: vertical
  mainAxisAlignment: center
  mainAxisSize: max
```

- **根本原因**：格子高度由 `childAspectRatio` 与列宽推导（`4` 列 → 窄屏单元格仅 66dp），
  内容为「图标 22 + 间距 6 + 两行文字」，字体放大后文字区高度超过剩余空间；
  分类卡片同理（三行文字 + `childAspectRatio: 2.4`）。
- **修复文件**：
  - `lib/features/workspace/presentation/pages/workspace_page.dart`
  - `lib/features/knowledge_base/presentation/pages/knowledge_home_page.dart`
- **修复方式**：
  1. 宫格改用固定 `mainAxisExtent`（工具 84、分类 76），让高度不再随列宽收缩；
  2. 文字包进 `Flexible`，空间不足时按约束裁剪而不是让 `Column` 溢出；
  3. 分类卡片把「父级路径」与「文档数量」合并为一行，从三行降为两行。
- **回归测试**：`page_layout_test.dart` 增加「小屏幕 + 字体放大」两例（工作页、更多工具页）
  与知识库首页渲染用例，全部 `takeException() == null`。
- **当前状态**：已修复（真机观感未验证）。

---

## BUG-3303 编辑模式清空全部入口后无法退出编辑态

- **问题描述**：工作页进入编辑模式后逐个移除全部工具，顶部「完成」按钮消失，
  用户被困在编辑态（格子全空，只能离开页面）。
- **复现步骤**：工作页 →「编辑工具」→ 依次点击每个入口右上角「−」直到为空。
- **根本原因**：`_SectionHeader.trailing` 的条件是 `shortcuts.value?.isEmpty ?? true ? null : TextButton(...)`，
  入口列表为空时直接不渲染管理按钮，与 `_editing` 状态无关。
- **修复文件**：`lib/features/workspace/presentation/pages/workspace_page.dart`
- **修复方式**：条件改为 `_editing || !(shortcuts.value?.isEmpty ?? true)`，
  编辑态始终保留「完成」按钮；空态下仍展示「更多工具」入口和恢复默认布局。
- **回归测试**：`workspace_shortcuts_test.dart`「用户清空全部入口后，再次初始化仍保持为空」
  锁定数据层行为；UI 条件为纯展示逻辑，由代码审查确认。
- **当前状态**：已修复。

---

## BUG-3304 从草稿列表进入编辑页重复确认

- **问题描述**：用户在「草稿」页点某条草稿进入编辑页，会再次弹出「发现未保存的草稿，
  是否继续编辑」，误点「放弃草稿」会直接删除该草稿。
- **复现步骤**：新增文档 → 输入内容 → 退出（草稿已自动保存）→ 知识库首页「草稿」→ 点该草稿。
- **根本原因**：`KnowledgeEditPage._restoreDraftIfNeeded()` 不区分「自动发现草稿」与
  「用户明确指定草稿」，一律弹确认框。
- **修复文件**：
  - `lib/features/knowledge_base/presentation/pages/knowledge_edit_page.dart`
  - `lib/features/knowledge_base/presentation/pages/knowledge_drafts_page.dart`
  - `lib/app/router/app_router.dart`（`/knowledge/new?draft=<id>`）
- **修复方式**：编辑页新增 `draftId` 参数；当该参数存在时直接 `_applyDraft(draft)`，
  不再二次询问；草稿页通过 query 参数携带草稿 ID 进入。
- **回归测试**：`knowledge_shortcuts_test.dart` 覆盖草稿相关存储路径；
  恢复逻辑为 UI 分支，已代码审查（`widget.draftId != null` 短路）。
- **当前状态**：已修复（未实机点击验证）。

---

## BUG-3305 收藏硬上限 8 个导致排序失败

- **问题描述**：`ToolPreferenceService.favorites()` 截断到 8 条，
  `reorderFavorites()` 在超过 8 条时抛「最多可收藏 8 个功能」，
  与「工作页入口数量由用户决定」的新模型冲突，且超限后拖动排序必然报错。
- **复现步骤**：添加 9 个以上工具后进入编辑模式拖动排序。
- **根本原因**：V3.2.0「常用功能」横条只有 8 个位置，限制被写进服务层；
  V3.3.0 改为宫格后该限制失去意义。
- **修复文件**：
  - `lib/features/workspace/domain/tool_preference_service.dart`
  - `lib/core/constants/app_constants.dart`（删除 `maxWorkspaceFavorites`，
    改为软提示阈值 `workspaceShortcutHintThreshold = 12`）
  - `lib/features/workspace/domain/workspace_shortcut_service.dart`
- **修复方式**：移除截断与抛错，新增 `addFavorite/removeFavorite/favoriteIds/setFavorites`；
  超过 12 个时首页给出「可移除不常用入口」的提示（不阻断）。
- **回归测试**：`workspace_shortcuts_test.dart`「排序结果持久化到 SQLite」
  与「入口过多时给出精简提示」（16 个入口仍可排序）。
- **当前状态**：已修复。

---

## BUG-3306 提醒健康检查与 AI「存为知识」失败时的异常原文

- **问题描述**：健康检查失败显示 `检查失败：$error`；AI 悬浮窗把回答存为知识失败时
  Snackbar 显示 `保存失败：$error`。
- **复现步骤**：健康检查数据源抛错；或在未配置 AI/写库失败时点击「存为知识」。
- **根本原因**：同 BUG-3301，异常对象直接插值。
- **修复文件**：
  - `lib/features/settings/presentation/pages/notification_health_page.dart`
  - `lib/app/shell/ai_floating_overlay.dart`
- **修复方式**：改用 `userMessageOf(error, fallback: ...)`。
- **回归测试**：静态分析 + 代码审查；相关域逻辑由 `notification_reconcile_test`、
  `knowledge_base_test` 覆盖。
- **当前状态**：已修复。

---

## BUG-3307 v4→v5 迁移测试硬编码版本号，阻断 schema v6

- **问题描述**：`test/schema_v5_migration_test.dart` 断言 `expect(version, 5)`，
  数据库版本升到 6 后该用例必然失败，导致「测试全绿」这一门禁无法通过。
- **复现步骤**：`dart test test/schema_v5_migration_test.dart`（修复前）。
- **异常输出**：`Expected: <5> Actual: <6>`（`schema_v5_migration_test.dart:262`）。
- **根本原因**：测试用字面量锁定版本号，而不是「迁移必须到达当前 schema 版本」这一语义。
- **修复文件**：`test/schema_v5_migration_test.dart`
- **修复方式**：断言改为 `expect(version, AppDatabase.schemaVersion)`，
  用例名改为「v4 升级到最新版本：v5 与 v6 新表字段就绪，历史数据完整保留」。
- **回归测试**：该文件 2 例通过；新增 `schema_v6_migration_test.dart` 4 例。
- **当前状态**：已修复。

---

## 已检查但未发现问题的项（避免误报）

| 检查项 | 结论 |
| --- | --- |
| 任务详情 / 资产详情 / 文档详情 / MFA 编辑的「记录不存在」 | 已有 null 分支与提示文案，未再改动 |
| `AsyncValue.value` 强制取值 | 页面均使用 `.when` 或 `?? const []` 兜底，未发现 `!` 强取 |
| Controller / Timer 释放 | MFA、OCR、编辑页、知识列表均已在 `dispose` 释放；新增页面同样成对释放 |
| Provider 在 dispose 后更新 | 新增页面均以 `if (!mounted) return` 守卫异步回调 |
| 事务内使用外部连接 | 新增 `setFavorites` / `setAll` 使用 `txn`，未混用外部 `_db` |
| 通知渠道 ID / 备份格式 / 安全存储前缀 | 未修改，`.env`/签名等敏感项未触碰 |
