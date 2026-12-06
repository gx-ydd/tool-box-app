# 虚拟 MFA 身份验证器（MFA）

V3.2.0 新增标准 TOTP 身份验证器，兼容阿里云、腾讯云、华为云、AWS、GitHub、GitLab、
Google、堡垒机与自建系统等标准 TOTP 服务。

本版本**只实现标准 TOTP**：不实现厂商推送认证、Passkey、短信验证码。

> **V3.3.1 变更**：
> - 解锁会话新增主动空闲锁定定时器与会话代际；验证码每秒刷新**不再续期**，
>   只有真实用户操作（如复制验证码）才调用 `touch()`；
> - 验证期间被锁定/切后台时旧验证结果作废，不会重新建立会话；
> - 密钥读取改为按 `mfa_accounts.secret_ref` 寻址，历史键 `mfa.secret.v1.{id}` 完全兼容；
> - 更换密钥改为「临时引用 → 轮换引用 → 元数据提交 → 清理旧引用」四阶段，
>   任一步失败都保留旧密钥与旧参数；启动自检会清理 `.pending` 残留；
> - 导出加密备份必须重新验证身份（60 秒内），不再只看会话是否过期；
> - 备份恢复改为先全量预校验再逐条写入，收藏状态失败只记警告。

## 1. 录入方式

| 方式 | 实现 | 备注 |
| --- | --- | --- |
| 相机扫码 | `image_picker` 拍照 → `google_mlkit_barcode_scanning` 本机解码 | 不经过 OCR、不上传 |
| 相册识别 | 同上，从相册选图 | 图片处理后即删除临时文件 |
| 粘贴 otpauth URI | `MfaUriParser` 解析 | 只接受 `otpauth://totp/...` |
| 手动输入 Base32 | 输入框限制字符集 + Base32 校验 | 支持空格/短横线 |
| 加密备份恢复 | `MfaBackupService.import` | 独立格式，见第 6 节 |

明确拒绝：

- `otpauth-migration://`（Google Authenticator 迁移二维码）：提示用户在原 App 逐个查看；
- `otpauth://hotp/...`（计数器型）：提示本版本不支持；
- 缺少 secret、secret 非法、digits 非 6/8、period 超出 10~600 秒、算法非 SHA1/256/512。

## 2. TOTP 实现（RFC 6238）

`TotpService`：

```text
counter = floor(unixSeconds / period)
msg     = 8 字节大端 counter
mac     = HMAC-SHA1/256/512(key, msg)
offset  = mac[19] & 0x0F
binary  = (mac[offset] & 0x7F) << 24 | ...
code    = binary % 10^digits，左侧补 0
```

- 每次都用**设备真实 Unix 时间**重新计算，禁止递增计数器模拟时间；
- 支持 SHA1 / SHA256 / SHA512，6 位或 8 位，周期 10~600 秒；
- 已用 RFC 6238 附录 B 全部 6 组向量（三种算法）做单元测试；
- 时间窗口剩余秒数按 `period - (seconds % period)` 计算，边界值为 `period`。

## 3. 数据模型与跨存储一致性

SQLite（`mfa_accounts`）只保存元数据：

```text
id, category_id, issuer, account_name, display_name,
secret_ref, otp_type(totp), algorithm, digits, period_seconds,
icon_key, color, notes, is_favorite, sort_order,
source_type, storage_status, last_used_at, created_at, updated_at
```

没有 `secret` / `secret_key` / `otp_code` / `raw_otpauth_uri` / `qr_content` 字段。

新增流程（`MfaAccountService.create`）：

1. 校验密钥、账号名、算法参数与分类；
2. 写入 `storage_status = pending` 元数据；
3. 写入安全存储 `mfa.secret.v1.{id}`；
4. 回读校验密钥存在；
5. 更新为 `active`；
6. 任一步失败 → 删除密钥与元数据（补偿回滚）。

删除流程：

1. 标记 `deleting`；
2. 删除安全存储密钥；
3. 清理 `asset_mfa_relations`；
4. 删除元数据。

启动自检（`repairOnStartup`）：

| 状态 | 处理 |
| --- | --- |
| `pending` 且密钥存在 | 补完成为 `active` |
| `pending` 且密钥缺失 | 标记为待修复，不伪造验证码 |
| `deleting` | 完成删除（密钥 + 关联 + 元数据） |
| `active` / `error` / `missing` 但密钥缺失 | 标记 `missing` |

**不会**在自检中删除可能仍有效的密钥，只完成用户已确认的删除。

## 4. 页面与交互

- 列表：服务商、账号、验证码、倒计时圆环、分类标签、收藏；点击复制，长按菜单
  （收藏 / 编辑 / 移动分类 / 删除）。
- 共享 Timer：整页只有一个 `Timer.periodic(1s)`，每秒用真实时间重算全部验证码；
  App 回到前台立即重算并重新加载密钥。
- 默认隐藏验证码（`mfa.mask_codes = true`），可在设置中关闭。
- 新增 / 编辑页提供验证码预览，方便确认录入是否正确。
- 设置项：默认隐藏、空闲锁定时间、分类管理、加密备份、立即锁定。

