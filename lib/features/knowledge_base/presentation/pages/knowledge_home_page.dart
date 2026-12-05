import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/services/app_settings_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/knowledge_category.dart';
import '../../data/models/knowledge_document.dart';
import '../../data/models/knowledge_query.dart';
import '../providers/knowledge_providers.dart';

/// Tab 3：运维知识库首页。
///
/// 展示快捷入口、多级分类（列表/宫格两种模式）与最近更新的文档。
class KnowledgeHomePage extends ConsumerStatefulWidget {
  const KnowledgeHomePage({super.key});

  @override
  ConsumerState<KnowledgeHomePage> createState() => _KnowledgeHomePageState();
}

class _KnowledgeHomePageState extends ConsumerState<KnowledgeHomePage> {
  bool _gridMode = false;

  @override
  void initState() {
    super.initState();
    _gridMode =
        ref.read(appSettingsServiceProvider).knowledgeLayoutMode ==
        KnowledgeLayoutMode.category;
  }

  Future<void> _refresh() async {
    ref.invalidate(knowledgeTreeProvider);
    ref.invalidate(knowledgeStatsProvider);
    ref.invalidate(recentKnowledgeProvider);
    await Future.wait(<Future<void>>[
      ref.read(knowledgeTreeProvider.future).then((_) {}),
      ref.read(knowledgeStatsProvider.future).then((_) {}),
    ]);
  }

