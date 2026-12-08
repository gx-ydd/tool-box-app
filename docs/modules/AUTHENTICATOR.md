# 模块：MFA 验证器（AUTHENTICATOR）

## 职责

标准 TOTP 账号管理、动态验证码、分类与排序、加密备份。
**高敏感模块**：只优化内部结构，不改密钥格式、验证码算法与安全存储配置。

## 组件

| 类 | 职责 | 敏感 |
| --- | --- | --- |
| `MfaAccountService` | 账号增删改、分类、收藏、排序、密钥替换协调 | 是 |
| `MfaSecretStore` | **唯一**明文密钥入口：`readRef` / `writeRef` / `deleteRef`，按 `secret_ref` 寻址 | 是 |
| `MfaLockService` | 解锁会话、空闲/后台锁定、`sessionGeneration`、`hasFreshAuthentication` | 是 |
| `TotpService` | RFC 6238 纯计算（算法/位数/周期/时间入参） | 是 |
| `MfaCategoryService` | 分类管理 | 否 |
| `MfaBackupService` | 独立加密备份（不含在普通业务备份中） | 是 |

## 密钥访问约定

1. 明文只能通过 `MfaSecretStore.readRef(secretRef)` 获取；
2. `readRef` 内部校验 `MfaLockService` 会话，未解锁抛错；
3. 密钥引用默认 `secret_ref = mfa.secret.v1.{accountId}`（历史键必须兼容）；
4. 更换引用走四阶段：写新键 → 校验 → 切数据库引用 → 删旧键（失败可回滚）；
5. 不向 AI、日志、异常 message、通知、路由参数暴露密钥或验证码；
6. 解锁状态只存内存，不持久化；`read` 操作不续期空闲计时；
7. 「清除内存引用」不等于物理内存覆写，文档不得夸大。

## 状态管理

- 验证码刷新使用**单个共享 Timer**（`MfaListPage`），不为每个账号建定时器；
- 页面退出/锁定立即停止计算；
- 进入页面必须通过 `MfaLockService.unlock`（本机认证）；
- 后台切换由 `MainShellPage` 监听并调用 `lockForBackground()`：
  未在验证时立即锁定；**验证进行中只记录事件、不递增代际**
  （系统生物识别弹窗会让窗口短暂失焦，Flutter 报 `inactive`），
  验证成功后正常建立会话，失败/取消时才按「进入后台」提示锁定。

## 页面（全部 `SensitiveArea`）

`/mfa`、`/mfa/add`、`/mfa/account/:id`、`/mfa/categories`、`/mfa/backup`

## 与其他模块

- 资产模块只能看到 `asset_mfa_relations` 的关联 ID 与非敏感元数据；
- AI 模块**不得**通过资产关联读取密钥或验证码（`test/architecture_guard_test.dart` 校验）。

## 原生注意事项

Android 使用 `local_auth` 需要 `MainActivity extends FlutterFragmentActivity`
并声明 `USE_BIOMETRIC`；修改基类后必须完整重建。

## 测试

`test/mfa_test.dart`、`test/mfa_lock_guard_test.dart`、
`test/mfa_secret_replace_test.dart`、`test/mfa_backup_security_test.dart`、
`test/totp_test.dart`（RFC 测试向量）
