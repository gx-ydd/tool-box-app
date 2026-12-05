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
import '../../data/models/knowledge_category.dart';
import '../../data/models/knowledge_document.dart';
import '../../data/models/knowledge_query.dart';
import '../widgets/knowledge_icons.dart';

/// 知识分类详情：直接子分类 + 当前分类文档列表。
///
/// 只展示当前分类的直接子分类，不在同一页面无限展开后代节点；
/// 文档默认只查当前分类（不含子分类），需要看子分类时逐级进入。
class KnowledgeCategoryDetailPage extends ConsumerStatefulWidget {
  const KnowledgeCategoryDetailPage({super.key, required this.categoryId});

  final String categoryId;

  @override
  ConsumerState<KnowledgeCategoryDetailPage> createState() =>
      _KnowledgeCategoryDetailPageState();
}

class _KnowledgeCategoryDetailPageState
    extends ConsumerState<KnowledgeCategoryDetailPage> {
  final TextEditingController _search = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  KnowledgeCategory? _category;
  List<String> _path = const <String>[];
  List<({KnowledgeCategory category, int documentCount})> _children =
      const <({KnowledgeCategory category, int documentCount})>[];
  List<KnowledgeDocument> _documents = const <KnowledgeDocument>[];
  KnowledgeListSort _sort = KnowledgeListSort.updatedDesc;
  String _keyword = '';
  bool _favorite = false;

  bool _loading = true;
  bool _loadingDocs = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _error;
  String? _docsError;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _loadingMore) return;
    if (_scrollController.position.extentAfter < 240) {
      _loadMore();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final id = widget.categoryId;
      if (id.isEmpty) {
        setState(() {
          _loading = false;
          _error = AppStrings.recordNotFound;
        });
        return;
      }
      final categoryDao = ref.read(knowledgeCategoryDaoProvider);
      final category = await categoryDao.findById(id);
      if (!mounted) return;
      if (category == null) {
        setState(() {
          _loading = false;
          _error = AppStrings.recordNotFound;
        });
        return;
      }
      final all = await categoryDao.listAll();
      final counts = await categoryDao.documentCounts();
      final favorites = await ref
          .read(knowledgeShortcutServiceProvider)
          .favoriteIds();
      if (!mounted) return;

      final byId = <String, KnowledgeCategory>{
        for (final item in all) item.id: item,
      };
      final path = <String>[];
      var parentId = category.parentId;
      var guard = 0;
      while (parentId != null && guard < 8) {
        final parent = byId[parentId];
        if (parent == null) break;
        path.insert(0, parent.name);
        parentId = parent.parentId;
        guard++;
      }

      setState(() {
        _category = category;
        _path = path;
        _favorite = favorites.contains(id);
        _children =
            <({KnowledgeCategory category, int documentCount})>[
              for (final item in all)
                if (item.parentId == id)
                  (category: item, documentCount: counts[item.id] ?? 0),
            ]..sort((a, b) {
              final byOrder = a.category.sortOrder.compareTo(
                b.category.sortOrder,
              );
              return byOrder != 0
                  ? byOrder
                  : a.category.name.compareTo(b.category.name);
            });
        _loading = false;
      });
      await _loadDocs(reset: true);
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  KnowledgeQuery _buildQuery({required int page}) {
    return KnowledgeQuery(
      categoryId: widget.categoryId,
      includeDescendants: false,
      keyword: _keyword,
      sort: _sort,
      page: page,
      pageSize: ref.read(appSettingsServiceProvider).knowledgePageSize,
    );
  }

  Future<void> _loadDocs({required bool reset}) async {
    if (reset) {
      setState(() {
        _loadingDocs = true;
        _docsError = null;
      });
    }
    try {
      final service = ref.read(knowledgeDocumentServiceProvider);
      final targetPage = reset ? 0 : _page + 1;
      final documents = await service.query(
        _buildQuery(page: targetPage),
        includeDescendants: false,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _documents = documents;
          _page = 0;
        } else {
          _documents = <KnowledgeDocument>[..._documents, ...documents];
          _page = targetPage;
        }
        final pageSize = ref.read(appSettingsServiceProvider).knowledgePageSize;
        _hasMore = documents.length >= pageSize;
        _loadingDocs = false;
        _loadingMore = false;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingDocs = false;
        _loadingMore = false;
        _docsError = error.message;
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    await _loadDocs(reset: false);
  }

  Future<void> _toggleFavorite() async {
    final category = _category;
    if (category == null) return;
    try {
      final service = ref.read(knowledgeShortcutServiceProvider);
      if (_favorite) {
        await service.remove(category.id);
      } else {
        await service.add(category.id);
      }
      if (!mounted) return;
      setState(() => _favorite = !_favorite);
      showAppSnack(
        context,
        _favorite
            ? AppStrings.knowledgeCategoryAdded
            : AppStrings.knowledgeCategoryRemoved,
      );
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _createDocument() async {
    final category = _category;
    if (category == null) return;
    final target = Uri(
      path: RoutePath.knowledgeNew,
      queryParameters: <String, String>{'category': category.id},
    ).toString();
    final created = await context.push<bool>(target);
    if (created == true) await _load();
  }

  Future<void> _pickSort() async {
    final selected = await showModalBottomSheet<KnowledgeListSort>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            for (final sort in KnowledgeListSort.values)
              ListTile(
                title: Text(sort.label),
                selected: _sort == sort,
                onTap: () => Navigator.of(sheetContext).pop(sort),
              ),
          ],
        ),
      ),
    );
    if (selected == null || selected == _sort) return;
    setState(() => _sort = selected);
    await _loadDocs(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = _category;
    return Scaffold(
      appBar: AppBar(
        title: Text(category?.name ?? '分类'),
        actions: <Widget>[
          if (category != null)
            IconButton(
              tooltip: _favorite ? '从首页移除' : '添加到首页',
              onPressed: _toggleFavorite,
              icon: Icon(
                _favorite ? Icons.star_rounded : Icons.star_border_rounded,
              ),
            ),
          IconButton(
            tooltip: '新增文档',
            onPressed: category == null ? null : _createDocument,
            icon: const Icon(Icons.add_rounded),
          ),
          IconButton(
            tooltip: AppStrings.moreCategories,
            onPressed: () async {
              await context.push(RoutePath.knowledgeCategoriesBrowse);
              await _load();
            },
            icon: const Icon(Icons.account_tree_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _buildBody(theme),
      floatingActionButton: category == null
          ? null
          : FloatingActionButton(
              onPressed: _createDocument,
              child: const Icon(Icons.edit_note_rounded),
            ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_loading) return const LoadingView(message: '正在加载分类…');
    if (_error != null) {
      return ErrorState(
        message: _error!,
        onRetry: _error == AppStrings.recordNotFound ? null : _load,
      );
    }
    final category = _category;
    if (category == null) {
      return const EmptyState(
        icon: Icons.folder_off_outlined,
        title: '分类不存在',
        message: AppStrings.recordNotFound,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                knowledgeCategoryIconOf(category.iconKey),
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _path.isEmpty ? category.name : _path.join(' / '),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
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
          if (category.description != null && category.description!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                category.description!,
                style: theme.textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: '在当前分类中搜索',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _search.clear();
                          setState(() => _keyword = '');
                          _loadDocs(reset: true);
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
              ),
              onSubmitted: (value) {
                setState(() => _keyword = value);
                _loadDocs(reset: true);
              },
            ),
          ),
          if (_children.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: <Widget>[
                Text('子分类', style: theme.textTheme.titleSmall),
                const Spacer(),
                Text(
                  '${_children.length} 个',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final child in _children)
              Card(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: ListTile(
                  leading: Icon(
                    knowledgeCategoryIconOf(child.category.iconKey),
                    color: theme.colorScheme.primary,
                  ),
                  title: Text(child.category.name),
                  subtitle: Text(
                    '${child.documentCount} ${AppStrings.categoryDocCount}',
                    style: theme.textTheme.labelSmall,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    await context.push(
                      RoutePath.knowledgeCategoryOf(child.category.id),
                    );
                    await _load();
                  },
                ),
              ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: <Widget>[
              Text('文档', style: theme.textTheme.titleSmall),
              const Spacer(),
              TextButton.icon(
                onPressed: _pickSort,
                icon: const Icon(Icons.sort_rounded, size: 16),
                label: Text(_sort.label),
              ),
            ],
          ),
          _buildDocs(theme),
        ],
      ),
    );
  }

  Widget _buildDocs(ThemeData theme) {
    if (_loadingDocs) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: LoadingView(message: '正在加载文档…'),
      );
    }
    if (_docsError != null) {
      return ErrorState(
        message: _docsError!,
        onRetry: () => _loadDocs(reset: true),
      );
    }
    if (_documents.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        alignment: Alignment.center,
        child: Text(
          _keyword.trim().isEmpty ? '当前分类下还没有文档，点击右下角按钮新增' : '没有匹配的文档',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return Column(
      children: <Widget>[
        for (final document in _documents)
          Card(
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: ListTile(
              leading: Icon(knowledgeDocumentTypeIconOf(document.documentType)),
              title: Text(
                document.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${document.documentType.label} · '
                '${DateTimeUtils.formatShortDateTime(document.updatedAt)}',
                style: theme.textTheme.bodySmall,
              ),
              onTap: () async {
                await context.push(RoutePath.knowledgeDocOf(document.id));
                await _loadDocs(reset: true);
              },
            ),
          ),
        if (_hasMore)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: _loadingMore
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : TextButton(onPressed: _loadMore, child: const Text('加载更多')),
          ),
      ],
    );
  }
}
