import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/mfa_account.dart';
import '../../data/models/mfa_category.dart';
import '../../domain/services/totp_service.dart';
import '../widgets/mfa_widgets.dart';

/// MFA 账号编辑页：元数据、密钥重录、资产关联与删除。
class MfaEditPage extends ConsumerStatefulWidget {
  const MfaEditPage({super.key, required this.accountId});

  final String accountId;

  @override
  ConsumerState<MfaEditPage> createState() => _MfaEditPageState();
}

class _MfaEditPageState extends ConsumerState<MfaEditPage> {
  MfaAccount? _account;
  List<MfaCategory> _categories = const <MfaCategory>[];
  List<String> _linkedAssetIds = const <String>[];
  final TextEditingController _issuer = TextEditingController();
  final TextEditingController _accountName = TextEditingController();
  final TextEditingController _displayName = TextEditingController();
  final TextEditingController _notes = TextEditingController();
  final TextEditingController _newSecret = TextEditingController();

  MfaAlgorithm _algorithm = MfaAlgorithm.sha1;
  int _digits = 6;
  int _period = 30;
  String _categoryId = MfaCategory.otherId;
  bool _favorite = false;
  bool _loading = true;
  bool _saving = false;
  bool _showSecretForm = false;
  String? _error;
  TotpWindow? _preview;

  @override
  void initState() {
    super.initState();
    _newSecret.addListener(_refreshPreview);
    _load();
  }

  @override
  void dispose() {
    _issuer.dispose();
    _accountName.dispose();
    _displayName.dispose();
    _notes.dispose();
    _newSecret.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final account = await ref
        .read(mfaAccountServiceProvider)
        .findById(widget.accountId);
    final categories = await ref.read(mfaCategoryServiceProvider).all();
    if (!mounted) return;
    if (account == null) {
      setState(() {
        _loading = false;
        _error = '账号不存在或已被删除';
      });
      return;
    }
    final linked = await ref
        .read(mfaAccountServiceProvider)
        .assetIdsOf(account);
    if (!mounted) return;
    setState(() {
      _account = account;
      _categories = categories;
      _linkedAssetIds = linked;
      _issuer.text = account.issuer;
      _accountName.text = account.accountName;
      _displayName.text = account.displayName;
      _notes.text = account.notes ?? '';
      _algorithm = account.algorithm;
      _digits = account.digits;
      _period = account.periodSeconds;
      _categoryId = account.categoryId;
      _favorite = account.isFavorite;
      _loading = false;
    });
  }

  void _refreshPreview() {
    if (_newSecret.text.trim().isEmpty) {
      setState(() => _preview = null);
      return;
    }
    try {
      final window = ref
          .read(totpServiceProvider)
          .generateWindow(
            secret: _newSecret.text,
            algorithm: _algorithm,
            digits: _digits,
            periodSeconds: _period,
          );
      setState(() {
        _preview = window;
        _error = null;
      });
    } on AppException catch (error) {
      setState(() {
        _preview = null;
        _error = error.message;
      });
    }
  }

  Future<void> _save() async {
    final account = _account;
    if (account == null || _saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(mfaAccountServiceProvider)
          .updateMetadata(
            account: account,
            accountName: _accountName.text,
            issuer: _issuer.text,
            displayName: _displayName.text,
            categoryId: _categoryId,
            algorithm: _algorithm,
            digits: _digits,
            periodSeconds: _period,
            notes: _notes.text,
            isFavorite: _favorite,
          );
      if (mounted) {
        showAppSnack(context, '已保存');
        Navigator.of(context).pop(true);
      }
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    }
  }

  Future<void> _replaceSecret() async {
    final account = _account;
    if (account == null) return;
    if (!ref.read(mfaLockServiceProvider).isUnlocked) {
      final result = await ref
          .read(mfaLockServiceProvider)
          .unlock(reason: '验证身份以更新验证器密钥');
      if (!result.isSuccess) return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await ref
          .read(mfaAccountServiceProvider)
          .replaceSecret(
            account: account,
            secret: _newSecret.text,
            algorithm: _algorithm,
            digits: _digits,
            periodSeconds: _period,
          );
      if (!mounted) return;
      setState(() {
        _account = updated;
        _saving = false;
        _showSecretForm = false;
        _newSecret.clear();
        _preview = null;
      });
      showAppSnack(context, '密钥已更新');
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    }
  }

