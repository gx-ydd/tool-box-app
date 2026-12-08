import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/localization/l10n_context.dart';
import '../../../../core/registry/feature_descriptor.dart';
import '../../../../core/registry/feature_localization.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../widgets/feature_icon.dart';

/// 更多工具：所有已注册可用工具的搜索、分类浏览与添加/移除入口。
///
/// 添加与移除直接写入 `tool_favorites`，返回工作页即生效；
/// 点击工具主体可直接使用该工具，不要求先添加到工作页。
class MoreToolsPage extends ConsumerStatefulWidget {
  const MoreToolsPage({super.key});

  @override
  ConsumerState<MoreToolsPage> createState() => _MoreToolsPageState();
}

class _MoreToolsPageState extends ConsumerState<MoreToolsPage> {
  final TextEditingController _search = TextEditingController();

  List<FeatureEntry> _entries = const <FeatureEntry>[];
  final Set<String> _busy = <String>{};
  bool _loading = true;
  String? _error;
  String _keyword = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final entries = await ref
          .read(workspaceShortcutServiceProvider)
          .catalog();
      if (!mounted) return;
      setState(() {
        _entries = entries;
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

  Future<void> _toggle(FeatureEntry entry) async {
    if (_busy.contains(entry.moduleId)) return;
    setState(() => _busy.add(entry.moduleId));
    try {
      final service = ref.read(workspaceShortcutServiceProvider);
      final bool added;
      if (entry.isFavorite) {
        await service.remove(entry.moduleId);
        added = false;
      } else {
        added = await service.add(entry.moduleId);
      }
      if (!mounted) return;
      setState(() {
        _entries = <FeatureEntry>[
          for (final item in _entries)
            if (item.moduleId == entry.moduleId)
              item.copyWith(isFavorite: added)
            else
              item,
        ];
      });
      showAppSnack(
        context,
        added
            ? context.l10n.workspaceToolAddedTip
            : context.l10n.workspaceToolRemovedTip,
      );
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    } finally {
      if (mounted) setState(() => _busy.remove(entry.moduleId));
    }
  }

  Future<void> _open(FeatureEntry entry) async {
    try {
      await ref.read(toolPreferenceServiceProvider).recordUsage(entry.moduleId);
    } on AppException {
      // 使用统计失败不影响打开工具。
    }
    if (!mounted) return;
    await context.push(entry.descriptor.route);
  }

  /// 按当前语言显示名称、描述与关键词过滤。
  ///
  /// 关键词里保留了英文技术别名（`json`、`ssl`、`totp`…），
  /// 因此切到英文后仍可按技术名搜索。
  List<FeatureEntry> _visible(AppLocalizations l10n) {
    final keyword = _keyword.trim().toLowerCase();
    if (keyword.isEmpty) return _entries;
    return _entries
        .where((entry) {
          final descriptor = entry.descriptor;
          if (descriptor.displayName(l10n).toLowerCase().contains(keyword)) {
            return true;
          }
          if (descriptor
              .displayDescription(l10n)
              .toLowerCase()
              .contains(keyword)) {
            return true;
          }
          return descriptor.keywords.any(
            (word) => word.toLowerCase().contains(keyword),
          );
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final addedCount = _entries.where((entry) => entry.isFavorite).length;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.moreToolsTitle),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: Center(
              child: Text(
                l10n.moreToolsAddedCount(addedCount),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: l10n.moreToolsSearchHint,
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _search.clear();
                          setState(() => _keyword = '');
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
              ),
              onChanged: (value) => setState(() => _keyword = value),
            ),
          ),
          Expanded(child: _buildBody(l10n)),
        ],
      ),
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    if (_loading) return LoadingView(message: l10n.moreToolsLoading);
    if (_error != null) {
      return ErrorState(message: _error!, onRetry: _load);
    }
    final visible = _visible(l10n);
    if (visible.isEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: _keyword.trim().isEmpty
            ? l10n.moreToolsEmptyTitle
            : l10n.moreToolsNoMatchTitle,
        message: _keyword.trim().isEmpty
            ? l10n.moreToolsEmptyMessage
            : l10n.moreToolsNoMatchMessage,
      );
    }
    final byGroup = <FeatureGroup, List<FeatureEntry>>{};
    for (final group in FeatureGroup.values) {
      final list =
          visible
              .where((entry) => entry.descriptor.group == group)
              .toList(growable: false)
            ..sort(
              (a, b) =>
                  a.descriptor.sortOrder.compareTo(b.descriptor.sortOrder),
            );
      if (list.isNotEmpty) byGroup[group] = list;
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: <Widget>[
        for (final group in byGroup.keys) ...<Widget>[
          _GroupHeader(
            label: localizedFeatureGroup(group, l10n),
            count: byGroup[group]!.length,
          ),
          for (final entry in byGroup[group]!)
            _ToolRow(
              entry: entry,
              busy: _busy.contains(entry.moduleId),
              onOpen: () => _open(entry),
              onToggle: () => _toggle(entry),
            ),
        ],
      ],
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.xs),
      child: Row(
        children: <Widget>[
          Text(label, style: theme.textTheme.titleSmall),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolRow extends StatelessWidget {
  const _ToolRow({
    required this.entry,
    required this.busy,
    required this.onOpen,
    required this.onToggle,
  });

  final FeatureEntry entry;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final descriptor = entry.descriptor;
    final added = entry.isFavorite;
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ListTile(
        leading: Icon(
          featureIconOf(descriptor.iconKey),
          color: descriptor.isSensitive
              ? theme.colorScheme.error
              : theme.colorScheme.primary,
        ),
        title: Row(
          children: <Widget>[
            Flexible(
              child: Text(
                descriptor.displayName(l10n),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (descriptor.requiresNetwork)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(Icons.wifi_rounded, size: 13),
              ),
            if (descriptor.isSensitive)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(
                  Icons.lock_outline_rounded,
                  size: 13,
                  color: theme.colorScheme.error,
                ),
              ),
          ],
        ),
        subtitle: Text(
          descriptor.displayDescription(l10n),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
        onTap: onOpen,
        trailing: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : TextButton(
                onPressed: onToggle,
                child: Text(
                  added ? l10n.toolRemove : l10n.toolAdd,
                  style: TextStyle(
                    color: added
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.primary,
                  ),
                ),
              ),
      ),
    );
  }
}
