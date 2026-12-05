import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../../assets/data/models/asset.dart';
import '../../../tasks/data/models/task_definition.dart';
import '../../data/models/knowledge_attachment.dart';
import '../../data/models/knowledge_document.dart';
import '../../data/models/knowledge_tag.dart';
import '../widgets/knowledge_markdown_view.dart';

/// 知识文档详情。
class KnowledgeDetailPage extends ConsumerStatefulWidget {
  const KnowledgeDetailPage({super.key, required this.documentId});

  final String documentId;

  @override
  ConsumerState<KnowledgeDetailPage> createState() =>
      _KnowledgeDetailPageState();
}

class _KnowledgeDetailPageState extends ConsumerState<KnowledgeDetailPage> {
  KnowledgeDocument? _document;
  List<KnowledgeTag> _tags = const <KnowledgeTag>[];
  List<KnowledgeAttachment> _attachments = const <KnowledgeAttachment>[];
  List<Asset> _assets = const <Asset>[];
  List<TaskDefinition> _tasks = const <TaskDefinition>[];
  int _versionCount = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final service = ref.read(knowledgeDocumentServiceProvider);
      final document = await service.findById(widget.documentId);
      if (!mounted) return;
      if (document == null) {
        setState(() {
          _loading = false;
          _error = '文档不存在或已被删除';
        });
        return;
      }
      final tags = await ref
          .read(knowledgeTagDaoProvider)
          .tagsOfDocument(document.id);
      final attachments = await ref
          .read(knowledgeAttachmentServiceProvider)
          .listByDocument(document.id);
      final relations = ref.read(knowledgeRelationDaoProvider);
      final assetLinks = await relations.assetsOfDocument(document.id);
      final taskLinks = await relations.tasksOfDocument(document.id);
      final assets = <Asset>[];
      for (final link in assetLinks) {
        final asset = await ref
            .read(assetRepositoryProvider)
            .findById(link.targetId);
        if (asset != null) assets.add(asset);
      }
      final tasks = <TaskDefinition>[];
      for (final link in taskLinks) {
        final task = await ref
            .read(taskRepositoryProvider)
            .findDefinition(link.targetId);
        if (task != null) tasks.add(task);
      }
      final versions = await service.versions(document.id);
      await service.recordView(document.id);
      if (!mounted) return;
      setState(() {
        _document = document;
        _tags = tags;
        _attachments = attachments;
        _assets = assets;
        _tasks = tasks;
        _versionCount = versions.length;
        _loading = false;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '加载失败：$error';
      });
    }
  }

  Future<void> _toggleFavorite() async {
    final document = _document;
    if (document == null) return;
    await ref
        .read(knowledgeDocumentServiceProvider)
        .updateFlags(document.id, isFavorite: !document.isFavorite);
    await _load();
  }

  Future<void> _togglePin() async {
    final document = _document;
    if (document == null) return;
    await ref
        .read(knowledgeDocumentServiceProvider)
        .updateFlags(document.id, isPinned: !document.isPinned);
    await _load();
  }

  Future<void> _toggleAiAccess() async {
    final document = _document;
    if (document == null) return;
    if (!document.aiAccessEnabled) {
      final confirmed = await showConfirmDialog(
        context,
        title: '允许 AI 读取该文档',
        message:
            '开启后，AI 助手在回答问题时可检索该文档内容。'
            '请确认文档中不包含密钥、密码、验证码或其他认证凭据。',
        confirmText: '确认开启',
      );
      if (!confirmed) return;
    }
    await ref
        .read(knowledgeDocumentServiceProvider)
        .updateFlags(document.id, aiAccessEnabled: !document.aiAccessEnabled);
    await _load();
  }

  Future<void> _delete() async {
    final document = _document;
    if (document == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: '删除文档',
      message: '文档将被隐藏并从列表移除，当前设备上的历史版本仍会保留。',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    await ref.read(knowledgeDocumentServiceProvider).delete(document.id);
    if (!mounted) return;
    showAppSnack(context, '已删除');
    Navigator.of(context).pop(true);
  }

  Future<void> _linkAsset() async {
    final document = _document;
    if (document == null) return;
    final assets = await ref.read(assetRepositoryProvider).search(limit: 50);
    if (!mounted) return;
    if (assets.isEmpty) {
      showAppSnack(context, '还没有可关联的 IT 资产', isError: true);
      return;
    }
    final selected = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                '关联 IT 资产',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (final asset in assets)
              ListTile(
                leading: const Icon(Icons.dns_outlined),
                title: Text(asset.name),
                subtitle: Text(asset.assetType.label),
                enabled: !_assets.any((item) => item.id == asset.id),
                onTap: () => Navigator.of(sheetContext).pop(asset.id),
              ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    await ref
        .read(knowledgeRelationDaoProvider)
        .upsertAsset(documentId: document.id, assetId: selected);
    await _load();
  }

  Future<void> _linkTask() async {
    final document = _document;
    if (document == null) return;
    final tasks = await ref.read(taskRepositoryProvider).activeDefinitions();
    if (!mounted) return;
    if (tasks.isEmpty) {
      showAppSnack(context, '还没有可关联的运维任务', isError: true);
      return;
    }
    final selected = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                '关联运维任务',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (final task in tasks)
              ListTile(
                leading: const Icon(Icons.task_alt_rounded),
                title: Text(task.title),
                subtitle: Text(task.repeatLabel),
                enabled: !_tasks.any((item) => item.id == task.id),
                onTap: () => Navigator.of(sheetContext).pop(task.id),
              ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    await ref
        .read(knowledgeRelationDaoProvider)
        .upsertTask(documentId: document.id, taskId: selected);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final document = _document;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('知识详情'),
        actions: <Widget>[
          if (document != null) ...<Widget>[
            IconButton(
              tooltip: document.isFavorite ? '取消收藏' : '收藏',
              onPressed: _toggleFavorite,
              icon: Icon(
                document.isFavorite
                    ? Icons.star_rounded
                    : Icons.star_border_rounded,
              ),
            ),
            IconButton(
              tooltip: document.isPinned ? '取消置顶' : '置顶',
              onPressed: _togglePin,
              icon: Icon(
                document.isPinned
                    ? Icons.push_pin_rounded
                    : Icons.push_pin_outlined,
              ),
            ),
            PopupMenuButton<String>(
              onSelected: (value) async {
                switch (value) {
                  case 'edit':
                    final changed = await context.push<bool>(
                      RoutePath.knowledgeEditOf(document.id),
                    );
                    if (changed == true) await _load();
                  case 'versions':
                    await context.push(
                      RoutePath.knowledgeVersionsOf(document.id),
                    );
                    await _load();
                  case 'ai':
                    await _toggleAiAccess();
                  case 'asset':
                    await _linkAsset();
                  case 'task':
                    await _linkTask();
                  case 'copy':
                    await showCodeCopySheet(context, document.content);
                  case 'delete':
                    await _delete();
                }
              },
              itemBuilder: (context) => <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(value: 'edit', child: Text('编辑')),
                const PopupMenuItem<String>(
                  value: 'versions',
                  child: Text('历史版本'),
                ),
                PopupMenuItem<String>(
                  value: 'ai',
                  child: Text(
                    document.aiAccessEnabled ? '禁止 AI 读取' : '允许 AI 读取',
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'asset',
                  child: Text('关联资产'),
                ),
                const PopupMenuItem<String>(value: 'task', child: Text('关联任务')),
                const PopupMenuItem<String>(
                  value: 'copy',
                  child: Text('复制正文 / 代码块'),
                ),
                PopupMenuItem<String>(
                  value: 'delete',
                  child: Text(
                    '删除',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: _loading
          ? const LoadingView()
          : document == null
          ? ErrorState(message: _error ?? '文档不存在')
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              children: <Widget>[
                Text(
                  document.title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: <Widget>[
                    Chip(
                      label: Text(document.documentType.label),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text('v${document.revision}'),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text(
                        document.aiAccessEnabled ? 'AI 可读' : 'AI 不可读',
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (_versionCount > 0)
                      Chip(
                        label: Text('历史 $_versionCount'),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '更新于 ${DateTimeUtils.formatDateTime(document.updatedAt)}'
                  ' · 阅读 ${document.viewCount} 次',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (_tags.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    children: <Widget>[
                      for (final tag in _tags)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.secondaryContainer
                                .withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '# ${tag.name}',
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                    ],
                  ),
                ],
                const Divider(height: AppSpacing.xl),
                KnowledgeMarkdownView(content: document.content),
                if (_attachments.isNotEmpty) ...<Widget>[
                  const Divider(height: AppSpacing.xl),
                  Text('附件', style: theme.textTheme.titleSmall),
                  const SizedBox(height: AppSpacing.sm),
                  for (final attachment in _attachments)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.attach_file_rounded),
                      title: Text(attachment.name),
                      subtitle: Text(
                        attachment.file?.displaySize ?? '',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                ],
                if (_assets.isNotEmpty || _tasks.isNotEmpty) ...<Widget>[
                  const Divider(height: AppSpacing.xl),
                  Text('关联内容', style: theme.textTheme.titleSmall),
                  const SizedBox(height: AppSpacing.sm),
                  for (final asset in _assets)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.dns_outlined),
                      title: Text(asset.name),
                      subtitle: Text(asset.assetType.label),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () =>
                          context.push(RoutePath.assetDetailOf(asset.id)),
                    ),
                  for (final task in _tasks)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.task_alt_rounded),
                      title: Text(task.title),
                      subtitle: Text(task.repeatLabel),
                      onTap: () => context.push(RoutePath.taskEditOf(task.id)),
                    ),
                ],
                const SizedBox(height: AppSpacing.lg),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: document.content),
                    );
                    if (context.mounted) showAppSnack(context, '正文已复制');
                  },
                  icon: const Icon(Icons.copy_all_outlined, size: 18),
                  label: const Text('复制正文'),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '知识库中的命令与脚本仅作文档记录，应用不会自动执行。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
    );
  }
}
