import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../domain/cron_expression.dart';
import '../../presentation/widgets/tool_widgets.dart';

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
