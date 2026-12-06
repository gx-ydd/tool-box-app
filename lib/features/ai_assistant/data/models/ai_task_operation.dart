import 'dart:convert';

import '../../../../core/utils/date_time_utils.dart';

/// AI 可执行的任务操作类型。
enum AiOperationType {
  createTask('create_task', '新增任务'),
  updateTask('update_task', '修改任务'),
  deleteTask('delete_task', '删除任务'),
  completeTask('complete_task', '标记完成'),
  snoozeTask('snooze_task', '延迟提醒'),
  createNextTask('create_next_task', '生成下次待办'),
  completeAndCreateNext('complete_and_create_next', '完成并生成下次待办'),
  batchCreateTasks('batch_create_tasks', '批量新增任务'),
  batchDeleteTasks('batch_delete_tasks', '批量删除任务'),
  createKnowledge('create_knowledge', '新增知识文档'),
  updateKnowledge('update_knowledge', '修改知识文档'),
  deleteKnowledge('delete_knowledge', '删除知识文档'),
  createTaskFromKnowledge('create_task_from_knowledge', '从知识创建任务'),
  linkKnowledgeToAsset('link_knowledge_to_asset', '关联知识到资产'),
  linkKnowledgeToTask('link_knowledge_to_task', '关联知识到任务');

  const AiOperationType(this.wire, this.label);

  final String wire;
  final String label;

  static AiOperationType fromWire(String? value) {
    return AiOperationType.values.firstWhere(
      (type) => type.wire == value,
      orElse: () => AiOperationType.createTask,
    );
  }

  bool get isBatch =>
      this == AiOperationType.batchCreateTasks ||
      this == AiOperationType.batchDeleteTasks;
}

/// 操作计划状态。
enum AiOperationStatus {
  pendingConfirmation('pending_confirmation', '待确认'),
  executing('executing', '执行中'),
  success('success', '已执行'),
  failed('failed', '执行失败'),
  cancelled('cancelled', '已取消'),
  expired('expired', '已过期');

  const AiOperationStatus(this.wire, this.label);

  final String wire;
  final String label;

  static AiOperationStatus fromWire(String? value) {
    return AiOperationStatus.values.firstWhere(
      (status) => status.wire == value,
      orElse: () => AiOperationStatus.pendingConfirmation,
    );
  }

  bool get isTerminal =>
      this == AiOperationStatus.success ||
      this == AiOperationStatus.cancelled ||
      this == AiOperationStatus.expired;
}

/// AI 操作计划：由 `prepare_*` 工具生成，用户在界面上确认后才会真正执行。
///
/// 记录保存于 `ai_task_operations` 表，`request_payload` 为结构化参数，
/// `result_payload` 为执行结果摘要，均不包含 API Key 等敏感信息。
class AiTaskOperation {
  const AiTaskOperation({
    required this.id,
    required this.type,
    required this.requestPayload,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.sessionId,
    this.messageId,
    this.resultPayload,
    this.targetTaskId,
    this.targetTaskInstanceId,
    this.errorMessage,
    this.confirmedAt,
    this.executedAt,
  });

  final String id;
  final String? sessionId;
  final String? messageId;
  final AiOperationType type;
  final Map<String, dynamic> requestPayload;
  final Map<String, dynamic>? resultPayload;
  final AiOperationStatus status;
  final String? targetTaskId;
  final String? targetTaskInstanceId;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime? confirmedAt;
  final DateTime? executedAt;
  final DateTime expiresAt;

  bool isExpiredAt(DateTime now) =>
      status == AiOperationStatus.expired || now.isAfter(expiresAt);

  /// 是否仍可被确认执行。
  bool canExecuteAt(DateTime now) =>
      status == AiOperationStatus.pendingConfirmation && !isExpiredAt(now);

  /// 需要「执行记录版本」快照的操作类型。
  static const Set<AiOperationType> instanceSnapshotTypes = <AiOperationType>{
    AiOperationType.updateTask,
    AiOperationType.deleteTask,
    AiOperationType.completeTask,
    AiOperationType.snoozeTask,
    AiOperationType.createNextTask,
    AiOperationType.completeAndCreateNext,
  };

  /// 需要「任务定义版本」快照的操作类型。
  ///
  /// 修改整个周期、停止重复、软删除都会改动任务定义，必须同时校验定义版本，
  /// 否则用户在执行前改了标题/周期/分类，计划会基于旧定义覆盖新数据。
  static const Set<AiOperationType> definitionSnapshotTypes = <AiOperationType>{
    AiOperationType.updateTask,
    AiOperationType.deleteTask,
    AiOperationType.createNextTask,
    AiOperationType.completeAndCreateNext,
  };

  bool get needsInstanceSnapshot => instanceSnapshotTypes.contains(type);

