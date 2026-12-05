# 工具匣 V3.3.1 应用体积及存储空间专项优化报告

> 生成日期：2026-12-05　工程：`/Users/gxz/workspace/learn/zodiac`　Flutter 3.44.4 / Dart 3.12.2
>
> 本报告所有体积数字均来自本机实际构建产物与产物内条目的逐项统计，**未编造任何数值或优化比例**。
> 无法在本机获取的数据一律标注「未实测 / 未验证」，不以估算值冒充实测值。

---

## 0. 结论摘要

| 项目 | 结论 |
|---|---|
| 「约 300MB」是否成立 | **不成立**。不存在 300MB 的单个安装包；最大单产物是 Debug 通用 APK 189.60 MiB（解压后 251.98 MiB）。300MB 更可能是「Debug 包解压后占用 + 构建中间目录 + 手机安装后展开」的混合口径。 |
| 真实根因 | ① 之前 **Release 构建是失败的**（R8 缺 ML Kit keep 规则），只能出 Debug 包；② 通用包同时打进 3 套 CPU 架构原生库；③ Debug 包额外含 JIT kernel、Vulkan 验证层、18 个未收缩 DEX。 |
| 核心修复 | 补齐 `proguard-rules.pro` + `build.gradle.kts` 使 Release/R8 构建成功；提供 `--split-per-abi` 单架构包与 AAB；补齐存储治理代码。 |
| 目标达成 | **ARM64 Release 41.81 MiB，已优于「60MB 以内」目标**；「35MB 左右」的进一步优化目标**未达成**，原因见 §12（不可在不删 OCR/MFA 功能的前提下达到）。 |
| 依赖 | **未删除、未升级、未调整任何第三方依赖**（经核查无未使用依赖、无重复模型、无重复 OCR 实现，符合任务「不盲目删除第三方依赖」原则）。 |
| 代码验证 | `dart format` 265 文件 0 改动；`dart analyze` 0 问题；`flutter test` **422 用例全部通过**（含 13 例存储专项 + 1 例图片链路闭环）。 |

---

## 1. 「当前 300MB 体积」的实际统计口径（任务三、十七.1）

单位统一说明：下文 **MiB = 2²⁰ 字节**；Flutter 构建工具输出的是 **MB = 10⁶ 字节**，两者并列给出以免混淆。APK 条目同时区分「压缩后（APK 内）」与「解压后（安装展开）」。

| # | 口径 | 实测值 | 数据来源与说明 |
|---|---|---|---|
| 1 | Debug 通用 APK | **189.60 MiB**（198.8 MB），解压合计 **251.98 MiB** | `build/app/outputs/flutter-apk/app-debug.apk`，逐条目统计。**沿用仓库已有 16:55 产物**，见 §13 限制说明。 |
| 2 | Release 通用 APK | **110.77 MiB**（工具报 116.1MB），解压合计 **113.53 MiB** | `app-release.apk`，本次 19:09 重新构建成功。 |
| 3 | ARM64 Release APK | **41.81 MiB**（工具报 43.8MB），解压 **44.69 MiB** | `app-arm64-v8a-release.apk`。 |
| 4 | ARM32 Release APK | **34.30 MiB**（工具报 36.0MB），解压 **37.13 MiB** | `app-armeabi-v7a-release.apk`。 |
| 5 | x86_64 Release APK | **44.78 MiB**（工具报 47.0MB），解压 **47.66 MiB** | `app-x86_64-release.apk`。 |
| 6 | AAB | **83.82 MiB**（工具报 87.9MB） | `build/app/outputs/bundle/release/app-release.aab`，内含 3 套 ABI，商店按设备下发单架构。 |
| 7 | 手机安装后的应用本体大小 | **未实测** | 本机无 Android 模拟器 / 真机；Android/iOS 均未向应用自身提供可靠的「安装后占用」API，设置页按任务要求显示「未知」，不伪造。 |
| 8 | SQLite 数据库大小 | **未实测（无真实用户数据）** | 设置页已具备统计能力（主库 + `-wal` + `-shm`），需真机累积数据后才有意义。 |
| 9 | 应用用户数据大小 | **未实测** | 同上；设置页「可统计合计」为运行时真实值，非伪造常量。 |
| 10 | 应用缓存大小 | **未实测** | 设置页按 `OCR 临时缓存 / 图片缓存` 分列，运行时统计。 |
| 11 | OCR 临时图片大小 | **未实测** | 已实现生命周期管理，见 §10；容量由缓存目录实际文件决定。 |
| 12 | 知识库附件大小 | **未实测** | `zodiac_storage/knowledge_files`，设置页实时统计。 |
| 13 | 备份文件大小 | **未实测** | `zodiac_storage/backups` 与 `mfa_backups`，设置页实时统计。 |
| 14 | 本地模型文件大小 | **不单独占用用户目录** | ML Kit 模型打包在 APK `assets/` 内：OCR 模型 30 文件 2.40 MiB 解压 / 1.84 MiB 压缩；二维码模型 3 文件 0.84 MiB。属应用本体，不计入用户数据。 |

