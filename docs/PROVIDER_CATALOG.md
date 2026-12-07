# Provider 索引

> V3.3.2 起 Provider 按模块拆分到 `lib/app/providers/`，
> `app_providers.dart` 只做聚合导出（`hide mfaSecretStoreProvider`）。
> 页面继续 `import 'app/providers/app_providers.dart'` 即可。

## 分层与依赖方向

```text
database_providers      (数据库实例 + 全部 DAO)
   ↓
core_providers          (时区/存储/加密/文件/图片/OCR)
   ↓
notification_providers  (原生通知、提醒调度、通知对账)
   ↓
task_providers          (任务门面、分类、周期)
   ├── mfa_providers        (密钥、锁定、账号、MFA 备份)
   ├── knowledge_providers  (文档/分类/搜索/附件)
   ├── workspace_providers  (工作台入口偏好)
   └── toolbox_providers    (工具箱、SSL 资产联动)
          ↓
       ai_providers        (AI 客户端、工具、操作执行)
          ↓
       asset_providers     (资产识别链路)
          ↓
       backup_providers    (普通业务备份)
```

禁止反向 import；`toolbox_providers` 依赖 `asset_providers`
（SSL 证书同步到资产），因此 `asset` 不得反过来依赖 `toolbox`。

## 文件与内容

| 文件 | 行数 | 提供对象 | 生命周期 | 说明 |
| --- | --- | --- | --- | --- |
| `database_providers.dart` | ~150 | `AppDatabase`、19 个 DAO | 应用级单例 | `AppDatabase` 由 `main()` 注入，DAO 随数据库实例派生 |
| `core_providers.dart` | ~110 | 时区、配置、安全存储、加密、文件、临时文件、OCR、二维码、剪贴板、生物识别 | 应用级 | 需释放的（OCR/剪贴板/二维码）已注册 `ref.onDispose` |
| `notification_providers.dart` | ~46 | `NotificationService`、`ReminderScheduler`、`NotificationReconcileService`、权限状态 | 应用级 | `NotificationService` 由 `main()` 注入 |
| `task_providers.dart` | ~95 | `TaskService`、`TaskGenerationService`、分类服务与仓库、`TaskChangeNotifier` | 应用级 | 任务业务的唯一门面 |
| `mfa_providers.dart` | ~71 | `TotpService`、`MfaLockService`、`MfaSecretStore`、账号/分类服务、MFA 备份 | 应用级（解锁会话在内存） | `mfaSecretStoreProvider` 不进入统一导出 |
| `knowledge_providers.dart` | ~67 | 文档/分类/搜索/附件/常用分类服务 | 应用级 | 写入只经 `KnowledgeDocumentService` |
| `workspace_providers.dart` | ~28 | `ToolPreferenceService`、`WorkspaceShortcutService` | 应用级 | 工作页只渲染收藏入口 |
| `toolbox_providers.dart` | ~35 | 密码/DNS/网络探测/SSL 服务 | 应用级 | 纯逻辑，无 UI 状态 |
| `ai_providers.dart` | ~128 | `OpenAiClient`、`AiChatEngine`、`AiToolRegistry`、`AiOperationExecutor`、`ChatContextBuilder`、Token 预算 | 应用级 | 唯一出站口 |
| `asset_providers.dart` | ~118 | OCR 链路、AI 解析器、导入、资产任务联动 | 应用级 | 依赖 `ai_providers` |
| `backup_providers.dart` | ~28 | `BusinessBackupService` | 应用级 | 恢复后调用 `recoverOnStartup` |

## 页面级 Provider（不进 app 层）

| 文件 | 内容 | 生命周期 |
| --- | --- | --- |
| `features/tasks/presentation/providers/task_list_providers.dart` | `allTasksProvider`、`TaskActionController` | 页面级（`autoDispose`） |
| `features/ai_assistant/presentation/providers/chat_providers.dart` | `chatProvider` + `ChatState` | 应用级（会话需跨页面保留） |
| `features/ai_assistant/presentation/providers/ai_panel_provider.dart` | `aiPanelOpenProvider` | 应用级（面板开合唯一事实来源） |
| `features/knowledge_base/presentation/providers/knowledge_providers.dart` | 知识库页面查询状态 | 页面级 |
| `features/assets/presentation/providers/asset_providers.dart`、`asset_scan_controller.dart` | 资产列表与扫描流程状态 | 页面级 |
| `features/workspace/presentation/providers/workspace_providers.dart` | 工作页入口列表 | 页面级 |
| `features/settings/presentation/providers/settings_providers.dart` | `themeModeProvider` 等 | 应用级 |

## 规则

1. **一个服务只允许有一个 Provider**：禁止在页面里另建同名实例。
2. 需要长生命周期的（数据库、通知、全局配置、AI 会话、面板开合）保持非
   `autoDispose`；一次性查询用 `FutureProvider.autoDispose`。
3. MFA 解锁状态存放在 `MfaLockService` 内存中，**不能**因为 Provider 长期存活
   而绕过空闲锁定；页面必须调用 `ensureUnlocked` / `lock`。
4. 新增 Provider 前先搜 `lib/app/providers/` 是否已有同类实例。
