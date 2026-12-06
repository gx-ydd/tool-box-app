import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/base32.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../data/models/mfa_category.dart';
import '../../domain/services/mfa_account_service.dart';
import '../../domain/services/mfa_uri_parser.dart';
import '../../domain/services/totp_service.dart';
import '../widgets/mfa_widgets.dart';

/// 新增 MFA 账号。
class MfaAddPage extends ConsumerStatefulWidget {
  const MfaAddPage({super.key});

  @override
  ConsumerState<MfaAddPage> createState() => _MfaAddPageState();
}

class _MfaAddPageState extends ConsumerState<MfaAddPage> {
  final TextEditingController _issuer = TextEditingController();
  final TextEditingController _account = TextEditingController();
  final TextEditingController _displayName = TextEditingController();
  final TextEditingController _secret = TextEditingController();
  final TextEditingController _uri = TextEditingController();
  final TextEditingController _periodController = TextEditingController(
    text: '${AppConstants.mfaDefaultPeriodSeconds}',
  );

  MfaAlgorithm _algorithm = MfaAlgorithm.sha1;
  int _digits = 6;
  int _period = AppConstants.mfaDefaultPeriodSeconds;
  String _categoryId = MfaCategory.otherId;
  MfaSourceType _sourceType = MfaSourceType.manual;
  String? _error;
  bool _saving = false;
  bool _scanning = false;
  TotpWindow? _preview;

  @override
  void initState() {
    super.initState();
    _secret.addListener(_refreshPreview);
  }

  @override
  void dispose() {
    _issuer.dispose();
    _account.dispose();
    _displayName.dispose();
    _secret.dispose();
    _uri.dispose();
    _periodController.dispose();
    super.dispose();
  }