**口径澄清（任务三明确要求不得混淆）**：
- `build/` 目录实测 **3.4 GiB**（其中 `build/app/intermediates` **2.1 GiB**）是 Gradle/Flutter 构建中间产物，与安装包、安装后占用、运行内存、用户数据均无关，不应计入「应用体积」。
- Debug APK 189.60 MiB 与解压后 251.98 MiB 的差异来自 `kernel_blob.bin`（39.36 MiB 压缩 / 119.41 MiB 解压）等可压缩条目；`.so` 原生库在 APK 内基本不压缩（压缩前后几乎相等），安装后按原大小落盘。
- 若把「Debug 包解压 252 MiB」再加上系统安装展开与用户数据，即接近用户感知的「约 300MB」。**这是 Debug 包 + 安装后展开的口径，不是任何 Release 发布包的体积。**

---

## 2. 体积过大的真实根因（任务十七.2）

1. **Release 构建此前不可用（首要根因）**
   `google_mlkit_text_recognition` 在初始化时按脚本类型引用 latin/chinese/japanese/korean/devanagari 全部选项类，而工程只打包中文与拉丁模型，未引入日/韩/天城文 AAR。Flutter Gradle 插件对 release 默认开启 R8，`Missing class ...` 直接中断构建。结果是**此前没有可发布的 Release 包，只能分发 Debug 包**（189.60 MiB，含大量调试期内容）。
2. **通用包重复打包 3 套 CPU 架构**
   通用 Release APK 的 `lib/` 达 **105.55 MiB**，其中 `libapp.so` 各架构一份（合计 32.28 MiB）、`libflutter.so` 各一份（31.37 MiB）、`libmlkit_google_ocr_pipeline.so` 各一份（28.11 MiB）、`libbarhopper_v3.so` 各一份（13.45 MiB）。这是通用包 110.77 MiB 的主体。
3. **Debug 包独有的调试负载**
   `kernel_blob.bin` 39.36 MiB（解压 119.41 MiB）、`libVkLayer_khronos_validation.so` 14.53 MiB、18 个 DEX（8.59 MiB 压缩 / 22.15 MiB 解压）、`libsqlite3.so` 1.65 MiB。这些在 Release 中全部消失或由 R8 收缩。
4. **原生 SDK 固有体积（不可随意删除）**
   ML Kit bundled 离线 OCR 与二维码识别自带大体积 native pipeline；任务明确要求保留离线 OCR、不降低识别质量，故这部分是刚性成本。
5. **用户数据侧无生命周期管理（非 APK 体积，属「存储空间」另一半）**
   拍照/裁剪中间图、空白/过期草稿、解除引用后遗留的孤立附件此前缺少统一清理，会随使用次数持续增长。

---

## 3. 优化前体积分布（任务十七.3）

### 3.1 Debug 通用 APK（189.60 MiB，此前唯一可用产物）

| 类别 | 压缩 MiB | 解压 MiB | 文件数 |
|---|---:|---:|---:|
| Dart kernel（debug JIT，`kernel_blob.bin`） | 39.36 | 119.41 | 1 |
| Flutter Engine（3 架构 `libflutter.so`） | 35.84 | 35.84 | 3 |
| ML Kit OCR native（3 架构） | 28.11 | 28.11 | 3 |
| Vulkan validation（debug only） | 14.53 | 14.53 | 1 |
| ML Kit Barcode native（3 架构） | 13.45 | 13.45 | 3 |
| Android DEX | 8.59 | 22.15 | 18 |
| Flutter assets | 4.73 | 12.33 | 11 |
| OCR 模型 | 1.87 | 2.40 | 30 |
| SQLite native | 1.65 | 1.65 | 1 |
| Barcode 模型 | 0.84 | 0.84 | 3 |
| 其它（resources/res/meta） | 0.98 | 1.01 | 574 |

按 ABI：arm64-v8a 67.40 MiB、x86_64 16.83 MiB、armeabi-v7a 9.62 MiB（合计 93.85 MiB 原生库）。

### 3.2 通用 Release APK（110.77 MiB，本次修复后新产物）

