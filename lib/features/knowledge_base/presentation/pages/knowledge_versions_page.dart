import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/knowledge_document.dart';
import '../../data/models/knowledge_version.dart';
import '../widgets/knowledge_markdown_view.dart';

/// 知识文档历史版本列表与恢复。
class KnowledgeVersionsPage extends ConsumerStatefulWidget {
  const KnowledgeVersionsPage({super.key, required this.documentId});

  final String documentId;

  @override
  ConsumerState<KnowledgeVersionsPage> createState() =>
      _KnowledgeVersionsPageState();
}

class _KnowledgeVersionsPageState extends ConsumerState<KnowledgeVersionsPage> {
  KnowledgeDocument? _document;
  List<KnowledgeVersion> _versions = const <KnowledgeVersion>[];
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
      final versions = await service.versions(widget.documentId);
      if (!mounted) return;
      setState(() {
        _document = document;
        _versions = versions;
        _loading = false;
        _error = document == null ? '文档不存在' : null;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _viewVersion(KnowledgeVersion version) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.85,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'v${version.versionNumber} · ${version.titleSnapshot}',
                      style: Theme.of(sheetContext).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${DateTimeUtils.formatDateTime(version.createdAt)}'
                      ' · ${version.sourceType.label}',
                      style: Theme.of(sheetContext).textTheme.bodySmall,
                    ),
                    if (version.changeSummary != null) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        version.changeSummary!,
                        style: Theme.of(sheetContext).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: KnowledgeMarkdownView(
                    content: version.contentSnapshot,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _restore(version);
                    },
                    child: const Text('恢复到此版本'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _restore(KnowledgeVersion version) async {
    final document = _document;
    if (document == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: '恢复历史版本',
      message:
          '恢复会以 v${version.versionNumber} 的内容创建一个新版本（v${document.revision + 1}），'
          '原有版本不会被删除。恢复不会自动开启 AI 读取权限。',
      confirmText: '恢复',
    );
    if (!confirmed) return;
    try {
      await ref
          .read(knowledgeDocumentServiceProvider)
          .restoreVersion(document: document, version: version);
      if (!mounted) return;
      showAppSnack(context, '已恢复为新版本');
      await _load();
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('历史版本')),
      body: _loading
          ? const LoadingView()
          : _error != null
          ? ErrorState(message: _error!)
          : _versions.isEmpty
          ? const EmptyState(
              icon: Icons.history_rounded,
              title: '暂无历史版本',
              message: '每次正式保存后都会生成一个版本',
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              itemCount: _versions.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final version = _versions[index];
                final isCurrent =
                    _document != null &&
                    version.versionNumber == _document!.revision;
                return ListTile(
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: isCurrent
                        ? theme.colorScheme.primary
                        : theme.colorScheme.surfaceContainerHighest,
                    child: Text(
                      '${version.versionNumber}',
                      style: TextStyle(
                        fontSize: 12,
                        color: isCurrent
                            ? theme.colorScheme.onPrimary
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  title: Text(
                    version.titleSnapshot,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${DateTimeUtils.formatDateTime(version.createdAt)}'
                    ' · ${version.sourceType.label}'
                    '${version.changeSummary == null ? '' : ' · ${version.changeSummary}'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  trailing: isCurrent
                      ? Chip(
                          label: const Text('当前'),
                          visualDensity: VisualDensity.compact,
                          labelStyle: theme.textTheme.labelSmall,
                        )
                      : const Icon(Icons.chevron_right_rounded),
                  onTap: () => _viewVersion(version),
                );
              },
            ),
    );
  }
}
