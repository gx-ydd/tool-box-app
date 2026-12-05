import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/registry/feature_registry.dart';
import 'package:zodiac/core/services/app_settings_service.dart';
import 'package:zodiac/features/workspace/domain/tool_preference_service.dart';
import 'package:zodiac/features/workspace/domain/workspace_shortcut_service.dart';

import 'helpers/test_env.dart';

/// V3.3.0 工作页「我的工具」：默认入口一次性初始化、添加/移除、排序与恢复默认。
void main() {
  late TestEnv env;
  late ToolPreferenceService preferences;
  late AppSettingsService settings;
  late WorkspaceShortcutService service;

  setUp(() async {
    env = await createTestEnv();
    preferences = ToolPreferenceService(env.database.db);
    settings = AppSettingsService(env.storageService);
    service = WorkspaceShortcutService(
      preferences: preferences,
      settings: settings,
    );
  });

  tearDown(() async {
    await env.dispose();
  });

  Future<List<String>> ids() async =>
      (await service.shortcuts()).map((entry) => entry.moduleId).toList();

  test('首次启动写入默认工具入口，并记录一次性初始化标记', () async {
    final inserted = await service.ensureInitialized();

    expect(inserted, isTrue);
    expect(settings.workspaceShortcutsInitialized, isTrue);
    expect(
      await ids(),
      WorkspaceShortcutService.defaultModuleIds,
      reason: '默认入口应按声明顺序写入',
    );
    // 每个默认入口都必须是注册表里真实存在且支持收藏的模块。
    for (final moduleId in WorkspaceShortcutService.defaultModuleIds) {
      final descriptor = FeatureRegistry.find(moduleId);
      expect(descriptor, isNotNull, reason: '$moduleId 未注册');
      expect(descriptor!.isEnabled, isTrue);
      expect(descriptor.supportsFavorite, isTrue);
    }
  });

  test('重复初始化不会重复写入入口', () async {
    await service.ensureInitialized();
    final second = await service.ensureInitialized();

    expect(second, isFalse);
    expect(
      await ids(),
      hasLength(WorkspaceShortcutService.defaultModuleIds.length),
    );
  });

  test('已有收藏的老用户被直接继承，不会被默认入口覆盖', () async {
    await preferences.addFavorite(FeatureRegistry.jsonTool);

    final inserted = await service.ensureInitialized();

    expect(inserted, isFalse);
    expect(await ids(), <String>[FeatureRegistry.jsonTool]);
    expect(settings.workspaceShortcutsInitialized, isTrue);
  });

  test('用户清空全部入口后，再次初始化仍保持为空', () async {
    await service.ensureInitialized();
    for (final moduleId in await ids()) {
      await service.remove(moduleId);
    }
    expect(await ids(), isEmpty);

    // 模拟下次启动。
    await service.ensureInitialized();

    expect(await ids(), isEmpty, reason: '清空后不得重新写入默认工具');
    expect(settings.workspaceShortcutsInitialized, isTrue);
  });

  test('添加、重复添加与移除', () async {
    await service.ensureInitialized();

    final added = await service.add(FeatureRegistry.dnsQuery);
    expect(added, isTrue);
    final duplicated = await service.add(FeatureRegistry.dnsQuery);
    expect(duplicated, isFalse);
    expect(
      (await ids()).where((id) => id == FeatureRegistry.dnsQuery).length,
      1,
    );

    final removed = await service.remove(FeatureRegistry.dnsQuery);
    expect(removed, isTrue);
    expect(await ids(), isNot(contains(FeatureRegistry.dnsQuery)));
  });

  test('排序结果持久化到 SQLite', () async {
    await service.ensureInitialized();
    final current = await ids();
    final reordered = <String>[
      current.last,
      ...current.sublist(0, current.length - 1),
    ];

    await service.reorder(reordered);

    expect(await ids(), reordered);
    expect(await preferences.favoriteIds(), reordered);
  });

  test('无效或未注册的工具 ID 被拒绝，且不污染收藏表', () async {
    await service.ensureInitialized();
    final before = await ids();

    await expectLater(
      service.add('not.a.real.module'),
      throwsA(isA<AppException>()),
    );
    expect(await ids(), before);
  });

  test('恢复默认布局会清除自定义顺序并回到默认入口', () async {
    await service.ensureInitialized();
    await service.add(FeatureRegistry.jwtTool);
    await service.reorder(<String>[FeatureRegistry.jwtTool]);

    await service.resetToDefaults();

    expect(
      await ids(),
      WorkspaceShortcutService.defaultModuleIds,
      reason: '恢复默认后应回到初始默认入口顺序',
    );
  });

  test('入口过多时给出精简提示', () async {
    await service.ensureInitialized();
    for (final descriptor in FeatureRegistry.all) {
      if (descriptor.supportsFavorite && descriptor.isEnabled) {
        await service.add(descriptor.moduleId);
      }
    }

    expect(await service.shouldSuggestTrim(), isTrue);
    expect((await service.shortcuts()).length, greaterThan(12));
  });
}