| 类别 | 压缩 MiB | 解压 MiB | 占比 | 文件数 |
|---|---:|---:|---:|---:|
| Dart AOT `libapp.so` | 32.28 | 32.28 | 29.2% | 3 |
| Flutter Engine `libflutter.so` | 31.37 | 31.37 | 28.4% | 3 |
| ML Kit OCR native | 28.11 | 28.11 | 25.4% | 3 |
| ML Kit Barcode native | 13.45 | 13.45 | 12.2% | 3 |
| OCR 模型 | 1.84 | 2.40 | 1.7% | 30 |
| Android DEX | 1.55 | 3.75 | 1.4% | 2 |
| Barcode 模型 | 0.84 | 0.84 | 0.8% | 3 |
| 其它 | 1.33 | 1.33 | 1.2% | 472 |

按 ABI：arm64-v8a 36.70 MiB、armeabi-v7a 29.18 MiB、x86_64 39.67 MiB。

### 3.3 Debug → Release 的收缩证据（R8 与资源压缩确实生效）

| 指标 | Debug | Release | 变化 |
|---|---:|---:|---|
| DEX 文件数 | 18 | 2 | −16 |
| DEX 解压大小 | 22.15 MiB | 3.75 MiB | −83.1% |
| `resources.arsc` | 0.53 MiB | 0.42 MiB | −20.8% |
| Android res 文件数 | 468 | 347 | −121 |
| `kernel_blob.bin` | 39.36 MiB | 0（AOT 取代） | 移除 |
| Vulkan 验证层 | 14.53 MiB | 0 | 移除 |

R8 输出物：`build/app/outputs/mapping/release/mapping.txt` 26 MB、`usage.txt` **29,568 行**（被移除的类/成员）、`seeds.txt` 1.9 MB。图标 tree-shaking 生效：`MaterialIcons-Regular.otf` 仅 0.03 MiB（子集化）。

---

## 4. 最大的 30 个文件 / 资源 / 依赖（任务四、十七.4）

以下为 **ARM64 Release APK（推荐发布包）** 内按「压缩后大小」排序的前 30 项（含并列截断）：

| # | 压缩 MiB | 解压 MiB | 条目 |
|---:|---:|---:|---|
| 1 | 11.04 | 11.04 | `lib/arm64-v8a/libflutter.so`（Flutter Engine） |
| 2 | 10.55 | 10.55 | `lib/arm64-v8a/libmlkit_google_ocr_pipeline.so`（OCR native） |
| 3 | 10.25 | 10.25 | `lib/arm64-v8a/libapp.so`（Dart AOT） |
| 4 | 4.72 | 4.72 | `lib/arm64-v8a/libbarhopper_v3.so`（二维码 native） |
| 5 | 1.47 | 3.57 | `classes.dex` |
| 6 | 0.57 | 0.85 | `assets/…/Hani_ctc/optical/lstm_model.fb`（中文识别模型） |
| 7 | 0.42 | 0.42 | `resources.arsc` |
| 8 | 0.37 | 0.37 | `assets/mlkit_barcode_models/barcode_ssd_mobilenet_v1_dmp25_quant.tflite` |
| 9 | 0.32 | 0.32 | `assets/…/taser/detector/rpn_text_detector_…tflite` |
| 10 | 0.30 | 0.30 | `assets/…/line_recognition_legacy_mobile/tflite_langid.tflite` |
| 11 | 0.26 | 0.26 | `assets/mlkit_barcode_models/oned_feature_extractor_mobile.tflite` |
| 12 | 0.20 | 0.20 | `assets/mlkit_barcode_models/oned_auto_regressor_mobile.tflite` |
| 13 | 0.17 | 0.30 | `assets/…/Latn_ctc/optical/lstm_model.fb`（拉丁识别模型） |
| 14 | 0.13 | 0.13 | `lib/arm64-v8a/libdartjni.so` |
| 15 | 0.12 | 0.12 | `assets/…/gocr/layout/line_clustering_custom_ops/model.tflite` |
| 16 | 0.11 | 0.15 | `assets/…/taser/segmenter/tflite_script_detector_0.3.lstm_model` |
| 17 | 0.11 | 0.11 | `assets/…/gocr/layout/line_splitting_custom_ops/model.tflite` |
| 18 | 0.11 | 0.11 | `assets/flutter_assets/NOTICES.Z` |
| 19 | 0.08 | 0.18 | `classes2.dex` |
| 20 | 0.03 | 0.04 | `assets/…/Latn_ctc/optical/conv_model.fb` |
| 21 | 0.03 | 0.04 | `assets/…/Hani_ctc/optical/conv_model.fb` |
| 22 | 0.03 | 0.04 | `assets/…/taser/segmenter/tflite_script_detector_0.3.conv_model` |
| 23 | 0.02 | 0.07 | `assets/…/Hani_ctc/optical/assets.extra/LabelMap.pb` |
| 24 | 0.02 | 0.03 | `assets/flutter_assets/fonts/MaterialIcons-Regular.otf` |
| 25 | 0.01 | 0.01 | `lib/arm64-v8a/libdatastore_shared_counter.so` |
| 26 | 0.01 | 0.03 | `kotlin/kotlin.kotlin_builtins` |
| 27 | 0.01 | 0.02 | `assets/flutter_assets/packages/material_ui/shaders/ink_sparkle.frag` |
| 28 | 0.01 | 0.02 | `assets/flutter_assets/shaders/ink_sparkle.frag` |
| 29 | 0.00 | 0.01 | `AndroidManifest.xml` |
| 30 | 0.00 | 0.01 | `META-INF/androidx/annotation/annotation/LICENSE.txt` |

