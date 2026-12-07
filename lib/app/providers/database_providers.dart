import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../features/ai_assistant/data/dao/ai_task_operation_dao.dart';
import '../../features/ai_assistant/data/dao/chat_dao.dart';
import '../../features/assets/data/dao/asset_dao.dart';
import '../../features/assets/data/dao/asset_import_batch_dao.dart';
import '../../features/authenticator/data/dao/asset_mfa_relation_dao.dart';
import '../../features/authenticator/data/dao/mfa_account_dao.dart';
import '../../features/authenticator/data/dao/mfa_category_dao.dart';
import '../../features/backup/domain/services/business_backup_service.dart';
import '../../features/knowledge_base/data/dao/knowledge_attachment_dao.dart';
import '../../features/knowledge_base/data/dao/knowledge_category_dao.dart';
import '../../features/knowledge_base/data/dao/knowledge_category_favorite_dao.dart';
import '../../features/knowledge_base/data/dao/knowledge_document_dao.dart';
import '../../features/knowledge_base/data/dao/knowledge_relation_dao.dart';
import '../../features/knowledge_base/data/dao/knowledge_tag_dao.dart';
import '../../features/knowledge_base/data/dao/knowledge_version_dao.dart';
import '../../features/ssl_checker/data/dao/ssl_record_dao.dart';
import '../../features/tasks/data/dao/task_action_log_dao.dart';
import '../../features/tasks/data/dao/task_category_dao.dart';
import '../../features/tasks/data/dao/task_dao.dart';
import '../../features/tasks/data/dao/task_instance_dao.dart';

/// 全应用唯一数据库实例。
///
/// 必须在 `main` 中完成异步初始化后通过 `ProviderScope.overrides` 注入；
/// 任何 DAO、Service、页面都不得自行 `openDatabase`，避免出现第二个连接与
/// 未关闭的句柄（见 `core/database/AGENTS.md`）。
final Provider<AppDatabase> appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw StateError('appDatabaseProvider 必须在 main 中注入'),
);

// ---------------------------------------------------------------- 任务

final Provider<TaskDao> taskDaoProvider = Provider<TaskDao>(
  (ref) => TaskDao(ref.watch(appDatabaseProvider).db),
);

final Provider<TaskInstanceDao> taskInstanceDaoProvider =
    Provider<TaskInstanceDao>(
      (ref) => TaskInstanceDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<TaskActionLogDao> taskActionLogDaoProvider =
    Provider<TaskActionLogDao>(
      (ref) => TaskActionLogDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<TaskCategoryDao> taskCategoryDaoProvider =
    Provider<TaskCategoryDao>(
      (ref) => TaskCategoryDao(ref.watch(appDatabaseProvider).db),
    );

// ---------------------------------------------------------------- 资产

final Provider<AssetDao> assetDaoProvider = Provider<AssetDao>(
  (ref) => AssetDao(ref.watch(appDatabaseProvider).db),
);

final Provider<AssetImportBatchDao> assetImportBatchDaoProvider =
    Provider<AssetImportBatchDao>(
      (ref) => AssetImportBatchDao(ref.watch(appDatabaseProvider).db),
    );

// ---------------------------------------------------------------- SSL / 网络检测

final Provider<SslRecordDao> sslRecordDaoProvider = Provider<SslRecordDao>(
  (ref) => SslRecordDao(ref.watch(appDatabaseProvider).db),
);

// ---------------------------------------------------------------- 备份

final Provider<BackupRecordDao> backupRecordDaoProvider =
    Provider<BackupRecordDao>(
      (ref) => BackupRecordDao(ref.watch(appDatabaseProvider).db),
    );

// ---------------------------------------------------------------- MFA

final Provider<MfaCategoryDao> mfaCategoryDaoProvider =
    Provider<MfaCategoryDao>(
      (ref) => MfaCategoryDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<MfaAccountDao> mfaAccountDaoProvider = Provider<MfaAccountDao>(
  (ref) => MfaAccountDao(ref.watch(appDatabaseProvider).db),
);

final Provider<AssetMfaRelationDao> assetMfaRelationDaoProvider =
    Provider<AssetMfaRelationDao>(
      (ref) => AssetMfaRelationDao(ref.watch(appDatabaseProvider).db),
    );

// ---------------------------------------------------------------- 知识库

final Provider<KnowledgeCategoryDao> knowledgeCategoryDaoProvider =
    Provider<KnowledgeCategoryDao>(
      (ref) => KnowledgeCategoryDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeCategoryFavoriteDao>
knowledgeCategoryFavoriteDaoProvider = Provider<KnowledgeCategoryFavoriteDao>(
  (ref) => KnowledgeCategoryFavoriteDao(ref.watch(appDatabaseProvider).db),
);

final Provider<KnowledgeDocumentDao> knowledgeDocumentDaoProvider =
    Provider<KnowledgeDocumentDao>(
      (ref) => KnowledgeDocumentDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeTagDao> knowledgeTagDaoProvider =
    Provider<KnowledgeTagDao>(
      (ref) => KnowledgeTagDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeVersionDao> knowledgeVersionDaoProvider =
    Provider<KnowledgeVersionDao>(
      (ref) => KnowledgeVersionDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeDraftDao> knowledgeDraftDaoProvider =
    Provider<KnowledgeDraftDao>(
      (ref) => KnowledgeDraftDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeFileDao> knowledgeFileDaoProvider =
    Provider<KnowledgeFileDao>(
      (ref) => KnowledgeFileDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeAttachmentDao> knowledgeAttachmentDaoProvider =
    Provider<KnowledgeAttachmentDao>(
      (ref) => KnowledgeAttachmentDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeRelationDao> knowledgeRelationDaoProvider =
    Provider<KnowledgeRelationDao>(
      (ref) => KnowledgeRelationDao(ref.watch(appDatabaseProvider).db),
    );

// ---------------------------------------------------------------- AI

final Provider<ChatDao> chatDaoProvider = Provider<ChatDao>(
  (ref) => ChatDao(ref.watch(appDatabaseProvider).db),
);

final Provider<AiTaskOperationDao> aiTaskOperationDaoProvider =
    Provider<AiTaskOperationDao>(
      (ref) => AiTaskOperationDao(ref.watch(appDatabaseProvider).db),
    );
