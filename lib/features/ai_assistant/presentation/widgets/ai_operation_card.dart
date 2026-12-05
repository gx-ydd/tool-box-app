import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../data/models/ai_task_operation.dart';

/// AI 原生业务确认卡片。
///
/// 内容完全来自本地结构化数据（`ai_task_operations.request_payload`），
/// 不解析模型输出的 Markdown 文本，避免模型描述与实际执行不一致。
class AiOperationCard extends StatelessWidget {
  const AiOperationCard({
    super.key,
    required this.operation,
    required this.executing,
    required this.onConfirm,
    required this.onCancel,
  });

  final AiTaskOperation operation;
  final bool executing;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  bool get _pending =>
      operation.status == AiOperationStatus.pendingConfirmation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final failed = operation.status == AiOperationStatus.failed;
    final success = operation.status == AiOperationStatus.success;
    final accent = failed
        ? theme.colorScheme.error
        : success
        ? TaskStatusColors.of(context).completed
        : theme.colorScheme.primary;

    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: accent.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.bolt_rounded, size: 16, color: accent),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  operation.type.label,
                  style: theme.textTheme.titleSmall?.copyWith(color: accent),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _statusLabel,
                  style: theme.textTheme.labelSmall?.copyWith(color: accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ..._buildLines(context),
          if (operation.errorMessage != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              operation.errorMessage!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          if (success && operation.resultPayload != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${operation.resultPayload!['message'] ?? '已执行'}'
              '${operation.resultPayload!['reminder_text'] == null ? '' : '：${operation.resultPayload!['reminder_text']}'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: TaskStatusColors.of(context).completed,
              ),
            ),
          ],
          if (_pending) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: executing ? null : onCancel,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(40),
                    ),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: FilledButton(
                    onPressed: executing ? null : onConfirm,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(40),
                    ),
                    child: executing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('确认执行'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String get _statusLabel {
    if (executing) return '执行中';
    return operation.status.label;
  }

  List<Widget> _buildLines(BuildContext context) {
    final theme = Theme.of(context);
    final payload = operation.requestPayload;
    final rows = <({String label, String value})>[];

    void add(String label, Object? value) {
      if (value == null) return;
      final text = value.toString().trim();
      if (text.isEmpty) return;
      rows.add((label: label, value: text));
    }

    final type = operation.type;

    if (type == AiOperationType.createTask) {
      add('任务标题', payload['title']);
      add('任务分类', payload['category_name']);
      add('提醒时间', payload['reminder_text'] ?? payload['reminder_at']);
      add('提醒策略', payload['strategy_label']);
      add('重复方式', _repeatLabel(payload['repeat_type']));
      add('实际到期', payload['expires_at']);
    } else if (type == AiOperationType.updateTask) {
      final changes = payload['changes'];
      final before = payload['before'];
      if (changes is Map<String, dynamic>) {
        if (changes['title'] != null) add('标题', changes['title']);
        if (changes['description'] != null) add('描述', changes['description']);
        if (changes['category_name'] != null) {
          add('分类', changes['category_name']);
        }
        if (changes['reminder_text'] != null) {
          final oldText = before is Map ? before['reminder_text'] : null;
          add('提醒时间', '${oldText ?? ''} → ${changes['reminder_text']}');
        }
        if (changes['repeat_type'] != null) {
          add('重复方式', _repeatLabel(changes['repeat_type']));
        }
        if (changes['expires_at'] != null) {
          add('实际到期', changes['expires_at']);
        }
      }
      add('修改范围', payload['scope'] == 'series' ? '当前及后续周期' : '仅本次');
    } else if (type == AiOperationType.deleteTask) {
      add('任务标题', payload['title']);
      add('任务分类', payload['category_name']);
      add('提醒时间', payload['reminder_text']);
      add('当前状态', payload['status']);
      add('删除范围', _deleteModeLabel(payload['mode']));
    } else if (type == AiOperationType.completeTask) {
      add('任务标题', payload['title']);
      add('任务分类', payload['category_name']);
      add('提醒时间', payload['reminder_text']);
    } else if (type == AiOperationType.snoozeTask) {
      add('任务标题', payload['title']);
      add('延迟选项', payload['option_label']);
      add('新提醒时间', payload['reminder_text']);
    } else if (type == AiOperationType.createNextTask ||
        type == AiOperationType.completeAndCreateNext) {
      add('任务标题', payload['title']);
      add('任务分类', payload['category_name']);
      add('提醒策略', payload['strategy_label']);
      add('下一次提醒', payload['reminder_text']);
      add('实际到期', payload['expires_at']);
    } else if (type == AiOperationType.batchCreateTasks) {
      final tasks = payload['tasks'];
      if (tasks is List) {
        add('任务数量', '${tasks.length} 条');
        for (var index = 0; index < tasks.length && index < 5; index++) {
          final item = tasks[index];
          if (item is Map<String, dynamic>) {
            add(
              '${index + 1}. ${item['title'] ?? ''}',
              '${item['category_name'] ?? ''} · ${item['reminder_text'] ?? ''}',
            );
          }
        }
        if (tasks.length > 5) add('…', '另有 ${tasks.length - 5} 条');
      }
    } else if (type == AiOperationType.batchDeleteTasks) {
      final items = payload['items'];
      if (items is List) {
        add('任务数量', '${items.length} 条');
        for (var index = 0; index < items.length && index < 5; index++) {
          final item = items[index];
          if (item is Map<String, dynamic>) {
            add(
              '${index + 1}. ${item['title'] ?? ''}',
              '${item['reminder_text'] ?? ''}',
            );
          }
        }
        if (items.length > 5) add('…', '另有 ${items.length - 5} 条');
      }
      add('删除范围', _deleteModeLabel(payload['mode']));
    } else if (type == AiOperationType.createKnowledge) {
      final preview = _mapOf(payload['preview']);
      add('文档标题', preview['title']);
      add('分类', preview['category'] ?? preview['category_id']);
      add('文档类型', preview['type']);
      add('标签', _joinList(preview['tags']));
      add('AI 读取', preview['ai_access_enabled'] == true ? '允许' : '不允许');
      add('正文摘要', _excerpt(preview['content']));
    } else if (type == AiOperationType.updateKnowledge) {
      final preview = _mapOf(payload['preview']);
      final currentTitle = payload['current_title'];
      add(
        '文档标题',
        currentTitle != null && currentTitle != preview['title']
            ? '$currentTitle → ${preview['title']}'
            : preview['title'],
      );
      add('分类', payload['category_name'] ?? preview['category_id']);
      add('新摘要', preview['summary']);
      add('标签', _joinList(preview['tags']));
      add('正文预览', _excerpt(preview['content']));
      add(
        '基准版本',
        payload['base_revision'] == null
            ? null
            : 'v${payload['base_revision']}',
      );
    } else if (type == AiOperationType.deleteKnowledge) {
      add('文档标题', payload['title']);
      add(
        '当前版本',
        payload['revision'] == null ? null : 'v${payload['revision']}',
      );
      add('删除方式', '软删除（历史版本保留）');
    } else if (type == AiOperationType.createTaskFromKnowledge) {
      add('来源文档', payload['document_title']);
      add('任务标题', payload['title']);
      add('提醒时间', payload['reminder_text']);
      add('任务描述', payload['description']);
    } else if (type == AiOperationType.linkKnowledgeToAsset) {
      add('知识文档', payload['document_title']);
      add('关联资产', payload['asset_id']);
      add('关联类型', _relationLabel(payload['relation_type']));
      add('说明', payload['description']);
    } else if (type == AiOperationType.linkKnowledgeToTask) {
      add('知识文档', payload['document_title']);
      add('关联任务', payload['task_title'] ?? payload['task_id']);
      add('关联类型', _relationLabel(payload['relation_type']));
      add('说明', payload['description']);
    }

    return <Widget>[
      for (final row in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 76,
                child: Text(
                  row.label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                child: Text(row.value, style: theme.textTheme.bodySmall),
              ),
            ],
          ),
        ),
    ];
  }

  static String _repeatLabel(Object? value) {
    switch (value) {
      case 'weekly':
        return '每周';
      case 'monthly':
        return '每月';
      default:
        return '不重复';
    }
  }

  static String _deleteModeLabel(Object? value) {
    switch (value) {
      case 'stop_repeat':
        return '停止后续周期任务';
      case 'soft_delete':
        return '删除任务定义并保留历史';
      default:
        return '取消本次任务';
    }
  }

  static Map<String, dynamic> _mapOf(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return value.cast<String, dynamic>();
    return const <String, dynamic>{};
  }

  static String? _joinList(Object? value) {
    if (value is List) {
      final items = value
          .map((item) => '$item'.trim())
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
      return items.isEmpty ? null : items.join('、');
    }
    final text = value?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  /// 正文只展示片段，避免确认卡片变成一整篇文档。
  static String? _excerpt(Object? value, {int maxLength = 120}) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return null;
    final singleLine = text.replaceAll(RegExp(r'\s+'), ' ');
    if (singleLine.length <= maxLength) return singleLine;
    return '${singleLine.substring(0, maxLength)}…';
  }

  static String _relationLabel(Object? value) {
    switch (value) {
      case 'maintenance':
        return '维护手册';
      case 'deployment':
        return '部署记录';
      case 'incident':
        return '故障处理';
      case 'runbook':
        return '操作手册';
      case 'follow_up':
        return '后续跟进';
      case 'other':
        return '其他';
      default:
        return '参考引用';
    }
  }
}
