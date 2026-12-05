import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../data/models/knowledge_category.dart';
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

/// 最近更新的文档（首页展示）。
final FutureProvider<List<KnowledgeDocument>> recentKnowledgeProvider =
    FutureProvider<List<KnowledgeDocument>>(
      (ref) => ref
          .watch(knowledgeDocumentServiceProvider)
          .query(
            const KnowledgeQuery(
              pageSize: 5,
              sort: KnowledgeListSort.updatedDesc,
            ),
          ),
    );

/// 文档标签。
final documentTagsProvider = FutureProvider.family<List<KnowledgeTag>, String>(
  (ref, documentId) =>
      ref.watch(knowledgeTagDaoProvider).tagsOfDocument(documentId),
);
