import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/app/providers/app_providers.dart';
import 'package:zodiac/app/theme/app_theme.dart';
import 'package:zodiac/features/knowledge_base/data/models/knowledge_document.dart';
import 'package:zodiac/features/knowledge_base/presentation/pages/knowledge_edit_page.dart';

import 'helpers/test_env.dart';
import 'helpers/l10n_test_env.dart';

/// 下拉框溢出回归。
///
/// 背景：`DropdownButtonFormField` 嵌在 `Row` 的 `Expanded` 内但未设置
/// `isExpanded` 时，其内部用于排列「选中项文本 + 箭头」的 `RenderFlex` 会按
/// 自然宽度布局；窄屏或字体放大后自然宽度超过分配宽度，就会抛出
/// `A RenderFlex overflowed by N pixels on the right`（知识编辑页实测 1.1px）。
///
/// 设置 `isExpanded: true` 后，选中项文本在剩余空间内省略、箭头固定宽度，
/// 内部 `RenderFlex` 不再溢出。下面用窄屏 + 大字体锁住这个行为。
void main() {
  late TestEnv env;

  setUp(() async {
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.dispose();
  });

  testWidgets('知识编辑页在窄屏与大字体下，分类/类型下拉不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(env.database),
          storageServiceProvider.overrideWithValue(env.storageService),
        ],
        child: MaterialApp(
          locale: chineseTestLocale,
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: testSupportedLocales,
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.6)),
            child: child ?? const SizedBox.shrink(),
          ),
          home: const KnowledgeEditPage(),
        ),
      ),
    );

    // 分类列表来自真实 SQLite 异步查询，循环推进直到两个下拉出现。
    for (
      var i = 0;
      i < 12 &&
          find
                  .byWidgetPredicate((w) => w is DropdownButtonFormField)
                  .evaluate()
                  .length <
              2;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pump();
    }

    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(
      find.byType(DropdownButtonFormField<KnowledgeDocumentType>),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
