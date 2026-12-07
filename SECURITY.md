# 安全设计（SECURITY）

本文说明身份验证密钥、敏感工具与备份相关安全边界。
所有边界都在**本地代码层**实现，不依赖 AI 提示词。

> V3.3.0 为品牌与界面优化版本，**未改动任何安全边界**：
> 安全存储 Key 前缀（`mfa.secret.v1.*`、`ai.api_key`）、数据库文件名、备份格式版本、
> 通知渠道 ID 全部保持不变；应用改名为「工具匣」只影响用户可见文案。
> 新增的「常用分类」表只存分类 ID 与排序，不含任何文档正文或敏感数据。

> **V3.3.2 说明**：本次为纯结构重构，安全机制未变更——数据库降级保护、
> AI 出站唯一出口（`OpenAiClient` + `AiOutboundGuard`）、MFA 锁定会话、
> 密钥引用四阶段替换、备份一致性、日志脱敏全部保持，并由
> `test/architecture_guard_test.dart` 增加「AI 不得接触 MFA 密钥 / 统一入口不得
> 导出密钥 Provider」两条自动检查。
>
> **V3.3.1 安全变更**（详见 [V3.3.1_SECURITY_REPORT.md](V3.3.1_SECURITY_REPORT.md)）：
> - AI 出站统一由 `AiOutboundGuard` 检查，覆盖聊天输入、历史、System Prompt、
>   OCR 数据与工具返回值；用户输入命中明确凭证时阻止发送；
> - MFA 会话改为主动空闲定时器 + 会话代际，验证码自动刷新不再续期；
> - MFA 密钥替换改为分阶段提交，失败保留旧密钥与旧参数；
> - 敏感页面统一用 `SensitiveArea` 引用计数控制 `FLAG_SECURE`，
>   Android 系统备份与设备迁移整体排除应用数据；
> - 备份恢复改为预检查 + 单事务 + 附件暂存校验，状态区分 success/partial_success/failed；
> - 日志统一脱敏，Release 保留 Warning/Error。

## 1. 威胁模型与边界

| 风险 | 处理方式 |
| --- | --- |
| 数据库被拷走 | MFA 密钥不在 SQLite，只在平台安全存储；验证码永不落库 |
| 截屏/录屏泄露验证码 | Android 敏感页面可启用 `FLAG_SECURE`（`SystemSettingsService` 预留能力）；iOS 仅能遮挡后台预览，无法阻止用户主动截图 |
| 剪贴板残留 | 复制验证码后定时清理，且只清理「本应用写入且未被替换」的内容 |
| 误把密钥发给 AI | 工具白名单 + 数据模型隔离 + 敏感页面隐藏入口 + OCR 前置过滤（四层） |
| 备份文件泄露 | AES-256-GCM 认证加密 + PBKDF2，密码不落盘、不进日志 |
| 备份文件被篡改 | 文件头元数据纳入 AAD，篡改后解密直接失败 |

## 2. MFA 密钥存储

- 密钥写入 `flutter_secure_storage`：iOS 使用 Keychain，Android 使用 Keystore 加密的
  SharedPreferences。
- Key 命名空间：`mfa.secret.v1.{account_uuid}`，与 AI API Key 的 Key 完全分开。
- SQLite 只保存 `mfa_accounts.secret_ref`（引用键），**不存在** `secret`、`secret_key`、
  `otp_code`、`raw_otpauth_uri`、`qr_content` 等字段。
- 明文密钥只在以下时机短暂存在于 Dart 内存：
  1. 用户录入 / 扫码 / 粘贴链接后；
  2. 解锁会话期间由 `MfaSecretStore.read()` 读出后立即计算验证码；
  3. 导出加密备份时。
- `MfaSecretStore.read()` 内部调用 `MfaLockService.ensureUnlocked()`，
  **没有有效解锁会话就抛 `AppException(unauthorized)`**，页面无法绕过。

## 3. 本地身份验证

