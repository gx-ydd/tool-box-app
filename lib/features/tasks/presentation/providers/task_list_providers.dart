import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/models/repeat_type.dart';
import '../../data/models/snooze_option.dart';
import '../../data/models/task_definition.dart';
import '../../data/models/task_instance.dart';
import '../../data/models/task_query.dart';
import '../../domain/services/task_change_notifier.dart';
import '../../domain/services/task_generation_service.dart';
import '../../domain/services/task_grouping_service.dart';

/// 待处理任务页状态。
class PendingTasksState {
  const PendingTasksState({
    this.isLoading = true,
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.errorMessage,
    this.groups = const <TaskDateGroup>[],
    this.stats = TaskStats.empty,
  });

  final bool isLoading;

  /// 静默刷新中（保留旧数据，刷新按钮显示加载态）。
  final bool isRefreshing;

  /// 是否正在加载更多（分页加载）。
  final bool isLoadingMore;

  /// 是否还有更多未展示的待处理记录。
  final bool hasMore;
  final String? errorMessage;

  /// 按自然日分组后的任务列表。
  final List<TaskDateGroup> groups;
  final TaskStats stats;

  int get totalOpen => stats.totalOpen;

  int get loadedCount =>
      groups.fold<int>(0, (sum, group) => sum + group.tasks.length);

  bool get isEmpty => !isLoading && errorMessage == null && groups.isEmpty;

  PendingTasksState copyWith({
    bool? isLoading,
    bool? isRefreshing,
    bool? isLoadingMore,
    bool? hasMore,
    String? Function()? errorMessage,
    List<TaskDateGroup>? groups,
    TaskStats? stats,
  }) {
    return PendingTasksState(
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      groups: groups ?? this.groups,
      stats: stats ?? this.stats,
    );
  }
}

/// 待处理任务列表状态管理。
///
/// 数据来源始终是 SQLite：任务变更通知触发后重新查询，
/// 分组数量来自数据库统计，而不是当前已加载数量。
class PendingTasksNotifier extends Notifier<PendingTasksState> {
  int _limit = AppConstants.pendingPageSize;
  bool _busy = false;

  /// 刷新期间又有变更事件时置位，当前刷新结束后补一次，
  /// 避免「刚保存就返回、刷新被 _busy 挡掉」导致列表不更新。
  bool _pendingRefresh = false;

  @override
  PendingTasksState build() {
    final subscription = ref
        .watch(taskChangeNotifierProvider)
        .changes
        .listen((_) => refresh(silent: true));
    ref.onDispose(subscription.cancel);
    Future<void>.microtask(refresh);
    return const PendingTasksState();
  }

