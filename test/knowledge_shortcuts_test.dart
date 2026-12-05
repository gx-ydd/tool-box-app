import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/services/app_settings_service.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_category_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_category_favorite_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_attachment_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_document_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_tag_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_version_dao.dart';
import 'package:zodiac/features/knowledge_base/data/models/knowledge_document.dart';
import 'package:zodiac/features/knowledge_base/data/models/knowledge_query.dart';
import 'package:zodiac/features/knowledge_base/domain/services/knowledge_category_service.dart';
import 'package:zodiac/features/knowledge_base/domain/services/knowledge_document_service.dart';
import 'package:zodiac/features/knowledge_base/domain/services/knowledge_shortcut_service.dart';

import 'helpers/test_env.dart';

/// V3.3.0 知识库首页「常用分类」：默认初始化、增删排序、改名/停用/删除联动。
void main() {
  late TestEnv env;
  late AppSettingsService settings;
  late KnowledgeShortcutService service;
  late KnowledgeCategoryService categoryService;
  late KnowledgeDocumentService documentService;

  setUp(() async {
    env = await createTestEnv();
    final categoryDao = KnowledgeCategoryDao(env.database.db);
    final documentDao = KnowledgeDocumentDao(env.database.db);
    final favoriteDao = KnowledgeCategoryFavoriteDao(env.database.db);
    settings = AppSettingsService(env.storageService);
    service = KnowledgeShortcutService(
      favoriteDao: favoriteDao,
      categoryDao: categoryDao,
      documentDao: documentDao,
      settings: settings,
    );
    categoryService = KnowledgeCategoryService(
      categoryDao: categoryDao,
      documentDao: documentDao,
    );
    documentService = KnowledgeDocumentService(
      database: env.database,
      documentDao: documentDao,
      categoryService: categoryService,
      categoryDao: categoryDao,
      tagDao: KnowledgeTagDao(env.database.db),
      versionDao: KnowledgeVersionDao(env.database.db),
      draftDao: KnowledgeDraftDao(env.database.db),
      attachmentDao: KnowledgeAttachmentDao(env.database.db),
      versionRetention: () => 20,
    );
  });

  tearDown(() async {
    await env.dispose();
  });

  Future<List<String>> ids() async =>
      (await service.shortcuts()).map((item) => item.category.id).toList();

  Future<KnowledgeDocument> createDoc(String categoryId, String title) {
    return documentService.create(
      KnowledgeDocumentInput(
        categoryId: categoryId,
        title: title,
        content: '内容 $title',
        documentType: KnowledgeDocumentType.note,
      ),
    );
  }

  test('首次初始化写入真实存在的默认常用分类', () async {
    final inserted = await service.ensureInitialized();

    expect(inserted, isTrue);
    expect(settings.knowledgeShortcutsInitialized, isTrue);
    expect(
      await ids(),
      KnowledgeShortcutService.defaultCategoryIds,
      reason: '内置分类已由 schema 种子写入，默认入口应全部命中',
    );
  });

  test('重复初始化不会重复写入', () async {
    await service.ensureInitialized();
    final second = await service.ensureInitialized();

    expect(second, isFalse);
    expect(await ids(), hasLength(4));
  });

  test('用户清空常用分类后保持空状态，不会重新写入默认分类', () async {
    await service.ensureInitialized();
    for (final id in await ids()) {
      await service.remove(id);
    }
    expect(await ids(), isEmpty);

    await service.ensureInitialized();

    expect(await ids(), isEmpty);
    expect(settings.knowledgeShortcutsInitialized, isTrue);
  });

  test('可以添加任意层级的分类，且重复添加被拦截', () async {
    await service.ensureInitialized();

    final added = await service.add('database.mysql');
    expect(added, isTrue);
    final duplicated = await service.add('database.mysql');
    expect(duplicated, isFalse);

    final shortcuts = await service.shortcuts();
    final mysql = shortcuts.firstWhere(
      (item) => item.category.id == 'database.mysql',
    );
    expect(mysql.parentPath, <String>['数据库']);
    expect(mysql.fullPath, '数据库 / MySQL');
    expect(mysql.hasParent, isTrue);
  });

  test('文档数量来自聚合查询，含子分类总量', () async {
    await service.ensureInitialized();
    await createDoc('database.mysql', 'MySQL 慢查询');
    await createDoc('database', '数据库总览');

    final shortcuts = await service.shortcuts();
    final database = shortcuts.firstWhere(
      (item) => item.category.id == 'database',
    );
    expect(database.documentCount, 1, reason: '直属文档数量');
    expect(database.totalDocumentCount, 2, reason: '含子分类的文档总量');
    expect(database.childCount, greaterThan(0));
  });

  test('排序结果持久化', () async {
    await service.ensureInitialized();
    final reordered = <String>['web', 'database', 'docker', 'linux'];

    await service.reorder(reordered);

    expect(await ids(), reordered);
  });

  test('移除常用分类不影响分类与文档', () async {
    await service.ensureInitialized();
    final doc = await createDoc('docker', 'Docker 镜像清理');

    await service.remove('docker');

    expect(await ids(), isNot(contains('docker')));
    expect(await categoryService.findById('docker'), isNotNull);
    expect(await documentService.findById(doc.id), isNotNull);
  });

  test('分类改名后首页自动展示最新名称与路径，无需回写快捷入口', () async {
    await service.ensureInitialized();

    await categoryService.update(id: 'docker', name: '容器平台');

    final shortcuts = await service.shortcuts();
    final docker = shortcuts.firstWhere((item) => item.category.id == 'docker');
    expect(docker.category.name, '容器平台');

    // 重命名子分类后，父路径同步更新。
    await categoryService.update(id: 'database', name: '数据存储');
    await service.add('database.mysql');
    final mysql = (await service.shortcuts()).firstWhere(
      (item) => item.category.id == 'database.mysql',
    );
    expect(mysql.fullPath, '数据存储 / MySQL');
  });

  test('分类停用后不出现在首页，但快捷关系保留', () async {
    await service.ensureInitialized();

    await categoryService.setEnabled('docker', false);
    expect(await ids(), isNot(contains('docker')));
    expect(await service.favoriteIds(), contains('docker'));

    await categoryService.setEnabled('docker', true);
    expect(await ids(), contains('docker'));
  });

  test('分类删除后快捷入口被级联清理', () async {
    await service.ensureInitialized();
    await service.add('cicd.git');
    expect(await ids(), contains('cicd.git'));

    await categoryService.delete(id: 'cicd.git');

    expect(await ids(), isNot(contains('cicd.git')));
    final remaining = await env.database.db.query(
      KnowledgeCategoryFavoriteDao.table,
      where: 'category_id = ?',
      whereArgs: <Object?>['cicd.git'],
    );
    expect(remaining, isEmpty);
  });

  test('添加不存在或已停用的分类会被拒绝', () async {
    await service.ensureInitialized();

    await expectLater(service.add('not.exist'), throwsA(isA<AppException>()));

    await categoryService.setEnabled('docker', false);
    await expectLater(service.add('docker'), throwsA(isA<AppException>()));
  });

  test('首页最近编辑查询受数量上限约束', () async {
    for (var i = 0; i < 8; i++) {
      await createDoc('linux', 'Linux 笔记 $i');
    }
    final limit = settings.knowledgeHomeRecentLimit;
    final recent = await documentService.query(
      KnowledgeQuery(pageSize: limit, sort: KnowledgeListSort.updatedDesc),
    );

    expect(limit, 5);
    expect(recent.length, lessThanOrEqualTo(limit));
  });
}
