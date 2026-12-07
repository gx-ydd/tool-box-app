import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/assets/data/repositories/asset_repository.dart';
import '../../features/assets/domain/services/asset_ai_batch_processor.dart';
import '../../features/assets/domain/services/asset_ai_client.dart';
import '../../features/assets/domain/services/asset_ai_diagnostics.dart';
import '../../features/assets/domain/services/asset_ai_parser.dart';
import '../../features/assets/domain/services/asset_evidence_validator.dart';
import '../../features/assets/domain/services/asset_field_extractor.dart';
import '../../features/assets/domain/services/asset_import_service.dart';
import '../../features/assets/domain/services/asset_local_parser.dart';
import '../../features/assets/domain/services/asset_recognition_service.dart';
import '../../features/assets/domain/services/asset_result_merger.dart';
import '../../features/assets/domain/services/asset_task_link_service.dart';
import '../../features/assets/domain/services/ocr_data_optimizer.dart';
import '../providers/ai_providers.dart';
import 'core_providers.dart';
import 'database_providers.dart';
import 'task_providers.dart';

/// 资产与 OCR 识别链路装配。
///
/// 链路（见 `docs/modules/OCR.md`）：本地 OCR → 布局解析 → 数据压缩 →
/// 本地字段提取 → AI 分批分析 → 证据校验 → 本地合并 → 用户确认 → 入库。
/// 原始图片只在本地处理，不落库、不上传。
final Provider<AssetRepository> assetRepositoryProvider =
    Provider<AssetRepository>(
      (ref) => AssetRepository(
        dao: ref.watch(assetDaoProvider),
        batchDao: ref.watch(assetImportBatchDaoProvider),
      ),
    );

final Provider<AssetFieldExtractor> assetFieldExtractorProvider =
    Provider<AssetFieldExtractor>((ref) => const AssetFieldExtractor());

final Provider<AssetEvidenceValidator> assetEvidenceValidatorProvider =
    Provider<AssetEvidenceValidator>((ref) => const AssetEvidenceValidator());

/// OCR 数据优化器：把完整 OCR 数据清洗为紧凑 TSV，去除坐标与重复字段。
final Provider<OcrDataOptimizer> ocrDataOptimizerProvider =
    Provider<OcrDataOptimizer>((ref) => const OcrDataOptimizer());

/// 本地规则解析器：高置信度字段直接生成草稿，不确定的行送 AI。
final Provider<AssetLocalParser> assetLocalParserProvider =
    Provider<AssetLocalParser>((ref) => AssetLocalParser());

/// 资产识别诊断收集器：Debug 环境记录各阶段字符数/Token/批次/错误。
final Provider<AssetAiDiagnostics> assetAiDiagnosticsProvider =
    Provider<AssetAiDiagnostics>((ref) => AssetAiDiagnostics());

/// 资产识别专用 AI 客户端：与聊天历史/任务工具完全解耦，
/// 仅复用 API Key / BaseURL / Model / Dio / 超时与异常处理。
final Provider<AssetAiClient> assetAiClientProvider = Provider<AssetAiClient>(
  (ref) => OpenAiAssetClient(
    configRepository: ref.watch(aiConfigRepositoryProvider),
    client: ref.watch(openAiClientProvider),
    budgetService: ref.watch(aiTokenBudgetServiceProvider),
  ),
);

/// 本地结果合并器：所有批次结果在本地合并，禁止再次发 AI 汇总。
final Provider<AssetResultMerger> assetResultMergerProvider =
    Provider<AssetResultMerger>((ref) => const AssetResultMerger());

/// 动态分批处理器：按预算分批，支持上下文超限自动拆分、限流退避、取消。
final Provider<AssetAiBatchProcessor> assetAiBatchProcessorProvider =
    Provider<AssetAiBatchProcessor>(
      (ref) => AssetAiBatchProcessor(
        client: ref.watch(assetAiClientProvider),
        budgetService: ref.watch(aiTokenBudgetServiceProvider),
        diagnostics: ref.watch(assetAiDiagnosticsProvider),
      ),
    );

/// 资产 AI 解析协调器：串联优化 → 本地解析 → 分批 → 合并。
final Provider<AssetAiParser> assetAiParserProvider = Provider<AssetAiParser>(
  (ref) => AssetAiParser(
    aiClient: ref.watch(assetAiClientProvider),
    evidenceValidator: ref.watch(assetEvidenceValidatorProvider),
    fieldExtractor: ref.watch(assetFieldExtractorProvider),
    optimizer: ref.watch(ocrDataOptimizerProvider),
    localParser: ref.watch(assetLocalParserProvider),
    budgetService: ref.watch(aiTokenBudgetServiceProvider),
    batchProcessor: ref.watch(assetAiBatchProcessorProvider),
    merger: ref.watch(assetResultMergerProvider),
    diagnostics: ref.watch(assetAiDiagnosticsProvider),
  ),
);

final Provider<AssetRecognitionService> assetRecognitionServiceProvider =
    Provider<AssetRecognitionService>(
      (ref) => AssetRecognitionService(
        ocrService: ref.watch(ocrServiceProvider),
        aiParser: ref.watch(assetAiParserProvider),
        fieldExtractor: ref.watch(assetFieldExtractorProvider),
      ),
    );

final Provider<AssetImportService> assetImportServiceProvider =
    Provider<AssetImportService>(
      (ref) => AssetImportService(
        database: ref.watch(appDatabaseProvider),
        repository: ref.watch(assetRepositoryProvider),
      ),
    );

final Provider<AssetTaskLinkService> assetTaskLinkServiceProvider =
    Provider<AssetTaskLinkService>(
      (ref) => AssetTaskLinkService(
        taskService: ref.watch(taskServiceProvider),
        taskRepository: ref.watch(taskRepositoryProvider),
        assetRepository: ref.watch(assetRepositoryProvider),
        categoryService: ref.watch(taskCategoryServiceProvider),
        reminderStrategy: ref.watch(reminderStrategyServiceProvider),
        changeNotifier: ref.watch(taskChangeNotifierProvider),
      ),
    );
