import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../presentation/widgets/tool_widgets.dart';

/// 正则表达式测试。
class RegexToolPage extends StatefulWidget {
  const RegexToolPage({super.key});

  @override
  State<RegexToolPage> createState() => _RegexToolPageState();
}

class _RegexToolPageState extends State<RegexToolPage> {
  final TextEditingController _pattern = TextEditingController(
    text: r'\d{3,4}-\d{7,8}',
  );
  final TextEditingController _text = TextEditingController(
    text: '技术支持热线 400-1234567，备用 010-12345678',
  );
  bool _caseSensitive = true;
  bool _multiLine = false;
  List<RegExpMatch> _matches = const <RegExpMatch>[];
  String? _error;
  bool _timedOut = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _pattern.dispose();
    _text.dispose();
    super.dispose();
  }

  void _run() {
    if (_text.text.length > AppConstants.maxRegexTextLength) {
      setState(() {
        _error = '测试文本超过 ${AppConstants.maxRegexTextLength} 字符上限';
        _matches = const <RegExpMatch>[];
      });
      return;
    }
    final stopwatch = Stopwatch()..start();
    try {
      final regex = RegExp(
        _pattern.text,
        caseSensitive: _caseSensitive,
        multiLine: _multiLine,
        unicode: true,
      );
      final matches = <RegExpMatch>[];
      for (final match in regex.allMatches(_text.text)) {
        matches.add(match);
        if (matches.length >= 200) break;
        // 复杂正则可能长时间占用 UI，超过 800ms 立即中止。
        if (stopwatch.elapsedMilliseconds > 800) {
          setState(() => _timedOut = true);
          break;
        }
      }
      setState(() {
        _matches = matches;
        _error = null;
      });
    } on FormatException catch (error) {
      setState(() {
        _error = '正则语法错误：${error.message}';
        _matches = const <RegExpMatch>[];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ToolPageScaffold(
      title: '正则测试',
      subtitle: '最多展示 200 条匹配；输入过长或执行超时会自动中止',
      children: <Widget>[
        if (_error != null) ToolErrorBanner(message: _error!),
        if (_timedOut) const ToolErrorBanner(message: '匹配执行时间过长，已展示部分结果，请简化正则'),
        ToolField(
          controller: _pattern,
          label: '正则表达式',
          hint: r'\d+',
          onSubmitted: (_) => _run(),
        ),
        const SizedBox(height: AppSpacing.md),
        ToolInputCard(
          controller: _text,
          label: '测试文本',
          hint: '输入需要匹配的文本',
          maxLines: 8,
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: <Widget>[
            Expanded(
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('区分大小写'),
                value: _caseSensitive,
                onChanged: (value) => setState(() => _caseSensitive = value),
              ),
            ),
            Expanded(
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('多行模式'),
                value: _multiLine,
                onChanged: (value) => setState(() => _multiLine = value),
              ),
            ),
          ],
        ),
        FilledButton(onPressed: _run, child: const Text('测试匹配')),
        const SizedBox(height: AppSpacing.md),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '匹配结果（${_matches.length}）',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: AppSpacing.sm),
                if (_matches.isEmpty)
                  const Text('没有匹配项')
                else
                  for (var i = 0; i < _matches.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          SelectableText(
                            '[${i + 1}] ${_matches[i].group(0)}'
                            '  (${_matches[i].start}-${_matches[i].end})',
                            style: const TextStyle(fontFamily: 'monospace'),
                          ),
                          if (_matches[i].groupCount > 1)
                            Padding(
                              padding: const EdgeInsets.only(left: 16),
                              child: Text(
                                <String>[
                                  for (
                                    var g = 1;
                                    g <= _matches[i].groupCount;
                                    g++
                                  )
                                    '组$g: ${_matches[i].group(g) ?? '未匹配'}',
                                ].join('   '),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
