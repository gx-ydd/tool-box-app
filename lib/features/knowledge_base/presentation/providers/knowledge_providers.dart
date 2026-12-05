import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../data/models/knowledge_category.dart';
import '../../data/models/knowledge_category_shortcut.dart';
import '../../data/models/knowledge_document.dart';
import '../../data/models/knowledge_query.dart';
import '../../data/models/knowledge_tag.dart';

/// 知识分类树（含文档数量聚合）。
final FutureProvider<List<KnowledgeCategoryNode>> knowledgeTreeProvider =
    FutureProvider<List<KnowledgeCategoryNode>>(
      (ref) => ref.watch(knowledgeCategoryServiceProvider).tree(),
    );

/// 知识库统计。
final FutureProvider<KnowledgeStats> knowledgeStatsProvider =
    FutureProvider<KnowledgeStats>(
      (ref) => ref.watch(knowledgeDocumentServiceProvider).stats(),
    );

/// 首页常用分类（只包含用户添加且仍启用的分类）。
final FutureProvider<List<KnowledgeCategoryShortcut>>
knowledgeShortcutsProvider = FutureProvider<List<KnowledgeCategoryShortcut>>(
  (ref) => ref.watch(knowledgeShortcutServiceProvider).shortcuts(),
);

/// 已添加的常用分类 ID（含已停用分类），供「更多分类」页标记状态。
final FutureProvider<Set<String>> knowledgeFavoriteIdsProvider =
    FutureProvider<Set<String>>(
      (ref) => ref.watch(knowledgeShortcutServiceProvider).favoriteIds(),
    );

/// 标签云（含使用次数）。
final FutureProvider<List<KnowledgeTagUsage>> knowledgeTagsProvider =
    FutureProvider<List<KnowledgeTagUsage>>(
      (ref) => ref.watch(knowledgeTagDaoProvider).listWithUsage(),
    );

/// 单篇文档。
final knowledgeDocumentProvider =
    FutureProvider.family<KnowledgeDocument?, String>(
      (ref, id) => ref.watch(knowledgeDocumentServiceProvider).findById(id),
    );

/// 最近更新的文档（首页展示，数量由用户配置决定，默认 5 篇）。
final FutureProvider<List<KnowledgeDocument>> recentKnowledgeProvider =
    FutureProvider<List<KnowledgeDocument>>(
      (ref) => ref
          .watch(knowledgeDocumentServiceProvider)
          .query(
            KnowledgeQuery(
              pageSize: ref
                  .watch(appSettingsServiceProvider)
                  .knowledgeHomeRecentLimit,
              sort: KnowledgeListSort.updatedDesc,
            ),
          ),
    );

/// 文档标签。
final documentTagsProvider = FutureProvider.family<List<KnowledgeTag>, String>(
  (ref, documentId) =>
      ref.watch(knowledgeTagDaoProvider).tagsOfDocument(documentId),
);
