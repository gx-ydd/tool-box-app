import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../domain/dev_text_tools.dart';
import '../../presentation/widgets/tool_widgets.dart';

/// JSON 格式化 / 压缩 / 校验。
class JsonToolPage extends StatefulWidget {
  const JsonToolPage({super.key});

  @override
  State<JsonToolPage> createState() => _JsonToolPageState();
}

class _JsonToolPageState extends State<JsonToolPage> {
  final TextEditingController _input = TextEditingController();
  String _output = '';
  String? _error;
  int _indent = 2;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _run({required bool minify}) {
    FocusScope.of(context).unfocus();
    try {
      final result = minify
          ? DevTextTools.minifyJson(_input.text)
          : DevTextTools.formatJson(_input.text, indent: _indent);
      setState(() {
        _output = result.output;
        _error = null;
      });
      showAppSnack(
        context,
        '已${minify ? '压缩' : '格式化'}（${result.byteLength} 字节）',
      );
    } on AppException catch (error) {
      setState(() {
        _error = error.message;
        _output = '';
      });
    }
  }

  void _validate() {
    final error = DevTextTools.validateJson(_input.text);
    setState(() {
      _error = error;
    });
    showAppSnack(context, error ?? 'JSON 格式合法', isError: error != null);
  }

  @override
  Widget build(BuildContext context) {
    return ToolPageScaffold(
      title: 'JSON 格式化',
      subtitle: '支持格式化、压缩与合法性校验；错误会提示具体行列位置',
      children: <Widget>[
        if (_error != null) ToolErrorBanner(message: _error!),
        ToolInputCard(
          controller: _input,
          label: 'JSON 输入',
          hint: '{"name": "nginx", "port": 80}',
          maxLines: 12,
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
              child: OutlinedButton(
                onPressed: _validate,
                child: const Text('校验'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _run(minify: true),
                child: const Text('压缩'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: FilledButton(
                onPressed: () => _run(minify: false),
                child: const Text('格式化'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: <Widget>[
            const Text('缩进'),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Slider(
                value: _indent.toDouble(),
                min: 2,
                max: 8,
                divisions: 6,
                label: '$_indent 空格',
                onChanged: (value) => setState(() => _indent = value.round()),
              ),
            ),
            Text('$_indent'),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        ToolOutputCard(title: '处理结果', content: _output),
      ],
    );
  }
}
