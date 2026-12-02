import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/services/image_source_service.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../domain/services/asset_ai_parser.dart';
import '../../domain/services/asset_recognition_service.dart';
import '../providers/asset_providers.dart';
import '../providers/asset_scan_controller.dart';

/// 智能资产录入页。
///
/// 流程：拍照/相册 → 本地 OCR → 用户确认待发送文本 → AI 结构化 → 预览导入。
/// 页面只与 `AssetScanController` 交互，不直接调用识别或导入服务。
class AssetScanPage extends ConsumerStatefulWidget {
  const AssetScanPage({super.key, this.initialSource});

  final AssetImageSource? initialSource;

  @override
  ConsumerState<AssetScanPage> createState() => _AssetScanPageState();
}

class _AssetScanPageState extends ConsumerState<AssetScanPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    final notifier = ref.read(assetScanControllerProvider.notifier);
    await notifier.reset();
    final source = widget.initialSource;
    if (source == null) return;
    await notifier.pickImage(source);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(assetScanControllerProvider);
    final notifier = ref.read(assetScanControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.assetScanTitle),
        actions: <Widget>[
          if (state.local != null)
            IconButton(
              tooltip: AppStrings.assetReselect,
              onPressed: state.isBusy ? null : () => _showSourceSheet(notifier),
              icon: const Icon(Icons.add_photo_alternate_outlined),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: switch (state.stage) {
        RecognitionStage.recognizing || RecognitionStage.parsingLayout =>
          const LoadingView(message: AppStrings.assetRecognizing),
        RecognitionStage.analyzing => const LoadingView(
          message: AppStrings.assetAnalyzing,
        ),
        RecognitionStage.awaitingApproval => _ReviewTextPanel(
          state: state,
          notifier: notifier,
        ),
        RecognitionStage.completed => _CompletedPanel(
          state: state,
          onOpenReview: () => context.push(RoutePath.assetReview),
          onRescan: () => _showSourceSheet(notifier),
        ),
        RecognitionStage.failed => ErrorState(
          message: state.errorMessage ?? AppStrings.operationFailed,
          onRetry: () => _showSourceSheet(notifier),
          retryLabel: AppStrings.assetReScan,
        ),
        RecognitionStage.idle => _LandingPanel(
          onCamera: () => notifier.pickImage(AssetImageSource.camera),
          onGallery: () => notifier.pickImage(AssetImageSource.gallery),
        ),
      },
    );
  }

  Future<void> _showSourceSheet(AssetScanController notifier) async {
    final source = await showModalBottomSheet<AssetImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text(AppStrings.assetTakePhoto),
              onTap: () =>
                  Navigator.of(sheetContext).pop(AssetImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text(AppStrings.assetPickGallery),
              onTap: () =>
                  Navigator.of(sheetContext).pop(AssetImageSource.gallery),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
    if (source == null) return;
    await notifier.pickImage(source);
    if (!mounted) return;
    final error = ref.read(assetScanControllerProvider).errorMessage;
    if (error != null) showAppSnack(context, error, isError: true);
  }
}

/// 初始状态：说明能力并选择图片来源。
class _LandingPanel extends StatelessWidget {
  const _LandingPanel({required this.onCamera, required this.onGallery});

  final VoidCallback onCamera;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: <Widget>[
        const SizedBox(height: AppSpacing.xl),
        Icon(
          Icons.document_scanner_outlined,
          size: 56,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          '截图变资产清单',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          AppStrings.assetEmptyMessage,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        FilledButton.icon(
          onPressed: onCamera,
          icon: const Icon(Icons.photo_camera_outlined),
          label: const Text(AppStrings.assetTakePhoto),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          onPressed: onGallery,
          icon: const Icon(Icons.photo_library_outlined),
          label: const Text(AppStrings.assetPickGallery),
        ),
        const SizedBox(height: AppSpacing.xl),
        const _PrivacyCard(),
      ],
    );
  }
}

