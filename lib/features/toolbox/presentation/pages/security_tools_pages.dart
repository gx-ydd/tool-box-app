import 'dart:io';

import 'package:file_picker/file_picker.dart';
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
import '../../../../core/utils/hash_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../domain/password_generator.dart';
import '../widgets/tool_widgets.dart';

// ---------------------------------------------------------------- 密码生成

/// 密码学安全随机密码生成器（不保存任何生成历史）。
class PasswordGeneratorPage extends ConsumerStatefulWidget {
  const PasswordGeneratorPage({super.key});

  @override
  ConsumerState<PasswordGeneratorPage> createState() =>
      _PasswordGeneratorPageState();
}

class _PasswordGeneratorPageState extends ConsumerState<PasswordGeneratorPage> {
  int _length = 16;
  bool _lower = true;
  bool _upper = true;
  bool _digits = true;
  bool _symbols = true;
  bool _excludeAmbiguous = true;
  int _batch = 1;
  List<String> _results = <String>[];
  bool _masked = true;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  PasswordOptions get _options => PasswordOptions(
    length: _length,
    useLowercase: _lower,
    useUppercase: _upper,
    useDigits: _digits,
    useSymbols: _symbols,
    excludeAmbiguous: _excludeAmbiguous,
  );

  void _generate() {
    try {
      final generator = ref.read(passwordGeneratorProvider);
      setState(() => _results = generator.generateBatch(_options, _batch));
    } on AppException catch (error) {
      showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _copy(String value) async {
    await ref
        .read(secureClipboardServiceProvider)
        .copy(value, sensitive: true, clearAfter: const Duration(seconds: 30));
    if (mounted) showAppSnack(context, '已复制，30 秒后自动清理剪贴板');
  }

  @override
  Widget build(BuildContext context) {
    final strength = PasswordGenerator.estimate(_options);
    final theme = Theme.of(context);
    return ToolPageScaffold(
      title: '密码生成器',
      subtitle: '使用密码学安全随机数；生成结果不保存、不上传，也不进入 AI 对话',
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text('长度', style: theme.textTheme.labelLarge),
                    Expanded(
                      child: Slider(
                        value: _length.toDouble(),
                        min: 6,
                        max: 64,
                        divisions: 58,
                        label: '$_length',
                        onChanged: (value) {
                          setState(() => _length = value.round());
                          _generate();
                        },
                      ),
                    ),
                    Text('$_length'),
                  ],
                ),
                Row(
                  children: <Widget>[
                    Text('强度：', style: theme.textTheme.bodySmall),
                    Text(
                      strength.label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: switch (strength) {
                          PasswordStrength.weak => theme.colorScheme.error,
                          PasswordStrength.medium => Colors.orange,
                          PasswordStrength.strong => Colors.green,
                          PasswordStrength.excellent => Colors.teal,
                        },
                      ),
                    ),
                    const Spacer(),
                    Text('批量 $_batch', style: theme.textTheme.bodySmall),
                    SizedBox(
                      width: 120,
                      child: Slider(
                        value: _batch.toDouble(),
                        min: 1,
                        max: 10,
                        divisions: 9,
                        onChanged: (value) =>
                            setState(() => _batch = value.round()),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: AppSpacing.sm,
                  children: <Widget>[
                    FilterChip(
                      label: const Text('小写'),
                      selected: _lower,
                      onSelected: (value) {
                        setState(() => _lower = value);
                        _generate();
                      },
                    ),
                    FilterChip(
                      label: const Text('大写'),
                      selected: _upper,
                      onSelected: (value) {
                        setState(() => _upper = value);
                        _generate();
                      },
                    ),
                    FilterChip(
                      label: const Text('数字'),
                      selected: _digits,
                      onSelected: (value) {
                        setState(() => _digits = value);
                        _generate();
                      },
                    ),
                    FilterChip(
                      label: const Text('符号'),
                      selected: _symbols,
                      onSelected: (value) {
                        setState(() => _symbols = value);
                        _generate();
                      },
                    ),
                    FilterChip(
                      label: const Text('排除易混淆'),
                      selected: _excludeAmbiguous,
                      onSelected: (value) {
                        setState(() => _excludeAmbiguous = value);
                        _generate();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: <Widget>[
            Expanded(
              child: FilledButton.icon(
                onPressed: _generate,
                icon: const Icon(Icons.casino_outlined, size: 18),
                label: const Text('重新生成'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            IconButton.outlined(
              tooltip: _masked ? '显示' : '隐藏',
              onPressed: () => setState(() => _masked = !_masked),
              icon: Icon(
                _masked
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        for (var i = 0; i < _results.length; i++)
          Card(
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: ListTile(
              title: SelectableText(
                _masked ? '•' * _results[i].length : _results[i],
                style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
              ),
              trailing: IconButton(
                tooltip: '复制',
                onPressed: () => _copy(_results[i]),
                icon: const Icon(Icons.copy_rounded, size: 18),
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- 哈希

/// 哈希计算（文本与文件，文件流式读取）。
class HashToolPage extends ConsumerStatefulWidget {
  const HashToolPage({super.key});

  @override
  ConsumerState<HashToolPage> createState() => _HashToolPageState();
}

class _HashToolPageState extends ConsumerState<HashToolPage> {
  final TextEditingController _text = TextEditingController();
  HashAlgorithm _algorithm = HashAlgorithm.sha256;
  String _textResult = '';
  String _filePath = '';
  String _fileResult = '';
  String? _fileError;
  bool _hashing = false;
  double _progress = 0;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _hashText() {
    if (_text.text.isEmpty) {
      showAppSnack(context, '请输入文本', isError: true);
      return;
    }
    try {
      setState(() {
        _textResult = HashUtils.hexOfText(_algorithm, _text.text);
      });
    } on Object catch (error) {
      showAppSnack(context, '计算失败：$error', isError: true);
    }
  }

  Future<void> _pickFile() async {
    try {
      final files = await FilePicker.pickFiles();
      final path = files.isEmpty ? null : files.single.path;
      if (path == null) return;
      setState(() {
        _filePath = path;
        _fileResult = '';
        _fileError = null;
        _hashing = true;
        _progress = 0;
      });
      final hash = await HashUtils.hashFile(
        path,
        algorithm: _algorithm,
        onProgress: (read, total) {
          if (!mounted || total <= 0) return;
          setState(() => _progress = (read / total).clamp(0, 1));
        },
      );
      if (!mounted) return;
      setState(() {
        _fileResult = hash;
        _hashing = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _fileError = '计算失败：$error';
        _hashing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ToolPageScaffold(
      title: '哈希计算',
      subtitle: 'MD5 / SHA1 仅用于兼容性校验，不建议用于密码存储',
      children: <Widget>[
        SegmentedButton<HashAlgorithm>(
          segments: const <ButtonSegment<HashAlgorithm>>[
            ButtonSegment(value: HashAlgorithm.md5, label: Text('MD5')),
            ButtonSegment(value: HashAlgorithm.sha1, label: Text('SHA1')),
            ButtonSegment(value: HashAlgorithm.sha256, label: Text('SHA256')),
            ButtonSegment(value: HashAlgorithm.sha512, label: Text('SHA512')),
          ],
          selected: <HashAlgorithm>{_algorithm},
          showSelectedIcon: false,
          onSelectionChanged: (selection) => setState(() {
            _algorithm = selection.first;
            _textResult = '';
            _fileResult = '';
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        ToolInputCard(
          controller: _text,
          label: '文本哈希',
          hint: '输入需要计算摘要的文本',
          onClear: () => setState(() {
            _text.clear();
            _textResult = '';
          }),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(onPressed: _hashText, child: const Text('计算文本哈希')),
        const SizedBox(height: AppSpacing.md),
        ToolOutputCard(title: '${_algorithm.label} 摘要', content: _textResult),
        const SizedBox(height: AppSpacing.xl),
        ToolSectionLabel(
          '文件哈希',
          trailing: TextButton(onPressed: _pickFile, child: const Text('选择文件')),
        ),
        if (_filePath.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _filePath.split(Platform.pathSeparator).last,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (_hashing) ...[
                    LinearProgressIndicator(value: _progress),
                    const SizedBox(height: AppSpacing.sm),
                    Text('正在计算… ${(_progress * 100).toStringAsFixed(0)}%'),
                  ] else if (_fileError != null)
                    ToolErrorBanner(message: _fileError!)
                  else
                    SelectableText(
                      _fileResult,
                      style: const TextStyle(fontFamily: 'monospace'),
                    ),
                ],
              ),
            ),
          )
        else
          const Text('大文件采用流式读取，不会整体载入内存'),
      ],
    );
  }
}

// ---------------------------------------------------------------- 二维码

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
