# 本地 OCR 与资产识别（V3）

V3.0 新增「IT 资产」能力：拍一张控制台截图，在**手机本地**完成文字识别，
再由用户确认后把必要文本交给已配置的 AI 服务做结构化，最后人工确认入库。

设计目标：**不引入云端 OCR 服务、不上传原始图片、不用 OCR API Key**。

---

## 1. 处理链路

```text
拍照 / 相册
   ↓ ImageSourceService（image_picker / image_cropper）
图片文件（复制到应用临时目录）
   ↓ ImagePreprocessService（image，独立 Isolate）
方向校正 + 长边限制 3200px
   ↓ OcrService → MlKitOcrEngine（google_mlkit_text_recognition，中文模型）
OcrResult：rawText + 每个文字块的 BoundingBox + 耗时
   ↓ OcrLayoutParser
按 Y 轴聚合视觉行、按 X 轴排序，生成 `[ROW_n] 文本` 与带坐标的行数据
   ↓ 用户在预览页查看 / 修改 / 脱敏，显式点击「发送并分析」
AssetAiParser（复用现有 OpenAI 兼容配置，temperature 0.1，非流式）
   ↓ JSON 解析 + 本地证据校验（AssetEvidenceValidator）
AssetDraft 列表（带 warnings）
   ↓ AssetReviewPage 人工确认 + 可选字段修正
AssetImportService（事务写入 + 去重判定）
   ↓
assets / asset_import_batches / asset_task_links
   ↓ AssetTaskLinkService（可选）
按真实到期时间生成单次续费提醒任务
```

模块边界：

| 层 | 文件 | 职责 |
| --- | --- | --- |
| 基础设施 | `core/models/ocr_result.dart` | 与引擎无关的识别结果模型 |
| 基础设施 | `core/services/image_source_service.dart` | 拍照、相册、裁剪、临时文件 |
| 基础设施 | `core/services/image_preprocess_service.dart` | 方向校正、缩放、编码 |
| 基础设施 | `core/services/ocr_service.dart` | 引擎抽象 + ML Kit 实现 + 统一异常 |
| 基础设施 | `core/utils/ocr_layout_parser.dart` | 纯坐标算法，无平台依赖，可单元测试 |
| 业务 | `features/assets/domain/services/asset_field_extractor.dart` | IP / 实例 ID / 日期等本地规则线索 |
| 业务 | `features/assets/domain/services/asset_ai_parser.dart` | 提示词、JSON 容错解析、数量上限 |
| 业务 | `features/assets/domain/services/asset_evidence_validator.dart` | 返回值回到原文核对 |
| 业务 | `features/assets/domain/services/asset_recognition_service.dart` | 串起「本地识别」与「AI 分析」 |
| 业务 | `features/assets/domain/services/asset_import_service.dart` | 去重、事务写入、批次记录 |
| 业务 | `features/assets/domain/services/asset_task_link_service.dart` | 资产 → 续费提醒任务 |

`core` 不依赖资产模块；OCR 服务可被后续「拍照建任务」「识别续费账单」等场景复用。

---

## 2. 依赖与原生配置

| 依赖 | 版本 | 用途 |
| --- | --- | --- |
| `image_picker` | ^1.2.3 | 拍照、相册 |
| `image_cropper` | ^12.2.1 | 裁剪识别区域（依赖 uCrop / TOCropViewController） |
| `google_mlkit_text_recognition` | ^0.17.1 | 本地中英文识别 |
| `image` | ^4.9.1 | 解码、方向校正、缩放 |

> **版本选择说明**：`google_mlkit_text_recognition` 更高版本（1.x）要求 Flutter ≥ 3.44，
> 本项目 SDK 为 3.44.4 可满足；选择 0.17.1 是为了与其 `google_mlkit_commons 0.13.0`
> 以及当前 Android/iOS 工程配置保持稳定组合，避免一次性升级多个原生依赖。
> `image_cropper` 13/14 要求 Flutter ≥ 3.47，当前 SDK 不满足，因此锁定 12.2.1。

### Android（已配置）

`android/app/build.gradle.kts`：

```kotlin
dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // 插件仅以 compileOnly 声明中文模型，必须由宿主应用显式引入
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
}
```

`android/app/src/main/AndroidManifest.xml`：

```xml
<!-- image_cropper 的裁剪界面 -->
<activity
    android:name="com.yalantis.ucrop.UCropActivity"
    android:screenOrientation="portrait"
    android:theme="@style/Theme.AppCompat.Light.NoActionBar"/>
```

- 未声明 `CAMERA` 权限：`image_picker` 通过系统相机 Intent 拍照，不需要运行时相机权限；
  一旦在 manifest 中声明，反而必须自行申请。