- 抽象接口 `LocalAuthenticator`，默认实现 `BiometricService`（`local_auth`）。
- 支持指纹 / Face ID / 设备凭证；`availability()` 区分「无硬件」「未录入」「平台不支持」。
- 解锁会话只在内存：`MfaLockService` 保存 `unlocked` 与 `unlockedAt`。
- 锁定时机：
  - 用户点击「立即锁定」；
  - 空闲超过 `mfa.idle_lock_seconds`（默认 60 秒，0 表示不自动锁定）；
  - App 进入后台（`paused / inactive / hidden`，由主框架统一处理，可用设置关闭）。
- **限制说明**：生物识别弹窗只证明「本机用户在场」，不等于密钥获得硬件级隔离；
  真正的保护强度由 Keychain / Keystore 决定。iOS 不允许应用阻止系统级截图。

## 4. 敏感页面与 AI 隔离

`sensitive_data_guard.dart` 维护敏感路径前缀，命中后：

- 不显示 AI 悬浮入口；
- 不注入页面上下文；
- 不发起任何携带业务数据的请求。

当前敏感路径：`/mfa`、`/mfa/add`、`/mfa/backup`、`/tools/password`、`/tools/qr`、
`/tools/jwt`、`/settings/ai`。

AI 工具层面：

- 工具白名单只包含任务、资产、知识库工具；
- **没有**任何读取 MFA 表、安全存储、AI API Key 的工具；
- 资产 DTO 不包含 MFA 关联详情，无法通过资产工具反查验证器；
- 知识库工具强制 `ai_access_enabled = 1` 且未归档、未删除；
- OCR 导入流程：识别文本若包含 `otpauth://` 或 `secret=` + `totp`，
  在发送 AI 前用 `SensitiveDataGuard.stripOtpCredentials()` 屏蔽，并提示用户走本地验证器流程。

## 5. 敏感工具数据处理

| 工具 | 处理 |
| --- | --- |
| 密码生成器 | `Random.secure()`；不保存历史；复制后 30 秒清理剪贴板 |
| 哈希计算 | 文件流式读取；不保存输入 |
| 二维码 | 本机 ML Kit 解码；识别到 otpauth 时提示跳转验证器，不发送 AI |
| JWT 解析 | 仅本地解码；界面明确「解码 ≠ 签名验证」 |
| 网络工具 | 响应头脱敏（Authorization / Cookie / API Key）；URL 查询参数脱敏 |

所有敏感工具默认不写 `tool_usage_stats` 的输入内容（表结构也不包含该字段）。

## 6. 备份加密

- 算法：AES-256-GCM（128 位认证标签），密钥 32 字节。
- 密钥派生：PBKDF2-HMAC-SHA256，默认 120000 次迭代，Salt 16 字节随机。
- Nonce：12 字节随机，每次加密重新生成；不存在固定 Salt / Nonce。
- AAD：`format|format_version|backup_type|app_version|created_at|item_count`，
  防止文件头被篡改。
- 导入时校验：文件大小上限 100MB、KDF 迭代次数上限（600000）、账号数量上限（500）。
- 备份密码要求 ≥ 8 位，仅用于本次派生的内存密钥，不写入任何存储。

## 7. 应用安全配置建议

- 不关闭全局 HTTPS 证书校验：SSL 检测的「诊断连接」只对**单次 socket** 使用
  `onBadCertificate`，不会修改 `HttpClient` 或全局 `SecurityContext`。
- Android 建议保留系统自动备份排除规则（`android:allowBackup`），避免安全存储内容被系统备份带走；
  iOS 同理应避免把敏感数据写入 iCloud 备份范围。
- 卸载应用、换机或清除安全存储后，SQLite 中残留的 MFA 元数据会被标记为
  `missing`，不会生成验证码，也不会自动删除可能仍有效的密钥。

## 8. 已知平台限制

1. `dart:io` 不暴露协商的 TLS 版本，SSL 检测的「TLS 版本」显示「未知」。
2. 只能读取叶子证书，无法读取中间证书/根证书，证书链信息不完整。
3. iOS 无法阻止用户主动截图；Android 端截图保护需在原生层为敏感 Activity 设置
   `FLAG_SECURE`（本版本通过设置项预留，未强制开启）。
4. 生物识别与安全存储在模拟器/桌面端不可用，相关功能需真机验证。
5. 无法检测厂商（小米/华为/OPPO 等）的后台限制时，界面显示「未知」，不做推测。
