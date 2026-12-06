import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../domain/services/mfa_backup_service.dart';

/// MFA 独立加密备份与恢复。
class MfaBackupPage extends ConsumerStatefulWidget {
  const MfaBackupPage({super.key});

  @override
  ConsumerState<MfaBackupPage> createState() => _MfaBackupPageState();
}

class _MfaBackupPageState extends ConsumerState<MfaBackupPage> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  final TextEditingController _importPassword = TextEditingController();
  bool _busy = false;
  String? _exportedPath;
  MfaBackupInfo? _importInfo;
  File? _importFile;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _importPassword.dispose();
    super.dispose();
  }

  Future<bool> _ensureUnlocked(String reason, {bool forceFresh = false}) async {
    final lockService = ref.read(mfaLockServiceProvider);
    // 导出全部密钥属于高风险操作：即使会话尚未过期，也要求刚刚验证过。
    if (forceFresh && !lockService.hasFreshAuthentication) {
      final result = await lockService.reauthenticate(reason: reason);
      if (!result.isSuccess && mounted) {
        showAppSnack(context, result.message ?? '身份验证未通过', isError: true);
      }
      return result.isSuccess;
    }
    if (lockService.isUnlocked) return true;
    final result = await lockService.unlock(reason: reason);
    if (!result.isSuccess && mounted) {
      showAppSnack(context, result.message ?? '身份验证未通过', isError: true);
    }
    return result.isSuccess;
  }

  Future<void> _export() async {
    if (!await _ensureUnlocked('验证身份以导出验证器加密备份', forceFresh: true)) {
      return;
    }
    if (_password.text.trim().length < 8) {
      setState(() => _error = '备份密码至少 8 位');
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => _error = '两次输入的密码不一致');
      return;
    }
    if (!mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: '确认导出验证器备份',
      message:
          '备份文件包含你的 MFA 密钥，任何人获得该文件并知道密码即可生成验证码。'
          '密码丢失后无法恢复，本应用不会保存备份密码。',
      confirmText: '我已了解，导出',
    );
    if (!confirmed) return;

    setState(() {
      _busy = true;
      _error = null;
      _exportedPath = null;
    });
    try {
      final file = await ref
          .read(mfaBackupServiceProvider)
          .export(password: _password.text, fileName: '');
      await ref.read(mfaBackupServiceProvider).pruneOldBackups();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _exportedPath = file.path;
        _password.clear();
        _confirm.clear();
      });
      showAppSnack(context, '备份已导出');
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  Future<void> _pickBackup() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.any,
        dialogTitle: '选择验证器备份文件',
      );
      final path = files.isEmpty ? null : files.single.path;
      if (path == null) return;
      setState(() {
        _busy = true;
        _error = null;
      });
      final info = await ref.read(mfaBackupServiceProvider).inspect(File(path));
      if (!mounted) return;
      setState(() {
        _importFile = File(path);
        _importInfo = info;
        _busy = false;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _importInfo = null;
        _importFile = null;
        _error = error.message;
      });
    }
  }

  Future<void> _import() async {
    final file = _importFile;
    if (file == null) return;
    if (_importPassword.text.trim().isEmpty) {
      setState(() => _error = '请输入备份密码');
      return;
    }
    if (!await _ensureUnlocked('验证身份以恢复验证器备份')) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(mfaBackupServiceProvider)
          .import(file: file, password: _importPassword.text);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _importPassword.clear();
      });
      await showConfirmDialog(
        context,
        title: '恢复完成',
        message: result.summary,
        confirmText: '知道了',
        cancelText: '关闭',
      );
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('加密备份与恢复')),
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
              color: theme.colorScheme.errorContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Text(
              '验证器备份与普通数据备份完全独立。文件使用 AES-256-GCM 加密，'
              '密码由你保管；本应用不保存密码，忘记密码将无法恢复。'
              '换机后请及时重新导出备份。',
              style: theme.textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (_error != null)
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              margin: const EdgeInsets.only(bottom: AppSpacing.md),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: AppSpacing.md),
          Text('导出加密备份', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: '备份密码',
              hintText: '至少 8 位，建议包含大小写字母、数字与符号',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _confirm,
            obscureText: true,
            decoration: const InputDecoration(labelText: '再次输入密码'),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            onPressed: _busy ? null : _export,
            icon: const Icon(Icons.lock_outline_rounded, size: 18),
            label: const Text('导出加密备份'),
          ),
          if (_exportedPath != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('备份文件已保存到应用私有目录', style: theme.textTheme.labelLarge),
                    const SizedBox(height: AppSpacing.sm),
                    SelectableText(
                      _exportedPath!,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      '建议把文件转移到安全位置（如加密 U 盘），并删除设备上的多余副本。',
                      style: theme.textTheme.bodySmall,
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: _exportedPath!),
                          );
                          if (context.mounted) {
                            showAppSnack(context, '路径已复制');
                          }
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('复制路径'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const Divider(height: AppSpacing.xxl),
          Text('从备份恢复', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickBackup,
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: const Text('选择备份文件'),
          ),
          if (_importInfo != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('文件信息', style: theme.textTheme.labelLarge),
                    const SizedBox(height: AppSpacing.sm),
                    _infoRow('格式版本', 'v${_importInfo!.formatVersion}'),
                    _infoRow('应用版本', _importInfo!.appVersion),
                    _infoRow(
                      '创建时间',
                      DateTimeUtils.formatDateTime(_importInfo!.createdAt),
                    ),
                    _infoRow('账号数量', '${_importInfo!.accountCount}'),
                    _infoRow(
                      '文件大小',
                      '${(_importInfo!.fileSizeBytes / 1024).toStringAsFixed(1)} KB',
                    ),
                    _infoRow('SHA256', _importInfo!.sha256),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _importPassword,
              obscureText: true,
              decoration: const InputDecoration(labelText: '备份密码'),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.tonal(
              onPressed: _busy ? null : _import,
              child: const Text('解密并恢复'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(value, style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}