  /// 重新查询并分组。
  ///
  /// [silent] 为 `true` 时保留旧数据，仅显示刷新态；
  /// [syncReminders] 为 `true` 时先补齐周期记录并校准通知（用户主动刷新）。
  Future<void> refresh({
    bool silent = false,
    bool syncReminders = false,
  }) async {
    if (_busy) {
      _pendingRefresh = true;
      return;
    }
    _busy = true;
    if (!silent) {
      state = state.copyWith(
        isLoading: state.groups.isEmpty,
        isRefreshing: state.groups.isNotEmpty,
        errorMessage: () => null,
      );
    } else {
      state = state.copyWith(isRefreshing: true);
    }

    try {
      if (syncReminders) {
        // 幂等：不会重复创建周期记录或重复注册通知。
        await ref.read(taskServiceProvider).recoverOnStartup();
      }
      final repository = ref.read(taskRepositoryProvider);
      // 多取一条用于判断是否还有更多。
      final instances = await repository.openInstances(limit: _limit + 1);
      final stats = await repository.stats();
      final counts = await repository.countOpenByDay();
      if (!ref.mounted) return;

      final hasMore = instances.length > _limit;
      final visible = hasMore ? instances.sublist(0, _limit) : instances;
      state = PendingTasksState(
        isLoading: false,
        hasMore: hasMore,
        groups: ref
            .read(taskGroupingServiceProvider)
            .group(visible, counts: counts),
        stats: stats,
      );
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('加载待处理任务失败', error: error, stackTrace: stackTrace);
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        isRefreshing: false,
        isLoadingMore: false,
        errorMessage: () => AppStrings.loadFailed,
      );
    } finally {
      _busy = false;
      if (_pendingRefresh) {
        _pendingRefresh = false;
        if (ref.mounted) {
          Future<void>.microtask(() => refresh(silent: true));
        }
      }
    }
  }

  /// 加载更多待处理记录，跨页的同一日期会合并为同一分组。
  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoadingMore || state.isLoading) return;
    state = state.copyWith(isLoadingMore: true);
    _limit += AppConstants.pendingPageSize;
    await refresh(silent: true);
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
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.errorMessage,
    this.items = const <TaskInstance>[],
    this.query = const TaskQuery(),
    this.hasMore = true,
  });

  final bool isLoading;
  final bool isRefreshing;
  final bool isLoadingMore;
  final String? errorMessage;
  final List<TaskInstance> items;
  final TaskQuery query;
  final bool hasMore;

  bool get isEmpty => !isLoading && errorMessage == null && items.isEmpty;

  AllTasksState copyWith({
    bool? isLoading,
    bool? isRefreshing,
    bool? isLoadingMore,
    String? Function()? errorMessage,
    List<TaskInstance>? items,
    TaskQuery? query,
    bool? hasMore,
  }) {
    return AllTasksState(
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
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

  /// 与待处理列表同理：刷新期间的变更事件在当前刷新结束后补一次。
  bool _pendingRefresh = false;

  @override
  AllTasksState build() {
    final subscription = ref
        .watch(taskChangeNotifierProvider)
        .changes
        .listen((_) => load(reset: true));
    ref.onDispose(subscription.cancel);
    Future<void>.microtask(() => load(reset: true));
    return const AllTasksState(isLoading: true);
  }

  /// 重新加载第一页。
  Future<void> load({bool reset = true}) async {
    if (_busy) {
      if (reset) _pendingRefresh = true;
      return;
    }
    _busy = true;

    final baseQuery = state.query;
    final query = reset
        ? baseQuery.copyWith(offset: 0)
        : baseQuery.copyWith(offset: state.items.length);

    state = state.copyWith(
      isLoading: reset && state.items.isEmpty,
      isRefreshing: reset && state.items.isNotEmpty,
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
        isRefreshing: false,
        isLoadingMore: false,
        errorMessage: () =>
            reset ? AppStrings.loadFailed : AppStrings.loadMoreFailed,
      );
    } finally {
      _busy = false;
      if (_pendingRefresh) {
        _pendingRefresh = false;
        if (ref.mounted) {
          Future<void>.microtask(() => load(reset: true));
        }
      }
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
    Set<String> categoryIds = const <String>{},
    DateTime? from,
    DateTime? to,
    RepeatType? repeatType,
    required TaskSort sort,
  }) async {
    state = state.copyWith(
      query: state.query.copyWith(
        statuses: statuses,
        categoryIds: categoryIds,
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

/// 任务操作服务提供者，供页面与 AI 执行器直接调用。
final Provider<TaskActionController> taskActionControllerProvider =
    Provider<TaskActionController>((ref) => TaskActionController(ref));

/// 统一封装任务写操作。
///
/// 写操作成功后广播 [TaskChangeType]，由各列表自行重新查询数据库，
/// 避免页面之间各自维护数据副本。
class TaskActionController {
  TaskActionController(this._ref);

  final Ref _ref;

  TaskChangeNotifier get _notifier => _ref.read(taskChangeNotifierProvider);

  void _notify(TaskChangeType type, {Set<String> instanceIds = const {}}) {
    _notifier.notify(type, instanceIds: instanceIds);
  }

  /// 标记完成。
  Future<void> complete(String instanceId) async {
    await _ref.read(taskServiceProvider).completeInstance(instanceId);
    _notify(TaskChangeType.taskCompleted, instanceIds: <String>{instanceId});
  }

  /// 延迟提醒。
  Future<void> snooze(String instanceId, SnoozeOption option) async {
    await _ref.read(taskServiceProvider).snoozeInstance(instanceId, option);
    _notify(TaskChangeType.taskSnoozed, instanceIds: <String>{instanceId});
  }

  /// 取消本次任务。
  Future<void> cancel(String instanceId) async {
    await _ref.read(taskServiceProvider).cancelInstance(instanceId);
    _notify(TaskChangeType.taskUpdated, instanceIds: <String>{instanceId});
  }

  /// 删除任务。
  Future<void> deleteTask(String taskId) async {
    await _ref.read(taskServiceProvider).deleteTask(taskId);
    _notify(TaskChangeType.taskDeleted);
  }

  /// 停止重复。
  Future<void> stopRepeat(String taskId) async {
    await _ref.read(taskServiceProvider).stopRepeat(taskId);
    _notify(TaskChangeType.taskUpdated);
  }

  /// 创建任务。
  Future<TaskDefinition> create({
    required String title,
    String? description,
    required DateTime reminderAt,
    required RepeatType repeatType,
    RepeatRule? repeatRule,
    String categoryId = 'other',
    DateTime? expiresAt,
    int? advanceReminderDays,
  }) async {
    final definition = await _ref
        .read(taskServiceProvider)
        .createTask(
          title: title,
          description: description,
          reminderAt: reminderAt,
          repeatType: repeatType,
          repeatRule: repeatRule,
          categoryId: categoryId,
          expiresAt: expiresAt,
          advanceReminderDays: advanceReminderDays,
        );
    _notify(TaskChangeType.taskCreated);
    return definition;
  }

  /// 修改任务。
  Future<void> update({
    required String taskId,
    required String title,
    String? description,
    required DateTime reminderAt,
    required RepeatType repeatType,
    RepeatRule? repeatRule,
    String? categoryId,
    DateTime? expiresAt,
    int? advanceReminderDays,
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
          categoryId: categoryId,
          expiresAt: expiresAt,
          advanceReminderDays: advanceReminderDays,
        );
    _notify(TaskChangeType.taskUpdated);
  }

  /// 生成下次待办。
  Future<GeneratedTaskResult> generateNext({
    required String sourceInstanceId,
    required DateTime reminderAt,
    DateTime? expiresAt,
    int? advanceReminderDays,
    bool completeSource = false,
    bool allowDuplicate = false,
  }) async {
    final result = await _ref
        .read(taskGenerationServiceProvider)
        .generate(
          sourceInstanceId: sourceInstanceId,
          reminderAt: reminderAt,
          expiresAt: expiresAt,
          advanceReminderDays: advanceReminderDays,
          completeSource: completeSource,
          allowDuplicate: allowDuplicate,
        );
    if (completeSource) {
      _notify(
        TaskChangeType.taskCompleted,
        instanceIds: <String>{sourceInstanceId},
      );
    }
    _notify(
      TaskChangeType.nextTaskCreated,
      instanceIds: <String>{result.instance.id},
    );
    return result;
  }

  /// 刷新全部分类相关数据（分类变更后调用）。
  void notifyCategoryChanged() {
    _ref.invalidate(taskCategoriesProvider);
    _ref.invalidate(enabledTaskCategoriesProvider);
    _notify(TaskChangeType.categoryUpdated);
  }
}

/// 分页大小，供界面展示"每页 20 条"等提示。
const int kTaskPageSize = AppConstants.pageSize;
