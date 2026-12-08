import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/app/providers/app_providers.dart';
import 'package:zodiac/app/theme/app_theme.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_category_favorite_dao.dart';
import 'package:zodiac/features/knowledge_base/presentation/pages/knowledge_home_page.dart';
import 'package:zodiac/features/workspace/domain/tool_preference_service.dart';
import 'package:zodiac/features/workspace/presentation/pages/more_tools_page.dart';
import 'package:zodiac/features/workspace/presentation/pages/workspace_page.dart';

import 'helpers/test_env.dart';
import 'helpers/l10n_test_env.dart';

/// V3.3.0 工作页与知识库首页的布局回归：
/// 在真实 Provider 依赖 + 内存 SQLite 下渲染，锁住
/// `BoxConstraints forces an infinite width`、`RenderFlex overflowed`
/// 与异步 Provider 崩溃等运行时问题。
void main() {
  late TestEnv env;

  setUp(() async {
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.dispose();
  });

  Future<void> pumpPage(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(390, 844),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child ?? const SizedBox.shrink(),
          ),
          home: page,
        ),
      ),
    );
    // 页面数据来自真实 SQLite 异步查询：先在 runAsync 中等待查询完成，
    // 再推进一帧让 Provider 重建。不能用 pumpAndSettle（加载指示器永远不会静止）。
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('工作页默认展示四列我的工具与更多工具入口，无布局异常', (tester) async {
    await tester.runAsync(() async {
      await ToolPreferenceService(
        env.database.db,
      ).setFavorites(<String>['asset.list', 'task.all']);
    });

    await pumpPage(tester, const WorkspacePage());

    expect(tester.takeException(), isNull);
    expect(find.text('工作'), findsOneWidget);
    expect(find.text('我的工具'), findsOneWidget);
    expect(find.text('IT 资产'), findsWidgets);
    expect(find.text('更多工具'), findsWidgets);
  });

  testWidgets('清空全部入口后展示空状态与更多工具入口', (tester) async {
    await pumpPage(tester, const WorkspacePage());

    expect(tester.takeException(), isNull);
    expect(find.text('还没有添加任何工具'), findsOneWidget);
    expect(find.text('更多工具'), findsWidgets);
  });

  testWidgets('小屏幕 + 字体放大时工作页不溢出', (tester) async {
    await tester.runAsync(() async {
      await ToolPreferenceService(env.database.db).setFavorites(<String>[
        'asset.list',
        'task.all',
        'asset.ocr',
        'mfa.authenticator',
        'network.ssl',
        'notification.health',
        'dev.json',
        'security.password',
      ]);
    });

    await pumpPage(
      tester,
      const WorkspacePage(),
      size: const Size(320, 568),
      textScale: 1.4,
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('知识库首页只展示常用分类与最近编辑，无布局异常', (tester) async {
    await tester.runAsync(() async {
      await KnowledgeCategoryFavoriteDao(
        env.database.db,
      ).setAll(<String>['linux', 'docker', 'database', 'web']);
    });

    await pumpPage(tester, const KnowledgeHomePage());

    expect(tester.takeException(), isNull);
    expect(find.text('知识库'), findsOneWidget);
    expect(find.text('常用分类'), findsOneWidget);
    expect(find.text('全部知识'), findsOneWidget);
    expect(find.text('草稿'), findsOneWidget);
    expect(find.text('Linux 运维'), findsOneWidget);
    expect(find.text('更多分类'), findsOneWidget);
  });

  testWidgets('更多工具页按分组列出全部工具并提供添加按钮', (tester) async {
    await pumpPage(tester, const MoreToolsPage());

    expect(tester.takeException(), isNull);
    expect(find.text('更多工具'), findsOneWidget);
    // 列表懒加载，首屏只构建第一组；分组标题与添加入口可见即可。
    expect(find.text('运维管理'), findsOneWidget);
    expect(find.text('当前待办'), findsOneWidget);
    expect(find.text('添加'), findsWidgets);
  });

  testWidgets('更多工具页在小屏幕 + 字体放大时不溢出', (tester) async {
    await pumpPage(
      tester,
      const MoreToolsPage(),
      size: const Size(320, 568),
      textScale: 1.4,
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('知识库首页没有常用分类时展示引导而不是空列表', (tester) async {
    await pumpPage(tester, const KnowledgeHomePage());

    expect(tester.takeException(), isNull);
    expect(find.text('还没有常用分类'), findsOneWidget);
  });
}
