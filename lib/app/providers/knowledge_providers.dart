import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/knowledge_base/domain/services/knowledge_attachment_service.dart';
import '../../features/knowledge_base/domain/services/knowledge_category_service.dart';
import '../../features/knowledge_base/domain/services/knowledge_document_service.dart';
import '../../features/knowledge_base/domain/services/knowledge_search_service.dart';
import '../../features/knowledge_base/domain/services/knowledge_shortcut_service.dart';
import 'core_providers.dart';
import 'database_providers.dart';

/// 知识库模块装配。
///
/// 文档写入只有一条正式入口 [knowledgeDocumentServiceProvider]
/// （revision、历史版本、标签、索引同步都在其内部完成）。
final Provider<KnowledgeShortcutService> knowledgeShortcutServiceProvider =
    Provider<KnowledgeShortcutService>(
      (ref) => KnowledgeShortcutService(
        favoriteDao: ref.watch(knowledgeCategoryFavoriteDaoProvider),
        categoryDao: ref.watch(knowledgeCategoryDaoProvider),
        documentDao: ref.watch(knowledgeDocumentDaoProvider),
        settings: ref.watch(appSettingsServiceProvider),
      ),
    );

final Provider<KnowledgeCategoryService> knowledgeCategoryServiceProvider =
    Provider<KnowledgeCategoryService>(
      (ref) => KnowledgeCategoryService(
        categoryDao: ref.watch(knowledgeCategoryDaoProvider),
        documentDao: ref.watch(knowledgeDocumentDaoProvider),
      ),
    );

final Provider<KnowledgeDocumentService> knowledgeDocumentServiceProvider =
    Provider<KnowledgeDocumentService>(
      (ref) => KnowledgeDocumentService(
        database: ref.watch(appDatabaseProvider),
        documentDao: ref.watch(knowledgeDocumentDaoProvider),
        categoryService: ref.watch(knowledgeCategoryServiceProvider),
        categoryDao: ref.watch(knowledgeCategoryDaoProvider),
        tagDao: ref.watch(knowledgeTagDaoProvider),
        versionDao: ref.watch(knowledgeVersionDaoProvider),
        draftDao: ref.watch(knowledgeDraftDaoProvider),
        attachmentDao: ref.watch(knowledgeAttachmentDaoProvider),
        versionRetention: () =>
            ref.read(appSettingsServiceProvider).knowledgeVersionRetention,
      ),
    );

final Provider<KnowledgeSearchService> knowledgeSearchServiceProvider =
    Provider<KnowledgeSearchService>(
      (ref) => KnowledgeSearchService(
        documentDao: ref.watch(knowledgeDocumentDaoProvider),
        categoryDao: ref.watch(knowledgeCategoryDaoProvider),
        relationDao: ref.watch(knowledgeRelationDaoProvider),
      ),
    );

final Provider<KnowledgeAttachmentService> knowledgeAttachmentServiceProvider =
    Provider<KnowledgeAttachmentService>(
      (ref) => KnowledgeAttachmentService(
        fileDao: ref.watch(knowledgeFileDaoProvider),
        attachmentDao: ref.watch(knowledgeAttachmentDaoProvider),
        fileStorage: ref.watch(fileStorageServiceProvider),
        maxAttachmentBytes: () =>
            ref.read(appSettingsServiceProvider).knowledgeMaxAttachmentBytes,
      ),
    );
