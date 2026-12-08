import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/localization/l10n_context.dart';
import '../../../../core/registry/feature_descriptor.dart';
import '../../../../core/registry/feature_localization.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../providers/workspace_providers.dart';
import '../widgets/feature_icon.dart';

/// Tab 2：工作。
///
/// 只展示用户已添加到「我的工具」的入口，不再自动展开全部工具；
/// 全部工具统一通过「更多工具」页面访问，因此工作页长度只取决于用户添加的数量。
class WorkspacePage extends ConsumerStatefulWidget {
  const WorkspacePage({super.key});

  @override
  ConsumerState<WorkspacePage> createState() => _WorkspacePageState();
}

class _WorkspacePageState extends ConsumerState<WorkspacePage> {
  bool _editing = false;

  Future<void> _refresh() async {
    ref.invalidate(workspaceOverviewProvider);
    ref.invalidate(workspaceShortcutsProvider);
    ref.invalidate(workspaceCatalogProvider);
    ref.invalidate(workspaceTrimHintProvider);
    await ref.read(workspaceShortcutsProvider.future);
  }

  Future<void> _openFeature(FeatureDescriptor descriptor) async {
    // 记录使用（只统计次数，不记录任何输入内容）。
    try {
      await ref
          .read(toolPreferenceServiceProvider)
          .recordUsage(descriptor.moduleId);
    } on AppException {
      // 使用统计失败不影响打开工具。
    }
    if (!mounted) return;
    switch (descriptor.route) {
      case RoutePath.pending:
      case RoutePath.knowledge:
      case RoutePath.workspace:
        context.go(descriptor.route);
      default:
        await context.push(descriptor.route);
        if (!mounted) return;
        await _refresh();
    }
  }

  Future<void> _openMoreTools() async {
    await context.push(RoutePath.moreTools);
    if (!mounted) return;
    await _refresh();
  }

