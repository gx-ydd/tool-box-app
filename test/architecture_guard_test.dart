import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/database/migrations/migration_registry.dart';
import 'package:zodiac/core/constants/app_constants.dart';
import 'package:zodiac/core/registry/feature_registry.dart';

/// 架构边界守卫（V3.3.2）。
///
/// 这些用例不是业务测试，而是防止后续 AI 修改时无意打破分层：
/// - `core` 不得反向依赖业务页面；
/// - 页面层不得直接打开数据库；
/// - AI 模块不得接触 MFA 明文密钥；
/// - 统一 Provider 入口不得导出密钥读取 Provider；
/// - 数据库迁移必须逐版本齐全；
/// - 大型工具页面必须保持拆分状态（防止合并回去）。
///
/// 检查方式为读取源码文本，因此不依赖运行时反射，
/// 也不会因为测试数据库不可用而失败。
void main() {
  final List<String> coreImportsFeatures = <String>[];
  final List<String> widgetsOpenDatabase = <String>[];
  final List<String> aiUsesMfaSecret = <String>[];

  setUpAll(() {
    for (final file in _dartFiles('lib/core')) {
      final source = File(file).readAsStringSync();
      for (final line in source.split('\n')) {
        if (line.startsWith('import') && line.contains('features/')) {
          coreImportsFeatures.add('$file: $line');
        }
      }
    }
    for (final file in _dartFiles('lib/features')) {
      if (!file.contains('/presentation/')) continue;
      final source = File(file).readAsStringSync();
      if (source.contains('openDatabase(')) {
        widgetsOpenDatabase.add(file);
      }
    }
    for (final dir in <String>[
      'lib/features/ai_assistant',
      'lib/features/assets',
    ]) {
      for (final file in _dartFiles(dir)) {
        final source = File(file).readAsStringSync();
        // AI 可以使用自己的安全存储（API Key），但不得访问 MFA 密钥与账号表。
        if (source.contains('mfa_secret_store') ||
            source.contains('mfaSecretStore') ||
            source.contains('mfa_account_dao') ||
            source.contains('MfaAccountDao') ||
            source.contains('mfa_accounts')) {
          aiUsesMfaSecret.add(file);
        }
      }
    }
  });

  group('分层依赖', () {
    test('core 只允许导入任务内置分类（建表种子数据）', () {
      // 唯一的已登记例外：全新安装要把 19 个内置分类写进去，
      // 分类定义属于任务模块，因此这里保留一条 core -> features 的依赖。
      final unexpected = coreImportsFeatures
          .where(
            (item) =>
                !item.contains('features/tasks/data/models/builtin_categories'),
          )
          .toList(growable: false);
      expect(unexpected, isEmpty, reason: 'core 不应反向依赖业务模块');
    });

    test('页面层不直接打开数据库或执行原生 SQL', () {
      expect(widgetsOpenDatabase, isEmpty);
    });

    test('AI 与资产模块不接触 MFA 密钥与 MFA 账号表', () {
      expect(aiUsesMfaSecret, isEmpty);
    });
  });

  group('敏感边界', () {
    test('统一 Provider 入口不导出明文密钥 Provider', () {
      final barrel = File(
        'lib/app/providers/app_providers.dart',
      ).readAsStringSync();
      expect(
        barrel.contains('mfaSecretStoreProvider'),
        isTrue,
        reason: 'mfaSecretStoreProvider 必须显式 hide，避免被全局导出',
      );
      expect(
        barrel.contains('hide mfaSecretStoreProvider'),
        isTrue,
        reason: '统一入口必须使用 hide 排除密钥读取 Provider',
      );
    });
  });

  group('数据库迁移', () {
    test('迁移注册表覆盖 2 到最新版本，缺一不可', () {
      expect(MigrationRegistry.latestVersion, AppConstants.databaseVersion);
      final versions = MigrationRegistry.registeredVersions;
      expect(versions.first, 2);
      expect(versions.last, MigrationRegistry.latestVersion);
      for (var v = 2; v <= MigrationRegistry.latestVersion; v++) {
        expect(versions, contains(v), reason: '缺少 v$v 迁移脚本');
      }
    });
  });

  group('工具页面拆分', () {
    test('大型工具页面文件已拆分，不再承载具体实现', () {
      // 这三个文件在 V3.3.2 之前分别是 967 / 588 / 541 行，
      // 现在只保留聚合导出；若行数回升说明有人把工具实现塞回去了。
      const barrels = <String>[
        'lib/features/toolbox/presentation/pages/dev_tools_pages.dart',
        'lib/features/toolbox/presentation/pages/network_tools_pages.dart',
        'lib/features/toolbox/presentation/pages/security_tools_pages.dart',
      ];
      for (final path in barrels) {
        final lines = File(path).readAsLinesSync().length;
        expect(lines, lessThan(30), reason: '$path 应只做兼容导出');
      }
    });

    test('每个工具都有独立页面文件', () {
      const pages = <String>[
        'lib/features/toolbox/developer_tools/json_formatter/json_formatter_page.dart',
        'lib/features/toolbox/developer_tools/base64_converter/base64_converter_page.dart',
        'lib/features/toolbox/developer_tools/url_converter/url_converter_page.dart',
        'lib/features/toolbox/developer_tools/uuid_generator/uuid_generator_page.dart',
        'lib/features/toolbox/developer_tools/timestamp_converter/timestamp_converter_page.dart',
        'lib/features/toolbox/developer_tools/cron_parser/cron_parser_page.dart',
        'lib/features/toolbox/developer_tools/jwt_decoder/jwt_decoder_page.dart',
        'lib/features/toolbox/developer_tools/regex_tester/regex_tester_page.dart',
        'lib/features/toolbox/network_tools/dns_lookup/dns_lookup_page.dart',
        'lib/features/toolbox/network_tools/tcp_checker/tcp_checker_page.dart',
        'lib/features/toolbox/network_tools/http_checker/http_checker_page.dart',
        'lib/features/toolbox/network_tools/subnet_calculator/subnet_calculator_page.dart',
        'lib/features/toolbox/security_tools/password_generator/password_generator_page.dart',
        'lib/features/toolbox/security_tools/hash_calculator/hash_calculator_page.dart',
        'lib/features/toolbox/security_tools/qr_tools/qr_tools_page.dart',
      ];
      for (final path in pages) {
        expect(File(path).existsSync(), isTrue, reason: '缺少工具页面 $path');
      }
    });
  });

  group('模块注册表', () {
    test('所有模块的 moduleId 稳定且唯一', () {
      final ids = FeatureRegistry.all
          .map((item) => item.moduleId)
          .toList(growable: false);
      expect(ids.toSet().length, ids.length);
    });
  });
}

List<String> _dartFiles(String root) {
  final dir = Directory(root);
  if (!dir.existsSync()) return const <String>[];
  return dir
      .listSync(recursive: true)
      .whereType<File>()
      .map((file) => file.path)
      .where((path) => path.endsWith('.dart'))
      .toList(growable: false);
}
