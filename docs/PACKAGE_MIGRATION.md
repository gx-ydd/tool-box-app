# 应用标识迁移（Package migration）

> 适用于 V3.4.0。描述的是**已经发生**的标识变更与真实迁移路径，
> 不含任何「自动迁移」承诺。

## 1. 标识变更

| 项 | 变更前 | 变更后 |
| --- | --- | --- |
| Android `applicationId` | `com.example.zodiac` | `io.github.zgx.toolbox` |
| Android `namespace` | `com.example.zodiac` | `io.github.zgx.toolbox` |
| Kotlin 源码目录 | `android/app/src/main/kotlin/com/example/zodiac/` | `android/app/src/main/kotlin/io/github/zgx/toolbox/` |
| iOS `PRODUCT_BUNDLE_IDENTIFIER` | `com.example.zodiac` | `io.github.zgx.toolbox` |
| iOS 测试 Target | `com.example.zodiac.RunnerTests` | `io.github.zgx.toolbox.RunnerTests` |
| Android 桌面名称 | 硬编码 `工具匣` | `@string/app_name`（values / values-zh-rCN） |
| iOS 桌面名称 | `Info.plist` 硬编码 | `en.lproj` / `zh-Hans.lproj` 的 `InfoPlist.strings` |

**未改动**（有意保持，避免破坏既有数据与用户偏好）：

- Dart 包名 `zodiac`（281 个源文件与 54 个测试文件的 `package:zodiac/...` 引用保持有效）
- 数据库文件名 `zodiac_ops.db`
- 数据库 schema 版本 `7`
- 安全存储键前缀与 MFA 密钥键名
- 通知渠道 ID `ops_task_reminder`
- 备份格式版本与加密参数（AES-256-GCM + PBKDF2）
- 原生 MethodChannel 名称 `app.zodiac/system`、`app.zodiac/screen`
  （它们是与原生代码约定的**内部协议**，改名会让系统设置跳转与截屏保护失效，
  因此保留并在本文记录）
- 应用签名（Release 仍使用 Flutter 模板的 debug 签名）

## 2. 为什么必须手动迁移数据

`applicationId` 变化后，Android 把新版本视为**另一个应用**：

- 不能覆盖安装（签名之外还要看包名）；
- 新应用无法读取旧应用的私有目录：SQLite、SharedPreferences、安全存储
  （MFA 密钥、AI API Key）、知识库附件、OCR 临时文件、用户配置；
- iOS 更换 Bundle Identifier 同样会得到新的沙盒与 Keychain 访问边界。

因此**不存在**「升级后历史数据自动保留」。这一点在 `README.md` / `README_CN.md` 中
也向用户明确说明。

## 3. 迁移流程

### 旧版本（保留，不卸载）

1. 打开「设置 → 数据备份与恢复」，导出普通业务加密备份，记录密码；
2. 打开「设置 → 验证器加密备份」，导出独立的 MFA 加密备份，记录密码；
3. 把两个备份文件保存到用户可访问的位置（导出时应用会提示保存路径）；
4. 确认备份文件存在、密码可用。

### 新版本（`io.github.zgx.toolbox`）

1. 安装新版本并初始化数据库（首次启动会自动建库、写入内置分类与默认入口）；
2. 「数据备份与恢复」→ 导入普通业务备份；
3. 「验证器加密备份」→ 导入 MFA 备份；
4. 重新配置 AI：Base URL、模型、API Key（密钥不进入普通备份）；
5. 重新授权：通知权限、精确闹钟、相机、相册、生物识别；
6. 让应用重新注册提醒：进入「提醒健康检查」执行一次修复，或等待启动对账；
7. 核对任务、资产、知识文档与附件、MFA 验证码；
8. 确认无误后再卸载旧版本。

### 旧应用的通知

- 旧应用的已注册通知由旧应用自己的渠道产生，新应用**不会**也不能取消它们；
- 建议在卸载旧应用前，先在系统设置中关闭旧应用的通知，避免两条提醒同时出现；
- 新应用不得尝试取消其他应用的通知（这是系统限制，应用不会绕过）。

## 4. 备份兼容性

两份备份都包含 `app_version` 字段，且该字段参与 AAD（附加认证数据）。

V3.4.0 修复了一个会破坏跨版本恢复的缺陷：此前解密时用**当前**应用版本重建 AAD，
应用一升级，旧备份就会被判定为「文件已损坏/被篡改」。现在：

- 加密：使用当前版本；
- 解密：使用**备份文件头记录的版本**（`document['app_version']`）。

因此 3.3.3 及更早版本导出的备份仍能导入，不需要重新导出。
实现位置：`features/authenticator/domain/services/mfa_backup_service.dart`
与 `features/backup/domain/services/business_backup_service.dart` 的 `_buildAad`。

其他兼容性保持不变：历史格式版本、KDF 参数读取、数据表与字段、附件相对路径、
MFA 密钥导入能力。

## 5. 已验证与未验证

已通过自动化测试验证：

- 普通业务备份的导出/导入往返、预检查、事务回滚、附件一致性（`business_backup_restore_test.dart`）
- MFA 备份的加密/解密、篡改拒绝、账号参数保持（`mfa_test.dart`）
- 备份策略完整性：所有业务表都在清单中（`business_backup_restore_test.dart`）

未验证（本机环境限制）：

- 真实旧 APK → 新 APK 的跨包名安装与端到端恢复（需要两台设备或可安装的两个构建）
- Android Release/AAB 构建与 `aapt2` 包名核对（本机无法完成 Gradle 构建）
- iOS 构建、真机安装、`InfoPlist.strings` 实际打包效果（无 Xcode/CocoaPods）
- 系统级「单应用语言」与桌面名称联动（需真机）

上述项目在具备完整构建环境时必须重新验证，不得以模拟测试替代。

## 6. 后续发布注意

- 正式发布前必须配置长期使用的 keystore，并妥善保存；
- 一旦以某个包名 + 签名发布到应用市场，后续升级必须沿用同一组标识；
- 若未来再次更换 `applicationId`，用户将再次面对同样的数据迁移成本。
