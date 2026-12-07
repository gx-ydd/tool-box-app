import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../domain/password_generator.dart';
import '../../presentation/widgets/tool_widgets.dart';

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
