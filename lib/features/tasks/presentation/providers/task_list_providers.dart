import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/models/repeat_type.dart';
import '../../data/models/snooze_option.dart';
import '../../data/models/task_instance.dart';
import '../../data/models/task_query.dart';
import '../../domain/services/pending_grouper.dart';

/// 待处理任务页状态。
class PendingTasksState {
  const PendingTasksState({
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.errorMessage,
    this.groups = const <PendingTaskGroup>[],
    this.stats = TaskStats.empty,
  });

  final bool isLoading;

  /// 是否正在加载更多（分页加载）。
  final bool isLoadingMore;

  /// 是否还有更多未展示的待处理记录。
  final bool hasMore;
  final String? errorMessage;
  final List<PendingTaskGroup> groups;
  final TaskStats stats;

  int get totalOpen =>
      groups.fold<int>(0, (sum, group) => sum + group.tasks.length);

  bool get isEmpty => !isLoading && errorMessage == null && groups.isEmpty;

  PendingTasksState copyWith({
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    String? Function()? errorMessage,
    List<PendingTaskGroup>? groups,
    TaskStats? stats,
  }) {
    return PendingTasksState(
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      groups: groups ?? this.groups,
      stats: stats ?? this.stats,
    );
  }
}

/// 待处理任务列表状态管理。
class PendingTasksNotifier extends Notifier<PendingTasksState> {
  /// 待处理列表单页容量，超出后通过「加载更多」继续查询。
  static const int _pageSize = 50;

  int _limit = _pageSize;

  @override
  PendingTasksState build() {
    Future<void>.microtask(refresh);
    return const PendingTasksState();
  }

  Future<void> refresh() async {
    final repository = ref.read(taskRepositoryProvider);
    try {
      // 多取一条用于判断是否还有更多。
      final instances = await repository.openInstances(limit: _limit + 1);
      final stats = await repository.stats();
      if (!ref.mounted) return;
      final hasMore = instances.length > _limit;
      final visible = hasMore ? instances.sublist(0, _limit) : instances;
      state = PendingTasksState(
        isLoading: false,
        hasMore: hasMore,
        groups: PendingGrouper.group(visible),
        stats: stats,
      );
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('加载待处理任务失败', error: error, stackTrace: stackTrace);
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        errorMessage: () => AppStrings.loadFailed,
      );
    }
  }

  /// 加载更多待处理记录。
  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoadingMore || state.isLoading) return;
    state = state.copyWith(isLoadingMore: true);
    _limit += _pageSize;
    await refresh();
  }
}

final NotifierProvider<PendingTasksNotifier, PendingTasksState>
pendingTasksProvider =
    NotifierProvider<PendingTasksNotifier, PendingTasksState>(
      PendingTasksNotifier.new,
    );

/// 全部任务列表状态。
class AllTasksState {
  const AllTasksState({
    this.isLoading = false,
    this.isLoadingMore = false,
    this.errorMessage,
    this.items = const <TaskInstance>[],
    this.query = const TaskQuery(),
    this.hasMore = true,
  });

  final bool isLoading;
  final bool isLoadingMore;
  final String? errorMessage;
  final List<TaskInstance> items;
  final TaskQuery query;
  final bool hasMore;

  bool get isEmpty => !isLoading && errorMessage == null && items.isEmpty;

  AllTasksState copyWith({
    bool? isLoading,
    bool? isLoadingMore,
    String? Function()? errorMessage,
    List<TaskInstance>? items,
    TaskQuery? query,
    bool? hasMore,
  }) {
    return AllTasksState(
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      items: items ?? this.items,
      query: query ?? this.query,
      hasMore: hasMore ?? this.hasMore,
    );
  }
}

/// 全部任务列表状态管理（数据库分页 + 搜索 + 筛选 + 排序）。
class AllTasksNotifier extends Notifier<AllTasksState> {
  bool _busy = false;

  @override
  AllTasksState build() {
    Future<void>.microtask(() => load(reset: true));
    return const AllTasksState(isLoading: true);
  }