**DevTools App Size 分析**（`flutter build apk --release --analyze-size --target-platform=android-arm64` 成功，产物 `~/.flutter-devtools/apk-code-size-analysis_01.json`）的 treemap 顶层为 `lib` 64.81 MB、`assets` 2.82 MB、`classes.dex` 1.47 MB、`resources.arsc` 0.42 MB；AOT 内部最大节点为 `@unknown/<(RO) String>` 0.815 MB、`package:timezone/…/initializeTimeZones` 0.246 MB。
**Android Studio APK Analyzer / DevTools GUI 未在本机启动**（无图形环境），APK 条目级分析由等价的逐条目统计完成，数据同源可复核。

---

## 5. 修改的文件清单（任务十七.5）

### 5.1 新增

| 文件 | 作用 |
|---|---|
| `android/app/proguard-rules.pro` | ML Kit/Play Core 缺失类定向放行 + OCR 关键类 keep，使 Release R8 构建成功；不开全局 `-dontoptimize`、不 `-keep class **` |
| `lib/core/services/temp_file_service.dart` | 专用临时缓存目录（`zodiac_temp`）、统一前缀 `asset_ocr_`、活跃文件登记、过期/全量清理与容量统计 |
| `lib/core/services/storage_usage_service.dart` | 存储占用统计（数据库/缓存/附件/备份/私有文件）与安全清理、WAL checkpoint |
| `lib/core/utils/size_format.dart` | 容量格式化（1024 进制） |
| `lib/app/services/startup_maintenance_service.dart` | 启动时清理过期临时图、空白/过期草稿、孤立附件 |
| `lib/features/settings/presentation/widgets/storage_usage_section.dart` | 设置页「存储空间」区块：三态、分类展示、清理前预计释放空间、清理后刷新 |
| `test/storage_optimization_test.dart` | 13 例存储专项回归测试 |

### 5.2 修改

| 文件 | 改动 |
|---|---|
| `android/app/build.gradle.kts` | release 增加 `proguardFiles(...)`，保留 debug 签名配置不变 |
| `lib/core/services/image_source_service.dart` | 拍照/裁剪输出统一归档到专用缓存目录并使用统一前缀；裁剪后删除插件原始输出；支持注入目录便于测试 |
| `lib/core/services/file_storage_service.dart` | 暴露 `rootDirectory()` 供统计使用 |
| `lib/features/assets/presentation/providers/asset_scan_controller.dart` | 识别期间 `markActive`、替换/重置时 `unmarkActive` + 及时删除上一个临时文件 |
| `lib/features/knowledge_base/data/dao/knowledge_attachment_dao.dart` | 新增 `listAll()` 用于孤立文件巡检 |
| `lib/features/knowledge_base/domain/services/knowledge_attachment_service.dart` | 新增 `purgeUnreferenced()` 清理无引用的附件记录与实体文件 |
| `lib/features/knowledge_base/data/dao/knowledge_version_dao.dart` | 新增 `deleteEmpty()` / `deleteUpdatedBefore()` |
| `lib/app/providers/app_providers.dart` | 注册 `tempFileServiceProvider` / `storageUsageServiceProvider` |
| `lib/main.dart` | 接入启动维护；启动期与运行期共用同一个 `TempFileService` 实例 |
| `lib/features/settings/presentation/pages/settings_page.dart` | 插入「存储空间」区块（不新增 Tab、不新增业务模块） |

**未改动**：包名/Bundle ID、数据库文件名 `zodiac_ops.db`、安全存储前缀、通知渠道 ID、备份格式版本、任何业务功能与数据表结构。

