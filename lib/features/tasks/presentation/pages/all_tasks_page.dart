import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/debounce_utils.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/repeat_type.dart';
import '../../data/models/task_category.dart';
import '../../data/models/task_instance.dart';
import '../../data/models/task_query.dart';
import '../providers/task_list_providers.dart';
import '../widgets/task_actions.dart';
import '../widgets/task_card.dart';

/// Tab 2：全部任务（含历史记录）。
///
/// 数据库层分页（每页 20 条），支持搜索、状态/日期/重复类型筛选与排序。
class AllTasksPage extends ConsumerStatefulWidget {
  const AllTasksPage({super.key});

  @override
  ConsumerState<AllTasksPage> createState() => _AllTasksPageState();
}

class _AllTasksPageState extends ConsumerState<AllTasksPage> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final Debouncer _debouncer = Debouncer();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debouncer.dispose();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      ref.read(allTasksProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(allTasksProvider);
    final filterCount = _activeFilterCount(state.query);
    final categories =
        ref.watch(taskCategoriesProvider).value ?? const <TaskCategory>[];
    final categoryMap = <String, TaskCategory>{
      for (final category in categories) category.id: category,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.allTasksTitle),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新',
            onPressed: state.isRefreshing || state.isLoading
                ? null
                : () => ref.read(allTasksProvider.notifier).refresh(),
            icon: state.isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: AppStrings.filterStatus,
            onPressed: () => _openFilterSheet(context),
            icon: Badge(
              isLabelVisible: filterCount > 0,
              label: Text('$filterCount'),
              child: const Icon(Icons.tune_rounded),
            ),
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
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onChanged: (value) {
                setState(() {});
                _debouncer.run(
                  () => ref.read(allTasksProvider.notifier).setKeyword(value),
                );
              },
              onSubmitted: (value) {
                _debouncer.cancel();
                ref.read(allTasksProvider.notifier).setKeyword(value);
              },
              decoration: InputDecoration(
                hintText: AppStrings.searchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          _debouncer.cancel();
                          ref.read(allTasksProvider.notifier).setKeyword('');
                          setState(() {});
                        },
                      ),
                isDense: true,
              ),
            ),
          ),
          if (filterCount > 0)
            Padding(
              padding: const EdgeInsets.only(
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                bottom: AppSpacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _filterSummary(state.query),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        ref.read(allTasksProvider.notifier).resetFilters(),
                    child: const Text(AppStrings.reset),
                  ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(allTasksProvider.notifier).refresh(),
              child: _buildList(context, state, categoryMap),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    AllTasksState state,
    Map<String, TaskCategory> categories,
  ) {
    if (state.isLoading && state.items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const <Widget>[
          SizedBox(height: 140),
          LoadingView(message: '正在加载任务…'),
        ],
      );
    }

    if (state.errorMessage != null && state.items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          const SizedBox(height: 120),
          ErrorState(
            message: state.errorMessage!,
            onRetry: () => ref.read(allTasksProvider.notifier).refresh(),
          ),
        ],
      );
    }

    if (state.items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const <Widget>[
          SizedBox(height: 100),
          EmptyState(
            icon: Icons.search_off_rounded,
            title: AppStrings.allTasksEmpty,
            message: AppStrings.allTasksEmptyHint,
          ),
        ],
      );
    }

    return ListView.separated(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      itemCount: state.items.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, index) {
        if (index == state.items.length) {
          return _buildFooter(context, state);
        }
        final TaskInstance instance = state.items[index];
        return TaskCard(
          instance: instance,
          category: categories[instance.categoryId],
          showQuickActions: false,
          onTap: () => context.push(RoutePath.taskDetailOf(instance.id)),
          onGenerateNext: () =>
              TaskActions.generateNext(context, ref, instance),
          onCompleteAndGenerate: instance.isOpen
              ? () => TaskActions.completeAndGenerate(context, ref, instance)
              : null,
        );
      },
    );
  }

  Widget _buildFooter(BuildContext context, AllTasksState state) {
    final theme = Theme.of(context);
    if (state.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ),
      );
    }
    if (state.errorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Flexible(
              child: Text(
                state.errorMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
            TextButton(
              onPressed: () => ref.read(allTasksProvider.notifier).loadMore(),
              child: const Text(AppStrings.retry),
            ),
          ],
        ),
      );
    }
    if (!state.hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Center(
          child: Text(
            AppStrings.noMoreData,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return const SizedBox(height: AppSpacing.lg);
  }

  Future<void> _openFilterSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _FilterSheet(),
    );
  }

  int _activeFilterCount(TaskQuery query) {
    var count = 0;
    if (query.statuses.isNotEmpty) count++;
    if (query.categoryIds.isNotEmpty) count++;
    if (query.from != null || query.to != null) count++;
    if (query.repeatType != null) count++;
    if (query.sort != TaskSort.scheduledDesc) count++;
    return count;
  }

  String _filterSummary(TaskQuery query) {
    final parts = <String>[];
    if (query.statuses.isNotEmpty) {
      parts.add('状态：${query.statuses.map((status) => status.label).join('、')}');
    }
    if (query.categoryIds.isNotEmpty) {
      parts.add('分类：${query.categoryIds.length} 项');
    }
    if (query.from != null && query.to != null) {
      parts.add(
        '日期：${DateTimeUtils.formatDate(query.from!)} ~ '
        '${DateTimeUtils.formatDate(query.to!)}',
      );
    }
    if (query.repeatType != null) {
      parts.add('重复：${query.repeatType!.label}');
    }
    if (query.sort != TaskSort.scheduledDesc) {
      parts.add('排序：${query.sort.label}');
    }
    return parts.join('  ·  ');
  }
}

