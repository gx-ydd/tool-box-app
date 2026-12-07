# 模块：OCR 与资产识别（OCR）

## 链路

```text
图片获取（相册/拍照）
  → 图片预处理（缩放/方向）
  → 本地 OCR（ML Kit 中文模型，离线）
  → 布局与表格解析（OcrLayoutParser）
  → 数据清洗与压缩（OcrDataOptimizer → 紧凑 TSV）
  → 本地字段提取（AssetLocalParser）
  → AI 辅助分析（AssetAiParser + AssetAiBatchProcessor）
  → 证据校验（AssetEvidenceValidator）
  → 本地合并（AssetResultMerger，禁止再发 AI 汇总）
  → 去重与用户确认
  → 正式入库（AssetImportService）
```

每个阶段输入输出明确，不共享可变 Map。

## 关键组件

| 类 | 路径 | 职责 |
| --- | --- | --- |
| `OcrService` | `core/services/ocr_service.dart` | 引擎初始化/释放、识别、图片预处理调用 |
| `OcrLayoutParser` | `core/utils/ocr_layout_parser.dart` | 行/列聚类，输出结构化行 |
| `OcrDataOptimizer` | `features/assets/domain/services/ocr_data_optimizer.dart` | 去坐标、去重复字段，生成紧凑 TSV |
| `AssetLocalParser` | 同目录 `asset_local_parser.dart` | 高置信字段直接成草稿 |
| `AssetAiBatchProcessor` | 同目录 `asset_ai_batch_processor.dart` | 按 Token 预算分批、超限递归拆分、限流退避、取消 |
| `AssetEvidenceValidator` | 同目录 `asset_evidence_validator.dart` | 字段必须能在原文找到 |
| `AssetResultMerger` | 同目录 `asset_result_merger.dart` | 本地合并、来源行号保留 |

## 安全与隐私

1. 原始图片与识别文本**只在本机**处理，不上传、不落库（临时图在缓存目录，任务结束清理）。
2. 发送给模型的是脱敏后的紧凑 TSV，不含图片与坐标。
3. 统一出口 `OpenAiClient`（`AiOutboundGuard` 脱敏）。
4. AI 结果必须经 `AssetEvidenceValidator` 原文核对，未命中的字段丢弃。

## 分批隔离（V3.3.1 红线，不得回退）

- 每次识别操作状态独立，禁止实例级共享 `_extraSubResults` 之类字段；
- 递归拆分结果显式返回，不写入共享容器；
- 取消请求不影响其他导入任务；
- 重试不读取其他任务的结果；
- 单批 ≤100 条、文本 ≤12000 字符；
- 不把所有批次合并结果再发 AI 汇总。

## 数据对象

| 对象 | 用途 |
| --- | --- |
| `OcrResult` / `OcrToken` | 完整识别结果（仅本地解析用，含坐标） |
| `CompactOcrData` | 发送给模型的紧凑数据 |
| `AssetDraft` | 待确认草稿（非正式资产） |
| `AssetImportResult` / `BatchResult` | 导入结果与批次统计 |

禁止再造一套表达相同信息的临时结构。

## 资源管理

- 引擎随 `OcrService` 生命周期，`ref.onDispose` 释放；
- 裁剪/预处理中间图由 `TempFileService` 管理；
- 异常退出残留文件在启动时由 `StartupMaintenanceService` 清理。

## 测试

`test/ocr_layout_parser_test.dart`、`test/ocr_data_optimizer_test.dart`、
`test/ocr_batch_isolation_test.dart`、`test/asset_ai_parser_test.dart`、
`test/asset_ai_batch_processor_test.dart`、`test/ai_token_budget_test.dart`、
`test/asset_context_error_test.dart`
