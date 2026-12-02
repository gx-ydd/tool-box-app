import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../tasks/data/models/repeat_type.dart';
import '../../../tasks/data/models/task_category.dart';
import '../../../tasks/data/models/task_definition.dart';
import '../../../tasks/data/repositories/task_repository.dart';
import '../../../tasks/domain/services/reminder_strategy_service.dart';
import '../../../tasks/domain/services/task_change_notifier.dart';
import '../../../tasks/domain/services/task_category_service.dart';
import '../../../tasks/domain/services/task_service.dart';
import '../../data/models/asset.dart';
import '../../data/models/asset_task_link.dart';
import '../../data/models/asset_type.dart';
import '../../data/repositories/asset_repository.dart';

/// 续费提醒任务计划（用户确认前展示）。
class RenewalTaskPlan {
  const RenewalTaskPlan({
    required this.title,
    required this.description,
    required this.categoryId,
    required this.reminderAt,
    required this.expiresAt,
    required this.advanceDays,
    this.existingTaskId,
  });

  final String title;
  final String description;
  final String categoryId;
  final DateTime reminderAt;
  final DateTime expiresAt;
  final int advanceDays;

  /// 已存在的未完成续费提醒任务 ID（存在时不应重复创建）。
  final String? existingTaskId;

  bool get hasExisting => existingTaskId != null;
}

/// 资产与运维任务联动。
///
/// 规则：
/// - 只依据**真实到期时间**生成提醒，不用分类默认策略伪造到期日；
/// - 一个资产同一时间只保留一个未完成的续费提醒任务；
/// - 任务与资产通过 `asset_task_links` 关联，删除任务不级联删除资产。
class AssetTaskLinkService {
  AssetTaskLinkService({
    required TaskService taskService,
    required TaskRepository taskRepository,
    required AssetRepository assetRepository,
    required TaskCategoryService categoryService,
    required ReminderStrategyService reminderStrategy,
    TaskChangeNotifier? changeNotifier,
    DateTime Function()? clock,
  }) : _taskService = taskService,
       _taskRepository = taskRepository,
       _assetRepository = assetRepository,
       _categoryService = categoryService,
       _reminderStrategy = reminderStrategy,
       _changeNotifier = changeNotifier,
       _clock = clock ?? DateTime.now;

  final TaskService _taskService;
  final TaskRepository _taskRepository;
  final AssetRepository _assetRepository;
  final TaskCategoryService _categoryService;
  final ReminderStrategyService _reminderStrategy;
  final TaskChangeNotifier? _changeNotifier;
  final DateTime Function() _clock;

  /// 查找该资产尚未完成的续费提醒任务。
  Future<TaskDefinition?> findPendingRenewalTask(Asset asset) async {
    final links = await _assetRepository.linksOf(asset.id);
    for (final link in links) {
      if (link.linkType != AssetTaskLink.typeRenewal) continue;
      final definition = await _taskRepository.findDefinition(link.taskId);
      if (definition == null || definition.isDeleted) continue;
      final instances = await _taskRepository.historyOfTask(definition.id);
      final hasOpen = instances.any((instance) => instance.isOpen);
      if (hasOpen) return definition;
    }
    return null;
  }

  /// 计算续费提醒计划，供确认弹窗展示。
  ///
  /// [reminderAt] 为用户手动指定的提醒时间；不传则按
  /// 「到期时间 - 提前天数 + 分类默认时分」计算。
  Future<RenewalTaskPlan> buildPlan(
    Asset asset, {
    DateTime? reminderAt,
    int? advanceDays,
  }) async {
    final expiresAt = asset.expiresAt?.toLocal();
    if (expiresAt == null) {
      throw const AppException(
        AppErrorType.validation,
        '该资产没有真实到期时间，请先填写到期时间再生成续费提醒',
      );
    }

    final categoryId =
        asset.assetType.renewalCategoryId ?? TaskCategory.otherId;
    final category = await _categoryService.find(categoryId);
    final days = (advanceDays ?? asset.advanceReminderDays).clamp(0, 365);

    final computed =
        reminderAt ??
        _reminderStrategy.reminderForExpiry(
          expiresAt: expiresAt,
          advanceDays: days,
          hour: category?.defaultReminderHour ?? 9,
          minute: category?.defaultReminderMinute ?? 0,
        );

    if (!computed.isAfter(_clock())) {
      throw AppException(
        AppErrorType.validation,
        '按提前 $days 天计算的提醒时间（${DateTimeUtils.formatDateTime(computed)}）已过，'
        '请手动调整提醒时间',
      );
    }

    final existing = await findPendingRenewalTask(asset);
    return RenewalTaskPlan(
      title: _buildTitle(asset),
      description: _buildDescription(asset, expiresAt, days),
      categoryId: category?.id ?? TaskCategory.otherId,
      reminderAt: computed,
      expiresAt: expiresAt,
      advanceDays: days,
      existingTaskId: existing?.id,
    );
  }

  /// 创建续费提醒任务并建立关联。
  ///
  /// 已存在未完成的续费提醒时直接返回该任务，避免重复创建。
  Future<TaskDefinition> createRenewalTask(
    Asset asset, {
    DateTime? reminderAt,
    int? advanceDays,
  }) async {
    final plan = await buildPlan(
      asset,
      reminderAt: reminderAt,
      advanceDays: advanceDays,
    );
    final existingId = plan.existingTaskId;
    if (existingId != null) {
      final existing = await _taskRepository.findDefinition(existingId);
      if (existing != null) return existing;
    }

    final definition = await _taskService.createTask(
      title: plan.title,
      description: plan.description,
      reminderAt: plan.reminderAt,
      repeatType: RepeatType.none,
      categoryId: plan.categoryId,
      expiresAt: plan.expiresAt,
      advanceReminderDays: plan.advanceDays,
    );

    await _assetRepository.linkTask(
      assetId: asset.id,
      taskId: definition.id,
      now: _clock(),
    );
    // 通知待处理/全部任务页面重新查询 SQLite。
    _changeNotifier?.notify(TaskChangeType.taskCreated);
    return definition;
  }

  String _buildTitle(Asset asset) {
    final suffix = switch (asset.assetType) {
      AssetType.sslCertificate => '证书更换提醒',
      AssetType.domain => '域名续费提醒',
      AssetType.softwareLicense => '授权续费提醒',
      _ => '续费提醒',
    };
    return '${asset.name} $suffix';
  }

  String _buildDescription(Asset asset, DateTime expiresAt, int advanceDays) {
    final buffer = StringBuffer()
      ..writeln('资产：${asset.name}（${asset.assetType.label}）');
    if (asset.provider != null) {
      buffer.write('厂商：${asset.provider}');
      if (asset.region != null) buffer.write('｜地域：${asset.region}');
      if (asset.externalId != null) buffer.write('｜实例：${asset.externalId}');
      buffer.writeln();
    }
    if (asset.publicIp != null) buffer.writeln('公网 IP：${asset.publicIp}');
    buffer
      ..writeln('真实到期时间：${DateTimeUtils.formatDate(expiresAt)}')
      ..writeln('提前 $advanceDays 天提醒')
      ..write('由资产识别自动创建，请以控制台实际到期时间为准');
    return buffer.toString();
  }
}
