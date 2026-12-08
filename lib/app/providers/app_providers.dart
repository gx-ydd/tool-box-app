/// 应用依赖装配统一入口。
///
/// V3.3.2 按模块拆分为多个文件，本文件只做聚合导出，**不再定义 Provider**。
/// 现有页面继续 `import 'app/providers/app_providers.dart'` 即可，无需改动。
///
/// 分层（依赖只能自下而上，禁止反向）：
///
/// ```text
/// database_providers   ← 数据库实例与全部 DAO
/// core_providers       ← 时区/存储/加密/文件/图片/OCR 等基础能力
/// notification_providers ← 原生通知、提醒调度、通知对账
/// task_providers       ← 任务业务门面、分类、周期
/// mfa_providers        ← MFA 密钥、锁定、账号、备份
/// knowledge_providers  ← 知识库文档/分类/搜索/附件
/// workspace_providers  ← 工作台入口偏好
/// toolbox_providers    ← 工具箱与 SSL 资产联动
/// ai_providers         ← AI 客户端、工具注册、操作执行
/// asset_providers      ← 资产识别链路（依赖 ai_providers）
/// backup_providers     ← 普通业务备份（依赖 task + core）
/// ```
///
/// 敏感约束：[mfaSecretStoreProvider] 不通过本入口导出，
/// 只能由 `features/authenticator` 内部直接 import `mfa_providers.dart` 获取。
library;

export 'ai_providers.dart';
export 'asset_providers.dart';
export 'backup_providers.dart';
export 'core_providers.dart';
export 'database_providers.dart';
export 'knowledge_providers.dart';
export 'locale_providers.dart';
export 'mfa_providers.dart' hide mfaSecretStoreProvider;
export 'notification_providers.dart';
export 'task_providers.dart';
export 'toolbox_providers.dart';
export 'workspace_providers.dart';
