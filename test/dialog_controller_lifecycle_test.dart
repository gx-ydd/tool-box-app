import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/app/providers/app_providers.dart';
import 'package:zodiac/app/theme/app_theme.dart';
import 'package:zodiac/core/widgets/app_dialogs.dart';
import 'package:zodiac/features/authenticator/presentation/pages/mfa_categories_page.dart';
import 'package:zodiac/features/knowledge_base/presentation/pages/knowledge_category_manage_page.dart';

import 'helpers/test_env.dart';
import 'helpers/l10n_test_env.dart';

/// 输入框表单对话框的控制器生命周期回归。
///
/// 背景：`showDialog` 的 future 在路由开始退出时即完成，但退出动画期间
/// 对话框子树（含 `TextField` 内部的 `AnimatedBuilder`）仍会 rebuild 并
/// `addListener`。此前调用方在 `await showDialog` 之后立即 dispose 控制器，
/// 会触发 `A TextEditingController was used after being disposed`；随后
/// Flutter 用 `ErrorWidget` 替换出错的 TextField，超长错误文本塞进
/// `Column(mainAxisSize: min)` 又连锁产生 `RenderFlex overflowed`。
///
/// 现在控制器由对话框自身的 State 持有并在其 `dispose()` 中释放，
/// 生命周期与退出动画对齐。下面用「逐帧推进退出动画」而非
/// `pumpAndSettle` 来锁住这个行为。
void main() {
  const fields = <AppFormField>[
    AppFormField(key: 'name', label: '分类名称', autofocus: true),
    AppFormField(key: 'description', label: '说明（可选）'),
  ];

  /// 推进退出动画的中间帧，逐帧断言没有异常被抛出。
  ///
  /// [settle] 为 false 时不做 `pumpAndSettle`：点击「确定」会触发 SQLite
  /// 写入与页面重载，测试环境的 fake async 与 sqflite 真实 I/O 混在一起，
  /// 全量 settle 会让重载时序不可控；这类用例改用 `runAsync` 单独等待。
  Future<void> advanceExit(WidgetTester tester, {bool settle = true}) async {
    // 这一帧让 Navigator.pop 生效、showDialog 的 future 完成。
    await tester.pump();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.takeException(), isNull, reason: '对话框退出动画第 $i 帧不应抛异常');
    }
    if (settle) {
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  }

  Widget dialogHost({
    required void Function(Map<String, String>? result) onResult,
    double textScale = 1.0,
    double bottomInset = 0,
  }) {
    return MaterialApp(
      locale: chineseTestLocale,
      localizationsDelegates: testLocalizationsDelegates,
      supportedLocales: testSupportedLocales,
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          viewInsets: EdgeInsets.only(bottom: bottomInset),
        ),
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Center(
          child: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                final result = await showTextFormDialog(
                  context,
                  title: '新增分类',
                  fields: fields,
                );
                onResult(result);
              },
              child: const Text('打开对话框'),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openDialog(WidgetTester tester) async {
    await tester.tap(find.text('打开对话框'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(AlertDialog), findsOneWidget);
  }

  group('showTextFormDialog', () {
    testWidgets('确定返回各字段 trim 后的文本，且退出动画期间无异常', (tester) async {
      Map<String, String>? result;
      var completed = false;
      await tester.pumpWidget(
        dialogHost(
          onResult: (value) {
            result = value;
            completed = true;
          },
        ),
      );

      await openDialog(tester);
      await tester.enterText(find.byType(TextField).at(0), '  运维手册  ');
      await tester.enterText(find.byType(TextField).at(1), '  常用命令  ');
      await tester.tap(find.text('确定'));
      await advanceExit(tester);

      expect(completed, isTrue);
      expect(result, <String, String>{'name': '运维手册', 'description': '常用命令'});
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('取消返回 null，退出动画期间同样无异常', (tester) async {
      Map<String, String>? result = <String, String>{'sentinel': 'x'};
      var completed = false;
      await tester.pumpWidget(
        dialogHost(
          onResult: (value) {
            result = value;
            completed = true;
          },
        ),
      );

      await openDialog(tester);
      await tester.enterText(find.byType(TextField).first, '草稿');
      await tester.tap(find.text('取消'));
      await advanceExit(tester);

      expect(completed, isTrue);
      expect(result, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('初始值正确回填，编辑态标题随字段配置', (tester) async {
      Map<String, String>? result;
      await tester.pumpWidget(
        MaterialApp(
          locale: chineseTestLocale,
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: testSupportedLocales,
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => FilledButton(
                  onPressed: () async {
                    result = await showTextFormDialog(
                      context,
                      title: '编辑分类',
                      fields: const <AppFormField>[
                        AppFormField(
                          key: 'name',
                          label: '分类名称',
                          initialValue: '数据库',
                          autofocus: true,
                        ),
                        AppFormField(
                          key: 'description',
                          label: '说明（可选）',
                          initialValue: 'MySQL / PostgreSQL',
                        ),
                      ],
                    );
                  },
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('编辑分类'), findsOneWidget);
      expect(find.text('数据库'), findsOneWidget);
      expect(find.text('MySQL / PostgreSQL'), findsOneWidget);

      await tester.tap(find.text('确定'));
      await advanceExit(tester);

      expect(result, <String, String>{
        'name': '数据库',
        'description': 'MySQL / PostgreSQL',
      });
    });

    testWidgets('小屏 + 字体放大 + 模拟键盘时不溢出', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        dialogHost(onResult: (_) {}, textScale: 1.6, bottomInset: 320),
      );
      await openDialog(tester);

      expect(tester.takeException(), isNull);
      // content 由 SingleChildScrollView 包裹，可滚动而不溢出。
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(SingleChildScrollView),
        ),
        findsWidgets,
      );
      // actions 里的 FilledButton 有有限宽度，不触发无限宽约束崩溃。
      final buttonSize = tester.getSize(
        find.widgetWithText(FilledButton, '确定'),
      );
      expect(buttonSize.width.isFinite, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('业务页面弹窗', () {
    late TestEnv env;

    setUp(() async {
      env = await createTestEnv();
    });

    tearDown(() async {
      await env.dispose();
    });

    Future<void> pumpPage(WidgetTester tester, Widget page) async {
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
            home: page,
          ),
        ),
      );
      // 页面数据来自真实 SQLite 异步查询，不能用 pumpAndSettle
      // （加载指示器不会静止）。
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }

    testWidgets('知识分类管理页新增弹窗可取消，退出动画无异常', (tester) async {
      await pumpPage(tester, const KnowledgeCategoryManagePage());

      await tester.tap(find.byTooltip('新增一级分类'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('新增分类'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '新分类');
      await tester.tap(find.text('取消'));
      await advanceExit(tester);

      expect(tester.takeException(), isNull);
    });

    testWidgets('知识分类管理页新增弹窗确定后写入分类，退出动画无异常', (tester) async {
      await pumpPage(tester, const KnowledgeCategoryManagePage());

      await tester.tap(find.byTooltip('新增一级分类'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.enterText(find.byType(TextField).first, '运维台账');
      await tester.tap(find.text('确定'));
      // 逐帧推进退出动画；不与 SQLite 真实 I/O 一起 pumpAndSettle。
      await advanceExit(tester, settle: false);
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      // 直接查库确认「确定」确实把文本交给了 service 并落库。
      final names = await tester.runAsync(() async {
        final rows = await env.database.db.query('knowledge_categories');
        return rows
            .map((row) => row['name'] as String?)
            .whereType<String>()
            .toList();
      });
      expect(names, contains('运维台账'));
    });

    testWidgets('MFA 分类页新增弹窗可取消，退出动画无异常', (tester) async {
      await pumpPage(tester, const MfaCategoriesPage());

      await tester.tap(find.byTooltip('新增分类'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('新增分类'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '工作账号');
      await tester.tap(find.text('取消'));
      await advanceExit(tester);

      expect(tester.takeException(), isNull);
    });
  });
}