---

## 6. 依赖专项检查与调整结论（任务七、十七.6）

- `flutter pub deps` 在本机会联网挂起（多次尝试均超时/被终止），故改用离线且等价的 `.dart_tool/package_config.json`（**148 个包**）与 `pubspec.lock`（147 条）解析，结果可复核。
- **28 个直接依赖全部在 `lib/` 中有实际 `package:` 引用**（最少 1 处，最多 85 处），无未使用依赖。
- 任务点名核查结果：

| 依赖 | 状态 | 结论 |
|---|---|---|
| `google_mlkit_text_recognition` 0.17.1 | 直接依赖，1 处引用 | 离线 OCR 核心，保留 |
| `google_mlkit_commons` | 传递依赖 | 上述两者共用，非重复引入 |
| `google_mlkit_barcode_scanning` 0.16.1 | 直接依赖，1 处引用 | `qr_scan_service.dart` 用于 MFA 二维码扫描，业务必需，保留 |
| `mobile_scanner` | **未引入** | 不存在重复扫码实现 |
| `cryptography` | **未引入** | 加密走 `pointycastle` + `crypto`，无重复加密库 |
| `image_picker` / `image_cropper` / `image` | 各 1 处引用 | 图片链路必需，保留 |
| `flutter_secure_storage` / `local_auth` | 各 1 处引用 | MFA 密钥与生物识别，保留 |
| `sqflite` / `flutter_local_notifications` | 25 / 1 处引用 | 核心基础设施，保留 |

- **未删除、未升级、未降级任何依赖**（符合任务「不盲目升级或删除第三方依赖」）。
- Android Gradle Release 侧显式依赖仅 2 项：`desugar_jdk_libs:2.1.5`（`flutter_local_notifications` 要求脱糖）与 `com.google.mlkit:text-recognition-chinese:16.0.1`（宿主必须显式引入中文模型，否则退化为拉丁模型）。

---

## 7. CPU 架构 / Release / ML Kit / 字体资源 专项结论（任务五、六、八、十一）

### 7.1 CPU 架构（任务五）
- 通用 Release APK 的 `lib/` 同时含 `arm64-v8a` / `armeabi-v7a` / `x86_64` 三套，各 6 个 `.so`，无重复同名库，但**跨架构重复打包**是通用包体积主因。
- 已提供 `--split-per-abi` 三份独立 APK，以及 AAB（商店按设备下发单架构）。
- **未无条件删除任何架构**：`build.gradle.kts` 未设置 `abiFilters`；是否只发 ARM64 由发布渠道决定。AAB 与 split-per-abi 均为可选发布形态，原通用包仍可构建。

### 7.2 Release 编译配置（任务六）
- 已确认 Flutter Gradle 插件对 release 默认开启 `isMinifyEnabled` / `isShrinkResources`；本次只补充定向 keep 规则，不改全局压缩行为。
- Dart AOT + tree shaking 生效（Debug 的 `kernel_blob.bin` 39.36 MiB 被 10.25 MiB 的 `libapp.so` 取代）；图标 tree shaking 生效（`MaterialIcons-Regular.otf` 0.03 MiB）。
- R8 收缩证据见 §3.3。`--split-debug-info=build/symbols` 已使用，**符号文件 3 份（5.5M / 5.5M / 4.7M）已保留**供 Release 异常分析。
- 未打包测试资源：`pubspec.yaml` 的 `flutter:` 段仅 `uses-material-design: true`，**无任何 `assets:` / `fonts:` 声明**，APK 内 `assets/flutter_assets` 仅 9 个文件 / 0.20 MiB（NOTICES、图标字体子集、shader、清单），无误打包的图片/模型包/数据库备份/构建产物。
- Debug 依赖未进入 Release（`libsqlite3.so` 1.65 MiB、`libVkLayer_khronos_validation.so` 14.53 MiB 仅存在于 Debug 包）。
- **未验证**：R8 开启后 OCR / MFA / 安全存储 / 通知等原生插件在真机上的运行行为（需真机，见 §13）。keep 规则只针对 ML Kit 与 Play Core 缺失类，不削弱安全边界。

### 7.3 Google ML Kit OCR（任务八）
- 打包模型仅 **中文 `Hani_ctc` + 拉丁 `Latn_ctc`** 两套识别模型，加通用检测/布局/语种判别模型；**未打包日文、韩文、天城文模型**。
- 全部为 **bundled（随 APK 内置）**，无 unbundled（联网下载）模型，无重复模型依赖，无重复 OCR 实现；全新安装飞行模式下模型已在包内。
- 保留 `text-recognition-chinese:16.0.1` 显式依赖，中文识别不退化。
- 二维码模块独立来自 `google_mlkit_barcode_scanning`（MFA 扫码用），非 OCR 重复模块。

