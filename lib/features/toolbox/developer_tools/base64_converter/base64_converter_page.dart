import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../domain/dev_text_tools.dart';
import '../../presentation/widgets/tool_widgets.dart';

/// Base64 / Base64URL 编解码（UTF-8）。
class Base64ToolPage extends StatefulWidget {
  const Base64ToolPage({super.key});

  @override
  State<Base64ToolPage> createState() => _Base64ToolPageState();
}

class _Base64ToolPageState extends State<Base64ToolPage> {
  final TextEditingController _input = TextEditingController();
  String _output = '';
  String? _error;
  bool _urlSafe = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _encode() {
    try {
      final result = DevTextTools.base64EncodeText(
        _input.text,
        urlSafe: _urlSafe,
      );
      setState(() {
        _output = result;
        _error = null;
      });
    } on AppException catch (error) {
      setState(() => _error = error.message);
    }
  }

  void _decode() {
    try {
      final result = DevTextTools.base64DecodeText(
        _input.text,
        urlSafe: _urlSafe,
      );
      setState(() {
        _output = result.output;
        _error = null;
      });
      showAppSnack(context, '解码完成（${result.bytes.length} 字节）');
    } on AppException catch (error) {
      setState(() {
        _error = error.message;
        _output = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ToolPageScaffold(
      title: 'Base64 编解码',
      subtitle: '使用 UTF-8 编码；Base64URL 会去掉填充符并替换 +/ 为 -_',
      children: <Widget>[
        if (_error != null) ToolErrorBanner(message: _error!),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Base64URL 模式'),
          subtitle: const Text('适合 URL 参数与 JWT 场景'),
          value: _urlSafe,
          onChanged: (value) => setState(() => _urlSafe = value),
        ),
        ToolInputCard(
          controller: _input,
          label: '输入',
          hint: '文本或 Base64 字符串',
          onClear: () => setState(() {
            _input.clear();
            _output = '';
            _error = null;
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: <Widget>[
            Expanded(
              child: FilledButton(onPressed: _encode, child: const Text('编码')),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: OutlinedButton(
                onPressed: _decode,
                child: const Text('解码'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        ToolOutputCard(title: '结果', content: _output),
      ],
    );
  }
}
