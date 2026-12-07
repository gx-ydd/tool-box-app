import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../presentation/widgets/tool_widgets.dart';

/// 二维码生成与本地识别。
class QrToolPage extends ConsumerStatefulWidget {
  const QrToolPage({super.key});

  @override
  ConsumerState<QrToolPage> createState() => _QrToolPageState();
}

class _QrToolPageState extends ConsumerState<QrToolPage> {
  final TextEditingController _input = TextEditingController();
  String _content = '';
  String? _scanResult;
  String? _error;
  bool _scanning = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _scan({required bool camera}) async {
    final source = ref.read(imageSourceServiceProvider);
    String? path;
    try {
      setState(() {
        _scanning = true;
        _error = null;
      });
      final file = camera
          ? await source.takePhoto()
          : await source.pickFromGallery();
      if (file == null) {
        if (mounted) setState(() => _scanning = false);
        return;
      }
      path = await source.persistToTemp(file);
      final result = await ref.read(qrScanServiceProvider).scanImagePath(path);
      if (!mounted) return;
      if (result.isEmpty) {
        setState(() {
          _error = result.errorMessage ?? '未识别到二维码';
          _scanResult = null;
          _scanning = false;
        });
        return;
      }
      final value = result.first!;
      setState(() {
        _scanResult = value;
        _scanning = false;
      });
      if (result.containsOtpUri) {
        final go = await showConfirmDialog(
          context,
          title: '识别到验证器二维码',
          message:
              '这是 TOTP 验证器配置（otpauth）链接。为避免密钥泄露，'
              '本页面不会发送给 AI，也不保存内容。是否前往「虚拟 MFA」导入？',
          confirmText: '去导入',
        );
        if (go && mounted) context.push(RoutePath.mfaAdd);
      }
    } on AppException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _scanning = false;
        });
      }
    } finally {
      await source.deleteQuietly(path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ToolPageScaffold(
      title: '二维码工具',
      subtitle: '生成文本/URL 二维码；识别在本机完成，内容不会上传或发送给 AI',
      children: <Widget>[
        ToolInputCard(
          controller: _input,
          label: '二维码内容',
          hint: '文本或 URL',
          maxLines: 4,
          onClear: () => setState(() {
            _input.clear();
            _content = '';
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          onPressed: () => setState(() => _content = _input.text.trim()),
          child: const Text('生成二维码'),
        ),
        const SizedBox(height: AppSpacing.md),
        if (_content.isNotEmpty)
          Center(
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              ),
              child: QrImageView(
                data: _content,
                version: QrVersions.auto,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.xl),
        ToolSectionLabel('扫码识别'),
        if (_error != null) ToolErrorBanner(message: _error!),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _scanning ? null : () => _scan(camera: true),
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: const Text('拍照扫码'),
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
        const SizedBox(height: AppSpacing.md),
        if (_scanning) const LinearProgressIndicator(),
        if (_scanResult != null)
          ToolOutputCard(
            title: '识别结果',
            content: _scanResult!,
            trailing: IconButton(
              tooltip: '复制',
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _scanResult!));
                if (context.mounted) showAppSnack(context, '已复制');
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
            ),
          ),
        if (_scanResult == null && !_scanning)
          Text(
            '识别结果不会保存历史记录；包含敏感信息的二维码请勿分享截图。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// 供工具箱页面共用的提示：敏感内容不会进入 AI。
const String sensitiveToolNotice =
    '该工具不记录输入与输出，也不会发送给 ${AppConstants.appName} 的 AI 助手';
