import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/app/router/app_tab.dart';
import 'package:zodiac/app/router/route_path.dart';
import 'package:zodiac/core/constants/app_constants.dart';
import 'package:zodiac/core/constants/app_strings.dart';
import 'package:zodiac/core/registry/feature_registry.dart';

/// V3.3.0：底部 Tab 顺序、默认启动页、工具路由可达性与品牌文案。
void main() {
  group('底部导航', () {
    test('Tab 顺序为待办、工作、知识库', () {
      expect(AppTabId.values.map((tab) => tab.id).toList(), <String>[
        'tasks',
        'workspace',
        'knowledge',
      ]);
      expect(AppTabId.values.map((tab) => tab.label).toList(), <String>[
        AppStrings.tabTodo,
        AppStrings.tabWorkspace,
        AppStrings.tabKnowledge,
      ]);
      expect(AppStrings.tabTodo, '待办');
      expect(AppStrings.tabWorkspace, '工作');
      expect(AppStrings.tabKnowledge, '知识库');
    });

    test('默认启动进入待办', () {
      expect(AppTabId.defaultTab, AppTabId.tasks);
      expect(AppTabId.defaultTab.location, RoutePath.pending);
      expect(AppTabId.fromIndex(0), AppTabId.tasks);
    });

    test('越界下标与未知标识回落到默认 Tab', () {
      expect(AppTabId.fromIndex(-1), AppTabId.tasks);
      expect(AppTabId.fromIndex(99), AppTabId.tasks);
      expect(AppTabId.fromId('not-exist'), AppTabId.tasks);
      expect(AppTabId.fromId('knowledge'), AppTabId.knowledge);
    });

    test('三个 Tab 的初始路由都指向已注册路由', () {
      for (final tab in AppTabId.values) {
        expect(
          RoutePath.registered,
          contains(tab.location),
          reason: '${tab.id} 的路由未注册',
        );
      }
    });

    test('Tab 下标与枚举声明顺序一致，避免图标与页面对不上', () {
      for (var i = 0; i < AppTabId.values.length; i++) {
        expect(AppTabId.values[i].tabIndex, i);
        expect(AppTabId.fromIndex(i), AppTabId.values[i]);
      }
    });
  });

  group('功能注册表', () {
    test('所有模块都具有有效路由且已被路由器注册', () {
      for (final descriptor in FeatureRegistry.all) {
        expect(descriptor.moduleId, isNotEmpty, reason: '模块缺少稳定 moduleId');
        expect(
          descriptor.name.trim(),
          isNotEmpty,
          reason: '${descriptor.moduleId} 缺少显示名称',
        );
        expect(
          descriptor.iconKey.trim(),
          isNotEmpty,
          reason: '${descriptor.moduleId} 缺少图标标识',
        );
        expect(
          descriptor.route.startsWith('/'),
          isTrue,
          reason: '${descriptor.moduleId} 路由必须是以 / 开头的绝对路径',
        );

        final path = descriptor.route.split('?').first;
        expect(
          RoutePath.registered,
          contains(path),
          reason: '${descriptor.moduleId} 注册的路由 $path 没有对应页面',
        );
      }
    });

    test('模块 ID 唯一', () {
      final ids = FeatureRegistry.all.map((item) => item.moduleId).toList();
      expect(ids.toSet().length, ids.length);
    });
  });

  group('品牌', () {
    test('应用名称、英文名与标语统一为工具匣', () {
      expect(AppConstants.appName, '工具匣');
      expect(AppStrings.appName, '工具匣');
      expect(AppConstants.appEnglishName, 'ToolBox');
      expect(AppStrings.appEnglishName, 'ToolBox');
      expect(AppConstants.appSlogan, '工作有序，生活有方。');
      expect(AppStrings.appSlogan, '工作有序，生活有方。');
    });

    test('版本号与数据库版本匹配当前发布，且与品牌改名解耦', () {
      expect(AppConstants.appVersion, '3.3.2');
      expect(AppConstants.appVersionName, contains('V3.3.2'));
      expect(AppConstants.databaseVersion, 7);
      // 品牌更名不得改变数据库文件名，否则旧用户会被识别为全新安装。
      expect(AppConstants.databaseName, 'zodiac_ops.db');
    });

    test('用户可见文案不再残留旧应用名', () {
      const legacyNames = <String>['运维任务', '运维工作台', '运维知识库'];
      final strings = <String>[
        AppStrings.appName,
        AppStrings.appSlogan,
        AppStrings.appDescription,
        AppStrings.tabWorkspace,
        AppStrings.tabTodo,
        AppStrings.tabKnowledge,
        AppStrings.workspaceTitle,
        AppStrings.knowledgeTitle,
      ];
      for (final text in strings) {
        for (final legacy in legacyNames) {
          expect(text, isNot(contains(legacy)), reason: '「$text」仍含「$legacy」');
        }
      }
    });
  });
}
