import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/mfa_category.dart';

/// MFA 分类管理。
class MfaCategoriesPage extends ConsumerStatefulWidget {
  const MfaCategoriesPage({super.key});

  @override
  ConsumerState<MfaCategoriesPage> createState() => _MfaCategoriesPageState();
}

class _MfaCategoriesPageState extends ConsumerState<MfaCategoriesPage> {
  List<MfaCategory> _categories = const <MfaCategory>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final categories = await ref.read(mfaCategoryServiceProvider).all();
    if (!mounted) return;
    setState(() {
      _categories = categories;
      _loading = false;
    });
  }

  Future<String?> _promptName({String? initial}) async {
    final controller = TextEditingController(text: initial ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(initial == null ? '新增分类' : '重命名分类'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: '分类名称'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _create() async {
    final name = await _promptName();
    if (name == null || name.isEmpty) return;
    try {
      await ref.read(mfaCategoryServiceProvider).create(name: name);
      await _load();
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _rename(MfaCategory category) async {
    final name = await _promptName(initial: category.name);
    if (name == null || name.isEmpty) return;
    try {
      await ref
          .read(mfaCategoryServiceProvider)
          .update(id: category.id, name: name);
      await _load();
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _toggle(MfaCategory category, bool enabled) async {
    try {
      await ref
          .read(mfaCategoryServiceProvider)
          .setEnabled(category.id, enabled);
      await _load();
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _delete(MfaCategory category) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '删除分类',
      message: '删除分类前需要把其中的账号移动到其他分类。确认删除「${category.name}」？',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(mfaCategoryServiceProvider).delete(category.id);
      await _load();
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MFA 分类'),
        actions: <Widget>[
          IconButton(
            tooltip: '新增分类',
            onPressed: _create,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              itemCount: _categories.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final category = _categories[index];
                return ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(category.name),
                  subtitle: category.isSystem ? const Text('内置分类') : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Switch(
                        value: category.isEnabled,
                        onChanged: category.isOther
                            ? null
                            : (value) => _toggle(category, value),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'rename') _rename(category);
                          if (value == 'delete') _delete(category);
                        },
                        itemBuilder: (context) => <PopupMenuEntry<String>>[
                          const PopupMenuItem<String>(
                            value: 'rename',
                            child: Text('重命名'),
                          ),
                          PopupMenuItem<String>(
                            value: 'delete',
                            enabled: !category.isSystem,
                            child: const Text('删除'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