## 5. 分类

内置 7 个稳定 ID 分类：`mfa_cloud`、`mfa_code_hosting`、`mfa_production`、
`mfa_test`、`mfa_enterprise`、`mfa_personal`、`mfa_other`。

- 支持新增、重命名、启用/停用、排序；
- 「其他」必须保留，不能停用或删除；
- 内置分类不能删除；
- 分类下仍有账号时不能删除。

## 5.1 平台配置（Android）

本机身份验证依赖 `local_auth`，它在 Android 上使用 `androidx.biometric.BiometricPrompt`，
**要求宿主 Activity 是 `FragmentActivity`**。因此：

- `MainActivity` 必须继承 `FlutterFragmentActivity`（不能是 `FlutterActivity`），
  否则 `authenticate()` 会抛
  `LocalAuthException(code uiUnavailable, The current Activity must be a FragmentActivity.)`。
  插件源码中的判定：`LocalAuthPlugin.kt` 里 `if (currentActivity !is FragmentActivity)`。
- `AndroidManifest.xml` 需要声明 `android.permission.USE_BIOMETRIC`；
- `LaunchTheme` / `NormalTheme` 必须是 `Theme.AppCompat` 的后代
  （`values` 用 `Theme.AppCompat.Light.NoActionBar`，`values-night` 用
  `Theme.AppCompat.NoActionBar`）。`minSdk = 24`，非 AppCompat 主题会在
  Android 8 及以下崩溃，MIUI 等定制系统也可能出现弹窗异常；
- 修改 Activity 基类或主题后必须**重新执行完整构建**（`flutter run` / `flutter build apk`），
  Hot Reload / Hot Restart 只重载 Dart 代码，不会更新原生类与资源。
  排查时可对比 `MainActivity.kt` 修改时间与 `build/app/outputs/flutter-apk/app-debug.apk`
  的构建时间，并确认进程号是否变化。

## 5.2 生命周期约定

- 页面在 `dispose()`、`ValueNotifier` 监听回调、`Timer` 回调里**不能访问 `ref`**：
  Riverpod 3 的 `ref` 依赖 `BuildContext`，元素失活后会抛
  `Bad state: Using "ref" when a widget is about to or has been unmounted is unsafe`。
  需要的服务（`MfaLockService`、`TotpService`、各 DAO Service）一律在 `initState`
  取好并保存为字段。
- 监听器必须在 `dispose()` 中移除，且移除时不经过 `ref`（否则移除语句本身抛异常，
  监听器泄漏，后续解锁会继续回调已销毁页面）。
- 身份验证弹窗期间页面可能被关闭，`onUnlocked` 回调需先判断 `mounted`。


## 6. 独立加密备份

格式（外层容器，与普通业务备份区分）：

```json
{
  "format": "ops_backup",
  "format_version": 1,
  "backup_type": "mfa_encrypted",
  "app_version": "3.2.0",
  "created_at": 0,
  "account_count": 0,
  "encryption": {
    "algorithm": "AES-256-GCM",
    "kdf": "PBKDF2-HMAC-SHA256",
    "kdf_params": { "iterations": 120000 },
    "salt": "",
    "nonce": ""
  },
  "ciphertext": "",
  "authentication_tag": ""
}
```

- 导出前必须已解锁并重新验证身份；
- 密码 ≥ 8 位，两次输入一致；
- 明文载荷包含账号元数据与 Base32 密钥（因此文件必须妥善保管）；
- 恢复时逐条创建（复用 `create` 的 pending→active 流程），
  按「密钥 + 算法参数」去重，已存在则跳过；
- 错误密码、篡改文件（包括修改 `account_count` 等头部字段）都会被拒绝；
- 明文载荷中的账号不会因为导入失败而留下 pending 记录。

## 7. 资产关联

- `asset_mfa_relations` 保存 `asset_id` 与 `mfa_account_id`，多对多；
- 只保存内部 ID，不写密钥或验证码；
- 资产详情的「关联的 MFA 账号」只展示显示名，点击进入验证器仍需身份验证；
- 删除资产级联删除关联关系（`ON DELETE CASCADE`），**不删除** MFA 账号；
- 删除 MFA 账号会清理关联关系，并提示「不会解除远程平台绑定」。

## 8. 测试覆盖

`test/totp_test.dart`：

- Base32 RFC 4648 向量；
- RFC 6238 六组时间点 × SHA1/SHA256/SHA512（8 位）；
- 6 位截断、周期边界剩余秒数、真实时间变化；
- 非法密钥 / 位数 / 周期。

`test/mfa_test.dart`：

- 新增 pending→active、写入失败回滚、删除清理密钥与关联；
- 未解锁读取被拒、解锁后可用、锁定后再次被拒；
- 密钥缺失标记 `missing`；pending 自检补全；重复密钥检测；同服务多密钥共存；
- 分类内置限制与账号占用限制；
- 备份导出/恢复往返、错误密码、篡改文件、重复导入跳过、未解锁拒绝导出。