- `minSdk` 24 已满足 ML Kit（21+）与通知插件要求。
- 中文模型随 APK 打包（约增加数 MB），首次识别无需联网下载。

### iOS（需在完整环境中补一步）

`ios/Runner/Info.plist` 已加入用途说明：

```xml
<key>NSCameraUsageDescription</key>
<string>用于拍摄服务器、证书等 IT 资产信息，并在本机离线完成文字识别</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>用于选择资产控制台截图，并在本机离线完成文字识别</string>
<key>NSPhotoLibraryAddUsageDescription</key>
<string>用于保存裁剪后的资产截图</string>
```

当前仓库的 `ios/` 目录没有 `Podfile`（从未执行过 `pod install`）。
首次在 macOS 上构建 iOS 前，需要生成 `Podfile` 并在 `Runner` target 中加入中文识别模型：

```ruby
target 'Runner' do
  use_frameworks!
  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))
  pod 'GoogleMLKit/TextRecognitionChinese', '~> 9.0.0'
end
```

然后执行：

```bash
cd ios && pod install && cd ..
```

> 这条配置**未在本机验证**：当前环境缺少完整 Xcode/CocoaPods。若跳过该 Pod，
> iOS 上中文识别会退化或不可用，属于已知平台限制。

---

## 3. 为什么必须做表格布局还原

直接把 `RecognizedText.text` 发给模型，表格中的「实例名称 / 实例 ID / 公网 IP / 到期时间」
可能被模型错误配对，导致把 A 服务器的到期日写到 B 服务器上。

`OcrLayoutParser` 的做法：

1. 按 `centerY` 排序所有文字块；
2. 用文字高度的中位数 × 0.6 作为行容差（不写死像素，适配不同截图分辨率）；
3. 逐个文字块寻找最近的已有行，超出容差则新建行；
4. 行内按 `centerX` 排序拼接；中文相邻块间隙过小时不插入空格；
5. 输出 `[ROW_n] 文本`（供用户阅读）与带 `tokens` 坐标的行数据（供 AI 判断列关系）。

AI 输入示例：

```json
{
  "current_datetime": "2026-12-02T11:00:00.000",
  "timezone": "Asia/Shanghai",
  "asset_types": ["cloud_server", "ssl_certificate", "..."],
  "raw_text": "...",
  "rows": [
    {"row_id": "ROW_1", "text": "实例名称 实例ID 公网IP 到期时间", "tokens": [...]},
    {"row_id": "ROW_2", "text": "prod-web-01 i-bp1abc001 203.0.113.12 2027-03-01", "tokens": [...]}
  ],
  "rule_hints": {
    "ipv4": ["203.0.113.12"],
    "external_ids": ["i-bp1abc001"],
    "expiring_dates": ["2027-03-01"],
    "provider": "aliyun"
  }
}
```

`rule_hints` 来自 `AssetFieldExtractor` 的正则提取，仅作辅助与校验，不替代模型判断资产类型。

---

## 4. 防止模型「编数据」

三层约束：

1. **提示词**：只允许使用输入中真实存在的数据；缺失字段返回 `null`；只输出 JSON。
2. **本地结构校验**：类型不认识 → 回退 `other` 并加警告；日期解析失败 → 置空并加警告，
   绝不用当天日期补全；单次最多 100 条（`AppConstants.maxAssetsPerImport`）。
3. **原文核对**：`AssetEvidenceValidator` 把实例 ID、公网/内网 IP、到期时间
   逐个回到 OCR 原文（去空格、忽略大小写）比对，对不上就写入 `warnings`，
   并在预览页以红色标记提示人工复核。

用户改过的字段不会被「覆盖判断」抹掉：更新已有资产时，草稿中为空的可选字段不覆盖旧值。

---

## 4.1 输出格式可靠性（V3.1.1）

模型不按 JSON 返回是这类方案最常见的失败点，当前按以下顺序兜底：

1. **请求层约束**：`response_format = {"type": "json_object"}`；若服务返回 400/422
   表示不支持该参数，自动去掉后重试一次（鉴权、限流、404、5xx 不做降级重试）。
2. **提示词约束**：要求首个非空字符为 `{`、末尾为 `}`，附一个完整示例，
   并禁止 Markdown 代码块、表格与解释文字。
3. **预算保护**：最小输出 token 提升到 2048；`finish_reason = length` 时直接提示
   「减少单次识别数量或调大最大输出 Token」，不解析半截 JSON。
4. **宽松解析**：剥离代码块、截取首尾括号、去掉行尾多余逗号；`content` 支持片段数组。
5. **一次自动修复**：首次解析失败时，把模型原文回传，要求「只输出 JSON」重写一次。
6. **推理模型兼容**：正文为空但 `reasoning_content` 内含完整 `assets` JSON 时直接采用并提示核对；
   否则自动重试一次，明确要求「直接输出最终 JSON，不要输出思考过程」。
