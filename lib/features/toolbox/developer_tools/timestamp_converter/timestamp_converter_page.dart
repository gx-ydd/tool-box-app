import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../domain/dev_text_tools.dart';
import '../../presentation/widgets/tool_widgets.dart';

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