  void _refreshPreview() {
    final secret = _secret.text.trim();
    if (secret.isEmpty) {
      setState(() => _preview = null);
      return;
    }
    try {
      final window = ref
          .read(totpServiceProvider)
          .generateWindow(
            secret: secret,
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

  Future<void> _applyData(OtpAuthData data, MfaSourceType source) async {
    setState(() {
      _issuer.text = data.issuer;
      _account.text = data.accountName;
      _displayName.text = data.displayName;
      _secret.text = data.secret;
      _algorithm = data.algorithm;
      _digits = data.digits;
      _period = data.periodSeconds;
      _sourceType = source;
      _error = null;
    });
    _refreshPreview();
    if (mounted) showAppSnack(context, '已识别验证器信息，请确认后保存');
  }

  void _parseUri() {
    try {
      final data = MfaUriParser.parse(_uri.text);
      _applyData(data, MfaSourceType.uriImport);
    } on AppException catch (error) {
      setState(() {
        _error = error.message;
        _preview = null;
      });
    }
  }

  Future<void> _scan({required bool camera}) async {
    final imageSource = ref.read(imageSourceServiceProvider);
    setState(() {
      _scanning = true;
      _error = null;
    });
    String? path;
    try {
      final file = camera
          ? await imageSource.takePhoto()
          : await imageSource.pickFromGallery();
      if (file == null) return;
      path = await imageSource.persistToTemp(file);
      final result = await ref.read(qrScanServiceProvider).scanImagePath(path);
      if (!mounted) return;
      if (result.isEmpty) {
        setState(() => _error = result.errorMessage ?? '未识别到二维码');
        return;
      }
      final value = result.first!;
      if (value.toLowerCase().startsWith('otpauth-migration://')) {
        setState(() => _error = '识别到验证器迁移二维码，本应用不支持该协议。请在原 App 中逐个查看密钥后手动录入。');
        return;
      }
      final data = MfaUriParser.parse(value);
      await _applyData(
        data,
        camera ? MfaSourceType.cameraQr : MfaSourceType.galleryQr,
      );
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      await imageSource.deleteQuietly(path);
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final lockService = ref.read(mfaLockServiceProvider);
    if (!lockService.isUnlocked) {
      final result = await lockService.unlock(reason: '验证身份以保存验证器密钥');
      if (!result.isSuccess) {
        if (mounted) {
          showAppSnack(context, result.message ?? '身份验证未通过', isError: true);
        }
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final service = ref.read(mfaAccountServiceProvider);
      final duplicate = await service.findDuplicate(
        secret: _secret.text,
        algorithm: _algorithm,
        digits: _digits,
        periodSeconds: _period,
      );
      if (duplicate != null) {
        if (!mounted) return;
        setState(() => _saving = false);
        final proceed = await showConfirmDialog(
          context,
          title: '检测到相同密钥',
          message:
              '已存在使用相同密钥与参数的账号「${duplicate.displayName}」。'
              '同一服务多个密钥是合法的，但重复录入通常是误操作。仍要保存吗？',
          confirmText: '仍要保存',
        );
        if (!proceed) return;
        setState(() => _saving = true);
        if (!lockService.isUnlocked) return;
      }
      // 写入密钥前再次校验会话：弹窗/重复确认期间可能已被锁定或切到后台。
      if (!lockService.ensureUnlocked()) {
        if (!mounted) return;
        setState(() => _saving = false);
        showAppSnack(context, '验证器已锁定，请重新验证身份', isError: true);
        return;
      }

      final account = await service.create(
        MfaAccountDraft(
          secret: _secret.text,
          issuer: _issuer.text,
          accountName: _account.text,
          displayName: _displayName.text,
          categoryId: _categoryId,
          algorithm: _algorithm,
          digits: _digits,
          periodSeconds: _period,
          sourceType: _sourceType,
        ),
      );
      if (!mounted) return;
      showAppSnack(context, '已添加「${account.serviceLabel}」');
      Navigator.of(context).pop(true);
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // 分类数量很少，这里一次性读取即可。
    return FutureBuilder<List<MfaCategory>>(
      future: ref.read(mfaCategoryServiceProvider).enabled(),
      builder: (context, snapshot) {
        final list = snapshot.data ?? const <MfaCategory>[];
        if (list.isNotEmpty && !list.any((item) => item.id == _categoryId)) {
          _categoryId = list.first.id;
        }
        return Scaffold(
          appBar: AppBar(
            title: const Text('添加验证器'),
            actions: <Widget>[
              TextButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? '保存中…' : '保存'),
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
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.secondaryContainer.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Text(
                  '密钥只保存在系统安全存储（Keychain / Keystore），'
                  '不会写入普通数据库，也不会发送给 AI。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.errorContainer.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                  child: SelectableText(
                    _error!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _scanning ? null : () => _scan(camera: true),
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: const Text('扫码录入'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _scanning ? null : () => _scan(camera: false),
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: const Text('相册识别'),
                    ),
                  ),
                ],
              ),
              if (_scanning)
                const Padding(
                  padding: EdgeInsets.only(top: AppSpacing.sm),
                  child: LinearProgressIndicator(),
                ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                '或粘贴 otpauth 链接',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _uri,
                minLines: 1,
                maxLines: 3,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                decoration: const InputDecoration(
                  hintText: 'otpauth://totp/Issuer:account?secret=...',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton(onPressed: _parseUri, child: const Text('解析链接')),
              const Divider(height: AppSpacing.xl),
              TextField(
                controller: _issuer,
                decoration: const InputDecoration(
                  labelText: '发行方（issuer）',
                  hintText: '例如 GitHub',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _account,
                decoration: const InputDecoration(
                  labelText: '账号名称',
                  hintText: '例如 ops@example.com',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _displayName,
                decoration: const InputDecoration(
                  labelText: '显示名称（可选）',
                  hintText: '留空时显示「发行方 · 账号」',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _secret,
                style: const TextStyle(fontFamily: 'monospace'),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z2-7=\s-]')),
                ],
                decoration: InputDecoration(
                  labelText: 'Base32 密钥',
                  hintText: '例如 JBSWY3DPEHPK3PXP',
                  helperText: Base32.isValid(_secret.text)
                      ? '密钥格式正确'
                      : '只允许 A-Z 与 2-7，可包含空格',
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
                        _refreshPreview();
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
                        _refreshPreview();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                keyboardType: TextInputType.number,
                controller: _periodController,
                decoration: const InputDecoration(
                  labelText: '周期（秒）',
                  helperText: '支持 10 ~ 600 秒，默认 30 秒',
                ),
                onChanged: (value) {
                  final parsed = int.tryParse(value);
                  if (parsed == null) return;
                  _period = parsed;
                  _refreshPreview();
                },
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: list.isEmpty ? null : _categoryId,
                decoration: const InputDecoration(labelText: '分类'),
                items: list
                    .map(
                      (item) => DropdownMenuItem<String>(
                        value: item.id,
                        child: Text(item.name),
                      ),
                    )
                    .toList(),
                onChanged: (value) =>
                    setState(() => _categoryId = value ?? MfaCategory.otherId),
              ),
              const SizedBox(height: AppSpacing.lg),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '验证码预览',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_preview == null)
                        Text(
                          '填写密钥后显示，用于确认录入是否正确',
                          style: Theme.of(context).textTheme.bodySmall,
                        )
                      else
                        Row(
                          children: <Widget>[
                            MfaCodeText(code: _preview!.code, digits: _digits),
                            const SizedBox(width: AppSpacing.md),
                            MfaCountdownRing(window: _preview!),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