### 7.4 字体与静态资源（任务十一）
- 无自定义中文字体、无多套字体、无大型设计文件、无测试图片、无示例文档；唯一字体为已子集化的 MaterialIcons。
- **结论：无可删除的字体/静态资源**，删除资源不会带来任何收益。

---

## 8. 存储治理实现（任务九、十、十二、十三）

### 8.1 图片与 OCR 临时文件（任务九）
完整链路：拍照/相册 → `persistToTemp` 复制到**专用缓存目录** `getTemporaryDirectory()/zodiac_temp/` 并统一 `asset_ocr_` 前缀 → 裁剪输出同样归档、删除插件原始输出 → 本地 OCR → 用户确认文本 → AI 分析 → 资产导入。
- 当前文件通过 `markActive` 登记，清理时跳过；替换上一张图或 `reset()` 时立即 `unmarkActive` + 删除。
- 用户取消：不产生副本；识别失败：保留当前图片供重试，其余已清理。
- 异常退出：启动时 `cleanupExpired()` 清理超过 24h 的残留；近 2 分钟内写入的文件始终跳过。
- 只处理应用自己缓存目录内的图片白名单（.jpg/.jpeg/.png/.webp/.heic/.heif/.bmp），**不触碰相册原图、正式附件、用户保存的备份**。
- 不将图片 Base64 写入 SQLite：全库扫描 `base64Encode` 仅用于加密材料（salt/nonce/ciphertext）、文本工具、**备份文件内的附件编码**（`business_backup_service.dart`），不是数据库列。

### 8.2 SQLite（任务十）
- `asset_import_batches` 只存 `token_count` / `row_count` / `asset_count` / `warnings` 等元信息，**不存 OCR 原文、tokens、坐标或图片**；`OcrDataOptimizer` 明确不把 BoundingBox/坐标/重复 raw_text 发送给 AI 或持久化。
- `chat_messages` 只存 `role` / `content` / `model` / `status` / `created_at`，不存完整重复请求；`ai_task_operations` 带 30 分钟过期。
- 知识历史版本按 `versionRetention`（`pruneOldVersions`）裁剪；新增空白草稿（>1h、无标题正文标签附件）与 30 天未更新草稿的清理。
- 引擎 schema 共 **34 张表 / 70 个索引**（去重后），无异常增长索引。
- `clearCache()` 执行 `PRAGMA wal_checkpoint(TRUNCATE)` 与 `PRAGMA optimize`；**未执行 `VACUUM`**——它会在库上长时间持锁并重写全库，风险高于收益，且 SQLite 会自动复用空闲页；按任务「不得在活跃事务或重要业务写入过程中强制执行数据库压缩」的要求，选择仅在用户主动点击清理时做 WAL 截断。

### 8.3 备份与附件（任务十二）
- 备份统一存 `zodiac_storage/backups`、MFA 加密备份存 `mfa_backups`，用户主动保存的备份**不会**被自动清理；恢复过程不产生常驻临时文件。
- `purgeUnreferenced()` 只在「文档、历史版本、草稿均不再引用」时删除附件记录与实体文件；启动期执行（无并发写入）。

### 8.4 设置页存储空间（任务十三）
- 在现有设置页插入区块，展示：应用本体（**未知**）、SQLite 数据库、OCR 临时缓存、图片缓存、知识库附件、备份文件、MFA 加密备份、其它私有文件、本地 OCR 模型（**随应用内置**，不伪造数值）、可统计合计。
- 清理前弹确认并显示「预计释放 xx」，清理范围仅临时图片 + WAL 截断；不明确列出不会删除 MFA 密钥/AI 配置/业务数据/附件/备份/草稿/离线模型。
- 覆盖 loading / error（统一 `userMessageOf`，不渲染异常原文，带重试）/ data 三态，异步后 `if (!mounted) return`。

### 8.5 未来大型模型管理原则（任务十四）
本次未接入语音识别或任何大模型，未引入下载依赖。架构约束记录如下，供未来实现：模型必须按需下载或本地导入、安装后支持离线使用，并具备版本管理、大小展示、完整性校验、下载状态、本地导入、删除、剩余空间检查七项能力；**禁止默认把语音/大模型打包进 APK**。

---

## 9. 优化后体积分布与产物大小（任务十七.7–11）