7. **可诊断失败**：仍失败时抛出 `AssetAiFormatException`，识别页提供
   「查看 AI 原始返回」（可复制），便于判断是模型不听话还是服务不兼容。

输入侧也做了瘦身：行数据只保留「行文本 + 文字块横坐标」，单次最多 400 行，
减少上下文超限与输出截断的概率。

## 5. 隐私边界

- 图片**不离开设备**，也不写入 SQLite；临时文件在识别完成或离开页面时清理。
- 只有用户在预览页点击「发送并分析」后，才发送 `raw_text` + 行结构 + 规则线索。
- 若用户编辑了待发送文本（例如删除账号、内网 IP），**不再发送文字坐标**，
  避免被删除的内容还能通过坐标还原。
- 发送内容不包含 API Key、数据库、历史任务；日志不记录 OCR 原文与密钥。
- `assets` 表保存识别出的资产字段，不保存原始图片与完整 OCR 文本。

---

## 6. 去重与导入规则

- 仅当存在**外部实例 ID** 时，才用 `provider|账号|地域|externalId` 作为身份键合并资产。
- 只有名称或 IP 相同不会自动合并，而是标记「疑似重复」并默认跳过；
  用户可在预览页打开「允许创建疑似重复的资产」后强行导入。
- 导入写入在一个 SQLite 事务内完成；写入结果分「新增 / 更新 / 无变化 / 跳过 / 信息不完整」。
- 每次识别生成一条 `asset_import_batches` 记录（来源、文字块数、行数、资产数、导入数），
  不保存图片和原文。

---

## 7. 资产与任务联动

- 资产类型映射任务分类（如 `cloud_server → server_renewal`、`ssl_certificate → ssl_certificate`）。
- 提醒时间 = 真实到期时间 − 提前天数，使用分类默认时分（默认 09:00），
  通过 `ReminderStrategyService` 计算，复用现有自然日工具。
- **没有真实到期时间就不生成提醒**，不用分类默认策略伪造到期日。
- 计算出的提醒时间已过去时，提示用户手动调整，而不是静默创建。
- 同一资产已有未完成的续费提醒时不重复创建；任务通过 `asset_task_links` 关联，
  删除任务不会级联删除资产。

---

## 8. 真机验证步骤（需在完整环境执行）

Android：

1. `flutter run`，首次进入「IT 资产」→「识别资产」→「拍照识别」，确认相机可用。
2. 拍摄/选择一张阿里云 ECS 列表截图，确认页面出现「正在本机识别文字…」后进入原文预览。
3. 检查「查看还原的表格行」中每行字段顺序是否与截图一致。
4. 点击「发送并分析」（需先配置 AI），确认返回资产数量与字段；故意删除原文中的实例 ID 再分析，
   确认出现「未在识别文本中找到」警告。
5. 修改某条资产的到期时间后导入，确认列表与详情展示正确。
6. 不配置 AI 时点击「发送并分析」，确认被拦截并提示去配置。
7. 飞行模式下重复步骤 2，确认本地 OCR 仍可用（AI 分析不可用属预期）。
8. 打开通知权限后，从资产详情「生成续费提醒」，确认待处理页出现任务并收到通知。

iOS 额外检查：

1. 首次拍照/选图出现系统权限弹窗，文案为上文的用途说明。
2. 中文截图识别结果正常（若异常，先确认已安装 `GoogleMLKit/TextRecognitionChinese`）。

---

## 9. 已知限制

- **识别质量取决于截图**：反光、缩放、深色主题下的低对比度小字都会降低准确率；
  裁剪、重新拍摄通常比反复重试更有效。
- **表格还原是启发式算法**：合并单元格、同名多行、实例名称与 ID 上下分行等复杂布局，
  可能被拆成多行，需要用户在预览页合并/修正（当前未提供自动合并）。
- **模型可能仍给出错误对应关系**：本地校验只能发现「原文中不存在的值」，
  无法发现「把 A 的值写到 B 上」，因此预览页必须人工确认。
- **仍可能拿不到合法 JSON**：个别模型/服务即使加 `response_format` 也会输出散文或表格，
  自动修复一次后仍失败会在识别页展示原始返回；此时建议换模型或调大最大输出 Token。
- **iOS 中文模型需手动补 Pod**：见第 2 节，未在本机验证。
- **Android 需允许 JitPack 依赖**：`image_cropper` 通过 JitPack 拉取 uCrop；离线构建需预先缓存。
- **单次最多 100 条资产**、发送文本最多 12000 字符（超出截断并提示）。
