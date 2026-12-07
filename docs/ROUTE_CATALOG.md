# 路由索引

> 路径常量唯一来源：`lib/app/router/route_path.dart`。
> 业务代码禁止硬编码路由字符串（`RoutePath.*` 或相对路径除外）。
> 「敏感」= 需要 `SensitiveArea` 包裹；「AI 悬浮」= 允许显示全局 AI 助手。

## 底部 Tab（`StatefulShellRoute.indexedStack`）

| Tab | 路径 | 页面 | 模块 |
| --- | --- | --- | --- |
| 待办 | `/pending` | `PendingTasksPage` | tasks |
| 工作 | `/workspace` | `WorkspacePage` | workspace |
| 知识库 | `/knowledge` | `KnowledgeHomePage` | knowledge_base |

Tab 顺序由 `AppTabId` 声明顺序决定，禁止写死 `goBranch(0/1/2)`。

## 任务

| 路径 | 页面 | 参数 | 敏感 | AI 悬浮 |
| --- | --- | --- | --- | --- |
| `/task/new` | `TaskEditPage` | 无 | 否 | 是 |
| `/task/:id` | `TaskDetailPage` | `id` | 否 | 是 |
| `/task/:id/edit` | `TaskEditPage` | `id` | 否 | 是 |
| `/all` | `AllTasksPage` | `category`（query，可选） | 否 | 是 |
| `/calendar` | `OperationsCalendarPage` | 无 | 否 | 是 |

## 工作台与工具

| 路径 | 页面 | 参数 | 敏感 |
| --- | --- | --- | --- |
| `/workspace/tools` | `MoreToolsPage` | 无 | 否 |
| `/tools/password` | `PasswordGeneratorPage` | 无 | 是（`SensitiveArea`） |
| `/tools/hash` | `HashToolPage` | 无 | 否 |
| `/tools/qr` | `QrToolPage` | 无 | 是（`SensitiveArea`） |
| `/tools/ssl` | `SslToolPage` | 无 | 否 |
| `/tools/dns` | `DnsToolPage` | 无 | 否 |
| `/tools/tcp` | `TcpProbePage` | 无 | 否 |
| `/tools/http` | `HttpProbePage` | 无 | 否 |
| `/tools/subnet` | `SubnetToolPage` | 无 | 否 |
| `/tools/json` | `JsonToolPage` | 无 | 否 |
| `/tools/base64` | `Base64ToolPage` | 无 | 否 |
| `/tools/url` | `UrlToolPage` | 无 | 否 |
| `/tools/uuid` | `UuidToolPage` | 无 | 否 |
| `/tools/timestamp` | `TimestampToolPage` | 无 | 否 |
| `/tools/cron` | `CronToolPage` | 无 | 否 |
| `/tools/jwt` | `JwtToolPage` | 无 | 是（`SensitiveArea`） |
| `/tools/regex` | `RegexToolPage` | 无 | 否 |

## 资产

| 路径 | 页面 | 参数 | 敏感 |
| --- | --- | --- | --- |
| `/assets` | `AssetListPage` | 无 | 否 |
| `/assets/import` | `AssetScanPage` | `source=gallery\|camera` | 否 |
| `/assets/review` | `AssetReviewPage` | 无 | 否 |
| `/assets/:id` | `AssetDetailPage` | `id` | 否 |

## 知识库

| 路径 | 页面 | 参数 | 敏感 |
| --- | --- | --- | --- |
| `/knowledge/search` | `KnowledgeSearchPage` | `q`（query，可选） | 否 |
| `/knowledge/list` | `KnowledgeListPage` | `category`（query，可选） | 否 |
| `/knowledge/new` | `KnowledgeEditPage` | `documentId`（query，可选） | 否 |
| `/knowledge/doc/:id` | `KnowledgeDetailPage` | `id` | 否 |
| `/knowledge/doc/:id/edit` | `KnowledgeEditPage` | `documentId` | 否 |
| `/knowledge/doc/:id/versions` | `KnowledgeVersionsPage` | `id` | 否 |
| `/knowledge/categories` | `KnowledgeCategoryManagePage` | 无 | 否 |
| `/knowledge/categories/browse` | `KnowledgeCategoriesBrowsePage` | 无 | 否 |
| `/knowledge/category/:id` | `KnowledgeCategoryDetailPage` | `id` | 否 |
| `/knowledge/drafts` | `KnowledgeDraftsPage` | 无 | 否 |

## MFA（全部敏感）

| 路径 | 页面 | 参数 |
| --- | --- | --- |
| `/mfa` | `MfaListPage` | 无 |
| `/mfa/add` | `MfaAddPage` | 无 |
| `/mfa/account/:id` | `MfaEditPage` | `id` |
| `/mfa/categories` | `MfaCategoryManagePage` | 无 |
| `/mfa/backup` | `MfaBackupPage` | 无 |

## AI 与设置

| 路径 | 页面 | 参数 | 敏感 |
| --- | --- | --- | --- |
| `/assistant` | `AssistantPage` | `context`（query，仅业务 ID） | 否 |
| `/settings` | `SettingsPage` | 无 | 否 |
| `/settings/ai` | `AiSettingsPage` | 无 | 是（含 API Key） |
| `/settings/notifications` | `NotificationHealthPage` | 无 | 否 |
| `/settings/categories` | `CategoryManagePage` | 无 | 否 |
| `/settings/categories/new` | `CategoryEditPage` | `categoryId`（query） | 否 |
| `/settings/categories/:id` | `CategoryEditPage` | `id` | 否 |
| `/settings/backup` | `BackupPage` | 无 | 是（`SensitiveArea`） |
| `/settings/security` | `SecuritySettingsPage` | 无 | 是 |

## 规则

1. 路由参数只传稳定业务 ID；**禁止**在 `extra` 里放整对象、API Key、
   MFA 密钥或验证码。
2. 必填参数缺失时必须渲染错误页并提供返回入口，不得静默返回上一页。
3. 通知点击（payload 为 `task_instances.id`）与 FeatureRegistry 的 route
   属于对外契约，修改前必须先兼容映射。
4. 新增路由必须同时在 `RoutePath` 登记，`test/navigation_branding_test.dart`
   会校验注册表里的模块路由是否可达。
