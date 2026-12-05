import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/knowledge_category.dart';
import '../../data/models/knowledge_document.dart';
import '../../data/models/knowledge_query.dart';

/// 知识文档列表：按分类 / 范围 / 类型 / 关键词筛选，支持分页。
class KnowledgeListPage extends ConsumerStatefulWidget {
  const KnowledgeListPage({
    super.key,
    this.categoryId,
    this.scope = KnowledgeScope.all,
    this.keyword = '',
  });

  final String? categoryId;
  final KnowledgeScope scope;
  final String keyword;

  @override
  ConsumerState<KnowledgeListPage> createState() => _KnowledgeListPageState();
}

class _KnowledgeListPageState extends ConsumerState<KnowledgeListPage> {
  final TextEditingController _search = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late KnowledgeQuery _query;
  List<KnowledgeDocument> _documents = const <KnowledgeDocument>[];
  Map<String, KnowledgeCategory> _categories = <String, KnowledgeCategory>{};
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _error;
  String _title = '全部知识';

  @override
  void initState() {
    super.initState();
    _query = KnowledgeQuery(
      categoryId: widget.categoryId,
      scope: widget.scope,
      keyword: widget.keyword,
      pageSize: ref.read(appSettingsServiceProvider).knowledgePageSize,
      sort: KnowledgeListSort.fromWire(
        ref.read(appSettingsServiceProvider).knowledgeDefaultSort.wire,
      ),
    );
    _search.text = widget.keyword;
    _title = widget.scope.label;
    _scrollController.addListener(_onScroll);
    _init();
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

  Future<void> _init() async {
    final categories = await ref.read(knowledgeCategoryServiceProvider).flat();
    if (!mounted) return;
    _categories = <String, KnowledgeCategory>{
      for (final category in categories) category.id: category,
    };
    final categoryId = widget.categoryId;
    if (categoryId != null) {
      _title = _categories[categoryId]?.name ?? widget.scope.label;
    } else if (widget.keyword.isNotEmpty) {
      _title = '搜索：${widget.keyword}';
    }
    await _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final service = ref.read(knowledgeDocumentServiceProvider);
      final effective = reset ? _query.copyWith(page: 0) : _query;
      final documents = await service.query(effective);
      if (!mounted) return;
      setState(() {
        if (reset) {
          _documents = documents;
        } else {
          _documents = <KnowledgeDocument>[..._documents, ...documents];
          _query = _query.copyWith(page: _query.page + 1);
        }
        _hasMore = documents.length >= _query.pageSize;
        _loading = false;
        _loadingMore = false;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = error.message;
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    await _load(reset: false);
  }

  Future<void> _applyQuery(KnowledgeQuery query) async {
    setState(() {
      _query = query.copyWith(page: 0);
      _documents = const <KnowledgeDocument>[];
    });
    await _load(reset: true);
  }

  Future<void> _showFilters() async {
    final types = <KnowledgeDocumentType?>[
      null,
      ...KnowledgeDocumentType.values,
    ];
    final selected = await showModalBottomSheet<KnowledgeDocumentType?>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                '按文档类型筛选',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (final type in types)
              ListTile(
                title: Text(type?.label ?? '全部类型'),
                selected: _query.documentType == type,
                onTap: () => Navigator.of(sheetContext).pop(type),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    await _applyQuery(_query.copyWith(documentType: () => selected));
  }

  Future<void> _toggleSort() async {
    final sorts = KnowledgeListSort.values;
    final selected = await showModalBottomSheet<KnowledgeListSort>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            for (final sort in sorts)
              ListTile(
                title: Text(sort.label),
                selected: _query.sort == sort,
                onTap: () => Navigator.of(sheetContext).pop(sort),
              ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    await _applyQuery(_query.copyWith(sort: selected));
  }

  Future<void> _delete(KnowledgeDocument document) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '删除知识文档',
      message: '文档将被移入回收状态并从列表隐藏，历史版本仍保留在当前设备的数据库中。',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    await ref.read(knowledgeDocumentServiceProvider).delete(document.id);
    if (!mounted) return;
    showAppSnack(context, '已删除');
    await _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final categoryName = _query.categoryId == null
        ? null
        : _categories[_query.categoryId]?.name;
    return Scaffold(
      appBar: AppBar(
        title: Text(categoryName ?? _title),
        actions: <Widget>[
          IconButton(
            tooltip: '筛选',
            onPressed: _showFilters,
            icon: Badge(
              isLabelVisible: _query.documentType != null,
              child: const Icon(Icons.filter_alt_outlined),
            ),
          ),
          IconButton(
            tooltip: '排序',
            onPressed: _toggleSort,
            icon: const Icon(Icons.sort_rounded),
          ),
          IconButton(
            tooltip: '新增文档',
            onPressed: () async {
              final created = await context.push<bool>(RoutePath.knowledgeNew);
              if (created == true) await _load(reset: true);
            },
            icon: const Icon(Icons.add_rounded),
          ),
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
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: '搜索标题、正文、摘要或标签',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _search.clear();
                          _applyQuery(_query.copyWith(keyword: ''));
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
              ),
              onSubmitted: (value) =>
                  _applyQuery(_query.copyWith(keyword: value)),
            ),
          ),
          if (_query.documentType != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Row(
                children: <Widget>[
                  Chip(
                    label: Text(_query.documentType!.label),
                    onDeleted: () =>
                        _applyQuery(_query.copyWith(documentType: () => null)),
                  ),
                  const Spacer(),
                  Text(
                    _query.sort.label,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          Expanded(child: _buildBody()),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final created = await context.push<bool>(RoutePath.knowledgeNew);
          if (created == true) await _load(reset: true);
        },
        child: const Icon(Icons.add_rounded),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const LoadingView(message: '正在加载知识…');
    if (_error != null) {
      return ErrorState(message: _error!, onRetry: () => _load(reset: true));
    }
    if (_documents.isEmpty) {
      return EmptyState(
        icon: Icons.menu_book_outlined,
        title: _query.hasKeyword ? '没有匹配的知识' : '这里还没有文档',
        message: _query.hasKeyword ? '试试更短的关键词，或改用标签筛选' : '点击右下角按钮新增第一篇知识',
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        itemCount: _documents.length + (_hasMore || _loadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _documents.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          final document = _documents[index];
          final category = _categories[document.categoryId];
          return Card(
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: ListTile(
              title: Row(
                children: <Widget>[
                  if (document.isPinned)
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Icon(Icons.push_pin_outlined, size: 14),
                    ),
                  if (document.isFavorite)
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Icon(Icons.star_rounded, size: 14),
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
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const SizedBox(height: 2),
                  Text(
                    document.displaySummary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${category?.name ?? '未归类'} · ${document.documentType.label} · '
                    '${DateTimeUtils.formatShortDateTime(document.updatedAt)}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              onTap: () async {
                await context.push(RoutePath.knowledgeDocOf(document.id));
                await _load(reset: true);
              },
              onLongPress: () async {
                final action = await showModalBottomSheet<String>(
                  context: context,
                  builder: (sheetContext) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ListTile(
                          leading: const Icon(Icons.edit_outlined),
                          title: const Text('编辑'),
                          onTap: () => Navigator.of(sheetContext).pop('edit'),
                        ),
                        ListTile(
                          leading: Icon(
                            Icons.delete_outline_rounded,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          title: Text(
                            '删除',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                          onTap: () => Navigator.of(sheetContext).pop('delete'),
                        ),
                      ],
                    ),
                  ),
                );
                if (action == 'edit') {
                  if (!context.mounted) return;
                  await context.push(RoutePath.knowledgeEditOf(document.id));
                  await _load(reset: true);
                } else if (action == 'delete') {
                  await _delete(document);
                }
              },
            ),
          );
        },
      ),
    );
  }
}
