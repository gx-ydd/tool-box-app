# AGENTS.md（MFA 模块专用）

> 高敏感模块。全局规则见根目录 `AGENTS.md`。

## 三条硬约束

1. 明文密钥只能 `MfaSecretStore.readRef(secretRef)`，且必须已通过
   `MfaLockService` 校验；不得新增任何其他读取路径。
2. `secret_ref` 不得随意变更；替换必须走四阶段补偿（写新 → 校验 →
   切引用 → 删旧），失败可回滚。
3. 密钥/验证码不得出现在：日志、异常 message、通知、路由参数、
   AI 上下文、备份（普通业务备份）、`toString()`。

## 会话

- 解锁状态只在内存，不持久化；
- 空闲超时由 `MfaLockService` 主动锁定，`read` 不续期；
- 页面必须检查 `sessionGeneration`，异步返回后若会话已变必须丢弃结果；
- 页面退出/手动锁定/空闲超时立即 `lock()`；
- 生命周期后台事件只能走 `lockForBackground()`：验证进行中不中断
  （系统指纹弹窗会让窗口失焦），非验证状态立即锁定。

## 界面

- 所有 MFA 路由页面必须包 `SensitiveArea`；
- 复制验证码/密钥使用 `SecureClipboardService`；
- 一张列表只允许一个共享 `Timer` 刷新验证码。

## 原生

`local_auth` 在 Android 要求 `MainActivity extends FlutterFragmentActivity`
并声明 `USE_BIOMETRIC`；改基类后必须完整重建。

## 改代码后必跑

```bash
flutter test test/totp_test.dart test/mfa_test.dart \
  test/mfa_lock_guard_test.dart test/mfa_secret_replace_test.dart \
  test/mfa_backup_security_test.dart test/architecture_guard_test.dart
```

不得删除或放宽上述断言。
