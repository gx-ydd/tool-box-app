import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../data/models/asset_draft.dart';
import '../providers/asset_scan_controller.dart';
import '../widgets/asset_form_sheet.dart';
import '../widgets/asset_type_icon.dart';

/// 识别结果预览与导入页。
///
/// 所有字段都可在导入前修改；默认只为勾选的资产创建记录。
class AssetReviewPage extends ConsumerWidget {
  const AssetReviewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(assetScanControllerProvider);
    final notifier = ref.read(assetScanControllerProvider.notifier);
    final drafts = state.drafts;

    if (drafts.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text(AppStrings.assetReviewTitle)),
        body: const Center(child: Text('没有可导入的资产')),
      );
    }

    final selected = state.selectedCount;
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.assetReviewTitle),
        actions: <Widget>[
          TextButton(
            onPressed: state.importing
                ? null
                : () => notifier.setAllSelected(selected != drafts.length),
            child: Text(selected == drafts.length ? '取消全选' : '全选'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: <Widget>[
          _SummaryBanner(
            total: drafts.length,
            selected: selected,
            needReview: drafts.where((item) => item.needsReview).length,
            warnings: state.warnings,
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Column(
              children: <Widget>[
                SwitchListTile.adaptive(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  value: state.createRenewalTasks,
                  onChanged: notifier.setCreateRenewalTasks,
                  title: const Text(AppStrings.assetCreateRenewalTask),
                  subtitle: const Text('按真实到期时间与提前天数生成单次提醒任务'),
                ),
                const Divider(height: 1),
                SwitchListTile.adaptive(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  value: state.allowDuplicateCreation,
                  onChanged: notifier.setAllowDuplicateCreation,
                  title: const Text(AppStrings.assetAllowDuplicate),
                  subtitle: const Text('默认跳过同名同 IP 但无实例 ID 的资产'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          for (final draft in drafts)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _DraftCard(
                draft: draft,
                onToggle: () => notifier.toggleSelected(draft.localId),
                onEdit: () => _edit(context, notifier, draft),
                onRemove: () => notifier.removeDraft(draft.localId),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (state.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Text(
                    state.errorMessage!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              FilledButton(
                onPressed: selected == 0 || state.importing
                    ? null
                    : () => _import(context, ref, notifier),
                child: state.importing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text('${AppStrings.assetImportAction}（$selected）'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    AssetScanController notifier,
    AssetDraft draft,
  ) async {
    final result = await showAssetFormSheet(
      context,
      initial: AssetFormResult(
        name: draft.name,
        assetType: draft.assetType,
        provider: draft.provider,
        accountKey: draft.accountKey,
        externalId: draft.externalId,
        region: draft.region,
        publicIp: draft.publicIp,
        privateIp: draft.privateIp,
        billingType: draft.billingType,
        expiresAt: draft.expiresAt,
        advanceReminderDays: draft.advanceReminderDays,
      ),
      title: '修正识别结果',
    );
    if (result == null) return;
    notifier.updateDraft(
      draft.copyWith(
        name: result.name,
        assetType: result.assetType,
        provider: () => result.provider,
        accountKey: result.accountKey ?? '',
        externalId: () => result.externalId,
        region: () => result.region,
        publicIp: () => result.publicIp,
        privateIp: () => result.privateIp,
        billingType: () => result.billingType,
        expiresAt: () => result.expiresAt,
        advanceReminderDays: result.advanceReminderDays,
      ),
    );
  }

  Future<void> _import(
    BuildContext context,
    WidgetRef ref,
    AssetScanController notifier,
  ) async {
    final outcome = await notifier.importSelected();
    if (!context.mounted) return;
    if (outcome == null) {
      final message = ref.read(assetScanControllerProvider).errorMessage;
      showAppSnack(
        context,
        message ?? AppStrings.operationFailed,
        isError: true,
      );
      return;
    }
    await _showResult(context, outcome);
    if (!context.mounted) return;
    // 返回识别页；识别页检测到已导入后会自行退出到资产列表，
    // 从而保留「列表 → 识别 → 预览」的导航栈与返回行为。
    Navigator.of(context).pop();
  }

  Future<void> _showResult(
    BuildContext context,
    AssetImportOutcome outcome,
  ) async {
    final summary = outcome.summary;
    final lines = <String>[
      '新增 ${summary.created} 条，更新 ${summary.updated} 条',
      if (summary.unchanged > 0) '无变化 ${summary.unchanged} 条',
      if (summary.skipped > 0) '跳过疑似重复 ${summary.skipped} 条',
      if (summary.invalid > 0) '信息不完整 ${summary.invalid} 条',
      if (outcome.createdTasks > 0) '已创建 ${outcome.createdTasks} 个续费提醒任务',
    ];
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.assetImportDone),
        // 结果条数与提示文案是动态拼接的，小屏或大字体下允许滚动，
        // 避免未约束的 Column 触发 RenderFlex overflowed。
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('· $line'),
                ),
              if (summary.notices.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '需要留意：',
                  style: Theme.of(dialogContext).textTheme.labelLarge,
                ),
                for (final notice in summary.notices.take(5))
                  Text(
                    '· $notice',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
              ],
              if (outcome.taskMessages.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '提醒任务：',
                  style: Theme.of(dialogContext).textTheme.labelLarge,
                ),
                for (final message in outcome.taskMessages.take(5))
                  Text(
                    '· $message',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(AppStrings.done),
          ),
        ],
      ),
    );
  }
}

class _SummaryBanner extends StatelessWidget {
  const _SummaryBanner({
    required this.total,
    required this.selected,
    required this.needReview,
    required this.warnings,
  });

  final int total;
  final int selected;
  final int needReview;
  final List<String> warnings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '共识别 $total 个资产，已选择 $selected 个',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              needReview > 0
                  ? '$needReview 个资产存在识别警告，建议逐条核对后再导入'
                  : '所有资产字段均已通过本地证据校验',
              style: theme.textTheme.bodySmall?.copyWith(
                color: needReview > 0
                    ? theme.colorScheme.tertiary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (warnings.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              for (final warning in warnings)
                Text(
                  '· $warning',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DraftCard extends StatelessWidget {
  const _DraftCard({
    required this.draft,
    required this.onToggle,
    required this.onEdit,
    required this.onRemove,
  });

  final AssetDraft draft;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = AssetTypeIcons.colorOf(draft.assetType, scheme);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xs,
          AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Checkbox(value: draft.selected, onChanged: (_) => onToggle()),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        AssetTypeIcons.iconOf(draft.assetType),
                        size: 16,
                        color: color,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          draft.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      if (draft.needsReview)
                        Icon(
                          Icons.error_outline_rounded,
                          size: 16,
                          color: scheme.error,
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _subtitle(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (draft.expiresAt != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '到期 ${DateTimeUtils.formatDate(draft.expiresAt!)}'
                        ' · 提前 ${draft.advanceReminderDays} 天提醒',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  for (final warning in draft.warnings)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '· $warning',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.tertiary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Column(
              children: <Widget>[
                IconButton(
                  tooltip: AppStrings.edit,
                  visualDensity: VisualDensity.compact,
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
                IconButton(
                  tooltip: '移除',
                  visualDensity: VisualDensity.compact,
                  onPressed: onRemove,
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _subtitle() {
    final parts = <String>[
      draft.assetType.label,
      if (draft.provider != null && draft.provider!.isNotEmpty) draft.provider!,
      if (draft.region != null && draft.region!.isNotEmpty) draft.region!,
      if (draft.externalId != null && draft.externalId!.isNotEmpty)
        draft.externalId!,
      if (draft.publicIp != null && draft.publicIp!.isNotEmpty) draft.publicIp!,
    ];
    return parts.join(' · ');
  }
}
