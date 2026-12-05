import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../assets/data/models/asset.dart';
import '../../../assets/data/models/asset_type.dart';
import '../../data/models/ssl_check_record.dart';
import '../../domain/services/ssl_checker_service.dart';
import '../../../toolbox/presentation/widgets/tool_widgets.dart';

/// SSL/TLS 证书检测页。
///
/// 检测结果与资产联动：
/// - 创建或更新证书资产（按「域名 + 端口」去重）；
/// - 生成证书更换待办（无到期时间时不生成）；
/// - 保留全部历史检测记录，可对比指纹变化。
class SslCheckPage extends ConsumerStatefulWidget {
  const SslCheckPage({super.key});

  @override
  ConsumerState<SslCheckPage> createState() => _SslCheckPageState();
}

class _SslCheckPageState extends ConsumerState<SslCheckPage> {
  final TextEditingController _host = TextEditingController();
  final TextEditingController _port = TextEditingController(
    text: '${AppConstants.sslDefaultPort}',
  );

  SslCheckResult? _result;
  SslCheckRecord? _record;
  Asset? _linkedAsset;
  List<SslCheckRecord> _history = const <SslCheckRecord>[];
  bool _loading = false;
  bool _fingerprintChanged = false;
  String? _error;

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    FocusScope.of(context).unfocus();
    final port = int.tryParse(_port.text.trim());
    if (port == null) {
      showAppSnack(context, '端口必须是数字', isError: true);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _record = null;
      _linkedAsset = null;
      _history = const <SslCheckRecord>[];
      _fingerprintChanged = false;
    });
    final service = ref.read(sslCheckerServiceProvider);
    try {
      final result = await service.check(hostname: _host.text, port: port);
      if (!mounted) return;
      final assetService = ref.read(sslAssetServiceProvider);
      final changed = await assetService.fingerprintChanged(result);
      final asset = await assetService.findLinkedAsset(result);
      final history = await assetService.history(result.hostname, result.port);
      if (!mounted) return;
      setState(() {
        _result = result;
        _linkedAsset = asset;
        _fingerprintChanged = changed;
        _history = history;
        _loading = false;
        _error = result.errorMessage;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  void _cancel() {
    ref.read(sslCheckerServiceProvider).cancel();
    setState(() => _loading = false);
  }

  Future<void> _syncAsset({String? existingAssetId}) async {
    final result = _result;
    if (result == null) return;
    try {
      final sync = await ref
          .read(sslAssetServiceProvider)
          .syncAsset(result: result, existingAssetId: existingAssetId);
      final record = await ref
          .read(sslAssetServiceProvider)
          .saveRecord(result, assetId: sync.asset.id);
      await ref
          .read(sslAssetServiceProvider)
          .linkRecordsToAsset(
            hostname: result.hostname,
            port: result.port,
            assetId: sync.asset.id,
          );
      if (!mounted) return;
      setState(() {
        _linkedAsset = sync.asset;
        _record = record;
      });
      showAppSnack(
        context,
        sync.created
            ? '已创建证书资产，到期时间 ${DateTimeUtils.formatDate(sync.asset.expiresAt!)}'
            : '已更新证书资产${sync.expiryUpdated ? '（到期时间已刷新）' : ''}',
      );
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _createRenewalTask() async {
    final asset = _linkedAsset;
    if (asset == null) {
      showAppSnack(context, '请先创建或关联证书资产', isError: true);
      return;
    }
    final result = await ref
        .read(sslAssetServiceProvider)
        .ensureRenewalTask(asset);
    if (!mounted) return;
    if (result.hasTask) {
      showAppSnack(
        context,
        '已生成证书更换待办：${DateTimeUtils.formatDateTime(result.task!.initialReminderAt)}',
      );
      return;
    }
    showAppSnack(context, result.message ?? '未能生成提醒任务', isError: true);
  }

  Future<void> _pickExistingAsset() async {
    final assets = await ref
        .read(assetRepositoryProvider)
        .search(type: AssetType.sslCertificate, limit: 50);
    if (!mounted) return;
    if (assets.isEmpty) {
      showAppSnack(context, '还没有 SSL 证书资产，可直接创建', isError: true);
      return;
    }
    final selected = await showModalBottomSheet<Asset>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                '选择要关联的证书资产',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (final asset in assets)
              ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: Text(asset.name),
                subtitle: Text(
                  asset.expiresAt == null
                      ? '未设置到期时间'
                      : '到期 ${DateTimeUtils.formatDate(asset.expiresAt!)}',
                ),
                onTap: () => Navigator.of(sheetContext).pop(asset),
              ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    await _syncAsset(existingAssetId: selected.id);
  }

  Future<void> _showHistory() async {
    final result = _result;
    if (result == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.6,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  '历史检测记录（${_history.length}）',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
              Expanded(
                child: _history.isEmpty
                    ? const Center(child: Text('暂无历史记录'))
                    : ListView.separated(
                        itemCount: _history.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final item = _history[index];
                          return ListTile(
                            title: Text(
                              DateTimeUtils.formatDateTime(item.checkedAt),
                            ),
                            subtitle: Text(
                              '${item.validityStatus} · '
                              '${item.fingerprintSha256 ?? '无指纹'}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: item.fingerprintSha256 == null
                                ? null
                                : const Icon(Icons.fingerprint, size: 18),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = _result;
    return ToolPageScaffold(
      title: 'SSL 证书检测',
      subtitle: '主动连接目标 TLS 服务读取证书；平台无法获取的字段显示「未知」',
      children: <Widget>[
        ToolField(
          controller: _host,
          label: '域名',
          hint: 'example.com',
          onSubmitted: (_) => _check(),
        ),
        const SizedBox(height: AppSpacing.md),
        ToolField(
          controller: _port,
          label: '端口',
          hint: '443',
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: <Widget>[
            Expanded(
              child: FilledButton(
                onPressed: _loading ? null : _check,
                child: Text(_loading ? '检测中…' : '开始检测'),
              ),
            ),
            if (_loading) ...<Widget>[
              const SizedBox(width: AppSpacing.sm),
              // 主题里的按钮最小宽度是 Infinity（用于整行按钮），
              // 作为 Row 的非 flex 子项必须显式给出有限宽度。
              OutlinedButton(
                onPressed: _cancel,
                style: AppTheme.horizontalButtonStyle(),
                child: const Text('取消'),
              ),
            ],
          ],
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.md),
            child: LinearProgressIndicator(),
          ),
        const SizedBox(height: AppSpacing.md),
        if (_error != null) ToolErrorBanner(message: _error!),
        if (result != null) ...<Widget>[
          if (result.isSuccess) _buildCertificateCard(context, result),
          if (result.isSuccess) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            if (_fingerprintChanged)
              Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: theme.colorScheme.tertiaryContainer.withValues(
                    alpha: 0.5,
                  ),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Text(
                  '证书指纹与上次检测不同，证书可能已更换。',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ToolSectionLabel(
              '资产联动',
              trailing: TextButton(
                onPressed: _showHistory,
                child: const Text('历史记录'),
              ),
            ),
            if (_linkedAsset != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: Text(_linkedAsset!.name),
                  subtitle: Text(
                    _linkedAsset!.expiresAt == null
                        ? '未设置到期时间'
                        : '到期 ${DateTimeUtils.formatDate(_linkedAsset!.expiresAt!)}'
                              '（剩余 ${_linkedAsset!.daysUntilExpiry() ?? 0} 天）',
                  ),
                  trailing: IconButton(
                    tooltip: '查看资产',
                    onPressed: () =>
                        context.push(RoutePath.assetDetailOf(_linkedAsset!.id)),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _syncAsset(),
                    child: Text(_linkedAsset == null ? '创建证书资产' : '更新到期时间'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _pickExistingAsset,
                    child: const Text('关联已有资产'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton.tonal(
              onPressed: _createRenewalTask,
              child: const Text('创建证书更换待办'),
            ),
            if (_record != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text('本次检测记录已保存', style: theme.textTheme.bodySmall),
              ),
          ],
        ],
      ],
    );
  }

  Widget _buildCertificateCard(BuildContext context, SslCheckResult result) {
    final theme = Theme.of(context);
    final remaining = result.remainingDays;
    final expiryColor = remaining == null
        ? null
        : remaining < 0
        ? theme.colorScheme.error
        : remaining <= 7
        ? Colors.orange
        : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  switch (result.validity) {
                    CertificateValidity.valid => Icons.verified_rounded,
                    CertificateValidity.expired => Icons.error_rounded,
                    CertificateValidity.notYetValid => Icons.schedule_rounded,
                    CertificateValidity.unknown => Icons.help_outline_rounded,
                  },
                  color: result.validity == CertificateValidity.valid
                      ? Colors.green
                      : theme.colorScheme.error,
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(result.validity.label, style: theme.textTheme.titleSmall),
                const Spacer(),
                Text('${result.elapsedMs ?? 0} ms'),
              ],
            ),
            const Divider(height: AppSpacing.lg),
            ToolResultRow(label: '检测域名', value: result.hostname),
            ToolResultRow(
              label: '连接地址',
              value: '${result.resolvedIp ?? '未知'}:${result.port}',
            ),
            ToolResultRow(
              label: 'Common Name',
              value: result.commonName ?? '未知',
            ),
            ToolResultRow(label: 'Subject', value: result.subject ?? '未知'),
            ToolResultRow(label: '签发机构', value: result.issuer ?? '未知'),
            ToolResultRow(label: '序列号', value: result.serialNumber ?? '未知'),
            ToolResultRow(
              label: 'SHA256',
              value: result.fingerprintSha256 ?? '未知',
              copyable: result.fingerprintSha256 != null,
            ),
            ToolResultRow(
              label: 'SAN',
              value: result.sanList.isEmpty
                  ? '未知（平台未能读取）'
                  : result.sanList.join('\n'),
            ),
            ToolResultRow(
              label: '生效时间',
              value: result.validFrom == null
                  ? '未知'
                  : DateTimeUtils.formatDateTime(result.validFrom!),
            ),
            ToolResultRow(
              label: '到期时间',
              value: result.validUntil == null
                  ? '未知'
                  : DateTimeUtils.formatDateTime(result.validUntil!),
              valueColor: expiryColor,
            ),
            ToolResultRow(
              label: '剩余天数',
              value: remaining == null ? '未知' : '$remaining 天',
              valueColor: expiryColor,
            ),
            ToolResultRow(
              label: '域名匹配',
              value: switch (result.hostnameMatch) {
                true => '匹配',
                false => '不匹配',
                null => '未知',
              },
              valueColor: result.hostnameMatch == false
                  ? theme.colorScheme.error
                  : null,
            ),
            ToolResultRow(
              label: '信任链',
              value: switch (result.chainTrusted) {
                true => '可信',
                false => '不可信（自签名或未知 CA）',
                null => '未知',
              },
              valueColor: result.chainTrusted == false
                  ? theme.colorScheme.error
                  : null,
            ),
            ToolResultRow(
              label: 'TLS 版本',
              value: result.tlsVersion ?? '未知（平台 API 未提供）',
            ),
            ToolResultRow(
              label: '检测时间',
              value: DateTimeUtils.formatDateTime(result.checkedAt),
            ),
            if (result.chainTrusted == false ||
                result.hostnameMatch == false ||
                result.validity != CertificateValidity.valid)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  '提示：证书在有效期内不代表信任链可信或域名匹配，'
                  '请分别核对上面三项状态。',
                  style: theme.textTheme.bodySmall?.copyWith(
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