  Future<void> _toggleLayout() async {
    final settings = ref.read(appSettingsServiceProvider);
    final next = _gridMode
        ? KnowledgeLayoutMode.list
        : KnowledgeLayoutMode.category;
    await settings.setKnowledgeLayoutMode(next);
    if (!mounted) return;
    setState(() => _gridMode = next == KnowledgeLayoutMode.category);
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
      delegate: _KnowledgeSearchDelegate(onKeyword: (value) {}),
    );
    if (keyword == null || keyword.trim().isEmpty) return;
    _openList(keyword: keyword.trim());
  }

  @override
  Widget build(BuildContext context) {
    final tree = ref.watch(knowledgeTreeProvider);
    final stats = ref.watch(knowledgeStatsProvider);
    final recent = ref.watch(recentKnowledgeProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('运维知识库'),
        actions: <Widget>[
          IconButton(
            tooltip: '搜索',
            onPressed: _search,
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: '分类管理',
            onPressed: () async {
              await context.push(RoutePath.knowledgeCategories);
              ref.invalidate(knowledgeTreeProvider);
            },
            icon: const Icon(Icons.account_tree_outlined),
          ),
          IconButton(
            tooltip: '新增文档',
            onPressed: () async {
              final created = await context.push<bool>(RoutePath.knowledgeNew);
              if (created == true) {
                await _refresh();
              }
            },
            icon: const Icon(Icons.add_rounded),
          ),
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
              data: (value) => _StatsCard(stats: value),
              loading: () => const SizedBox(height: 88, child: LoadingView()),
              error: (error, _) => ErrorState(
                message: '统计加载失败：$error',
                onRetry: () => ref.invalidate(knowledgeStatsProvider),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _QuickEntries(onTap: _openList),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: <Widget>[
                Text('知识分类', style: theme.textTheme.titleSmall),
                const Spacer(),
                IconButton(
                  tooltip: _gridMode ? '切换为分类宫格' : '切换为列表',
                  onPressed: _toggleLayout,
                  icon: Icon(
                    _gridMode
                        ? Icons.grid_view_rounded
                        : Icons.view_list_rounded,
                    size: 20,
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await context.push(RoutePath.knowledgeCategories);
                    ref.invalidate(knowledgeTreeProvider);
                  },
                  child: const Text('管理'),
                ),
              ],
            ),
            tree.when(
              data: (nodes) => nodes.isEmpty
                  ? const EmptyState(
                      icon: Icons.folder_open_outlined,
                      title: '还没有知识分类',
                      message: '点击「管理」创建分类，或直接新增文档',
                    )
                  : (_gridMode
                        ? _CategoryGrid(
                            nodes: nodes,
                            onTap: (category) =>
                                _openList(categoryId: category.id),
                          )
                        : _CategoryList(
                            nodes: nodes,
                            onTap: (category) =>
                                _openList(categoryId: category.id),
                          )),
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: LoadingView(),
              ),
              error: (error, _) => ErrorState(
                message: '分类加载失败：$error',
                onRetry: () => ref.invalidate(knowledgeTreeProvider),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: <Widget>[
                Text('最近更新', style: theme.textTheme.titleSmall),
                const Spacer(),
                TextButton(
                  onPressed: () =>
                      _openList(scope: KnowledgeScope.recentEdited),
                  child: const Text('查看全部'),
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
              error: (error, _) => Text('加载失败：$error'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.stats});

  final KnowledgeStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget item(String label, int value, IconData icon) {
      return Expanded(
        child: Column(
          children: <Widget>[
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(height: 4),
            Text(
              '$value',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Row(
          children: <Widget>[
            item('全部文档', stats.totalDocuments, Icons.description_outlined),
            item('收藏', stats.favoriteDocuments, Icons.star_border_rounded),
            item('未归类', stats.uncategorizedDocuments, Icons.inbox_outlined),
            item('分类', stats.totalCategories, Icons.folder_outlined),
          ],
        ),
      ),
    );
  }
}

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
    const entries = <({String label, IconData icon, KnowledgeScope scope})>[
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
        label: '最近编辑',
        icon: Icons.edit_note_rounded,
        scope: KnowledgeScope.recentEdited,
      ),
      (
        label: '未归类',
        icon: Icons.inbox_outlined,
        scope: KnowledgeScope.uncategorized,
      ),
    ];
    return SizedBox(
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: entries.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, index) {
          final entry = entries[index];
          final theme = Theme.of(context);
          return InkWell(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            onTap: () => onTap(scope: entry.scope),
            child: Container(
              width: 92,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.45,
                ),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(entry.icon, size: 22),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    entry.label,
                    style: theme.textTheme.labelSmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CategoryList extends StatelessWidget {
  const _CategoryList({required this.nodes, required this.onTap});

  final List<KnowledgeCategoryNode> nodes;
  final void Function(KnowledgeCategory category) onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: <Widget>[
          for (var i = 0; i < nodes.length; i++) ...<Widget>[
            if (i > 0) const Divider(height: 1),
            _CategoryTile(node: nodes[i], onTap: onTap),
          ],
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.node, required this.onTap});

  final KnowledgeCategoryNode node;
  final void Function(KnowledgeCategory category) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = node.category;
    return ListTile(
      leading: Icon(_iconOf(category.iconKey)),
      title: Text(category.name),
      subtitle: Text(
        '${node.childCount} 个子分类 · ${node.totalDocumentCount} 篇文档',
        style: theme.textTheme.bodySmall,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (!category.isEnabled)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: Text(
                '已停用',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
      onTap: () => onTap(category),
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({required this.nodes, required this.onTap});

  final List<KnowledgeCategoryNode> nodes;
  final void Function(KnowledgeCategory category) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: AppSpacing.sm,
        mainAxisSpacing: AppSpacing.sm,
        childAspectRatio: 1.05,
      ),
      itemCount: nodes.length,
      itemBuilder: (context, index) {
        final node = nodes[index];
        return InkWell(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          onTap: () => onTap(node.category),
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.4,
              ),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(_iconOf(node.category.iconKey), size: 22),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  node.category.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium,
                ),
                Text(
                  '${node.totalDocumentCount} 篇',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      },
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
        leading: Icon(_typeIcon(document.documentType)),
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

IconData _iconOf(String? key) {
  switch (key) {
    case 'terminal':
      return Icons.terminal_rounded;
    case 'deployed_code':
      return Icons.view_in_ar_outlined;
    case 'grid_view':
      return Icons.grid_view_rounded;
    case 'storage':
      return Icons.storage_rounded;
    case 'language':
      return Icons.language_rounded;
    case 'cloud':
      return Icons.cloud_outlined;
    case 'lan':
      return Icons.lan_outlined;
    case 'shield':
      return Icons.shield_outlined;
    case 'account_tree':
      return Icons.account_tree_outlined;
    case 'monitoring':
      return Icons.monitor_heart_outlined;
    case 'backup':
      return Icons.backup_outlined;
    case 'code':
      return Icons.code_rounded;
    case 'report':
      return Icons.report_outlined;
    case 'rule':
      return Icons.rule_rounded;
    default:
      return Icons.folder_outlined;
  }
}

IconData _typeIcon(KnowledgeDocumentType type) {
  switch (type) {
    case KnowledgeDocumentType.note:
      return Icons.description_outlined;
    case KnowledgeDocumentType.command:
      return Icons.terminal_rounded;
    case KnowledgeDocumentType.script:
      return Icons.code_rounded;
    case KnowledgeDocumentType.runbook:
      return Icons.checklist_rtl_rounded;
    case KnowledgeDocumentType.incident:
      return Icons.report_problem_outlined;
    case KnowledgeDocumentType.tutorial:
      return Icons.school_outlined;
    case KnowledgeDocumentType.reference:
      return Icons.menu_book_outlined;
    case KnowledgeDocumentType.checklist:
      return Icons.fact_check_outlined;
  }
}

/// 知识搜索页（仅返回关键词）。
class _KnowledgeSearchDelegate extends SearchDelegate<String?> {
  _KnowledgeSearchDelegate({required this.onKeyword});

  final void Function(String) onKeyword;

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
  Widget buildSuggestions(BuildContext context) {
    return buildResults(context);
  }
}
