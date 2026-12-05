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
import '../../domain/services/business_backup_service.dart';

/// 普通业务数据备份与恢复。
///
/// 默认加密；不包含 MFA 密钥、AI API Key 与任何安全存储内容。
class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  final TextEditingController _restorePassword = TextEditingController();

  List<BackupRecord> _records = const <BackupRecord>[];
  File? _importFile;
  BackupPreview? _preview;
  ({BackupPreview preview, Map<String, Object?> payload})? _verified;
  bool _busy = false;
  String? _error;
  String? _exportedPath;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _restorePassword.dispose();
    super.dispose();
  }

  Future<void> _loadRecords() async {
    final records = await ref.read(businessBackupServiceProvider).records();
    if (!mounted) return;
    setState(() => _records = records);
  }

  Future<void> _export() async {
    if (_password.text.trim().length < 8) {
      setState(() => _error = '备份密码至少 8 位');
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => _error = '两次输入的密码不一致');
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      title: '导出加密备份',
      message:
          '将备份任务、资产、知识库、AI 聊天记录与工具偏好。'
          'MFA 密钥、AI API Key 不会包含在普通备份中。请妥善保管备份密码。',
      confirmText: '开始备份',
    );
    if (!confirmed) return;
    setState(() {
      _busy = true;
      _error = null;
      _exportedPath = null;
    });
    try {
      final file = await ref
          .read(businessBackupServiceProvider)
          .export(password: _password.text);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _exportedPath = file.path;
        _password.clear();
        _confirm.clear();
      });
      await _loadRecords();
      if (mounted) showAppSnack(context, '备份完成');
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  Future<void> _pickFile() async {
    try {
      final files = await FilePicker.pickFiles(dialogTitle: '选择业务数据备份文件');
      final path = files.isEmpty ? null : files.single.path;
      if (path == null) return;
      setState(() {
        _busy = true;
        _error = null;
        _verified = null;
      });
      final preview = await ref
          .read(businessBackupServiceProvider)
          .inspect(File(path));
      if (!mounted) return;
      setState(() {
        _importFile = File(path);
        _preview = preview;
        _busy = false;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _preview = null;
        _importFile = null;
        _error = error.message;
      });
    }
  }

  Future<void> _verify() async {
    final file = _importFile;
    if (file == null) return;
    if (_restorePassword.text.isEmpty) {
      setState(() => _error = '请输入备份密码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final verified = await ref
          .read(businessBackupServiceProvider)
          .verify(file: file, password: _restorePassword.text);
      if (!mounted) return;
      setState(() {
        _verified = verified;
        _busy = false;
      });
      showAppSnack(context, '密码正确，可预览并合并恢复');
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _verified = null;
        _error = error.message;
      });
    }
  }

  Future<void> _restore() async {
    final file = _importFile;
    if (file == null) return;
    final preview = _verified?.preview ?? _preview;
    final confirmed = await showConfirmDialog(
      context,
      title: '合并恢复',
      message:
          '将把备份中的记录合并到当前数据库：已存在的记录会跳过，不会覆盖现有数据。\n\n'
          '预计导入 ${preview?.totalItems ?? 0} 条记录。恢复完成后会重新注册任务提醒。',
      confirmText: '开始恢复',
    );
    if (!confirmed) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(businessBackupServiceProvider)
          .restore(file: file, password: _restorePassword.text);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _verified = null;
      });
      await _loadRecords();
      if (!mounted) return;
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
      appBar: AppBar(title: const Text('数据备份与恢复')),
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
              color: theme.colorScheme.secondaryContainer.withValues(
                alpha: 0.4,
              ),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Text(
              '备份范围：任务与执行记录、任务分类、IT 资产、知识库（含附件与历史版本）、'
              'AI 聊天记录、工具收藏与常规配置。\n'
              '不包含：MFA 密钥、AI API Key 及任何安全存储内容。',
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
          Text('导出备份', style: theme.textTheme.titleSmall),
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
          if (_exportedPath != null)
            Card(
              margin: const EdgeInsets.only(top: AppSpacing.md),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('备份文件', style: theme.textTheme.labelLarge),
                    const SizedBox(height: AppSpacing.sm),
                    SelectableText(
                      _exportedPath!,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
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
          const Divider(height: AppSpacing.xxl),
          Text('从备份恢复', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickFile,
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: const Text('选择备份文件'),
          ),
          if (_preview != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('备份信息', style: theme.textTheme.labelLarge),
                    const SizedBox(height: AppSpacing.sm),
                    _row('格式版本', 'v${_preview!.formatVersion}'),
                    _row('应用版本', _preview!.appVersion),
                    _row(
                      '创建时间',
                      DateTimeUtils.formatDateTime(_preview!.createdAt),
                    ),
                    _row('记录总数', '${_preview!.totalItems}'),
                    _row(
                      '知识附件',
                      '${_preview!.itemCount['knowledge_attachments'] ?? 0} 个',
                    ),
                    _row('SHA256', _preview!.sha256),
                    if (_verified != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.sm),
                        child: Text(
                          '密码校验通过',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.green,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _restorePassword,
              obscureText: true,
              decoration: const InputDecoration(labelText: '备份密码'),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : _verify,
                    child: const Text('验证密码'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : _restore,
                    child: const Text('合并恢复'),
                  ),
                ),
              ],
            ),
          ],
          const Divider(height: AppSpacing.xxl),
          Text('备份记录', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          if (_records.isEmpty)
            Text(
              '暂无备份记录',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            for (final record in _records)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  record.operationType == 'export'
                      ? Icons.upload_file_outlined
                      : Icons.download_outlined,
                  color: switch (record.status) {
                    'success' => Colors.green,
                    'failed' => theme.colorScheme.error,
                    _ => null,
                  },
                ),
                title: Text(
                  '${record.operationType == 'export' ? '导出' : '恢复'}'
                  ' · ${record.totalItems} 条',
                ),
                subtitle: Text(
                  '${DateTimeUtils.formatDateTime(record.startedAt)}'
                  ' · ${_statusLabel(record.status)}'
                  '${record.errorMessage == null ? '' : ' · ${record.errorMessage}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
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

  String _statusLabel(String status) {
    switch (status) {
      case 'success':
        return '成功';
      case 'failed':
        return '失败';
      case 'processing':
        return '进行中';
      case 'cancelled':
        return '已取消';
      default:
        return '待处理';
    }
  }
}