  Future<void> _delete() async {
    final account = _account;
    if (account == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: '删除验证器账号',
      message:
          '删除后本地无法再生成验证码，但不会自动解除远程平台的 MFA 绑定。'
          '请确认你仍保留其他登录方式或恢复码。',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(mfaAccountServiceProvider).delete(account);
      if (mounted) {
        showAppSnack(context, '账号已删除');
        Navigator.of(context).pop(true);
      }
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _addAssetLink() async {
    final account = _account;
    if (account == null) return;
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
                '选择要关联的资产',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (final asset in assets)
              ListTile(
                leading: const Icon(Icons.dns_outlined),
                title: Text(asset.name),
                subtitle: Text(asset.assetType.label),
                enabled: !_linkedAssetIds.contains(asset.id),
                onTap: () => Navigator.of(sheetContext).pop(asset.id),
              ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    try {
      await ref
          .read(mfaAccountServiceProvider)
          .linkAsset(account: account, assetId: selected);
      await _load();
      if (mounted) showAppSnack(context, '已关联资产');
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _unlinkAsset(String assetId) async {
    final account = _account;
    if (account == null) return;
    await ref
        .read(mfaAccountServiceProvider)
        .unlinkAsset(account: account, assetId: assetId);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final account = _account;
    return Scaffold(
      appBar: AppBar(
        title: const Text('编辑验证器账号'),
        actions: <Widget>[
          if (account != null)
            TextButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? '保存中…' : '保存'),
            ),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : account == null
          ? ErrorState(message: _error ?? '账号不存在')
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              children: <Widget>[
                if (_error != null) ...<Widget>[
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer.withValues(
                        alpha: 0.6,
                      ),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                    child: Text(
                      _error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
                TextField(
                  controller: _issuer,
                  decoration: const InputDecoration(labelText: '发行方'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _accountName,
                  decoration: const InputDecoration(labelText: '账号名称'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _displayName,
                  decoration: const InputDecoration(labelText: '显示名称'),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  initialValue: _categoryId,
                  decoration: const InputDecoration(labelText: '分类'),
                  items: _categories
                      .map(
                        (item) => DropdownMenuItem<String>(
                          value: item.id,
                          child: Text(item.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(
                    () => _categoryId = value ?? MfaCategory.otherId,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DropdownButtonFormField<MfaAlgorithm>(
                        isExpanded: true,
                        initialValue: _algorithm,
                        decoration: const InputDecoration(labelText: '算法'),
                        items: MfaAlgorithm.values
                            .map(
                              (item) => DropdownMenuItem<MfaAlgorithm>(
                                value: item,
                                child: Text(item.label),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _algorithm = value);
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        isExpanded: true,
                        initialValue: _digits,
                        decoration: const InputDecoration(labelText: '位数'),
                        items: const <int>[6, 8]
                            .map(
                              (value) => DropdownMenuItem<int>(
                                value: value,
                                child: Text('$value 位'),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _digits = value);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _notes,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: '备注（非敏感信息）',
                    hintText: '例如：生产环境堡垒机',
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('收藏'),
                  value: _favorite,
                  onChanged: (value) => setState(() => _favorite = value),
                ),
                const Divider(height: AppSpacing.xl),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text('密钥', style: theme.textTheme.titleSmall),
                    ),
                    TextButton(
                      onPressed: () =>
                          setState(() => _showSecretForm = !_showSecretForm),
                      child: Text(_showSecretForm ? '收起' : '重新录入'),
                    ),
                  ],
                ),
                Text(
                  '当前状态：${account.storageStatus.label}。'
                  '密钥保存在系统安全存储，页面不显示明文。',
                  style: theme.textTheme.bodySmall,
                ),
                if (_showSecretForm) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _newSecret,
                    style: const TextStyle(fontFamily: 'monospace'),
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[A-Za-z2-7=\s-]'),
                      ),
                    ],
                    decoration: const InputDecoration(
                      labelText: '新的 Base32 密钥',
                      hintText: '用于换机或密钥错误时重新录入',
                    ),
                  ),
                  if (_preview != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.md),
                      child: Row(
                        children: <Widget>[
                          MfaCodeText(code: _preview!.code, digits: _digits),
                          const SizedBox(width: AppSpacing.md),
                          MfaCountdownRing(window: _preview!),
                        ],
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton.tonal(
                    onPressed: _saving ? null : _replaceSecret,
                    child: const Text('确认更新密钥'),
                  ),
                ],
                const Divider(height: AppSpacing.xl),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text('关联资产', style: theme.textTheme.titleSmall),
                    ),
                    TextButton.icon(
                      onPressed: _addAssetLink,
                      icon: const Icon(Icons.add_link_rounded, size: 18),
                      label: const Text('关联'),
                    ),
                  ],
                ),
                if (_linkedAssetIds.isEmpty)
                  Text(
                    '尚未关联 IT 资产。关联只保存内部 ID，不会把密钥写入资产数据。',
                    style: theme.textTheme.bodySmall,
                  )
                else
                  for (final assetId in _linkedAssetIds)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.dns_outlined),
                      title: Text(assetId),
                      trailing: IconButton(
                        tooltip: '解除关联',
                        onPressed: () => _unlinkAsset(assetId),
                        icon: const Icon(Icons.link_off_rounded, size: 18),
                      ),
                      onTap: () =>
                          context.push(RoutePath.assetDetailOf(assetId)),
                    ),
                const SizedBox(height: AppSpacing.lg),
                OutlinedButton.icon(
                  onPressed: _delete,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: theme.colorScheme.error,
                    size: 18,
                  ),
                  label: Text(
                    '删除账号',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '删除只清理本机数据，不会解除远程平台绑定。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (_period != AppConstants.mfaDefaultPeriodSeconds)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Text(
                      '当前周期：$_period 秒',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
    );
  }
}
