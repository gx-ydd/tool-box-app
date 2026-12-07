import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../domain/dev_text_tools.dart';
import '../../presentation/widgets/tool_widgets.dart';

/// UUID v4 生成（支持批量）。
class UuidToolPage extends StatefulWidget {
  const UuidToolPage({super.key});

  @override
  State<UuidToolPage> createState() => _UuidToolPageState();
}

class _UuidToolPageState extends State<UuidToolPage> {
  int _count = 1;
  List<String> _results = <String>[];

  @override
  void initState() {
    super.initState();
    _generate();
  }

  void _generate() {
    try {
      setState(() => _results = DevTextTools.uuidBatch(_count));
    } on AppException catch (error) {
      showAppSnack(context, error.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ToolPageScaffold(
      title: 'UUID 生成',
      subtitle: '使用密码学安全随机数生成 UUID v4',
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Slider(
                value: _count.toDouble(),
                min: 1,
                max: AppConstants.maxBatchGenerateCount.toDouble(),
                divisions: AppConstants.maxBatchGenerateCount - 1,
                label: '$_count 个',
                onChanged: (value) => setState(() => _count = value.round()),
              ),
            ),
            Text('$_count 个'),
          ],
        ),
        FilledButton.icon(
          onPressed: _generate,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('重新生成'),
        ),
        const SizedBox(height: AppSpacing.md),
        ToolOutputCard(
          title: '生成结果',
          content: _results.join('\n'),
          emptyHint: '点击上方按钮生成',
        ),
      ],
    );
  }
}
