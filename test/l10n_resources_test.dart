import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/registry/feature_descriptor.dart';
import 'package:zodiac/core/registry/feature_localization.dart';
import 'package:zodiac/core/registry/feature_registry.dart';
import 'package:zodiac/features/tasks/data/models/builtin_categories.dart';
import 'package:zodiac/features/tasks/data/models/task_category.dart';
import 'package:zodiac/features/tasks/domain/services/task_category_localization.dart';
import 'package:zodiac/l10n/generated/app_localizations.dart';

/// V3.4.0：ARB 资源完整性与本地化覆盖。
///
/// 这里检查的是「翻译资源本身」和「注册表/内置分类是否都提供了本地化」，
/// 不涉及具体页面文案，避免 UI 调整时频繁改测试。
Map<String, dynamic> _readArb(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    throw StateError('缺少语言资源文件 $path（请先执行 flutter gen-l10n）');
  }
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

void main() {
  final AppLocalizations en = lookupAppLocalizations(const Locale('en'));
  final AppLocalizations zh = lookupAppLocalizations(const Locale('zh'));

  group('ARB 资源', () {
    // 在 group 内直接读文件会脱离测试 Zone（expect 不可用），因此放到 setUpAll。
    late Map<String, dynamic> enArb;
    late Map<String, dynamic> zhArb;

    setUpAll(() {
      enArb = _readArb('lib/l10n/app_en.arb');
      zhArb = _readArb('lib/l10n/app_zh.arb');
    });

    Set<String> keysOf(Map<String, dynamic> arb) =>
        arb.keys.where((key) => !key.startsWith('@')).toSet();

    test('模板语言为英文，且声明了 locale', () {
      expect(enArb['@@locale'], 'en');
      expect(zhArb['@@locale'], 'zh');
    });

    test('中英文 Key 完全一致，不允许某一语言缺键', () {
      final enKeys = keysOf(enArb);
      final zhKeys = keysOf(zhArb);
      expect(zhKeys.difference(enKeys), isEmpty, reason: '简体中文存在英文模板没有的 Key');
      expect(enKeys.difference(zhKeys), isEmpty, reason: '以下 Key 缺少简体中文翻译');
    });

    test('翻译值非空', () {
      for (final entry in enArb.entries) {
        if (entry.key.startsWith('@')) continue;
        expect((entry.value as String).trim(), isNotEmpty, reason: entry.key);
      }
      for (final entry in zhArb.entries) {
        if (entry.key.startsWith('@')) continue;
        expect((entry.value as String).trim(), isNotEmpty, reason: entry.key);
      }
    });

    test('英文资源不含中文字符（防止漏翻）', () {
      final chinese = RegExp(r'[\u4e00-\u9fff]');
      for (final entry in enArb.entries) {
        if (entry.key.startsWith('@')) continue;
        // 语言自名允许保留中文：Language 选择项需要显示「简体中文」。
        if (entry.key == 'languageChineseSimplified') continue;
        expect(
          chinese.hasMatch(entry.value as String),
          isFalse,
          reason: '英文资源 ${entry.key} 仍含中文：${entry.value}',
        );
      }
    });

    test('占位符类型在模板中声明，避免运行时格式化失败', () {
      for (final entry in enArb.entries) {
        if (!entry.key.startsWith('@')) continue;
        if (entry.value is! Map<String, dynamic>) continue;
        final meta = entry.value as Map<String, dynamic>;
        if (!meta.containsKey('placeholders')) continue;
        final placeholders = meta['placeholders'] as Map<String, dynamic>;
        expect(placeholders, isNotEmpty, reason: entry.key);
      }
    });
  });

  group('功能注册表本地化', () {
    test('每个工具都有中英文名称与描述', () {
      for (final descriptor in FeatureRegistry.all) {
        final enName = localizedFeatureName(descriptor, en);
        expect(enName.trim(), isNotEmpty, reason: descriptor.moduleId);
        final zhName = localizedFeatureName(descriptor, zh);
        expect(zhName.trim(), isNotEmpty, reason: descriptor.moduleId);
        expect(
          localizedFeatureDescription(descriptor, en).trim(),
          isNotEmpty,
          reason: descriptor.moduleId,
        );
        expect(
          localizedFeatureDescription(descriptor, zh).trim(),
          isNotEmpty,
          reason: descriptor.moduleId,
        );
      }
    });

    test('英文界面不再显示中文工具名（未映射模块会回落到中文兜底）', () {
      final chinese = RegExp(r'[\u4e00-\u9fff]');
      for (final descriptor in FeatureRegistry.all) {
        expect(
          chinese.hasMatch(localizedFeatureName(descriptor, en)),
          isFalse,
          reason: '${descriptor.moduleId} 缺少英文名称映射',
        );
        expect(
          chinese.hasMatch(localizedFeatureDescription(descriptor, en)),
          isFalse,
          reason: '${descriptor.moduleId} 缺少英文描述映射',
        );
      }
    });

    test('集团名称本地化', () {
      for (final group in FeatureGroup.values) {
        expect(localizedFeatureGroup(group, en).trim(), isNotEmpty);
        expect(localizedFeatureGroup(group, zh).trim(), isNotEmpty);
      }
    });

    test('moduleId 不随语言变化（收藏与统计依赖它）', () {
      for (final descriptor in FeatureRegistry.all) {
        expect(descriptor.moduleId, isNotEmpty);
        expect(
          localizedFeatureName(descriptor, en),
          isNot(descriptor.moduleId),
        );
      }
    });
  });

  group('内置任务分类本地化', () {
    test('种子表覆盖全部内置分类，且与类型 ID 一致', () {
      for (final category in BuiltinCategories.build()) {
        expect(
          TaskCategoryLocalization.seedNames.containsKey(category.id),
          isTrue,
          reason: '内置分类 ${category.id} 未登记本地化',
        );
        expect(category.isSystem, isTrue);
      }
    });

    test('系统分类显示英文名，用户改名后保留原名', () {
      final category = BuiltinCategories.build().firstWhere(
        (item) => item.id == 'ssl_certificate',
      );
      expect(
        TaskCategoryLocalization.nameOf(category, en),
        'SSL Certificate Renewal',
      );
      expect(TaskCategoryLocalization.nameOf(category, zh), 'SSL 证书更换');

      // 用户改名：is_system 仍为 true，但名称已与种子不同。
      final renamed = category.copyWith(name: '生产环境证书');
      expect(TaskCategoryLocalization.nameOf(renamed, en), '生产环境证书');
      expect(TaskCategoryLocalization.nameOf(renamed, zh), '生产环境证书');
    });

    test('用户自建分类永远不翻译', () {
      final builtin = BuiltinCategories.build().first;
      final custom = TaskCategory(
        id: 'custom_production_mysql',
        name: '生产环境MySQL',
        description: '用户自建分类',
        icon: builtin.icon,
        color: builtin.color,
        defaultReminderValue: null,
        defaultReminderUnit: builtin.defaultReminderUnit,
        defaultReminderHour: builtin.defaultReminderHour,
        defaultReminderMinute: builtin.defaultReminderMinute,
        sortOrder: 999,
        isSystem: false,
        isEnabled: true,
        createdAt: builtin.createdAt,
        updatedAt: builtin.updatedAt,
      );
      expect(TaskCategoryLocalization.nameOf(custom, en), '生产环境MySQL');
      expect(TaskCategoryLocalization.nameOf(custom, zh), '生产环境MySQL');
    });
  });
}
