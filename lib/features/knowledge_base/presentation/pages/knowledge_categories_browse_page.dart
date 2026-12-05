import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/knowledge_category.dart';
import '../providers/knowledge_providers.dart';
import '../widgets/knowledge_icons.dart';

/// 全部分类浏览与管理：搜索分类、逐级展开、添加/移除首页常用分类。
///
/// 与「分类管理」区分：这里只管理首页快捷入口，不创建、不重命名、不删除分类。
class KnowledgeCategoriesBrowsePage extends ConsumerStatefulWidget {
  const KnowledgeCategoriesBrowsePage({super.key});

  @override
  ConsumerState<KnowledgeCategoriesBrowsePage> createState() =>
      _KnowledgeCategoriesBrowsePageState();
}

class _KnowledgeCategoriesBrowsePageState
    extends ConsumerState<KnowledgeCategoriesBrowsePage> {
  final TextEditingController _search = TextEditingController();
  final Set<String> _expanded = <String>{};
  final Set<String> _busy = <String>{};
  String _keyword = '';

  List<KnowledgeCategoryNode> _roots = const <KnowledgeCategoryNode>[];
  Set<String> _favoriteIds = <String>{};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tree = await ref.read(knowledgeTreeProvider.future);
      final favorites = await ref
          .read(knowledgeShortcutServiceProvider)
          .favoriteIds();
      if (!mounted) return;
      setState(() {
        _roots = tree;
        _favoriteIds = favorites;
        _loading = false;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _toggleFavorite(KnowledgeCategory category) async {
    if (_busy.contains(category.id)) return;
    setState(() => _busy.add(category.id));
    try {
      final service = ref.read(knowledgeShortcutServiceProvider);
      if (_favoriteIds.contains(category.id)) {
        await service.remove(category.id);
      } else {
        await service.add(category.id);
      }
      if (!mounted) return;
      final favorites = await service.favoriteIds();
      if (!mounted) return;
      setState(() => _favoriteIds = favorites);
      showAppSnack(
        context,
        favorites.contains(category.id)
            ? AppStrings.knowledgeCategoryAdded
            : AppStrings.knowledgeCategoryRemoved,
      );
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    } finally {
      if (mounted) setState(() => _busy.remove(category.id));
    }
  }

  /// 扁平化分类树：只展开用户点开的节点，搜索时忽略折叠状态。
  List<({KnowledgeCategoryNode node, List<String> path})> _visibleRows() {
    final keyword = _keyword.trim().toLowerCase();
    final rows = <({KnowledgeCategoryNode node, List<String> path})>[];

    void walk(
      KnowledgeCategoryNode node,
      List<String> path,
      bool parentVisible,
    ) {
      final matches = keyword.isEmpty
          ? true
          : node.category.name.toLowerCase().contains(keyword) ||
                path.join(' ').toLowerCase().contains(keyword);
      if (keyword.isEmpty) {
        if (parentVisible) {
          rows.add((node: node, path: path));
        }
        final expanded = _expanded.contains(node.category.id);
        for (final child in node.children) {
          walk(child, <String>[...path, node.category.name], expanded);
        }
        return;
      }
      if (matches) {
        rows.add((node: node, path: path));
      }
      for (final child in node.children) {
        walk(child, <String>[...path, node.category.name], false);
      }
    }

    for (final root in _roots) {
      walk(root, const <String>[], true);
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.moreCategoriesTitle),
        actions: <Widget>[
          IconButton(
            tooltip: '分类管理',
            onPressed: () async {
              await context.push(RoutePath.knowledgeCategories);
              await _load();
            },
            icon: const Icon(Icons.settings_suggest_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: AppStrings.knowledgeCategorySearchHint,
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _search.clear();
                          setState(() => _keyword = '');
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
              ),
              onChanged: (value) => setState(() => _keyword = value),
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const LoadingView(message: '正在加载分类…');
    if (_error != null) return ErrorState(message: _error!, onRetry: _load);
    final rows = _visibleRows();
    if (rows.isEmpty) {
      return EmptyState(
        icon: Icons.folder_off_outlined,
        title: _keyword.trim().isEmpty ? '还没有知识分类' : '没有匹配的分类',
        message: _keyword.trim().isEmpty ? '在「分类管理」中创建第一个知识分类' : '试试更短的关键词',
        actionLabel: _keyword.trim().isEmpty ? '去分类管理' : null,
        onAction: _keyword.trim().isEmpty
            ? () async {
                await context.push(RoutePath.knowledgeCategories);
                await _load();
              }
            : null,
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        itemCount: rows.length,
        itemBuilder: (context, index) {
          final row = rows[index];
          final node = row.node;
          return Card(
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _CategoryRow(
              node: node,
              path: row.path,
              depth: row.path.length,
              expanded: _expanded.contains(node.category.id),
              favorite: _favoriteIds.contains(node.category.id),
              busy: _busy.contains(node.category.id),
              onToggleExpand: () {
                setState(() {
                  final id = node.category.id;
                  if (!_expanded.remove(id)) _expanded.add(id);
                });
              },
              onToggleFavorite: () => _toggleFavorite(node.category),
              onOpen: () => _openDetail(node.category),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openDetail(KnowledgeCategory category) async {
    await context.push(RoutePath.knowledgeCategoryOf(category.id));
    await _load();
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.node,
    required this.path,
    required this.depth,
    required this.expanded,
    required this.favorite,
    required this.busy,
    required this.onToggleExpand,
    required this.onToggleFavorite,
    required this.onOpen,
  });

  final KnowledgeCategoryNode node;
  final List<String> path;
  final int depth;
  final bool expanded;
  final bool favorite;
  final bool busy;
  final VoidCallback onToggleExpand;
  final VoidCallback onToggleFavorite;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = node.category;
    return Padding(
      padding: EdgeInsets.only(left: depth * 12.0),
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 4, right: 4),
        leading: Icon(
          knowledgeCategoryIconOf(category.iconKey),
          color: category.isEnabled
              ? theme.colorScheme.primary
              : theme.colorScheme.outline,
        ),
        title: Text(
          category.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (path.isNotEmpty)
              Text(
                path.join(' / '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            Text(
              '${node.childCount} ${AppStrings.categoryChildCount} · '
              '${node.totalDocumentCount} ${AppStrings.categoryDocCount}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (busy)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              IconButton(
                tooltip: favorite
                    ? AppStrings.knowledgeCategoryRemoved
                    : AppStrings.knowledgeCategoryAdded,
                onPressed: onToggleFavorite,
                icon: Icon(
                  favorite ? Icons.star_rounded : Icons.star_border_rounded,
                  color: favorite
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            if (node.hasChildren)
              IconButton(
                tooltip: expanded ? '收起子分类' : '展开子分类',
                onPressed: onToggleExpand,
                icon: Icon(
                  expanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                ),
              )
            else
              const SizedBox(width: 8),
          ],
        ),
        onTap: onOpen,
      ),
    );
  }
}
