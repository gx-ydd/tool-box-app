import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/services/storage_usage_service.dart';
import '../../../../core/utils/size_format.dart';
import '../../../../core/widgets/app_dialogs.dart';

/// 存储占用统计。
final FutureProvider<StorageUsage> storageUsageProvider =
    FutureProvider<StorageUsage>(
      (ref) => ref.watch(storageUsageServiceProvider).compute(),
    );

/// 设置页「存储空间」区块：分类展示实际可统计的占用，并提供安全清理。
///
/// 只展示平台能够可靠获取的数据；应用本体（APK/IPA）大小没有稳定 API，
/// 明确显示「未知」而不是给出估计值。清理范围严格限定为临时图片缓存，
/// 数据库、附件、备份、草稿与安全存储中的密钥都不会被删除。
class StorageUsageSection extends ConsumerStatefulWidget {
  const StorageUsageSection({super.key});

  @override
  ConsumerState<StorageUsageSection> createState() =>
      _StorageUsageSectionState();
}

class _StorageUsageSectionState extends ConsumerState<StorageUsageSection> {
  bool _clearing = false;

  Future<void> _clearCache(StorageUsage usage) async {
    final reclaimable = usage.clearableCacheBytes;
    if (reclaimable <= 0 || _clearing) return;
    final confirmed = await showConfirmDialog(
      context,
      title: '清理缓存',
      message:
          '将清理 OCR 与图片临时缓存，预计释放 ${formatBytes(reclaimable)}，'
          '并截断数据库 WAL 文件。\n\n'
          '不会删除：任务、IT 资产、知识文档与附件、备份文件、草稿、'
          'MFA 数据与密钥。',
      confirmText: '清理',
    );
    if (!confirmed) return;
    setState(() => _clearing = true);
    try {
      final freed = await ref.read(storageUsageServiceProvider).clearCache();
      if (!mounted) return;
      ref.invalidate(storageUsageProvider);
      showAppSnack(
        context,
        freed > 0 ? '已释放 ${formatBytes(freed)}' : '没有可清理的缓存文件',
      );
    } on Object catch (error) {
      if (!mounted) return;
      showAppSnack(
        context,
        userMessageOf(error, fallback: '清理缓存失败，请稍后重试'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final usageAsync = ref.watch(storageUsageProvider);

    return Card(
      child: usageAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: AppSpacing.md),
              Text('正在统计存储占用…'),
            ],
          ),
        ),
        error: (error, _) => Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                userMessageOf(error, fallback: '存储占用统计失败'),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton.icon(
                onPressed: () => ref.invalidate(storageUsageProvider),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('重新统计'),
              ),
            ],
          ),
        ),
        data: (usage) => _buildBody(context, theme, usage),
      ),
    );
  }

  Widget _buildBody(BuildContext context, ThemeData theme, StorageUsage usage) {
    final reclaimable = usage.clearableCacheBytes;
    return Column(
      children: <Widget>[
        _row(
          theme,
          icon: Icons.phone_android_rounded,
          label: '应用本体',
          value: usage.appInstallKnown
              ? formatBytes(usage.appInstallBytes!)
              : '未知',
          hint: usage.appInstallKnown ? null : '系统未提供可靠的安装包大小接口',
        ),
        _row(
          theme,
          icon: Icons.auto_awesome_outlined,
          label: '本地 OCR 模型',
          value: '随应用内置',
          hint: '离线模型打包在安装包内，不单独占用用户数据，也不参与缓存清理',
        ),
        _row(
          theme,
          icon: Icons.storage_rounded,
          label: 'SQLite 数据库',
          value: formatBytes(usage.databaseBytes),
          hint: '含 -wal / -shm',
        ),
        _row(
          theme,
          icon: Icons.document_scanner_outlined,
          label: 'OCR 临时缓存',
          value: formatBytes(usage.ocrCacheBytes),
          hint: usage.ocrCacheCount == 0 ? null : '${usage.ocrCacheCount} 个文件',
        ),
        _row(
          theme,
          icon: Icons.image_outlined,
          label: '图片缓存',
          value: formatBytes(usage.imageCacheBytes),
          hint: usage.imageCacheCount == 0
              ? null
              : '${usage.imageCacheCount} 个文件',
        ),
        _row(
          theme,
          icon: Icons.attach_file_rounded,
          label: '知识库附件',
          value: formatBytes(usage.knowledgeAttachmentBytes),
          hint: '正式附件，不参与缓存清理',
        ),
        _row(
          theme,
          icon: Icons.backup_outlined,
          label: '备份文件',
          value: formatBytes(usage.backupBytes),
          hint: '用户主动保存，不自动删除',
        ),
        _row(
          theme,
          icon: Icons.shield_outlined,
          label: 'MFA 加密备份',
          value: formatBytes(usage.mfaBackupBytes),
        ),
        _row(
          theme,
          icon: Icons.folder_outlined,
          label: '其它私有文件',
          value: formatBytes(usage.otherPrivateBytes),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '可统计合计 ${formatBytes(usage.totalKnownBytes)}'
                  '（不含应用本体）',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _clearing || reclaimable <= 0
                    ? null
                    : () => _clearCache(usage),
                icon: _clearing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.cleaning_services_outlined, size: 16),
                label: Text(
                  reclaimable <= 0
                      ? '无需清理'
                      : '清理缓存（${formatBytes(reclaimable)}）',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(
    ThemeData theme, {
    required IconData icon,
    required String label,
    required String value,
    String? hint,
  }) {
    return ListTile(
      dense: true,
      leading: Icon(icon, size: 20),
      title: Text(label),
      subtitle: hint == null
          ? null
          : Text(hint, style: theme.textTheme.labelSmall),
      trailing: Text(
        value,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
