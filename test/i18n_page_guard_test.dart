import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// R08 / R09 回归守卫：用户可见页面不得再硬编码中文界面文案。
///
/// 只检查**字符串字面量**（先去掉注释），因此代码注释里的中文不受影响。
/// 覆盖范围是本次实际修复的页面；新增页面请一并加入 [_guardedFiles]，
/// 这样「翻完一个页面就回退」不会悄悄发生。
const List<String> _guardedFiles = <String>[
  'lib/features/authenticator/presentation/pages/mfa_backup_page.dart',
  'lib/features/settings/presentation/pages/notification_health_page.dart',
];

final RegExp _cjk = RegExp(r'[\u4e00-\u9fff]');

/// 提取文件里所有单引号字符串字面量中的中文片段。
List<String> _chineseLiterals(String path) {
  var code = File(path).readAsStringSync();
  // 去掉块注释与行注释，避免注释里的中文被当成界面文案。
  code = code.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  code = code.replaceAll(RegExp(r'//[^\n]*'), '');
  final literals = RegExp(r"'([^'\\\n]|\\.)*'").allMatches(code);
  final hits = <String>[];
  for (final match in literals) {
    final text = match.group(0) ?? '';
    if (!_cjk.hasMatch(text)) continue;
    // 日志是开发诊断信息，不进界面，允许保留中文。
    final prefixStart = match.start - 80 < 0 ? 0 : match.start - 80;
    final prefix = code.substring(prefixStart, match.start);
    if (prefix.contains('LoggerUtils.')) continue;
    hits.add(text);
  }
  return hits;
}

void main() {
  test('目标页面不再包含硬编码中文文案', () {
    final report = <String>[];
    for (final path in _guardedFiles) {
      final hits = _chineseLiterals(path);
      if (hits.isNotEmpty) {
        report.add('$path:\n  ${hits.take(8).join('\n  ')}');
      }
    }
    expect(
      report,
      isEmpty,
      reason:
          '以下文件中仍有硬编码中文界面文案，请改为 context.l10n 的 ARB Key：\n'
          '${report.join('\n')}',
    );
  });

  test('通知与 MFA 备份相关 ARB Key 在中英文资源中都存在', () {
    final en = File('lib/l10n/app_en.arb').readAsStringSync();
    final zh = File('lib/l10n/app_zh.arb').readAsStringSync();
    const requiredKeys = <String>[
      'notifChannelName',
      'notifChannelDescription',
      'notifActionComplete',
      'notifActionSnooze',
      'notifActionOpen',
      'notifTestTitle',
      'notifTestBody',
      'notifOverdueTitle',
      'notifOverdueBody',
      'notifPlannedAt',
      'notifReconcileSummary',
      'notifHealthTitle',
      'notifHealthRequestNoResult',
      'notifFailureLogTitle',
      'notifNoFailures',
      'notifFailureLine',
      'mfaBackupTitle',
      'mfaBackupIntro',
      'mfaBackupExportAction',
      'mfaBackupImportSection',
      'mfaBackupConfirmExportMessage',
      'mfaImportRestored',
      'mfaImportFailed',
    ];
    for (final key in requiredKeys) {
      expect(en, contains('"$key"'), reason: '英文资源缺少 $key');
      expect(zh, contains('"$key"'), reason: '中文资源缺少 $key');
    }
  });
}
