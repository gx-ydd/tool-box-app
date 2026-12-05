import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/knowledge_category_shortcut.dart';
import '../../data/models/knowledge_document.dart';
import '../../data/models/knowledge_query.dart';
import '../providers/knowledge_providers.dart';
import '../widgets/knowledge_icons.dart';

/// Tab 3：知识库首页。
///
/// 只展示用户添加到首页的「常用分类」，全部分类统一通过「更多分类」访问，
/// 因此首页长度不再随分类数量增长；最近编辑固定展示有限篇数并提供查看全部。
class KnowledgeHomePage extends ConsumerStatefulWidget {
  const KnowledgeHomePage({super.key});

  @override
  ConsumerState<KnowledgeHomePage> createState() => _KnowledgeHomePageState();
}

class _KnowledgeHomePageState extends ConsumerState<KnowledgeHomePage> {
  Future<void> _refresh() async {
    ref.invalidate(knowledgeShortcutsProvider);
    ref.invalidate(knowledgeStatsProvider);
    ref.invalidate(recentKnowledgeProvider);
    await Future.wait(<Future<void>>[
      ref.read(knowledgeShortcutsProvider.future).then((_) {}),
      ref.read(recentKnowledgeProvider.future).then((_) {}),
    ]);
  }

  void _openList({
    String? categoryId,
    KnowledgeScope scope = KnowledgeScope.all,
    String keyword = '',
  }) {
    final query = <String, String>{
      'scope': scope.wire,
      'category': ?categoryId,
      if (keyword.isNotEmpty) 'q': keyword,
    };
    context.push(
      Uri(path: RoutePath.knowledgeList, queryParameters: query).toString(),
    );
  }

  Future<void> _search() async {
    final keyword = await showSearch<String?>(
      context: context,
      delegate: _KnowledgeSearchDelegate(),
    );
    if (keyword == null || keyword.trim().isEmpty) return;
    _openList(keyword: keyword.trim());
  }

  Future<void> _openMoreCategories() async {
    await context.push(RoutePath.knowledgeCategoriesBrowse);
    if (!mounted) return;
    await _refresh();
  }

  Future<void> _openCategory(KnowledgeCategoryShortcut shortcut) async {
    await context.push(RoutePath.knowledgeCategoryOf(shortcut.category.id));
    if (!mounted) return;
    await _refresh();
  }