  Future<void> _removeShortcut(FeatureEntry entry) async {
    try {
      await ref.read(workspaceShortcutServiceProvider).remove(entry.moduleId);
      await _refresh();
      if (!mounted) return;
      showAppSnack(context, context.l10n.workspaceToolRemovedTip);
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _reorder(List<FeatureEntry> entries, int from, int to) async {
    if (from == to) return;
    final ids = entries.map((item) => item.moduleId).toList();
    final item = ids.removeAt(from);
    ids.insert(to.clamp(0, ids.length), item);
    try {
      await ref.read(workspaceShortcutServiceProvider).reorder(ids);
      await _refresh();
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _resetLayout() async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.workspaceRestoreDefault,
      message: l10n.workspaceRestoreDefaultConfirm,
      confirmText: l10n.workspaceRestoreDefault,
      destructive: true,
    );
    if (!confirmed) return;
    await ref.read(workspaceShortcutServiceProvider).resetToDefaults();
    if (!mounted) return;
    setState(() => _editing = false);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final overview = ref.watch(workspaceOverviewProvider);
    final shortcuts = ref.watch(workspaceShortcutsProvider);
    final trimHint = ref.watch(workspaceTrimHintProvider);
    final settings = ref.watch(appSettingsServiceProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.workspaceTitle),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.workspaceMoreTools,
            onPressed: _openMoreTools,
            icon: const Icon(Icons.widgets_outlined),
          ),
          IconButton(
            tooltip: l10n.settingsTitle,
            onPressed: () async {
              await context.push(RoutePath.settings);
              await _refresh();
            },
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            120,
          ),
          children: <Widget>[
            if (settings.workspaceShowOverview) ...<Widget>[
              overview.when(
                data: (value) => _OverviewRow(overview: value),
                loading: () => const SizedBox(height: 76, child: LoadingView()),
                error: (error, _) => ErrorState(
                  message: l10n.workspaceOverviewFailed,
                  onRetry: () => ref.invalidate(workspaceOverviewProvider),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            _SectionHeader(
              title: l10n.workspaceMyTools,
              // 编辑模式下一律保留「完成」按钮，避免清空全部入口后困在编辑态。
              trailing: _editing || !(shortcuts.value?.isEmpty ?? true)
                  ? TextButton(
                      onPressed: () => setState(() => _editing = !_editing),
                      child: Text(
                        _editing ? l10n.commonDone : l10n.workspaceEditTools,
                      ),
                    )
                  : null,
            ),
            if (_editing)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(
                  l10n.workspaceEditHint,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            shortcuts.when(
              data: (entries) => _ToolGrid(
                entries: entries,
                editing: _editing,
                onOpen: _openFeature,
                onRemove: _removeShortcut,
                onReorder: (from, to) => _reorder(entries, from, to),
                onMore: _openMoreTools,
              ),
              loading: () => const SizedBox(height: 180, child: LoadingView()),
              error: (error, _) => ErrorState(
                message: l10n.workspaceToolsFailed,
                onRetry: () => ref.invalidate(workspaceShortcutsProvider),
              ),
            ),
            if (trimHint.value == true)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.md),
                child: Text(
                  l10n.workspaceTooManyHint,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (_editing) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              Center(
                child: TextButton.icon(
                  onPressed: _resetLayout,
                  icon: const Icon(Icons.restart_alt_rounded, size: 16),
                  label: Text(l10n.workspaceRestoreDefault),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 四列工具宫格，末位固定为「更多工具」入口。
class _ToolGrid extends StatelessWidget {
  const _ToolGrid({
    required this.entries,
    required this.editing,
    required this.onOpen,
    required this.onRemove,
    required this.onReorder,
    required this.onMore,
  });

  final List<FeatureEntry> entries;
  final bool editing;
  final void Function(FeatureDescriptor descriptor) onOpen;
  final Future<void> Function(FeatureEntry entry) onRemove;
  final void Function(int from, int to) onReorder;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final total = entries.length + 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (entries.isEmpty && !editing)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.3,
              ),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.workspaceNoToolsTitle,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.workspaceNoToolsMessage,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        if (entries.isEmpty && !editing) const SizedBox(height: AppSpacing.md),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: AppConstants.workspaceGridColumns,
            crossAxisSpacing: AppSpacing.sm,
            mainAxisSpacing: AppSpacing.sm,
            // 固定高度而不是固定宽高比：窄屏与系统字体放大时仍能容纳图标 + 两行名称。
            mainAxisExtent: 84,
          ),
          itemCount: total,
          itemBuilder: (context, index) {
            if (index >= entries.length) {
              return _AddMoreTile(onTap: onMore);
            }
            final entry = entries[index];
            final tile = _ShortcutTile(
              entry: entry,
              editing: editing,
              onTap: editing ? null : () => onOpen(entry.descriptor),
              onRemove: () => onRemove(entry),
            );
            if (!editing) return tile;
            return DragTarget<int>(
              onWillAcceptWithDetails: (details) => details.data != index,
              onAcceptWithDetails: (details) => onReorder(details.data, index),
              builder: (context, candidate, rejected) {
                return LongPressDraggable<int>(
                  data: index,
                  feedback: Material(
                    color: Colors.transparent,
                    child: SizedBox(
                      width: 76,
                      height: 84,
                      child: Opacity(
                        opacity: 0.9,
                        child: _ShortcutTile(
                          entry: entry,
                          editing: false,
                          onTap: null,
                          onRemove: null,
                        ),
                      ),
                    ),
                  ),
                  childWhenDragging: Opacity(opacity: 0.35, child: tile),
                  child: tile,
                );
              },
            );
          },
        ),
      ],
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.entry,
    required this.editing,
    required this.onTap,
    required this.onRemove,
  });

  final FeatureEntry entry;
  final bool editing;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final descriptor = entry.descriptor;
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Container(
            width: double.infinity,
            height: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.35,
              ),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  featureIconOf(descriptor.iconKey),
                  size: 22,
                  color: descriptor.isSensitive
                      ? theme.colorScheme.error
                      : theme.colorScheme.primary,
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: Text(
                    descriptor.displayName(l10n),
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w500,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (editing && onRemove != null)
            // 徽标保持在格子内部：GridView 默认裁剪溢出内容，负偏移会被切掉。
            Positioned(
              right: 2,
              top: 2,
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.error,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.remove_rounded,
                    size: 14,
                    color: theme.colorScheme.onError,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddMoreTile extends StatelessWidget {
  const _AddMoreTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: theme.colorScheme.outlineVariant,
            style: BorderStyle.solid,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              Icons.add_rounded,
              size: 22,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 6),
            Flexible(
              child: Text(
                context.l10n.workspaceMoreTools,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 紧凑业务概览：IT 资产数量、即将到期数量、逾期任务数量。
class _OverviewRow extends StatelessWidget {
  const _OverviewRow({required this.overview});

  final WorkspaceOverview overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    Widget cell(
      String label,
      int value,
      IconData icon,
      Color color,
      VoidCallback onTap,
    ) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.3,
              ),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(icon, size: 14, color: color),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '$value',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: <Widget>[
        cell(
          l10n.workspaceAssets,
          overview.assetTotal,
          Icons.inventory_2_outlined,
          theme.colorScheme.primary,
          () => context.push(RoutePath.assets),
        ),
        const SizedBox(width: AppSpacing.sm),
        cell(
          l10n.workspaceExpiringSoon,
          overview.assetExpiringSoon,
          Icons.event_busy_outlined,
          Colors.orange,
          () => context.push(RoutePath.assets),
        ),
        const SizedBox(width: AppSpacing.sm),
        cell(
          l10n.workspaceOverdue,
          overview.overdue,
          Icons.warning_amber_rounded,
          theme.colorScheme.error,
          () => context.go(RoutePath.pending),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          Text(title, style: theme.textTheme.titleSmall),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}