/// 筛选面板。
class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet();

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late Set<TaskStatus> _statuses;
  late Set<String> _categoryIds;
  late DateTime? _from;
  late DateTime? _to;
  late RepeatType? _repeatType;
  late TaskSort _sort;

  @override
  void initState() {
    super.initState();
    final query = ref.read(allTasksProvider).query;
    _statuses = Set<TaskStatus>.from(query.statuses);
    _categoryIds = Set<String>.from(query.categoryIds);
    _from = query.from;
    _to = query.to;
    _repeatType = query.repeatType;
    _sort = query.sort;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories =
        ref.watch(taskCategoriesProvider).value ?? const <TaskCategory>[];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.xl,
          right: AppSpacing.xl,
          top: AppSpacing.sm,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    AppStrings.filterStatus,
                    style: theme.textTheme.titleMedium,
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _statuses = <TaskStatus>{};
                        _categoryIds = <String>{};
                        _from = null;
                        _to = null;
                        _repeatType = null;
                        _sort = TaskSort.scheduledDesc;
                      });
                    },
                    child: const Text(AppStrings.reset),
                  ),
                ],
              ),
              Wrap(
                spacing: AppSpacing.sm,
                children: <Widget>[
                  for (final status in TaskStatus.values)
                    FilterChip(
                      label: Text(status.label),
                      selected: _statuses.contains(status),
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            _statuses.add(status);
                          } else {
                            _statuses.remove(status);
                          }
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Text('任务分类', style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: <Widget>[
                  for (final category in categories)
                    FilterChip(
                      label: Text(category.name),
                      selected: _categoryIds.contains(category.id),
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            _categoryIds.add(category.id);
                          } else {
                            _categoryIds.remove(category.id);
                          }
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(AppStrings.filterDate, style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickDateRange,
                      icon: const Icon(Icons.date_range_rounded, size: 18),
                      label: Text(
                        _from == null || _to == null
                            ? '选择日期范围'
                            : '${DateTimeUtils.formatDate(_from!)} ~ '
                                  '${DateTimeUtils.formatDate(_to!)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                      ),
                    ),
                  ),
                  if (_from != null) ...<Widget>[
                    const SizedBox(width: AppSpacing.sm),
                    IconButton(
                      tooltip: AppStrings.reset,
                      onPressed: () => setState(() {
                        _from = null;
                        _to = null;
                      }),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(AppStrings.filterRepeat, style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                children: <Widget>[
                  ChoiceChip(
                    label: const Text('全部'),
                    selected: _repeatType == null,
                    onSelected: (_) => setState(() => _repeatType = null),
                  ),
                  for (final type in RepeatType.values)
                    ChoiceChip(
                      label: Text(type.label),
                      selected: _repeatType == type,
                      onSelected: (_) => setState(() => _repeatType = type),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(AppStrings.filterSort, style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: <Widget>[
                  for (final sort in TaskSort.values)
                    ChoiceChip(
                      label: Text(sort.label),
                      selected: _sort == sort,
                      onSelected: (_) => setState(() => _sort = sort),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: () async {
                  await ref
                      .read(allTasksProvider.notifier)
                      .applyFilters(
                        statuses: _statuses,
                        categoryIds: _categoryIds,
                        from: _from,
                        to: _to,
                        repeatType: _repeatType,
                        sort: _sort,
                      );
                  if (context.mounted) Navigator.of(context).pop();
                },
                child: const Text(AppStrings.ok),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5),
      initialDateRange: _from != null && _to != null
          ? DateTimeRange(start: _from!, end: _to!)
          : null,
      helpText: AppStrings.filterDate,
      saveText: AppStrings.ok,
    );
    if (range == null) return;
    setState(() {
      _from = DateTime(range.start.year, range.start.month, range.start.day);
      _to = DateTime(
        range.end.year,
        range.end.month,
        range.end.day,
        23,
        59,
        59,
      );
    });
  }
}
