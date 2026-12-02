import 'package:zodiac/features/assets/data/dao/asset_dao.dart';
import 'package:zodiac/features/assets/data/dao/asset_import_batch_dao.dart';
import 'package:zodiac/features/assets/data/repositories/asset_repository.dart';
import 'package:zodiac/features/assets/domain/services/asset_ai_parser.dart';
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

/// 可控的假 AI 客户端：记录提示词并返回预设 JSON。
class FakeAiTextClient implements AiTextClient {
  FakeAiTextClient(this.response);

  String response;
  String? lastSystemPrompt;
  String? lastUserPrompt;
  int callCount = 0;

  Object? error;

  @override
  Future<String> complete({
    required String systemPrompt,
    required String userPrompt,
  }) async {
    callCount++;
    lastSystemPrompt = systemPrompt;
    lastUserPrompt = userPrompt;
    final thrown = error;
    if (thrown != null) throw thrown;
    return response;
  }
}

/// 构造资产测试环境。
Future<AssetTestEnv> createAssetTestEnv({
  FakeAiTextClient? aiClient,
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
    aiClient: aiClient ?? FakeAiTextClient('{"assets": []}'),
    timezoneService: base.timezoneService,
    clock: clock,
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
