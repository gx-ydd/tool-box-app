import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/validator_utils.dart';
import '../../data/models/asset_type.dart';
import 'asset_type_icon.dart';

/// 资产编辑表单的值对象。
///
/// 与 [AssetDraft] / [Asset] 解耦：预览页与详情页共用同一个表单，
/// 由调用方决定如何转换回各自模型。
class AssetFormResult {
  const AssetFormResult({
    required this.name,
    required this.assetType,
    this.provider,
    this.accountKey,
    this.externalId,
    this.region,
    this.publicIp,
    this.privateIp,
    this.billingType,
    this.expiresAt,
    this.advanceReminderDays = 7,
  });

  final String name;
  final AssetType assetType;
  final String? provider;
  final String? accountKey;
  final String? externalId;
  final String? region;
  final String? publicIp;
  final String? privateIp;
  final String? billingType;
  final DateTime? expiresAt;
  final int advanceReminderDays;
}

/// 打开资产编辑表单。
Future<AssetFormResult?> showAssetFormSheet(
  BuildContext context, {
  required AssetFormResult initial,
  String title = '编辑资产信息',
  String submitLabel = '保存',
}) {
  return showModalBottomSheet<AssetFormResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => _AssetFormSheet(
      initial: initial,
      title: title,
      submitLabel: submitLabel,
    ),
  );
}

class _AssetFormSheet extends StatefulWidget {
  const _AssetFormSheet({
    required this.initial,
    required this.title,
    required this.submitLabel,
  });

  final AssetFormResult initial;
  final String title;
  final String submitLabel;

  @override
  State<_AssetFormSheet> createState() => _AssetFormSheetState();
}

class _AssetFormSheetState extends State<_AssetFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _provider;
  late final TextEditingController _account;
  late final TextEditingController _externalId;
  late final TextEditingController _region;
  late final TextEditingController _publicIp;
  late final TextEditingController _privateIp;
  late final TextEditingController _billing;
  late final TextEditingController _advanceDays;

  late AssetType _type;
  DateTime? _expiresAt;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _name = TextEditingController(text: initial.name);
    _provider = TextEditingController(text: initial.provider ?? '');
    _account = TextEditingController(text: initial.accountKey ?? '');
    _externalId = TextEditingController(text: initial.externalId ?? '');
    _region = TextEditingController(text: initial.region ?? '');
    _publicIp = TextEditingController(text: initial.publicIp ?? '');
    _privateIp = TextEditingController(text: initial.privateIp ?? '');
    _billing = TextEditingController(text: initial.billingType ?? '');
    _advanceDays = TextEditingController(
      text: initial.advanceReminderDays.toString(),
    );
    _type = initial.assetType;
    _expiresAt = initial.expiresAt;
  }

  @override
  void dispose() {
    _name.dispose();
    _provider.dispose();
    _account.dispose();
    _externalId.dispose();
    _region.dispose();
    _publicIp.dispose();
    _privateIp.dispose();
    _billing.dispose();
    _advanceDays.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
        child: Form(
          key: _formKey,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      widget.title,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                    tooltip: '关闭',
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _name,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: '资产名称',
                  counterText: '',
                  hintText: '例如：prod-web-01',
                ),
                validator: (value) =>
                    ValidatorUtils.required(value, label: '资产名称'),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<AssetType>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: '资产类型'),
                items: <DropdownMenuItem<AssetType>>[
                  for (final type in AssetType.values)
                    DropdownMenuItem<AssetType>(
                      value: type,
                      child: Row(
                        children: <Widget>[
                          Icon(
                            AssetTypeIcons.iconOf(type),
                            size: 18,
                            color: AssetTypeIcons.colorOf(
                              type,
                              theme.colorScheme,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(type.label),
                        ],
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _type = value);
                },
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextFormField(
                      controller: _provider,
                      decoration: const InputDecoration(
                        labelText: '厂商',
                        hintText: 'aliyun',
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextFormField(
                      controller: _region,
                      decoration: const InputDecoration(
                        labelText: '地域',
                        hintText: 'cn-hangzhou',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _externalId,
                decoration: const InputDecoration(
                  labelText: '实例 ID',
                  hintText: 'i-bp1xxxxxxxx',
                  helperText: '用于重复导入时自动识别同一资产',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _account,
                decoration: const InputDecoration(
                  labelText: '账号标识（可选）',
                  hintText: '同一厂商多账号时用于区分',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextFormField(
                      controller: _publicIp,
                      keyboardType: TextInputType.text,
                      decoration: const InputDecoration(labelText: '公网 IP'),
                      validator: _validateIp,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextFormField(
                      controller: _privateIp,
                      decoration: const InputDecoration(labelText: '内网 IP'),
                      validator: _validateIp,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _billing,
                decoration: const InputDecoration(
                  labelText: '计费方式（可选）',
                  hintText: '包年包月 / 按量付费',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(
                    child: InkWell(
                      onTap: _pickExpiry,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      child: InputDecorator(
                        decoration: const InputDecoration(labelText: '真实到期时间'),
                        child: Text(
                          _expiresAt == null
                              ? '未设置'
                              : DateTimeUtils.formatDate(_expiresAt!),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: _expiresAt == null
                                ? theme.colorScheme.onSurfaceVariant
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextFormField(
                      controller: _advanceDays,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: '提前提醒天数'),
                      validator: (value) {
                        final parsed = int.tryParse(value?.trim() ?? '');
                        if (parsed == null || parsed < 0 || parsed > 365) {
                          return '需为 0 ~ 365 的整数';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '到期时间用于计算续费提醒，与提醒时间分开保存；未识别到到期时间时请留空。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(onPressed: _submit, child: Text(widget.submitLabel)),
            ],
          ),
        ),
      ),
    );
  }

  String? _validateIp(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final pattern = RegExp(r'^(\d{1,3}\.){3}\d{1,3}$');
    if (!pattern.hasMatch(text)) return 'IP 格式不正确';
    final parts = text.split('.').map(int.tryParse).toList();
    if (parts.any((part) => part == null || part < 0 || part > 255)) {
      return 'IP 格式不正确';
    }
    return null;
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiresAt ?? now.add(const Duration(days: 365)),
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 20),
      helpText: '选择真实到期日期',
    );
    if (picked == null) return;
    setState(() => _expiresAt = picked);
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final advance = int.tryParse(_advanceDays.text.trim()) ?? 7;
    Navigator.of(context).pop(
      AssetFormResult(
        name: _name.text.trim(),
        assetType: _type,
        provider: _emptyToNull(_provider.text),
        accountKey: _emptyToNull(_account.text),
        externalId: _emptyToNull(_externalId.text),
        region: _emptyToNull(_region.text),
        publicIp: _emptyToNull(_publicIp.text),
        privateIp: _emptyToNull(_privateIp.text),
        billingType: _emptyToNull(_billing.text),
        expiresAt: _expiresAt,
        advanceReminderDays: advance,
      ),
    );
  }

  String? _emptyToNull(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
