import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/utils/hash_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../presentation/widgets/tool_widgets.dart';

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
