import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../domain/dev_text_tools.dart';
import '../../presentation/widgets/tool_widgets.dart';

/// URL 编解码（完整 URL / 组件模式）。
class UrlToolPage extends StatefulWidget {
  const UrlToolPage({super.key});

  @override
  State<UrlToolPage> createState() => _UrlToolPageState();
}

class _UrlToolPageState extends State<UrlToolPage> {
  final TextEditingController _input = TextEditingController();
  String _output = '';
  String? _error;
  bool _componentMode = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _run({required bool encode}) {
    try {
      final text = _input.text;
      final result = encode
          ? (_componentMode
                ? DevTextTools.urlEncodeComponent(text)
                : DevTextTools.urlEncodeFull(text))
          : (_componentMode
                ? DevTextTools.urlDecodeComponent(text)
                : DevTextTools.urlDecodeFull(text));
      setState(() {
        _output = result;
        _error = null;
      });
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
      title: 'URL 编解码',
      subtitle: '组件模式会编码 :/?& 等保留字符；完整 URL 模式保留 URL 结构',
      children: <Widget>[
        if (_error != null) ToolErrorBanner(message: _error!),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('组件模式'),
          subtitle: const Text('对整个输入做百分号编码，适合参数值'),
          value: _componentMode,
          onChanged: (value) => setState(() => _componentMode = value),
        ),
        ToolInputCard(
          controller: _input,
          label: '输入',
          hint: 'https://例子.com/搜索?q=运维 或 %E8%BF%90%E7%BB%B4',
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
              child: FilledButton(
                onPressed: () => _run(encode: true),
                child: const Text('编码'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _run(encode: false),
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