| 产物 | 大小 | 说明 |
|---|---:|---|
| Debug 通用 APK | 189.60 MiB（198.8 MB） | 仅用于开发调试，**不得作为发布包** |
| **Release 通用 APK** | **110.77 MiB（116.1 MB）** | 含 3 套架构，兼容面最广 |
| **ARM64 Release APK** | **41.81 MiB（43.8 MB）** | 推荐给 ARM64 主力设备 |
| ARM32 Release APK | 34.30 MiB（36.0 MB） | 老设备 |
| x86_64 Release APK | 44.78 MiB（47.0 MB） | 模拟器 / x86 设备 |
| **AAB** | **83.82 MiB（87.9 MB）** | 应用商店发布，按设备下发单架构 |

ARM64 包内部分布（压缩后）：Flutter Engine 11.04 MiB（26.5%）、ML Kit OCR native 10.55 MiB（25.3%）、Dart AOT 10.25 MiB（24.6%）、Barcode native 4.72 MiB（11.3%）、OCR 模型 1.84 MiB（4.4%）、DEX 1.55 MiB（3.7%）、Barcode 模型 0.84 MiB（2.0%）、其余 1.89 MiB。

---

## 10. 实际减少的 MB 及百分比（任务十七.12）

> **口径说明**：优化前并没有「可发布的 Release 包」（构建失败），因此下列对比是**发布形态切换**带来的下载体积变化，不是同一个文件被压缩的前后对比。不同口径不可混为一谈。

| 对比 | 前 | 后 | 减少 | 比例 |
|---|---:|---:|---:|---:|
| 此前唯一可用包（Debug 通用）→ 推荐发布包（ARM64 Release） | 189.60 MiB | 41.81 MiB | **147.79 MiB** | **−77.9%** |
| 通用 Release → ARM64 单架构（去架构重复） | 110.77 MiB | 41.81 MiB | **68.96 MiB** | **−62.3%** |
| Debug DEX → Release DEX（R8 收缩，解压口径） | 22.15 MiB | 3.75 MiB | 18.40 MiB | −83.1% |
| 通用 Release 安装展开（解压）→ ARM64 安装展开 | 113.53 MiB | 44.69 MiB | 68.84 MiB | −60.6% |

工具输出口径（10⁶ MB）对照：Debug 198.8MB → ARM64 43.8MB；通用 Release 116.1MB → ARM64 43.8MB。

**目标核对**：ARM64 Release 41.81 MiB < 60 MB，第一目标达成；35 MB 目标未达成，原因见 §12。

---

## 11. 测试及验收（任务十六、十七.13–14）

### 11.1 已在本机执行
- `dart format .`：265 文件，0 changed。
- `dart analyze`：**No issues found**（0 error / 0 warning / 0 info）。
- `flutter test`：**422 用例全部通过**（V3.3.0 遗留 409 + V3.3.1 存储专项 13）。
- Release 构建：通用 APK、3 份 split-per-abi APK、AAB、`--analyze-size` 全部 `rc=0`；符号文件保留。
- 平台配置：`plutil -lint ios/Runner/Info.plist` 通过；AndroidManifest XML 解析通过（V3.3.0 阶段）。

### 11.2 OCR 缓存清理测试结果（`test/storage_optimization_test.dart`，13 例全通过）
| 测试 | 断言 |
|---|---|
| 统计只识别图片并区分 OCR 前缀与其它图片 | `notes.txt` 不计入；`asset_ocr_*` 与其它图片分列 |
| 启动清理删除过期图片，保留近期文件与非图片 | 30h 前文件被删；刚写入与非图片保留 |
| 正在使用的文件不会被清理 | `markActive` 期间保留，`unmarkActive` 后可删 |
| 清理缓存跳过最近 2 分钟写入的文件 | 3 分钟前文件释放，刚写入的保留 |
| **选图归档文件可被统计、启动清理回收，且不触碰用户原图** | 统一前缀 → 可统计 → 30h 后回收；相册原图仍在 |
| 删除空白草稿，保留有内容的草稿 | 仅 1h 前的空壳被删 |
| 删除超过 30 天的草稿，保留近期草稿 | 40 天草稿被删 |
| 被正式文档引用的附件不会被清理 | `purgeUnreferenced` 返回 0 |
| 解除引用后遗留的附件记录与实体文件会被清理 | 记录与磁盘文件同时清除 |
| 统计数据库、附件、备份与缓存，并对应用本体返回未知 | `appInstallKnown == false`，不伪造 |
| 清理缓存只删除临时图片，不动数据库与附件 | 正式附件保留 |
| 启动维护汇总清理过期临时文件、空草稿与孤立附件 | 三项计数正确 |
| 容量格式化按 1024 进制 | 0 B / 1 KB / 1.5 KB / 42 MB |

