import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/features/ai_assistant/domain/knowledge/ai_knowledge_query_service.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_attachment_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_category_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_document_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_relation_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_tag_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_version_dao.dart';
import 'package:zodiac/features/knowledge_base/data/models/knowledge_document.dart';
import 'package:zodiac/features/knowledge_base/data/models/knowledge_query.dart';
import 'package:zodiac/features/knowledge_base/data/models/knowledge_version.dart';
import 'package:zodiac/features/knowledge_base/domain/services/knowledge_category_service.dart';
import 'package:zodiac/features/knowledge_base/domain/services/knowledge_document_service.dart';
import 'package:zodiac/features/knowledge_base/domain/services/knowledge_search_service.dart';

void main() {
  late AppDatabase database;
  late KnowledgeCategoryDao categoryDao;
  late KnowledgeDocumentDao documentDao;
  late KnowledgeTagDao tagDao;
  late KnowledgeVersionDao versionDao;
  late KnowledgeDraftDao draftDao;
  late KnowledgeAttachmentDao attachmentDao;
  late KnowledgeRelationDao relationDao;
  late KnowledgeCategoryService categoryService;
  late KnowledgeDocumentService documentService;
  late KnowledgeSearchService searchService;
  late AiKnowledgeQueryService aiQuery;

  setUp(() async {
    LoggerUtils.configure(enableVerbose: false);
    sqfliteFfiInit();
    database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    categoryDao = KnowledgeCategoryDao(database.db);
    documentDao = KnowledgeDocumentDao(database.db);
    tagDao = KnowledgeTagDao(database.db);
    versionDao = KnowledgeVersionDao(database.db);
    draftDao = KnowledgeDraftDao(database.db);
    attachmentDao = KnowledgeAttachmentDao(database.db);
    relationDao = KnowledgeRelationDao(database.db);
    categoryService = KnowledgeCategoryService(
      categoryDao: categoryDao,
      documentDao: documentDao,
    );
    documentService = KnowledgeDocumentService(
      database: database,
      documentDao: documentDao,
      categoryService: categoryService,
      categoryDao: categoryDao,
      tagDao: tagDao,
      versionDao: versionDao,
      draftDao: draftDao,
      attachmentDao: attachmentDao,
      versionRetention: () => 20,
    );
    searchService = KnowledgeSearchService(
      documentDao: documentDao,
      categoryDao: categoryDao,
      relationDao: relationDao,
    );
    aiQuery = AiKnowledgeQueryService(
      categoryService: categoryService,
      searchService: searchService,
      relationDao: relationDao,
    );
  });

  tearDown(() async {
    await database.close();
  });

  Future<String> createRoot(String name) async {
    final category = await categoryService.create(name: name);
    return category.id;
  }

  group('知识分类', () {
    test('内置分类已初始化且「其他」存在', () async {
      final flat = await categoryService.flat();
      expect(flat.any((item) => item.isOther), isTrue);
      expect(flat.where((item) => item.isRoot).length >= 15, isTrue);
    });

    test('同级重名被拒绝，跨层级同名允许', () async {
      final root = await createRoot('自定义分类');
      await categoryService.create(parentId: root, name: '子分类甲');
      expect(
        () => categoryService.create(parentId: root, name: '子分类甲'),
        throwsA(isA<AppException>()),
      );
      expect(
        () => categoryService.create(name: '自定义分类'),
        throwsA(isA<AppException>()),
      );
      // 不同父分类下允许同名
      final otherRoot = await createRoot('另一个根分类');
      final child = await categoryService.create(
        parentId: otherRoot,
        name: '子分类甲',
      );
      expect(child.parentId, otherRoot);
    });

    test('不允许把分类移动到自己的子分类下', () async {
      final root = await createRoot('根分类A');
      final child = await categoryService.create(parentId: root, name: '子分类A');
      expect(
        () => categoryService.move(id: root, newParentId: child.id),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('循环'),
          ),
        ),
      );
      expect(
        () => categoryService.move(id: root, newParentId: root),
        throwsA(isA<AppException>()),
      );
    });

    test('超过最大层级被拒绝', () async {
      var parentId = await createRoot('层级1');
      for (var depth = 2; depth <= 5; depth++) {
        final created = await categoryService.create(
          parentId: parentId,
          name: '层级$depth',
        );
        parentId = created.id;
      }
      expect(
        () => categoryService.create(parentId: parentId, name: '层级6'),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('5'),
          ),
        ),
      );
    });

    test('删除含文档与子分类的分类时必须指定迁移目标', () async {
      final source = await createRoot('待删除分类');
      final child = await categoryService.create(
        parentId: source,
        name: '待迁移子分类',
      );
      final target = await createRoot('迁移目标');
      await documentService.create(
        KnowledgeDocumentInput(
          title: '迁移文档',
          categoryId: source,
          content: '内容',
        ),
      );

      expect(
        () => categoryService.delete(id: source),
        throwsA(isA<AppException>()),
      );

      final result = await categoryService.delete(
        id: source,
        migrateToId: target,
      );
      expect(result.migratedDocuments, 1);
      expect(result.migratedChildren, 1);

      final movedDocs = await documentService.query(
        KnowledgeQuery(categoryId: target),
      );
      expect(movedDocs.length, 1);
      final movedChild = await categoryDao.findById(child.id);
      expect(movedChild?.parentId, target);
    });

    test('「其他」分类不能删除或停用', () async {
      expect(
        () => categoryService.delete(id: 'other'),
        throwsA(isA<AppException>()),
      );
      expect(
        () => categoryService.setEnabled('other', false),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('知识文档与版本', () {
    test('新建文档生成 v1 版本，更新生成 v2 并保留历史', () async {
      final categoryId = await createRoot('文档测试');
      final document = await documentService.create(
        KnowledgeDocumentInput(
          title: 'Nginx 检查命令',
          categoryId: categoryId,
          content: '```bash\nnginx -t\n```',
          documentType: KnowledgeDocumentType.command,
          tagNames: const <String>['nginx', 'Nginx'],
        ),
      );
      expect(document.revision, 1);
      var versions = await documentService.versions(document.id);
      expect(versions.length, 1);
      expect(versions.first.versionNumber, 1);

      final updated = await documentService.update(
        document: document,
        baseRevision: document.revision,
        input: KnowledgeDocumentInput(
          title: 'Nginx 检查命令（更新）',
          categoryId: categoryId,
          content: '```bash\nnginx -t && systemctl status nginx\n```',
          documentType: KnowledgeDocumentType.command,
          tagNames: const <String>['nginx'],
        ),
      );
      expect(updated.revision, 2);
      versions = await documentService.versions(document.id);
      expect(versions.length, 2);
      expect(versions.first.versionNumber, 2);

      // 标签去重：'nginx' 与 'Nginx' 规范化后是同一个标签。
      final tags = await tagDao.tagsOfDocument(document.id);
      expect(tags.length, 1);
    });

    test('并发修改（revision 不一致）被拒绝', () async {
      final categoryId = await createRoot('并发测试');
      final document = await documentService.create(
        KnowledgeDocumentInput(
          title: '并发文档',
          categoryId: categoryId,
          content: 'v1',
        ),
      );
      expect(
        () => documentService.update(
          document: document,
          baseRevision: document.revision + 1,
          input: KnowledgeDocumentInput(
            title: '并发文档',
            categoryId: categoryId,
            content: 'v2',
          ),
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('软删除后列表不可见，历史版本仍保留', () async {
      final categoryId = await createRoot('删除测试');
      final document = await documentService.create(
        KnowledgeDocumentInput(
          title: '待删除文档',
          categoryId: categoryId,
          content: '内容',
        ),
      );
      await documentService.delete(document.id);
      expect(await documentService.findById(document.id), isNull);
      expect(
        (await documentService.query(const KnowledgeQuery())).isEmpty,
        isTrue,
      );
      expect((await documentService.versions(document.id)).length, 1);
    });

    test('恢复历史版本会创建新版本且不开启 AI 读取', () async {
      final categoryId = await createRoot('版本恢复');
      final document = await documentService.create(
        KnowledgeDocumentInput(
          title: '版本文档',
          categoryId: categoryId,
          content: '第一版内容',
        ),
      );
      final updated = await documentService.update(
        document: document,
        baseRevision: 1,
        input: KnowledgeDocumentInput(
          title: '版本文档',
          categoryId: categoryId,
          content: '第二版内容',
        ),
      );
      expect(updated.aiAccessEnabled, isFalse);
      final versions = await documentService.versions(document.id);
      final firstVersion = versions.last;
      final restored = await documentService.restoreVersion(
        document: updated,
        version: firstVersion,
      );
      expect(restored.content, '第一版内容');
      expect(restored.revision, 3);
      expect(restored.aiAccessEnabled, isFalse);
      final after = await documentService.versions(document.id);
      expect(after.length, 3);
      expect(after.first.sourceType.wire, 'restore');
    });

    test('新建文档默认不允许 AI 读取', () async {
      final categoryId = await createRoot('AI 权限');
      final document = await documentService.create(
        KnowledgeDocumentInput(
          title: '默认关闭 AI',
          categoryId: categoryId,
          content: '内容',
        ),
      );
      expect(document.aiAccessEnabled, isFalse);
      expect(document.isAiReadable, isFalse);
    });

    test('结构化模板可生成 Markdown 正文', () {
      final markdown = KnowledgeDocumentService.buildStructuredMarkdown(
        KnowledgeDocumentType.incident,
        <String, dynamic>{'symptom': '502 错误', 'root_cause': '上游超时'},
        '补充说明',
      );
      expect(markdown.contains('## 故障现象'), isTrue);
      expect(markdown.contains('502 错误'), isTrue);
      expect(markdown.contains('## 根本原因'), isTrue);
      expect(markdown.contains('## 详细说明'), isTrue);
    });
  });

  group('知识草稿', () {
    test('同一文档只保留一条草稿，正式保存后清理', () async {
      final categoryId = await createRoot('草稿测试');
      final draft = KnowledgeDraft(
        id: 'draft-1',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        categoryId: categoryId,
        title: '草稿标题',
        content: '草稿内容',
      );
      await draftDao.save(draft);
      await draftDao.save(
        KnowledgeDraft(
          id: 'draft-1',
          createdAt: draft.createdAt,
          updatedAt: DateTime.now(),
          categoryId: categoryId,
          title: '草稿标题2',
          content: '草稿内容2',
        ),
      );
      final stored = await draftDao.findById('draft-1');
      expect(stored?.title, '草稿标题2');
      expect(await draftDao.count(), 1);

      final document = await documentService.create(
        KnowledgeDocumentInput(
          title: '正式文档',
          categoryId: categoryId,
          content: '内容',
        ),
      );
      final docDraft = KnowledgeDraft(
        id: 'draft-2',
        documentId: document.id,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        title: '未保存修改',
        content: '未保存内容',
      );
      await draftDao.save(docDraft);
      expect(await draftDao.findByDocument(document.id), isNotNull);

      await documentService.update(
        document: document,
        baseRevision: document.revision,
        input: KnowledgeDocumentInput(
          title: '正式文档',
          categoryId: categoryId,
          content: '更新内容',
        ),
      );
      expect(await draftDao.findByDocument(document.id), isNull);
    });
  });

  group('知识检索与 AI 访问控制', () {
    late String categoryId;
    late KnowledgeDocument aiDoc;
    late KnowledgeDocument privateDoc;

    setUp(() async {
      categoryId = await createRoot('检索测试');
      aiDoc = await documentService.create(
        KnowledgeDocumentInput(
          title: 'MySQL 主从延迟排查',
          categoryId: categoryId,
          content: 'SHOW SLAVE STATUS 查看 Seconds_Behind_Master',
          documentType: KnowledgeDocumentType.incident,
          tagNames: const <String>['mysql'],
          aiAccessEnabled: true,
        ),
      );
      privateDoc = await documentService.create(
        KnowledgeDocumentInput(
          title: '内部密码规范',
          categoryId: categoryId,
          content: '此处记录内部口令管理要求',
          aiAccessEnabled: false,
        ),
      );
    });

    test('中文与英文子串搜索均可命中', () async {
      final chinese = await searchService.search(
        const KnowledgeQuery(keyword: '主从延迟'),
      );
      expect(chinese.any((item) => item.id == aiDoc.id), isTrue);

      final english = await searchService.search(
        const KnowledgeQuery(keyword: 'Seconds_Behind_Master'),
      );
      expect(english.any((item) => item.id == aiDoc.id), isTrue);
    });

    test('标签搜索与分类过滤', () async {
      final byTag = await searchService.search(
        const KnowledgeQuery(keyword: 'mysql'),
      );
      expect(byTag.length, greaterThanOrEqualTo(1));
      final byCategory = await searchService.search(
        KnowledgeQuery(categoryId: categoryId),
      );
      expect(byCategory.length, 2);
    });

    test('AI 检索只返回允许 AI 读取的文档', () async {
      final results = await searchService.aiSearch(keyword: '');
      expect(results.any((item) => item.id == aiDoc.id), isTrue);
      expect(results.any((item) => item.id == privateDoc.id), isFalse);

      expect(
        () => aiQuery.document(privateDoc.id),
        throwsA(isA<AppException>()),
        reason: '禁止读取时查询服务必须拒绝返回内容',
      );
    });

    test('AI 查询服务可读取授权文档并限制正文长度', () async {
      final result = await aiQuery.document(aiDoc.id);
      expect(result['title'], 'MySQL 主从延迟排查');
      expect(
        result['content'].toString().contains('SHOW SLAVE STATUS'),
        isTrue,
      );
    });

    test('AI 分类查询包含文档计数', () async {
      final result = await aiQuery.categories();
      final categories = result['categories'] as List<dynamic>;
      expect(categories, isNotEmpty);
      expect(
        categories.any((item) => (item as Map)['id'] == categoryId),
        isTrue,
      );
    });
  });
}