  /// 重新加载第一页。
  Future<void> load({bool reset = true}) async {
    if (_busy) return;
    _busy = true;

    final baseQuery = state.query;
    final query = reset
        ? baseQuery.copyWith(offset: 0)
        : baseQuery.copyWith(offset: state.items.length);

    state = state.copyWith(
      isLoading: reset,
      isLoadingMore: !reset,
      errorMessage: () => null,
    );

    try {
      final repository = ref.read(taskRepositoryProvider);
      final page = await repository.page(query);
      final total = await repository.count(query);
      final items = reset ? page : <TaskInstance>[...state.items, ...page];
      if (!ref.mounted) return;
      state = AllTasksState(
        items: items,
        query: query,
        hasMore: items.length < total,
      );
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('加载全部任务失败', error: error, stackTrace: stackTrace);
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        errorMessage: () =>
            reset ? AppStrings.loadFailed : AppStrings.loadMoreFailed,
      );
    } finally {
      _busy = false;
    }
  }

  Future<void> refresh() => load(reset: true);

  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoading || state.isLoadingMore) return;
    await load(reset: false);
  }

  Future<void> setKeyword(String keyword) async {
    final normalized = keyword.trim();
    if (normalized == (state.query.keyword ?? '')) return;
    state = state.copyWith(
      query: state.query.copyWith(
        keyword: () => normalized.isEmpty ? null : normalized,
        offset: 0,
      ),
    );
    await load(reset: true);
  }

  /// 一次性应用筛选条件，避免多次重复查询。
  Future<void> applyFilters({
    required Set<TaskStatus> statuses,
    DateTime? from,
    DateTime? to,
    RepeatType? repeatType,
    required TaskSort sort,
  }) async {
    state = state.copyWith(
      query: state.query.copyWith(
        statuses: statuses,
        from: () => from,
        to: () => to,
        repeatType: () => repeatType,
        sort: sort,
        offset: 0,
      ),
    );
    await load(reset: true);
  }

  Future<void> resetFilters() async {
    final keyword = state.query.keyword;
    state = AllTasksState(
      isLoading: true,
      query: TaskQuery(keyword: keyword, limit: AppConstants.pageSize),
    );
    await load(reset: true);
  }
}

final NotifierProvider<AllTasksNotifier, AllTasksState> allTasksProvider =
    NotifierProvider<AllTasksNotifier, AllTasksState>(AllTasksNotifier.new);

/// 任务操作服务提供者，供页面直接调用。
final Provider<TaskActionController> taskActionControllerProvider =
    Provider<TaskActionController>((ref) => TaskActionController(ref));

/// 统一封装任务写操作，并在成功后刷新两个列表。
class TaskActionController {
  TaskActionController(this._ref);

  final Ref _ref;

  Future<void> _refreshAll() async {
    await _ref.read(pendingTasksProvider.notifier).refresh();
    // 全部任务列表存在缓存，失效后在下次展示时重新加载。
    _ref.invalidate(allTasksProvider);
  }

  /// 标记完成。
  Future<void> complete(String instanceId) async {
    await _ref.read(taskServiceProvider).completeInstance(instanceId);
    await _refreshAll();
  }

  /// 延迟提醒。
  Future<void> snooze(String instanceId, SnoozeOption option) async {
    await _ref.read(taskServiceProvider).snoozeInstance(instanceId, option);
    await _refreshAll();
  }

  /// 取消本次任务。
  Future<void> cancel(String instanceId) async {
    await _ref.read(taskServiceProvider).cancelInstance(instanceId);
    await _refreshAll();
  }

  /// 删除任务。
  Future<void> deleteTask(String taskId) async {
    await _ref.read(taskServiceProvider).deleteTask(taskId);
    await _refreshAll();
  }

  /// 停止重复。
  Future<void> stopRepeat(String taskId) async {
    await _ref.read(taskServiceProvider).stopRepeat(taskId);
    await _refreshAll();
  }

  /// 创建任务。
  Future<void> create({
    required String title,
    String? description,
    required DateTime reminderAt,
    required RepeatType repeatType,
    RepeatRule? repeatRule,
  }) async {
    await _ref
        .read(taskServiceProvider)
        .createTask(
          title: title,
          description: description,
          reminderAt: reminderAt,
          repeatType: repeatType,
          repeatRule: repeatRule,
        );
    await _refreshAll();
  }

  /// 修改任务。
  Future<void> update({
    required String taskId,
    required String title,
    String? description,
    required DateTime reminderAt,
    required RepeatType repeatType,
    RepeatRule? repeatRule,
  }) async {
    await _ref
        .read(taskServiceProvider)
        .updateTask(
          taskId: taskId,
          title: title,
          description: description,
          reminderAt: reminderAt,
          repeatType: repeatType,
          repeatRule: repeatRule,
        );
    await _refreshAll();
  }
}

/// 分页大小，供界面展示"每页 20 条"等提示。
const int kTaskPageSize = AppConstants.pageSize;
