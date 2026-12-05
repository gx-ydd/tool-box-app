import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/knowledge_category.dart';

/// 多级知识分类管理。
class KnowledgeCategoryManagePage extends ConsumerStatefulWidget {
  const KnowledgeCategoryManagePage({super.key});

  @override
  ConsumerState<KnowledgeCategoryManagePage> createState() =>
      _KnowledgeCategoryManagePageState();
}

class _KnowledgeCategoryManagePageState
    extends ConsumerState<KnowledgeCategoryManagePage> {
  List<KnowledgeCategoryNode> _tree = const <KnowledgeCategoryNode>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final tree = await ref.read(knowledgeCategoryServiceProvider).tree();
      if (!mounted) return;
      setState(() {
        _tree = tree;
        _loading = false;
        _error = null;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<({String name, String? description})?> _promptCategory({
    String? initialName,
    String? initialDescription,
  }) async {
    final nameController = TextEditingController(text: initialName ?? '');
    final descController = TextEditingController(
      text: initialDescription ?? '',
    );
    final result = await showDialog<({String name, String? description})>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(initialName == null ? '新增分类' : '编辑分类'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: '分类名称'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: descController,
              decoration: const InputDecoration(labelText: '说明（可选）'),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop((
              name: nameController.text.trim(),
              description: descController.text.trim().isEmpty
                  ? null
                  : descController.text.trim(),
            )),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    nameController.dispose();
    descController.dispose();
    return result;
  }

  Future<void> _create(String? parentId) async {
    final data = await _promptCategory();
    if (data == null || data.name.isEmpty) return;
    try {
      await ref
          .read(knowledgeCategoryServiceProvider)
          .create(
            parentId: parentId,
            name: data.name,
            description: data.description,
          );
      await _load();
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _rename(KnowledgeCategory category) async {
    final data = await _promptCategory(
      initialName: category.name,
      initialDescription: category.description,
    );
    if (data == null || data.name.isEmpty) return;
    try {
      await ref
          .read(knowledgeCategoryServiceProvider)
          .update(
            id: category.id,
            name: data.name,
            description: data.description,
          );
      await _load();
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _move(KnowledgeCategory category) async {
    final flat = await ref.read(knowledgeCategoryServiceProvider).flat();
    if (!mounted) return;
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.7,
          child: ListView(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  '移动到',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.home_outlined),
                title: const Text('顶层（根分类）'),
                onTap: () => Navigator.of(sheetContext).pop('__root__'),
              ),
              for (final item in flat)
                if (item.id != category.id)
                  ListTile(
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(item.name),
                    subtitle: item.parentId == null ? const Text('一级分类') : null,
                    onTap: () => Navigator.of(sheetContext).pop(item.id),
                  ),
            ],
          ),
        ),
      ),
    );
    if (selected == null) return;
    try {
      await ref
          .read(knowledgeCategoryServiceProvider)
          .move(
            id: category.id,
            newParentId: selected == '__root__' ? null : selected,
          );
      await _load();
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _toggle(KnowledgeCategory category, bool enabled) async {
    try {
      await ref
          .read(knowledgeCategoryServiceProvider)
          .setEnabled(category.id, enabled);
      await _load();
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _delete(KnowledgeCategory category) async {
    final impact = await ref
        .read(knowledgeCategoryServiceProvider)
        .impactOf(category.id);
    if (!impact.canDelete) {
      if (mounted) {
        showAppSnack(context, impact.blockReason ?? '该分类不能删除', isError: true);
      }
      return;
    }
    String? migrateToId;
    if (impact.needsMigration) {
      final flat = await ref.read(knowledgeCategoryServiceProvider).flat();
      if (!mounted) return;
      final selected = await showModalBottomSheet<String>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  '该分类下有 ${impact.documentCount} 篇文档、'
                  '${impact.childCount} 个子分类，请选择迁移目标',
                  style: Theme.of(sheetContext).textTheme.bodyMedium,
                ),
              ),
              for (final item in flat)
                if (item.id != category.id)
                  ListTile(
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(item.name),
                    onTap: () => Navigator.of(sheetContext).pop(item.id),
                  ),
            ],
          ),
        ),
      );
      if (selected == null) return;
      migrateToId = selected;
    }
    if (!mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: '删除分类',
      message: impact.needsMigration
          ? '文档与子分类将迁移到所选分类，确认删除「${category.name}」？'
          : '确认删除分类「${category.name}」？',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      final result = await ref
          .read(knowledgeCategoryServiceProvider)
          .delete(id: category.id, migrateToId: migrateToId);
      await _load();
      if (mounted) {
        showAppSnack(
          context,
          '已删除，迁移 ${result.migratedDocuments} 篇文档、'
          '${result.migratedChildren} 个子分类',
        );
      }
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  List<KnowledgeCategoryNode> get _flattened {
    final result = <KnowledgeCategoryNode>[];
    void walk(List<KnowledgeCategoryNode> nodes) {
      for (final node in nodes) {
        result.add(node);
        walk(node.children);
      }
    }

    walk(_tree);
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('知识分类管理'),
        actions: <Widget>[
          IconButton(
            tooltip: '新增一级分类',
            onPressed: () => _create(null),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : _error != null
          ? ErrorState(message: _error!, onRetry: _load)
          : _tree.isEmpty
          ? EmptyState(
              icon: Icons.account_tree_outlined,
              title: '还没有分类',
              message: '最多支持 ${AppConstants.maxKnowledgeCategoryDepth} 级分类',
              actionLabel: '新增分类',
              onAction: () => _create(null),
            )
          : ListView(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.sm,
                  ),
                  child: Text(
                    '最多 ${AppConstants.maxKnowledgeCategoryDepth} 级；'
                    '不能把分类移动到自己的子分类下。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                for (final node in _flattened) _buildTile(context, node),
              ],
            ),
    );
  }

  Widget _buildTile(BuildContext context, KnowledgeCategoryNode node) {
    final theme = Theme.of(context);
    final category = node.category;
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.lg + (node.depth - 1) * 20,
        right: AppSpacing.sm,
      ),
      child: ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          node.hasChildren ? Icons.folder_open_outlined : Icons.folder_outlined,
          size: 20,
        ),
        title: Row(
          children: <Widget>[
            Flexible(
              child: Text(
                category.name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: category.isEnabled ? null : theme.disabledColor,
                ),
              ),
            ),
            if (category.isSystem)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                  '内置',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Text(
          '${node.totalDocumentCount} 篇 · 第 ${node.depth} 级',
          style: theme.textTheme.labelSmall,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconButton(
              tooltip: '新增子分类',
              visualDensity: VisualDensity.compact,
              onPressed: node.depth >= AppConstants.maxKnowledgeCategoryDepth
                  ? null
                  : () => _create(category.id),
              icon: const Icon(Icons.add_rounded, size: 18),
            ),
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'rename':
                    _rename(category);
                  case 'move':
                    _move(category);
                  case 'toggle':
                    _toggle(category, !category.isEnabled);
                  case 'delete':
                    _delete(category);
                }
              },
              itemBuilder: (context) => <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                  value: 'rename',
                  child: Text('重命名'),
                ),
                const PopupMenuItem<String>(value: 'move', child: Text('移动')),
                PopupMenuItem<String>(
                  value: 'toggle',
                  enabled: !category.isOther,
                  child: Text(category.isEnabled ? '停用' : '启用'),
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
        ),
      ),
    );
  }
}