  /// 删除方式为「仅取消本次」时不改动任务定义，无需定义快照。
  bool get needsDefinitionSnapshot {
    if (!definitionSnapshotTypes.contains(type)) return false;
    if (type == AiOperationType.updateTask) {
      return (requestPayload['scope'] as String?) == 'series';
    }
    if (type == AiOperationType.deleteTask) {
      return ((requestPayload['mode'] as String?) ?? 'cancel') != 'cancel';
    }
    return true;
  }

  /// 计划是否带有执行所需的版本快照。
  ///
  /// 历史版本生成的操作计划可能没有快照；这类计划不允许静默跳过校验，
  /// 必须过期并让用户重新发起。
  bool get hasRequiredSnapshot {
    // 批量删除：快照在每条目标上，而不是计划顶层。
    if (type == AiOperationType.batchDeleteTasks) {
      final items = requestPayload['items'];
      if (items is! List || items.isEmpty) return false;
      for (final item in items) {
        if (item is! Map) return false;
        if (item['target_updated_at'] is! int) return false;
      }
      return true;
    }
    if (needsInstanceSnapshot && requestPayload['target_updated_at'] is! int) {
      return false;
    }
    if (needsDefinitionSnapshot &&
        requestPayload['target_task_updated_at'] is! int) {
      return false;
    }
    return true;
  }

  /// 任务标题（用于卡片标题）。
  String get title {
    final value = requestPayload['title'];
    if (value is String && value.isNotEmpty) return value;
    final tasks = requestPayload['tasks'];
    if (tasks is List && tasks.isNotEmpty) {
      return '${tasks.length} 条任务';
    }
    final instanceIds = requestPayload['instance_ids'];
    if (instanceIds is List) return '${instanceIds.length} 条任务';
    final source = requestPayload['title_snapshot'];
    if (source is String) return source;
    return type.label;
  }

  AiTaskOperation copyWith({
    AiOperationStatus? status,
    Map<String, dynamic>? resultPayload,
    String? errorMessage,
    String? Function()? targetTaskId,
    String? Function()? targetTaskInstanceId,
    DateTime? confirmedAt,
    DateTime? executedAt,
  }) {
    return AiTaskOperation(
      id: id,
      sessionId: sessionId,
      messageId: messageId,
      type: type,
      requestPayload: requestPayload,
      resultPayload: resultPayload ?? this.resultPayload,
      status: status ?? this.status,
      targetTaskId: targetTaskId != null ? targetTaskId() : this.targetTaskId,
      targetTaskInstanceId: targetTaskInstanceId != null
          ? targetTaskInstanceId()
          : this.targetTaskInstanceId,
      errorMessage: errorMessage,
      createdAt: createdAt,
      confirmedAt: confirmedAt ?? this.confirmedAt,
      executedAt: executedAt ?? this.executedAt,
      expiresAt: expiresAt,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'session_id': sessionId,
      'message_id': messageId,
      'operation_type': type.wire,
      'request_payload': jsonEncode(requestPayload),
      'result_payload': resultPayload == null
          ? null
          : jsonEncode(resultPayload),
      'status': status.wire,
      'target_task_id': targetTaskId,
      'target_task_instance_id': targetTaskInstanceId,
      'error_message': errorMessage,
      'created_at': DateTimeUtils.toUtcMs(createdAt),
      'confirmed_at': confirmedAt == null
          ? null
          : DateTimeUtils.toUtcMs(confirmedAt!),
      'executed_at': executedAt == null
          ? null
          : DateTimeUtils.toUtcMs(executedAt!),
      'expires_at': DateTimeUtils.toUtcMs(expiresAt),
    };
  }

  factory AiTaskOperation.fromMap(Map<String, Object?> map) {
    Map<String, dynamic> decode(Object? raw) {
      if (raw is! String || raw.isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    }

    final confirmedAtMs = map['confirmed_at'] as int?;
    final executedAtMs = map['executed_at'] as int?;
    final resultRaw = map['result_payload'];
    return AiTaskOperation(
      id: map['id'] as String,
      sessionId: map['session_id'] as String?,
      messageId: map['message_id'] as String?,
      type: AiOperationType.fromWire(map['operation_type'] as String?),
      requestPayload: decode(map['request_payload']),
      resultPayload: resultRaw == null ? null : decode(resultRaw),
      status: AiOperationStatus.fromWire(map['status'] as String?),
      targetTaskId: map['target_task_id'] as String?,
      targetTaskInstanceId: map['target_task_instance_id'] as String?,
      errorMessage: map['error_message'] as String?,
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      confirmedAt: confirmedAtMs == null
          ? null
          : DateTimeUtils.fromUtcMs(confirmedAtMs),
      executedAt: executedAtMs == null
          ? null
          : DateTimeUtils.fromUtcMs(executedAtMs),
      expiresAt: DateTimeUtils.fromUtcMs(map['expires_at'] as int),
    );
  }
}
