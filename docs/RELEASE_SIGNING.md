# 正式签名与数据迁移方案（R04）

> 本文记录 V3.4.1 时的**真实**签名配置与后续落地步骤。
> 本次任务只做检查与方案，**未修改任何签名配置、未生成或提交签名私钥**。

## 1. 当前状态（检查结论）

| 项 | 当前值 | 位置 |
| --- | --- | --- |
| Android `namespace` | `io.github.zgx.toolbox` | `android/app/build.gradle.kts` |
| Android `applicationId` | `io.github.zgx.toolbox` | `android/app/build.gradle.kts` |
| iOS Bundle ID | `io.github.zgx.toolbox` | `ios/Runner.xcodeproj/project.pbxproj` |
| Release 签名 | **沿用 debug 签名**（`signingConfig = signingConfigs.getByName("debug")`） | `android/app/build.gradle.kts` 的 `buildTypes.release` |
| 签名配置文件 | 无 `key.properties`、无 `*.jks`、`.gitignore` 未放行密钥文件 | 仓库根目录 |
| CI 发布 | 无（`R07` 的 CI 只做分析/测试，不产出安装包） | `.github/workflows/ci.yml` |

结论：**包名已正确，Release 仍使用 debug 签名**，与审查结论一致。

## 2. 为什么必须处理

1. debug 签名的私钥是公开的（`~/.android/debug.keystore`，口令 `android`），
   任何拿到 APK 的人都能以其身份重签，无法作为正式分发渠道的信任基础。
2. 一旦以正式密钥发布，**签名即为不可变身份**：后续版本必须使用同一把密钥签名，
   否则系统会拒绝覆盖安装（表现为「应用未安装 / 签名不一致」）。
3. 因此「什么时候换签名」需要一次明确的决策，且换签名必然产生**一次数据迁移**。

## 3. 迁移影响

更换签名后（同一 `applicationId`）：

- 已安装的 debug 签名版本**无法升级覆盖**，必须先卸载；
- 卸载会删除应用私有目录，`zodiac_ops.db`、知识库附件、MFA 密钥
  （Keychain/Keystore 条目）全部丢失；
- 因此迁移必须走**导出 → 卸载 → 安装正式签名版 → 导入**：
  1. 普通业务备份（`数据备份与恢复`）——任务、分类、资产、知识库、工具配置、附件；
  2. 验证器加密备份（`虚拟 MFA → 加密备份`）——MFA 账号与密钥（独立加密、独立密码）。

两条链路互相独立，缺一条就会丢对应数据；MFA 密钥**不在**普通业务备份里。

## 4. 落地步骤（需要用户明确确认后执行）

1. 生成正式密钥库（**禁止提交到仓库**）：

   ```bash
   keytool -genkeypair -v -keystore release.jks -alias toolbox \
     -keyalg RSA -keysize 4096 -validity 10000
   ```

2. 在**本机**创建 `android/key.properties`（已在 `.gitignore` 中排除）：

   ```properties
   storePassword=...
   keyPassword=...
   keyAlias=toolbox
   storeFile=/absolute/path/to/release.jks
   ```

3. 修改 `android/app/build.gradle.kts`：读取 `key.properties`，
   新建 `signingConfigs.release`，并把 `buildTypes.release.signingConfig` 指向它。
   缺少 `key.properties` 时**必须**回退到 debug 签名并打印警告，
   保证没有密钥的贡献者仍能本地构建（当前行为不变）。
4. 备份密钥库到离线介质（至少两份，异地保存）；口令与密钥库分开保管。
5. 发布说明中写明「本次为签名变更，需要先做两份备份再卸载重装」。
6. 在 `docs/PACKAGE_MIGRATION.md` 追加签名变更章节（与包名变更章节并列）。

## 5. 禁止事项

- 不得把 `*.jks` / `*.keystore` / `key.properties` 提交到仓库或 CI 产物。
- 不得在 CI 中长期保存签名密钥（如需自动化发布，使用受保护的 secrets 并在文档中说明）。
- 不得为了「让 release 能装」而修改 `applicationId`：包名是数据与迁移路径的锚点。
- 不得在没有用户确认的情况下更换签名（会强制所有用户卸载重装）。

## 6. 本次任务的交付边界

- 已完成：记录现状、明确风险、给出可执行方案。
- 未执行：生成密钥、修改 `build.gradle.kts`、改动 CI 发布流程。
  这三项都需要用户先确认签名主体与保管方式。