  Future<void> _removeShortcut(KnowledgeCategoryShortcut shortcut) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '从首页移除',
      message:
          '仅移除「${shortcut.category.name}」的首页入口，'
          '分类、子分类与文档都不会被删除。',
      confirmText: '移除',
    );
    if (!confirmed) return;
    try {
      await ref
          .read(knowledgeShortcutServiceProvider)
          .remove(shortcut.category.id);
      if (!mounted) return;
      showAppSnack(context, AppStrings.knowledgeCategoryRemoved);
      await _refresh();
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shortcuts = ref.watch(knowledgeShortcutsProvider);
    final stats = ref.watch(knowledgeStatsProvider);
    final recent = ref.watch(recentKnowledgeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.knowledgeTitle),
        actions: <Widget>[
          IconButton(
            tooltip: '搜索',
            onPressed: _search,
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: '新增文档',
            onPressed: () async {
              final created = await context.push<bool>(RoutePath.knowledgeNew);
              if (created == true) await _refresh();
            },
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: <Widget>[
            stats.when(
              data: (value) => Text(
                '${value.totalDocuments} 篇文档 · '
                '${value.totalCategories} 个分类 · '
                '${value.favoriteDocuments} 篇收藏',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              loading: () => const SizedBox(height: 18),
              error: (error, _) => const SizedBox.shrink(),
            ),
            const SizedBox(height: AppSpacing.md),
            _QuickEntries(onTap: _openList),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: <Widget>[
                Text(
                  AppStrings.commonCategories,
                  style: theme.textTheme.titleSmall,
                ),
                const Spacer(),
                TextButton(
                  onPressed: _openMoreCategories,
                  child: const Text(AppStrings.moreCategories),
                ),
              ],
            ),
            shortcuts.when(
              data: (items) => items.isEmpty
                  ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusMd,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            AppStrings.knowledgeNoCommonCategory,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            AppStrings.knowledgeNoCommonCategoryMessage,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextButton.icon(
                            onPressed: _openMoreCategories,
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text(AppStrings.moreCategories),
                          ),
                        ],
                      ),
                    )
                  : _CategoryGrid(
                      items: items,
                      onTap: _openCategory,
                      onLongPress: _removeShortcut,
                    ),
              loading: () => const SizedBox(height: 120, child: LoadingView()),
              error: (error, _) => ErrorState(
                message: '常用分类加载失败，请稍后重试',
                onRetry: () => ref.invalidate(knowledgeShortcutsProvider),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: <Widget>[
                Text(
                  AppStrings.knowledgeRecentEdited,
                  style: theme.textTheme.titleSmall,
                ),
                const Spacer(),
                TextButton(
                  onPressed: () =>
                      _openList(scope: KnowledgeScope.recentEdited),
                  child: const Text(AppStrings.knowledgeViewAll),
                ),
              ],
            ),
            recent.when(
              data: (documents) => documents.isEmpty
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.lg,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '暂无文档，点击右上角「+」新增第一篇知识',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : Column(
                      children: <Widget>[
                        for (final document in documents)
                          _RecentDocTile(document: document),
                      ],
                    ),
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: LoadingView(),
              ),
              error: (error, _) => ErrorState(
                message: '最近编辑加载失败，请稍后重试',
                onRetry: () => ref.invalidate(recentKnowledgeProvider),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 紧凑快捷入口：全部知识 / 我的收藏 / 最近阅读 / 草稿。
class _QuickEntries extends StatelessWidget {
  const _QuickEntries({required this.onTap});

  final void Function({
    String? categoryId,
    KnowledgeScope scope,
    String keyword,
  })
  onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const entries = <({String label, IconData icon, KnowledgeScope? scope})>[
      (
        label: '全部知识',
        icon: Icons.menu_book_outlined,
        scope: KnowledgeScope.all,
      ),
      (
        label: '我的收藏',
        icon: Icons.star_outline_rounded,
        scope: KnowledgeScope.favorites,
      ),
      (
        label: '最近阅读',
        icon: Icons.history_rounded,
        scope: KnowledgeScope.recentViewed,
      ),
      (
        label: AppStrings.knowledgeDrafts,
        icon: Icons.drafts_outlined,
        scope: null,
      ),
    ];
    return Row(
      children: <Widget>[
        for (var i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              onTap: () {
                final scope = entries[i].scope;
                if (scope == null) {
                  context.push(RoutePath.knowledgeDrafts);
                  return;
                }
                onTap(scope: scope);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.45,
                  ),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Column(
                  children: <Widget>[
                    Icon(entries[i].icon, size: 20),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      entries[i].label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// 常用分类宫格：图标、名称、父分类路径（必要时）与文档数量。
class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({
    required this.items,
    required this.onTap,
    required this.onLongPress,
  });

  final List<KnowledgeCategoryShortcut> items;
  final void Function(KnowledgeCategoryShortcut item) onTap;
  final void Function(KnowledgeCategoryShortcut item) onLongPress;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: AppSpacing.sm,
        mainAxisSpacing: AppSpacing.sm,
        // 固定高度而不是宽高比：窄屏与系统字体放大时仍能容纳图标 + 两行文字。
        mainAxisExtent: 76,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return _CategoryCard(
          item: item,
          onTap: () => onTap(item),
          onLongPress: () => onLongPress(item),
        );
      },
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.item,
    required this.onTap,
    required this.onLongPress,
  });

  final KnowledgeCategoryShortcut item;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = item.category;
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.4,
          ),
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              knowledgeCategoryIconOf(category.iconKey),
              size: 20,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      category.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  // 父路径与文档数量合并为一行，避免小屏 / 字体放大时内容溢出色块。
                  Flexible(
                    child: Text(
                      item.hasParent
                          ? '${item.parentPath.join(' / ')} · '
                                '${item.totalDocumentCount} ${AppStrings.categoryDocCount}'
                          : '${item.totalDocumentCount} ${AppStrings.categoryDocCount}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!category.isEnabled)
              Text(
                '已停用',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RecentDocTile extends StatelessWidget {
  const _RecentDocTile({required this.document});

  final KnowledgeDocument document;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ListTile(
        leading: Icon(knowledgeDocumentTypeIconOf(document.documentType)),
        title: Row(
          children: <Widget>[
            if (document.isPinned)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(Icons.push_pin_outlined, size: 14),
              ),
            Expanded(
              child: Text(
                document.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        subtitle: Text(
          '${document.documentType.label} · '
          '${DateTimeUtils.formatShortDateTime(document.updatedAt)}',
          style: theme.textTheme.bodySmall,
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.push(RoutePath.knowledgeDocOf(document.id)),
      ),
    );
  }
}

/// 知识搜索入口（只回传关键词，实际检索在列表页完成）。
class _KnowledgeSearchDelegate extends SearchDelegate<String?> {
  @override
  List<Widget> buildActions(BuildContext context) => <Widget>[
    if (query.isNotEmpty)
      IconButton(
        onPressed: () => query = '',
        icon: const Icon(Icons.close_rounded),
      ),
  ];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
    onPressed: () => close(context, null),
    icon: const Icon(Icons.arrow_back_rounded),
  );

  @override
  Widget buildResults(BuildContext context) {
    if (query.trim().isEmpty) {
      return const EmptyState(
        icon: Icons.search_rounded,
        title: '输入关键词搜索知识',
        message: '支持标题、正文、摘要与标签；中文按子串匹配',
      );
    }
    return Center(
      child: FilledButton(
        onPressed: () => close(context, query.trim()),
        child: Text('搜索「${query.trim()}」'),
      ),
    );
  }

  @override
  Widget buildSuggestions(BuildContext context) => buildResults(context);
}
