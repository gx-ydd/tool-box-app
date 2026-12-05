import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../domain/cron_expression.dart';
import '../../domain/dev_text_tools.dart';
import '../../domain/jwt_decoder.dart';
import '../widgets/tool_widgets.dart';

// ---------------------------------------------------------------- JSON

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

// ---------------------------------------------------------------- Base64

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

// ---------------------------------------------------------------- URL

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

// ---------------------------------------------------------------- UUID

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

// ---------------------------------------------------------------- 时间戳

/// Unix 时间戳与本地/UTC 时间互转。
class TimestampToolPage extends StatefulWidget {
  const TimestampToolPage({super.key});

  @override
  State<TimestampToolPage> createState() => _TimestampToolPageState();
}

class _TimestampToolPageState extends State<TimestampToolPage> {
  final TextEditingController _timestamp = TextEditingController();
  DateTime? _parsed;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc();
    _timestamp.text = DevTextTools.toSeconds(now).toString();
    _parsed = now;
  }

  @override
  void dispose() {
    _timestamp.dispose();
    super.dispose();
  }

  void _parse() {
    try {
      final value = DevTextTools.parseTimestamp(_timestamp.text);
      setState(() {
        _parsed = value;
        _error = null;
      });
    } on AppException catch (error) {
      setState(() {
        _error = error.message;
        _parsed = null;
      });
    }
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(1970),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now),
    );
    if (time == null) return;
    final value = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      _timestamp.text = DevTextTools.toSeconds(value).toString();
      _parsed = value.toUtc();
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final value = _parsed;
    return ToolPageScaffold(
      title: '时间戳转换',
      subtitle: '10 位按秒解析，13 位按毫秒解析',
      children: <Widget>[
        if (_error != null) ToolErrorBanner(message: _error!),
        ToolField(
          controller: _timestamp,
          label: 'Unix 时间戳',
          hint: '例如 1767225600',
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: <Widget>[
            Expanded(
              child: FilledButton(onPressed: _parse, child: const Text('转换')),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: OutlinedButton(
                onPressed: _pickDateTime,
                child: const Text('选择日期'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (value != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: <Widget>[
                  ToolResultRow(
                    label: '本地时间',
                    value: DateTimeUtils.formatDateTime(value),
                    copyable: true,
                  ),
                  ToolResultRow(
                    label: 'UTC 时间',
                    value: value.toIso8601String(),
                    copyable: true,
                  ),
                  ToolResultRow(
                    label: '秒级',
                    value: DevTextTools.toSeconds(value).toString(),
                    copyable: true,
                  ),
                  ToolResultRow(
                    label: '毫秒级',
                    value: DevTextTools.toMilliseconds(value).toString(),
                    copyable: true,
                  ),
                  ToolResultRow(
                    label: '时区',
                    value: DateTime.now().timeZoneName,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Cron

/// Cron 五字段解析与下次执行时间。
class CronToolPage extends StatefulWidget {
  const CronToolPage({super.key});

  @override
  State<CronToolPage> createState() => _CronToolPageState();
}

class _CronToolPageState extends State<CronToolPage> {
  final TextEditingController _input = TextEditingController(text: '0 3 * * *');
  CronExpression? _expression;
  List<DateTime> _runs = const <DateTime>[];
  String? _error;

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _parse() {
    try {
      final expression = CronExpression.parse(_input.text);
      final offset = DateTime.now().timeZoneOffset;
      setState(() {
        _expression = expression;
        _runs = expression.nextRuns(count: 5, utcOffset: offset);
        _error = null;
      });
    } on AppException catch (error) {
      setState(() {
        _error = error.message;
        _expression = null;
        _runs = const <DateTime>[];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ToolPageScaffold(
      title: 'Cron 表达式解析',
      subtitle: '仅支持标准五字段（分 时 日 月 周）；Quartz 六/七字段会明确提示',
      children: <Widget>[
        if (_error != null) ToolErrorBanner(message: _error!),
        ToolField(
          controller: _input,
          label: 'Cron 表达式',
          hint: '0 3 * * *',
          onSubmitted: (_) => _parse(),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(onPressed: _parse, child: const Text('解析')),
        const SizedBox(height: AppSpacing.md),
        if (_expression != null) ...<Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('含义', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: AppSpacing.sm),
                  SelectableText(_expression!.describe()),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    '接下来 5 次执行（${DateTime.now().timeZoneName}）',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (_runs.isEmpty)
                    const Text('按当前规则在未来 4 年内没有可执行时间')
                  else
                    for (final run in _runs)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: <Widget>[
                            const Icon(Icons.schedule_rounded, size: 14),
                            const SizedBox(width: 6),
                            Text(
                              '${DateTimeUtils.formatDateTime(run)}  '
                              '${DateTimeUtils.weekdayLabel(run.weekday)}',
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- JWT

/// JWT 解析（只解码，不验证签名）。
class JwtToolPage extends StatefulWidget {
  const JwtToolPage({super.key});

  @override
  State<JwtToolPage> createState() => _JwtToolPageState();
}

class _JwtToolPageState extends State<JwtToolPage> {
  final TextEditingController _input = TextEditingController();
  JwtDecoded? _decoded;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _decode() {
    try {
      final decoded = JwtDecoder.decode(_input.text);
      setState(() {
        _decoded = decoded;
        _error = null;
      });
    } on AppException catch (error) {
      setState(() {
        _error = error.message;
        _decoded = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final decoded = _decoded;
    return ToolPageScaffold(
      title: 'JWT 解析',
      subtitle: '仅解码内容，不校验签名；请勿在共享设备上留下 Token',
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          margin: const EdgeInsets.only(bottom: AppSpacing.md),
          decoration: BoxDecoration(
            color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: theme.colorScheme.onTertiaryContainer,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '解码成功不代表签名验证通过。本工具不联网、不保存内容，也不会发送给 AI。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_error != null) ToolErrorBanner(message: _error!),
        ToolInputCard(
          controller: _input,
          label: 'JWT',
          hint: 'eyJhbGciOi...',
          maxLines: 6,
          onClear: () => setState(() {
            _input.clear();
            _decoded = null;
            _error = null;
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(onPressed: _decode, child: const Text('解析')),
        const SizedBox(height: AppSpacing.md),
        if (decoded != null) ...<Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: <Widget>[
                  ToolResultRow(label: '算法', value: decoded.algorithm ?? '未声明'),
                  ToolResultRow(label: '签发方', value: decoded.issuer ?? '—'),
                  ToolResultRow(label: '主体', value: decoded.subject ?? '—'),
                  if (decoded.audience.isNotEmpty)
                    ToolResultRow(
                      label: '受众',
                      value: decoded.audience.join('、'),
                    ),
                  ToolResultRow(
                    label: '签发时间',
                    value: decoded.issuedAt == null
                        ? '—'
                        : DateTimeUtils.formatDateTime(decoded.issuedAt!),
                  ),
                  ToolResultRow(
                    label: '生效时间',
                    value: decoded.notBefore == null
                        ? '—'
                        : DateTimeUtils.formatDateTime(decoded.notBefore!),
                  ),
                  ToolResultRow(
                    label: '过期时间',
                    value: decoded.expiresAt == null
                        ? '—'
                        : DateTimeUtils.formatDateTime(decoded.expiresAt!),
                    valueColor: decoded.isExpired
                        ? theme.colorScheme.error
                        : null,
                  ),
                  ToolResultRow(
                    label: '状态',
                    value: decoded.isExpired
                        ? '已过期'
                        : decoded.isNotYetValid
                        ? '尚未生效'
                        : '时间字段正常',
                    valueColor: decoded.isExpired || decoded.isNotYetValid
                        ? theme.colorScheme.error
                        : null,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ToolOutputCard(title: 'Header', content: decoded.headerJson),
          const SizedBox(height: AppSpacing.md),
          ToolOutputCard(title: 'Payload', content: decoded.payloadJson),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- 正则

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

/// JSON 预览（供知识文档结构化字段展示复用）。
String prettyJson(Object? value) {
  try {
    return const JsonEncoder.withIndent('  ').convert(value);
  } on Object {
    return '$value';
  }
}
