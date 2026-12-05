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
import '../../../tasks/data/models/task_definition.dart';
import '../../data/models/asset.dart';
import '../../domain/services/asset_task_link_service.dart';
import '../providers/asset_providers.dart';
import '../widgets/asset_form_sheet.dart';
import '../widgets/asset_type_icon.dart';

/// 资产详情：字段核对、编辑、续费提醒与关联任务。
class AssetDetailPage extends ConsumerWidget {
  const AssetDetailPage({super.key, required this.assetId});

  final String assetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assetAsync = ref.watch(assetDetailProvider(assetId));

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.assetDetailTitle),
        actions: <Widget>[
          assetAsync.value == null
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: AppStrings.assetArchive,
                  onPressed: () => _archive(context, ref, assetAsync.value!),
                  icon: const Icon(Icons.archive_outlined),
                ),
          const SizedBox(width: 4),
        ],
      ),
      body: assetAsync.when(
        loading: () => const LoadingView(message: '正在加载资产…'),
        error: (error, stackTrace) => ErrorState(
          message: AppStrings.loadFailed,
          onRetry: () => ref.invalidate(assetDetailProvider(assetId)),
        ),
        data: (asset) {
          if (asset == null) {
            return const EmptyState(
              title: '资产不存在',
              message: '该资产可能已被归档或删除',
              icon: Icons.inventory_2_outlined,
            );
          }
          return _DetailBody(asset: asset);
        },
      ),
    );
  }

  Future<void> _archive(
    BuildContext context,
    WidgetRef ref,
    Asset asset,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: AppStrings.assetArchive,
      message: '归档后将不再出现在资产列表，关联的运维任务与历史记录会保留。',
      confirmText: '归档',
      destructive: true,
    );
    if (!confirmed) return;
    await ref.read(assetRepositoryProvider).archive(asset.id);
    ref
      ..invalidate(assetDetailProvider(assetId))
      ..invalidate(assetListProvider)
      ..invalidate(assetTypeCountsProvider);
    if (!context.mounted) return;
    showAppSnack(context, AppStrings.assetArchived);
    context.pop();
  }
}

class _DetailBody extends ConsumerWidget {
  const _DetailBody({required this.asset});

