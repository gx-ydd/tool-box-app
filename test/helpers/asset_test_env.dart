import 'package:dio/dio.dart';
import 'package:zodiac/features/assets/data/dao/asset_dao.dart';
import 'package:zodiac/features/assets/data/dao/asset_import_batch_dao.dart';
import 'package:zodiac/features/assets/data/repositories/asset_repository.dart';
import 'package:zodiac/features/assets/domain/services/asset_ai_client.dart';
import 'package:zodiac/features/assets/domain/services/asset_ai_parser.dart';
import 'package:zodiac/features/assets/domain/services/asset_context_error.dart';
import 'package:zodiac/features/assets/domain/services/asset_import_service.dart';
import 'package:zodiac/features/assets/domain/services/asset_task_link_service.dart';
import 'package:zodiac/features/ai_assistant/domain/ai_text_client.dart';

import 'test_env.dart';

/// 资产模块测试环境：在任务测试环境之上叠加资产相关服务。
class AssetTestEnv {
  AssetTestEnv({
    required this.base,
    required this.assetDao,
    required this.batchDao,
    required this.repository,
    required this.importService,
    required this.taskLinkService,
    required this.aiParser,
  });

  final TestEnv base;
  final AssetDao assetDao;
  final AssetImportBatchDao batchDao;
  final AssetRepository repository;
  final AssetImportService importService;
  final AssetTaskLinkService taskLinkService;
  final AssetAiParser aiParser;

  Future<void> dispose() => base.dispose();
}

/// 可控的假 AI 客户端（旧 AiTextClient 接口，保留用于向后兼容的聊天测试）。
class FakeAiTextClient implements AiTextClient {
  FakeAiTextClient(String response) : responses = <String>[response];

  FakeAiTextClient.sequence(this.responses);

  /// 按调用次数依次返回；次数超出后重复最后一条。
  List<String> responses;

  String? lastSystemPrompt;
  String? lastUserPrompt;
  bool? lastJsonMode;
  int callCount = 0;
  String? finishReason;

  /// 模拟推理模型：正文为空、内容放在 reasoning_content。
  String reasoningContent = '';

  /// 按调用次数指定 reasoning_content（优先于 [reasoningContent]）。
  List<String> reasoningResponses = const <String>[];
  Object? error;

  @override
  Future<AiTextResult> complete({
    required String systemPrompt,
    required String userPrompt,
    bool jsonMode = false,
  }) async {
    callCount++;
    lastSystemPrompt = systemPrompt;
    lastUserPrompt = userPrompt;
    lastJsonMode = jsonMode;
    final thrown = error;
    if (thrown != null) throw thrown;
    final index = (callCount - 1).clamp(0, responses.length - 1);
    final reasoning = callCount <= reasoningResponses.length
        ? reasoningResponses[callCount - 1]
        : reasoningContent;
    return AiTextResult(
      content: responses[index],
      reasoningContent: reasoning,
      finishReason: finishReason,
    );
  }
}

/// 可控的假资产 AI 客户端（V2 架构，实现 [AssetAiClient]）。
///
/// 记录每次请求的 systemPrompt/userPayload，按顺序返回预设内容；
/// 可注入错误分类用于测试上下文超限自动恢复、限流退避等。
class FakeAssetAiClient implements AssetAiClient {
  FakeAssetAiClient(String response) : responses = <String>[response];

  FakeAssetAiClient.sequence(this.responses);

  /// 按调用次数依次返回；次数超出后重复最后一条。
  List<String> responses;

  String? lastSystemPrompt;
  String? lastUserPayload;
  bool? lastJsonMode;
  int callCount = 0;
  String? finishReason;

  /// 模拟推理模型：正文为空、内容放在 reasoning_content。
  String reasoningContent = '';

  /// 按调用次数指定 reasoning_content（优先于 [reasoningContent]）。
  List<String> reasoningResponses = const <String>[];

  /// 注入错误分类；非 null 时下次调用直接返回该错误（不消耗 response）。
  AssetAiError? error;

  /// 按调用次数注入错误（优先于 [error]），调用后消耗。
  List<AssetAiError?> errorSequence = const <AssetAiError?>[];

  @override
  Future<AssetAiCompletion> complete({
    required String systemPrompt,
    required String userPayload,
    required int maxOutputTokens,
    bool jsonMode = true,
    CancelToken? cancelToken,
  }) async {
    callCount++;
    lastSystemPrompt = systemPrompt;
    lastUserPayload = userPayload;
    lastJsonMode = jsonMode;

    // 错误注入：优先用 errorSequence，其次 error。
    AssetAiError? thrown;
    if (callCount <= errorSequence.length &&
        errorSequence[callCount - 1] != null) {
      thrown = errorSequence[callCount - 1];
    } else {
      thrown = error;
    }
    if (thrown != null) {
      return AssetAiCompletion(
        content: '',
        reasoningContent: '',
        finishReason: null,
        error: thrown,
        estimatedInputTokens: 0,
      );
    }

    final index = (callCount - 1).clamp(0, responses.length - 1);
    final reasoning = callCount <= reasoningResponses.length
        ? reasoningResponses[callCount - 1]
        : reasoningContent;
    return AssetAiCompletion(
      content: responses[index],
      reasoningContent: reasoning,
      finishReason: finishReason,
      error: null,
      estimatedInputTokens: 0,
    );
  }
}

/// 构造资产测试环境。
Future<AssetTestEnv> createAssetTestEnv({
  AssetAiClient? aiClient,
  FakeAiTextClient? legacyAiClient,
  DateTime Function()? clock,
}) async {
  final base = await createTestEnv();
  final assetDao = AssetDao(base.database.db);
  final batchDao = AssetImportBatchDao(base.database.db);
  final repository = AssetRepository(dao: assetDao, batchDao: batchDao);
  final importService = AssetImportService(
    database: base.database,
    repository: repository,
    clock: clock,
  );
  final taskLinkService = AssetTaskLinkService(
    taskService: base.service,
    taskRepository: base.repository,
    assetRepository: repository,
    categoryService: base.categoryService,
    reminderStrategy: base.reminderStrategy,
    changeNotifier: base.changeNotifier,
    clock: clock,
  );
  final aiParser = AssetAiParser(
    aiClient: aiClient ?? FakeAssetAiClient('{"assets": []}'),
  );

  return AssetTestEnv(
    base: base,
    assetDao: assetDao,
    batchDao: batchDao,
    repository: repository,
    importService: importService,
    taskLinkService: taskLinkService,
    aiParser: aiParser,
  );
}
