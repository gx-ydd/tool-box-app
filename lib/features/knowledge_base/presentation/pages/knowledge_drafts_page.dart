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
import '../../data/models/knowledge_version.dart';

/// 知识草稿列表。
///
/// 草稿由编辑页自动保存产生，这里只做「继续编辑 / 删除草稿」，
/// 不会把草稿当成正式文档，也不参与全文检索与统计。
class KnowledgeDraftsPage extends ConsumerStatefulWidget {
  const KnowledgeDraftsPage({super.key});

  @override
  ConsumerState<KnowledgeDraftsPage> createState() =>
      _KnowledgeDraftsPageState();
}

class _KnowledgeDraftsPageState extends ConsumerState<KnowledgeDraftsPage> {
  List<KnowledgeDraft> _drafts = const <KnowledgeDraft>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final drafts = await ref.read(knowledgeDraftDaoProvider).listAll();
      if (!mounted) return;
      setState(() {
        // 空草稿不计入列表，避免用户看到一条空白记录。
        _drafts = drafts
            .where((draft) => !draft.isEmpty)
            .toList(growable: false);
        _loading = false;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _resume(KnowledgeDraft draft) async {
    final target = Uri(
      path: RoutePath.knowledgeNew,
      queryParameters: <String, String>{'draft': draft.id},
    ).toString();
    final saved = await context.push<bool>(target);
    if (!mounted) return;
    if (saved == true) await _load();
  }

  Future<void> _delete(KnowledgeDraft draft) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '删除草稿',
      message: '仅删除这条未保存的编辑内容，不影响已经保存的知识文档。',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    await ref.read(knowledgeDraftDaoProvider).delete(draft.id);
    if (!mounted) return;
    showAppSnack(context, '草稿已删除');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.knowledgeDrafts)),
      body: _buildBody(theme),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_loading) return const LoadingView(message: '正在加载草稿…');
    if (_error != null) return ErrorState(message: _error!, onRetry: _load);
    if (_drafts.isEmpty) {
      return const EmptyState(
        icon: Icons.drafts_outlined,
        title: '没有未保存的草稿',
        message: '编辑文档时每 5 秒自动保存一次草稿，退出后可在这里继续',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        itemCount: _drafts.length,
        itemBuilder: (context, index) {
          final draft = _drafts[index];
          return Card(
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: ListTile(
              leading: const Icon(Icons.drafts_outlined),
              title: Text(
                draft.title.trim().isEmpty ? '(未命名草稿)' : draft.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${draft.documentType.label} · '
                '${DateTimeUtils.formatShortDateTime(draft.updatedAt)}',
                style: theme.textTheme.bodySmall,
              ),
              onTap: () => _resume(draft),
              trailing: IconButton(
                tooltip: '删除草稿',
                onPressed: () => _delete(draft),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ),
          );
        },
      ),
    );
  }
}