### 11.3 原有功能回归
`flutter test` 全量 422 用例覆盖：数据库 v1→v6 迁移、通知六态与对账、任务编辑/删除语义、MFA 加密备份与篡改拒绝、AI 操作执行器、知识库版本/附件/草稿、工作页与知识库首页布局（含小屏 + 1.4x 字体防溢出）、导航品牌一致性等，**无回归失败**。

### 11.4 未执行的真机验收（任务十六清单）
全新安装、旧版本升级安装、离线 OCR 识别、中英混合识别、MFA 动态验证码、MFA 二维码扫描、MFA 安全存储、AI 助手、本地通知、精确闹钟授权、备份恢复、连续多次 OCR 后存储增长实测、清理缓存后的业务数据完整性——**均需真机/模拟器，本机不具备，未执行、未标为通过**。

---

## 12. 未完成事项及已知限制（任务十五、十七.15）

1. **35 MB 目标未达成，且在不删功能的前提下不可达**：ARM64 包中仅 4 个刚性原生库即 `libflutter.so` 11.04 + `libmlkit_google_ocr_pipeline.so` 10.55 + `libapp.so` 10.25 + `libbarhopper_v3.so` 4.72 = **36.56 MiB**，已超过 35 MB；再叠加 DEX、模型与资源。继续缩减只能：删除离线 OCR 或 MFA 扫码、改成 unbundled 联网下载模型（违反任务第八/九条）、或裁剪 CPU 架构（只能减少通用包，不能减少单架构包）。均被任务原则禁止，故如实停在 41.81 MiB。
2. **Debug 包重新构建在本机卡住**：`flutter build apk --debug` 在 Gradle 配置阶段停滞（daemon 日志无进展、无缓存写入、无编译输出），多次复现；本报告 Debug 数据取自仓库中 16:55 生成的真实产物（同一工程、同一依赖集，V3.3.1 改动仅涉及 Dart 存储治理代码与 release 混淆规则，不改变 Debug 包的架构组成）。该产物未标为「本次重新构建通过」。
3. **无真机/模拟器与图形环境**：安装后应用本体大小、SQLite/用户数据/缓存/附件/备份的实际占用、Android Studio APK Analyzer 与 DevTools GUI 分析、全部真机验收项均未执行。设置页对不可获取的应用本体显示「未知」，不伪造。
4. **iOS 构建未验证**：无 Xcode / CocoaPods 环境。
5. `dart pub deps` 在本机联网挂起，依赖分析改用离线 `package_config.json` / `pubspec.lock`（结论等价、可复核）。
6. **R8 开启后的插件真机行为未验证**：keep 规则仅针对 ML Kit 与 Play Core 缺失类，理论不影响 OCR/MFA/通知，但需真机确认。
7. 未启用 `VACUUM`（理由见 §8.2）；未设置 `abiFilters` 强制裁剪架构（保留发布灵活性）。
8. 应用图标仍为 V3.2.0 资源（V3.3.0 遗留），与本次体积优化无关。

---

## 附录 A：构建命令与复现

```bash
# 国内镜像可解决 Flutter 引擎 AAR 下载慢的问题
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
export FLUTTER_ROOT=$HOME/env/flutter
FL="$FLUTTER_ROOT/bin/cache/dart-sdk/bin/dart $FLUTTER_ROOT/bin/cache/flutter_tools.snapshot"

$FL build apk --debug --no-pub --no-version-check
$FL build apk --release --split-debug-info=build/symbols --no-pub --no-version-check
$FL build apk --release --split-per-abi --split-debug-info=build/symbols --no-pub --no-version-check
$FL build apk --release --analyze-size --target-platform=android-arm64 --no-pub --no-version-check
$FL build appbundle --release --split-debug-info=build/symbols --no-pub --no-version-check
```

体积统计脚本口径：Python `zipfile` 遍历 `ZipInfo.file_size`（解压）与 `compress_size`（压缩），按前缀归类；`--analyze-size` 产物为 `~/.flutter-devtools/apk-code-size-analysis_01.json`。

## 附录 B：关键结论一句话

**「300MB」是 Debug 包 + 安装展开 + 构建中间目录的混合口径；修复 Release 构建并采用分架构/AAB 发布后，用户实际下载的 ARM64 包为 41.81 MiB，已优于 60MB 目标；剩余体积是离线 OCR、二维码识别、Flutter 引擎与 Dart AOT 的刚性成本，无法通过不删功能的方式继续压缩。**
