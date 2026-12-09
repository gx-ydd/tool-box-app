import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/localization/l10n_context.dart';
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
        showAppSnack(
          context,
          result.message ?? context.l10n.commonOperationFailed,
          isError: true,
        );
      }
      return result.isSuccess;
    }
    if (lockService.isUnlocked) return true;
    final result = await lockService.unlock(reason: reason);
    if (!result.isSuccess && mounted) {
      showAppSnack(
        context,
        result.message ?? context.l10n.commonOperationFailed,
        isError: true,
      );
    }
    return result.isSuccess;
  }

  Future<void> _export() async {
    final l10n = context.l10n;
    if (!await _ensureUnlocked(
      l10n.mfaBackupVerifyToExport,
      forceFresh: true,
    )) {
      return;
    }
    if (_password.text.trim().length < 8) {
      setState(() => _error = l10n.mfaBackupPasswordTooShort);
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => _error = l10n.mfaBackupPasswordMismatch);
      return;
    }
    if (!mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.mfaBackupConfirmExportTitle,
      message: l10n.mfaBackupConfirmExportMessage,
      confirmText: l10n.mfaBackupConfirmExportAction,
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
      showAppSnack(context, context.l10n.mfaBackupExportedToast);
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
        dialogTitle: context.l10n.mfaBackupPickFileDialog,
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
      setState(() => _error = context.l10n.mfaBackupPasswordRequired);
      return;
    }
    if (!await _ensureUnlocked(context.l10n.mfaBackupVerifyToImport)) return;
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
        title: context.l10n.mfaBackupImportDoneTitle,
        message: result.summary,
        confirmText: context.l10n.mfaBackupImportDoneAction,
        cancelText: context.l10n.commonClose,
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
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.mfaBackupTitle)),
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
            child: Text(l10n.mfaBackupIntro, style: theme.textTheme.bodySmall),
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
          Text(l10n.mfaBackupExportSection, style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: InputDecoration(
              labelText: l10n.mfaBackupPasswordLabel,
              hintText: l10n.mfaBackupPasswordHint,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _confirm,
            obscureText: true,
            decoration: InputDecoration(
              labelText: l10n.mfaBackupPasswordConfirmLabel,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            onPressed: _busy ? null : _export,
            icon: const Icon(Icons.lock_outline_rounded, size: 18),
            label: Text(l10n.mfaBackupExportAction),
          ),
          if (_exportedPath != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.mfaBackupExportedTitle,
                      style: theme.textTheme.labelLarge,
                    ),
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
                      l10n.mfaBackupTransferHint,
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
                            showAppSnack(context, l10n.mfaBackupPathCopied);
                          }
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: Text(l10n.mfaBackupCopyPath),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const Divider(height: AppSpacing.xxl),
          Text(l10n.mfaBackupImportSection, style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickBackup,
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: Text(l10n.mfaBackupPickFile),
          ),
          if (_importInfo != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.mfaBackupFileInfoTitle,
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _infoRow(
                      l10n.mfaBackupFormatVersion,
                      'v${_importInfo!.formatVersion}',
                    ),
                    _infoRow(l10n.mfaBackupAppVersion, _importInfo!.appVersion),
                    _infoRow(
                      l10n.mfaBackupCreatedAt,
                      DateTimeUtils.formatDateTime(_importInfo!.createdAt),
                    ),
                    _infoRow(
                      l10n.mfaBackupAccountCount,
                      '${_importInfo!.accountCount}',
                    ),
                    _infoRow(
                      l10n.mfaBackupFileSize,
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
              decoration: InputDecoration(
                labelText: l10n.mfaBackupPasswordLabel,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.tonal(
              onPressed: _busy ? null : _import,
              child: Text(l10n.mfaBackupDecryptAction),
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