  final Asset asset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = AssetTypeIcons.colorOf(asset.assetType, scheme);
    final linkedAsync = ref.watch(assetLinkedTasksProvider(asset.id));
    final days = asset.daysUntilExpiry();

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Icon(AssetTypeIcons.iconOf(asset.assetType), color: color),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(asset.name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    '${asset.assetType.label}'
                    '${asset.provider == null ? '' : ' · ${asset.provider}'}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Column(
              children: <Widget>[
                _InfoRow(label: '地域', value: asset.region),
                _InfoRow(label: '实例 ID', value: asset.externalId),
                _InfoRow(label: '公网 IP', value: asset.publicIp),
                _InfoRow(label: '内网 IP', value: asset.privateIp),
                _InfoRow(label: '计费方式', value: asset.billingType),
                _InfoRow(label: '账号标识', value: asset.accountKey),
                _InfoRow(
                  label: '真实到期时间',
                  value: asset.expiresAt == null
                      ? null
                      : '${DateTimeUtils.formatDate(asset.expiresAt!.toLocal())}'
                            '${days == null ? '' : _expiryHint(days)}',
                  valueColor: days != null && days < 0 ? scheme.error : null,
                ),
                _InfoRow(
                  label: '提前提醒',
                  value: '${asset.advanceReminderDays} 天',
                ),
                _InfoRow(
                  label: '数据来源',
                  value: asset.source == 'ocr' ? '拍照识别' : '手动录入',
                ),
                _InfoRow(
                  label: '更新时间',
                  value: DateTimeUtils.formatDateTime(
                    asset.updatedAt.toLocal(),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (asset.attributes.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('规格与扩展信息', style: theme.textTheme.labelLarge),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: <Widget>[
                      for (final entry in asset.attributes.entries)
                        Chip(
                          label: Text('${entry.key}: ${entry.value}'),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        FilledButton.icon(
          onPressed: () => _createRenewalTask(context, ref),
          icon: const Icon(Icons.alarm_add_outlined),
          label: const Text(AppStrings.assetCreateRenewal),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          onPressed: () => _edit(context, ref),
          icon: const Icon(Icons.edit_outlined),
          label: const Text(AppStrings.assetEditInfo),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(AppStrings.assetLinkedTasks, style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpacing.sm),
        linkedAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: LinearProgressIndicator(minHeight: 2),
          ),
          error: (error, stackTrace) =>
              Text(AppStrings.loadFailed, style: theme.textTheme.bodySmall),
          data: (tasks) {
            if (tasks.isEmpty) {
              return Text(
                AppStrings.assetNoLinkedTasks,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              );
            }
            return Card(
              child: Column(
                children: <Widget>[
                  for (var i = 0; i < tasks.length; i++) ...<Widget>[
                    if (i > 0) const Divider(height: 1),
                    _LinkedTaskTile(definition: tasks[i]),
                  ],
                ],
              ),
            );
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        _AssetMfaSection(assetId: asset.id),
      ],
    );
  }

  String _expiryHint(int days) {
    if (days < 0) return '（已过期 ${-days} 天）';
    if (days == 0) return '（今天到期）';
    return '（剩 $days 天）';
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final result = await showAssetFormSheet(
      context,
      initial: AssetFormResult(
        name: asset.name,
        assetType: asset.assetType,
        provider: asset.provider,
        accountKey: asset.accountKey,
        externalId: asset.externalId,
        region: asset.region,
        publicIp: asset.publicIp,
        privateIp: asset.privateIp,
        billingType: asset.billingType,
        expiresAt: asset.expiresAt?.toLocal(),
        advanceReminderDays: asset.advanceReminderDays,
      ),
      title: AppStrings.assetEditInfo,
    );
    if (result == null) return;

    final updated = asset.copyWith(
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
      identityKey: () => Asset.buildIdentityKey(
        provider: result.provider,
        accountKey: result.accountKey,
        region: result.region,
        externalId: result.externalId,
      ),
      updatedAt: DateTime.now(),
    );

    await ref.read(assetRepositoryProvider).update(updated);
    ref
      ..invalidate(assetDetailProvider(asset.id))
      ..invalidate(assetListProvider)
      ..invalidate(assetTypeCountsProvider);
    if (!context.mounted) return;
    showAppSnack(context, '资产信息已更新');
  }

  Future<void> _createRenewalTask(BuildContext context, WidgetRef ref) async {
    final service = ref.read(assetTaskLinkServiceProvider);
    final RenewalTaskPlan plan;
    try {
      plan = await service.buildPlan(asset);
    } on AppException catch (error) {
      if (!context.mounted) return;
      showAppSnack(context, error.message, isError: true);
      return;
    }

    if (plan.hasExisting) {
      if (!context.mounted) return;
      showAppSnack(context, '该资产已有未完成的续费提醒任务');
      return;
    }

    if (!context.mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: AppStrings.assetCreateRenewal,
      message:
          '任务：${plan.title}\n'
          '提醒时间：${DateTimeUtils.formatDateTime(plan.reminderAt)}\n'
          '真实到期：${DateTimeUtils.formatDate(plan.expiresAt)}\n'
          '提前 ${plan.advanceDays} 天提醒',
      confirmText: '创建提醒',
    );
    if (!confirmed) return;

    try {
      final task = await service.createRenewalTask(asset);
      if (!context.mounted) return;
      ref.invalidate(assetLinkedTasksProvider(asset.id));
      showAppSnack(
        context,
        '已创建提醒：${DateTimeUtils.formatDateTime(task.initialReminderAt.toLocal())}',
      );
    } on AppException catch (error) {
      if (!context.mounted) return;
      showAppSnack(context, error.message, isError: true);
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.valueColor});

  final String label;
  final String? value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = (value == null || value!.trim().isEmpty) ? '—' : value!.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(color: valueColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkedTaskTile extends StatelessWidget {
  const _LinkedTaskTile({required this.definition});

  final TaskDefinition definition;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      dense: true,
      leading: const Icon(Icons.event_note_outlined, size: 20),
      title: Text(
        definition.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium,
      ),
      subtitle: Text(
        '提醒 ${DateTimeUtils.formatDateTime(definition.initialReminderAt.toLocal())}'
        ' · ${definition.repeatLabel}',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// 资产关联的 MFA 账号（只展示元数据，不展示任何密钥或验证码）。
///
/// 点击进入验证器时仍需完成本机身份验证，避免「从资产详情绕过解锁」。
class _AssetMfaSection extends ConsumerWidget {
  const _AssetMfaSection({required this.assetId});

  final String assetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return FutureBuilder(
      future: _load(ref),
      builder: (context, snapshot) {
        final accounts = snapshot.data ?? const <String>[];
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 48,
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('关联的 MFA 账号', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            if (accounts.isEmpty)
              Text(
                '暂无关联账号。可在「虚拟 MFA」的账号编辑页中关联本资产。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              Card(
                child: Column(
                  children: <Widget>[
                    for (var i = 0; i < accounts.length; i++) ...<Widget>[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.shield_outlined),
                        title: Text(accounts[i]),
                        subtitle: const Text('验证码需在验证器中解锁查看'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(RoutePath.mfa),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '密钥与验证码不会写入资产数据；删除资产不会删除验证器账号。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        );
      },
    );
  }

  Future<List<String>> _load(WidgetRef ref) async {
    final relations = await ref
        .read(assetMfaRelationDaoProvider)
        .listByAsset(assetId);
    final names = <String>[];
    for (final relation in relations) {
      final account = await ref
          .read(mfaAccountDaoProvider)
          .findById(relation.mfaAccountId);
      if (account == null) continue;
      names.add(account.displayName);
    }
    return names;
  }
}
