# 模块：IT 资产（ASSETS）

## 职责

正式资产台账：增删改查、导入批次、资产 ↔ 任务关联、续费提醒任务。
识别与解析在 `docs/modules/OCR.md` 描述的链路中完成，本模块只接收**已确认**的数据。

## 边界

- `assets`：正式资产（唯一事实来源）；
- `asset_import_batches`：每次导入的统计与警告；
- `asset_task_links`：资产与任务的关联（如续费提醒）；
- `asset_renewal_records`：续费提醒生成记录（防重复）。

识别结果在用户确认前是**草稿**（内存中的 `AssetDraft`），不写库。

## 对外入口

| 类 | 职责 |
| --- | --- |
| `AssetRepository` | 资产与批次的数据访问（含去重查询） |
| `AssetImportService` | 用户确认后批量写入（单事务） |
| `AssetTaskLinkService` | 资产 ↔ 任务关联、生成续费提醒 |
| `AssetRecognitionService` | 图片 → 草稿（OCR + 本地解析 + AI 解析） |

## 主要页面

- `AssetListPage`（`/assets`）、`AssetDetailPage`（`/assets/:id`）
- `AssetScanPage`（`/assets/import?source=gallery|camera`）
- `AssetReviewPage`（`/assets/review`）草稿复核与导入

## 关键规则

1. 去重**只**认 `identity_key = provider|account_key|region|external_id`；
   名称或 IP 相同只提示，不自动合并。
2. 空值不得覆盖已有有效数据（合并策略在 `AssetResultMerger`）。
3. 无真实到期时间**不**生成续费提醒；已有未完成提醒不重复创建
   （`asset_renewal_records` + 未完成实例检查）。
4. 续费提醒任务必须经 `TaskService.createTask` 创建。
5. `expires_at` 使用 UTC 毫秒；展示时转本地。
6. 导入批次记录 must 保持与资产写入同事务，避免「有资产没批次」。

## 主要依赖

- `TaskService`（生成提醒任务）
- `AssetTaskLinkService`（关联与防重复）
- `SSL 检测`（`SslAssetService` 也会写入资产，走同一 Repository 与 identity_key 规则）

## 测试

`test/asset_import_test.dart`、`test/asset_migration_test.dart`、
`test/asset_result_merger_test.dart`、`test/asset_field_extractor_test.dart`、
`test/asset_local_parser_test.dart`
