import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/app/theme/app_theme.dart';
import 'helpers/l10n_test_env.dart';

/// 主题里 `FilledButton` / `OutlinedButton` 的最小宽度是 `double.infinity`
/// （为了让按钮在 `Column` 中占满整行）。`Row` 会给非 flex 子项无界的横向约束，
/// 因此横向排列的按钮必须自己给出有限宽度，否则整页渲染失败。
///
/// 这组用例锁住这条约定，避免再次出现
/// `BoxConstraints forces an infinite width` 的运行时崩溃。
void main() {
  Widget host(Widget child) => MaterialApp(
    locale: chineseTestLocale,
    localizationsDelegates: testLocalizationsDelegates,
    supportedLocales: testSupportedLocales,
    theme: AppTheme.light(),
    home: Scaffold(body: child),
  );

  testWidgets('行内按钮使用 horizontalButtonStyle 可以正常布局', (tester) async {
    await tester.pumpWidget(
      host(
        Row(
          children: <Widget>[
            Expanded(
              child: FilledButton(onPressed: () {}, child: const Text('开始检测')),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () {},
              style: AppTheme.horizontalButtonStyle(),
              child: const Text('取消'),
            ),
          ],
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('取消'), findsOneWidget);
    // 取消按钮宽度有限，且明显小于整行。
    final rowWidth = tester.getSize(find.byType(Row)).width;
    final cancelWidth = tester
        .getSize(find.widgetWithText(OutlinedButton, '取消'))
        .width;
    expect(cancelWidth, lessThan(rowWidth));
    expect(cancelWidth, greaterThanOrEqualTo(88));
  });

  testWidgets('主题按钮在 Column 中仍然占满整行', (tester) async {
    await tester.pumpWidget(
      host(
        Column(
          children: <Widget>[
            FilledButton(onPressed: () {}, child: const Text('整行按钮')),
          ],
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    final columnWidth = tester.getSize(find.byType(Column)).width;
    final buttonWidth = tester
        .getSize(find.widgetWithText(FilledButton, '整行按钮'))
        .width;
    expect(buttonWidth, columnWidth);
  });
}
