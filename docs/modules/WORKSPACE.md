# 模块：工作台（WORKSPACE）

## 职责

「工作」Tab 的入口管理：只渲染用户添加的工具，并提供「更多工具」浏览入口。

## 组件

| 类 | 路径 | 职责 |
| --- | --- | --- |
| `WorkspaceShortcutService` | `features/workspace/domain/workspace_shortcut_service.dart` | 常用工具列表、添加/移除、排序、默认入口初始化 |
| `ToolPreferenceService` | 同目录 `tool_preference_service.dart` | `tool_favorites` / `tool_module_preferences` / `tool_usage_stats` 读写 |
| `FeatureRegistry` | `core/registry/feature_registry.dart` | 模块元数据唯一来源（名称/图标/路由/分组） |

## 数据

- `tool_favorites`：用户添加的入口（含排序、隐藏）
- `tool_module_preferences`：分组偏好与使用统计开关
- `tool_usage_stats`：使用次数（用于排序建议，可在设置里关闭）

数据库中**不存**名称、图标、描述、路由——全部实时从 `FeatureRegistry` 派生，
避免改名/改路由后出现两套数据。

## 关键规则

1. 工作页只渲染 `tool_favorites`；未添加的工具通过 `/workspace/tools` 访问。
2. 默认 6 个入口由 `WorkspaceShortcutService.ensureInitialized()` 在 `main()`
   写入，**写入成功后才置位** `workspace.shortcuts_initialized`。
3. 老用户已有收藏直接继承；用户清空后不再重写默认值。
4. `moduleId` 变更会导致用户收藏丢失，禁止。
5. 宫格用固定 `mainAxisExtent` + `Flexible` 文本，避免小屏/字体放大溢出。

## 页面

- `WorkspacePage`（`/workspace`）
- `MoreToolsPage`（`/workspace/tools`）：分组浏览 + 搜索 + 添加

## 测试

`test/workspace_shortcuts_test.dart`、`test/navigation_branding_test.dart`