class _PrivacyCard extends StatelessWidget {
  const _PrivacyCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            Icons.lock_outline_rounded,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              AppStrings.assetPrivacyNotice,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 本地识别完成后的确认面板：可编辑待发送文本。
class _ReviewTextPanel extends ConsumerWidget {
  const _ReviewTextPanel({required this.state, required this.notifier});

  final AssetScanState state;
  final AssetScanController notifier;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final local = state.local!;
    final aiReady = ref.watch(aiReadyProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: <Widget>[
        if (state.imagePath != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            child: Image.file(
              File(state.imagePath!),
              height: 160,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                height: 160,
                alignment: Alignment.center,
                color: theme.colorScheme.surfaceContainerHighest,
                child: const Text('图片预览不可用'),
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: <Widget>[
            _StatChip(
              icon: Icons.timer_outlined,
              label: '${local.processingTimeMs} ms',
            ),
            _StatChip(
              icon: Icons.text_fields_rounded,
              label: '${local.tokenCount} 个文字块',
            ),
            _StatChip(
              icon: Icons.table_rows_outlined,
              label: '${local.rowCount} 行',
            ),
            if (local.hints.externalIds.isNotEmpty)
              _StatChip(
                icon: Icons.badge_outlined,
                label: '${local.hints.externalIds.length} 个实例 ID',
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        const _PrivacyCard(),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: <Widget>[
            Expanded(child: Text('识别原文', style: theme.textTheme.titleSmall)),
            TextButton.icon(
              onPressed: () => _copy(context, state.text),
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: const Text(AppStrings.copyMessage),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        TextFormField(
          key: ValueKey<LocalRecognitionResult>(local),
          initialValue: state.text,
          maxLines: 12,
          minLines: 6,
          onChanged: notifier.updateText,
          decoration: const InputDecoration(
            hintText: AppStrings.assetOcrEditableHint,
            alignLabelWithHint: true,
          ),
        ),
        if (state.textEdited)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              '文本已被修改：为保证脱敏有效，本次不再发送文字坐标，表格还原精度可能下降。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.tertiary,
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('查看还原的表格行'),
          subtitle: Text(
            '按坐标还原，用于提高字段对应准确率',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          children: <Widget>[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.4,
                ),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: SelectableText(
                local.structuredText.isEmpty
                    ? '未能还原表格行，将按原始文本分析'
                    : local.structuredText,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.6),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
        if (state.errorMessage != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            state.errorMessage!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
          if (state.aiRawResponse != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    _showRawResponse(context, state.aiRawResponse!),
                icon: const Icon(Icons.code_rounded, size: 16),
                label: const Text('查看 AI 原始返回'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
        ],
        if (aiReady.value == false) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Card(
            color: theme.colorScheme.errorContainer.withValues(alpha: 0.5),
            child: ListTile(
              leading: const Icon(Icons.smart_toy_outlined),
              title: const Text(AppStrings.assetAiNotConfigured),
              subtitle: const Text('结构化分析复用「设置 - AI 服务配置」'),
              trailing: TextButton(
                onPressed: () => context.push(RoutePath.aiSettings),
                child: const Text(AppStrings.configureNow),
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        FilledButton.icon(
          onPressed: state.canAnalyze && aiReady.value != false
              ? () => _analyze(context, ref)
              : null,
          icon: const Icon(Icons.auto_awesome_rounded),
          label: const Text(AppStrings.assetSendToAi),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          onPressed: state.isBusy ? null : notifier.cropCurrent,
          icon: const Icon(Icons.crop_rounded),
          label: const Text(AppStrings.assetCrop),
        ),
      ],
    );
  }

  Future<void> _analyze(BuildContext context, WidgetRef ref) async {
    final ok = await notifier.analyze();
    if (!context.mounted) return;
    if (!ok) {
      final message = ref.read(assetScanControllerProvider).errorMessage;
      if (message != null) showAppSnack(context, message, isError: true);
      return;
    }
    await context.push<void>(RoutePath.assetReview);
    if (!context.mounted) return;
    final latest = ref.read(assetScanControllerProvider);
    // 导入完成后批次已写入且状态回到 idle，此时退出识别页返回资产列表。
    if (latest.stage == RecognitionStage.idle && latest.batchId != null) {
      context.pop();
    }
  }

  Future<void> _showRawResponse(BuildContext context, String raw) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('AI 原始返回'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(
              raw.isEmpty ? '（空内容）' : raw,
              style: Theme.of(dialogContext).textTheme.bodySmall,
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: raw));
              Navigator.of(dialogContext).pop();
              showAppSnack(context, AppStrings.copied);
            },
            child: const Text(AppStrings.copyMessage),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(AppStrings.close),
          ),
        ],
      ),
    );
  }

  void _copy(BuildContext context, String text) {
    // 复制使用系统剪贴板，避免额外依赖。
    Clipboard.setData(ClipboardData(text: text));
    showAppSnack(context, AppStrings.copied);
  }
}

/// AI 分析完成后的中间状态。
class _CompletedPanel extends StatelessWidget {
  const _CompletedPanel({
    required this.state,
    required this.onOpenReview,
    required this.onRescan,
  });

  final AssetScanState state;
  final VoidCallback onOpenReview;
  final VoidCallback onRescan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final needReview = state.drafts.where((item) => item.needsReview).length;
    final stats = state.statistics;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: <Widget>[
        const SizedBox(height: AppSpacing.lg),
        Icon(
          Icons.check_circle_outline_rounded,
          size: 56,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          '识别到 ${state.drafts.length} 个资产',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          needReview > 0
              ? '其中 $needReview 个需要人工复核，请在导入前核对字段'
              : '字段已完成本地证据校验，可进入预览确认',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (stats != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _StatisticsCard(stats: stats),
        ],
        if (state.warnings.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          for (final warning in state.warnings)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text(
                '· $warning',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.tertiary,
                ),
              ),
            ),
        ],
        const SizedBox(height: AppSpacing.xl),
        FilledButton(onPressed: onOpenReview, child: const Text('查看并导入')),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(
          onPressed: onRescan,
          child: const Text(AppStrings.assetReScan),
        ),
      ],
    );
  }
}

/// V2 分析统计指标卡片：展示 OCR 字符数/压缩比/Token/本地解析/AI/批次进度。
class _StatisticsCard extends StatelessWidget {
  const _StatisticsCard({required this.stats});

  final AnalysisStatistics stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compressionPercent = ((1 - stats.compressionRatio) * 100)
        .round()
        .clamp(0, 99);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('数据优化与分析统计', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                _StatChip(
                  icon: Icons.text_fields_outlined,
                  label: '原始 ${stats.rawOcrChars} 字',
                ),
                _StatChip(
                  icon: Icons.compress_rounded,
                  label: '优化 ${stats.optimizedChars} 字',
                ),
                _StatChip(
                  icon: Icons.trending_down_rounded,
                  label: '压缩 $compressionPercent%',
                ),
                _StatChip(
                  icon: Icons.token_outlined,
                  label: '~${stats.estimatedTokens} Token',
                ),
                _StatChip(
                  icon: Icons.memory_rounded,
                  label: '本地 ${stats.localParsedCount} 条',
                ),
                _StatChip(
                  icon: Icons.smart_toy_outlined,
                  label: 'AI ${stats.aiAnalyzedCount} 条',
                ),
                if (stats.batchCount > 0)
                  _StatChip(
                    icon: Icons.layers_outlined,
                    label:
                        '${stats.completedBatches}/${stats.batchCount} 批成功'
                        '${stats.failedBatches > 0 ? ' · 失败 ${stats.failedBatches}' : ''}',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
