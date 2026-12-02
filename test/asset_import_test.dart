import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/utils/id_utils.dart';
import 'package:zodiac/features/assets/data/models/asset.dart';
import 'package:zodiac/features/assets/data/models/asset_draft.dart';
import 'package:zodiac/features/assets/data/models/asset_type.dart';

import 'helpers/asset_test_env.dart';

AssetDraft draft({
  String name = 'prod-web-01',
  AssetType type = AssetType.cloudServer,
  String? provider = 'aliyun',
  String? externalId = 'i-bp1abc001',
  String? publicIp = '203.0.113.12',
  DateTime? expiresAt,
  bool selected = true,
}) {
  return AssetDraft(
    localId: IdUtils.next(),
    name: name,
    assetType: type,
    provider: provider,
    externalId: externalId,
    region: 'cn-hangzhou',
    publicIp: publicIp,
    expiresAt: expiresAt ?? DateTime(2027, 3, 1),
    attributes: const <String, dynamic>{'cpu': '2核'},
    selected: selected,
  );
}

void main() {
  late AssetTestEnv env;

  setUp(() async {
    env = await createAssetTestEnv();
  });

  tearDown(() async {
    await env.dispose();
  });

  group('资产导入', () {
    test('首次导入创建资产并记录来源批次', () async {
      final batchId = await env.importService.createBatch(
        source: 'gallery',
        ocrEngine: 'mlkit_zh',
        tokenCount: 30,
        rowCount: 4,
        assetCount: 1,
      );

      final summary = await env.importService.importDrafts(<AssetDraft>[
        draft(),
      ], batchId: batchId);

      expect(summary.created, 1);
      expect(summary.imported, 1);

      final saved = await env.repository.findByIdentityKey(
        'aliyun||cn-hangzhou|i-bp1abc001',
      );
      expect(saved, isNotNull);
      expect(saved!.name, 'prod-web-01');
      expect(saved.source, 'ocr');
      expect(saved.lastImportId, batchId);
      expect(saved.attributes['cpu'], '2核');
      expect(saved.expiresAt, DateTime(2027, 3, 1).toUtc());

      final batch = await env.repository.findBatch(batchId);
      expect(batch!.status, 'imported');
      expect(batch.importedCount, 1);
    });

    test('同一实例 ID 再次识别时更新字段而不是新增', () async {
      final firstBatch = await env.importService.createBatch(
        source: 'gallery',
        ocrEngine: 'mlkit_zh',
        tokenCount: 10,
        rowCount: 1,
        assetCount: 1,
      );
      await env.importService.importDrafts(<AssetDraft>[
        draft(),
      ], batchId: firstBatch);
      final before = await env.repository.findByIdentityKey(
        'aliyun||cn-hangzhou|i-bp1abc001',
      );

      final secondBatch = await env.importService.createBatch(
        source: 'camera',
        ocrEngine: 'mlkit_zh',
        tokenCount: 12,
        rowCount: 1,
        assetCount: 1,
      );
      final summary = await env.importService.importDrafts(<AssetDraft>[
        draft(name: 'prod-web-01-renamed', expiresAt: DateTime(2027, 9, 1)),
      ], batchId: secondBatch);

      expect(summary.updated, 1);
      expect(summary.created, 0);

      final after = await env.repository.findByIdentityKey(
        'aliyun||cn-hangzhou|i-bp1abc001',
      );
      expect(after!.id, before!.id);
      expect(after.name, 'prod-web-01-renamed');
      expect(after.expiresAt, DateTime(2027, 9, 1).toUtc());
      expect((await env.repository.search()).length, 1);
    });

    test('完全相同的资产不重复写入', () async {
      final batchId = await env.importService.createBatch(
        source: 'gallery',
        ocrEngine: 'mlkit_zh',
        tokenCount: 10,
        rowCount: 1,
        assetCount: 1,
      );
      await env.importService.importDrafts(<AssetDraft>[
        draft(),
      ], batchId: batchId);
      final summary = await env.importService.importDrafts(<AssetDraft>[
        draft(),
      ], batchId: batchId);

      expect(summary.unchanged, 1);
      expect(summary.imported, 0);
    });

    test('无实例 ID 时同名同 IP 只提示重复，不自动合并', () async {
      final batchId = await env.importService.createBatch(
        source: 'gallery',
        ocrEngine: 'mlkit_zh',
        tokenCount: 10,
        rowCount: 1,
        assetCount: 1,
      );
      await env.importService.importDrafts(<AssetDraft>[
        draft(externalId: null, publicIp: '203.0.113.77'),
      ], batchId: batchId);

      final skipped = await env.importService.importDrafts(<AssetDraft>[
        draft(externalId: null, publicIp: '203.0.113.77'),
      ], batchId: batchId);

      expect(skipped.skipped, 1);
      expect(skipped.notices.single, contains('未自动创建'));

      final allowed = await env.importService.importDrafts(
        <AssetDraft>[draft(externalId: null, publicIp: '203.0.113.77')],
        batchId: batchId,
        allowCreateForPossibleDuplicates: true,
      );
      expect(allowed.created, 1);
      expect((await env.repository.search()).length, 2);
    });

    test('缺少名称的草稿标记为信息不完整', () async {
      final batchId = await env.importService.createBatch(
        source: 'gallery',
        ocrEngine: 'mlkit_zh',
        tokenCount: 5,
        rowCount: 1,
        assetCount: 1,
      );
      final summary = await env.importService.importDrafts(<AssetDraft>[
        draft(name: '   ', externalId: null),
      ], batchId: batchId);

      expect(summary.invalid, 1);
      expect(summary.imported, 0);
      expect(await env.repository.search(), isEmpty);
    });

    test('未勾选的草稿不会写入数据库', () async {
      final batchId = await env.importService.createBatch(
        source: 'gallery',
        ocrEngine: 'mlkit_zh',
        tokenCount: 5,
        rowCount: 1,
        assetCount: 1,
      );
      final summary = await env.importService.importDrafts(<AssetDraft>[
        draft(selected: false),
      ], batchId: batchId);

      expect(summary.items, isEmpty);
      expect(await env.repository.search(), isEmpty);
    });
  });

  group('资产与任务联动', () {
    Future<Asset> saveAsset({
      AssetType type = AssetType.cloudServer,
      DateTime? expiresAt,
      int advanceDays = 7,
    }) async {
      final now = DateTime(2026, 12, 2, 10);
      final asset = Asset(
        id: IdUtils.next(),
        name: '生产服务器',
        assetType: type,
        provider: 'aliyun',
        externalId: 'i-bp1abc001',
        region: 'cn-hangzhou',
        publicIp: '203.0.113.12',
        expiresAt: expiresAt ?? DateTime(2027, 3, 1),
        advanceReminderDays: advanceDays,
        identityKey: Asset.buildIdentityKey(
          provider: 'aliyun',
          region: 'cn-hangzhou',
          externalId: 'i-bp1abc001',
        ),
        createdAt: now,
        updatedAt: now,
      );
      await env.repository.save(asset);
      return asset;
    }

    test('按到期时间与提前天数生成续费提醒任务', () async {
      final assetLinkEnv = await createAssetTestEnv(
        clock: () => DateTime(2026, 12, 2, 10),
      );
      addTearDown(assetLinkEnv.dispose);

      final asset = Asset(
        id: IdUtils.next(),
        name: '生产服务器',
        assetType: AssetType.cloudServer,
        provider: 'aliyun',
        externalId: 'i-bp1abc001',
        expiresAt: DateTime(2027, 3, 1),
        advanceReminderDays: 7,
        createdAt: DateTime(2026, 12, 2, 10),
        updatedAt: DateTime(2026, 12, 2, 10),
      );
      await assetLinkEnv.repository.save(asset);

      final plan = await assetLinkEnv.taskLinkService.buildPlan(asset);
      expect(plan.categoryId, 'server_renewal');
      expect(plan.reminderAt, DateTime(2027, 2, 22, 9));
      expect(plan.title, contains('续费提醒'));
      expect(plan.hasExisting, isFalse);

      final task = await assetLinkEnv.taskLinkService.createRenewalTask(asset);
      expect(task.initialReminderAt, DateTime(2027, 2, 22, 9).toUtc());
      expect(task.expiresAt, DateTime(2027, 3, 1).toUtc());

      final links = await assetLinkEnv.repository.linksOf(asset.id);
      expect(links, hasLength(1));

      // 再次调用返回同一任务，不重复创建。
      final again = await assetLinkEnv.taskLinkService.createRenewalTask(asset);
      expect(again.id, task.id);
      expect(
        (await assetLinkEnv.base.repository.activeDefinitions()).length,
        1,
      );
    });

    test('SSL 证书生成证书更换提醒', () async {
      final assetLinkEnv = await createAssetTestEnv(
        clock: () => DateTime(2026, 12, 2, 10),
      );
      addTearDown(assetLinkEnv.dispose);

      final asset = Asset(
        id: IdUtils.next(),
        name: 'api.example.com',
        assetType: AssetType.sslCertificate,
        expiresAt: DateTime(2027, 3, 1),
        advanceReminderDays: 7,
        createdAt: DateTime(2026, 12, 2, 10),
        updatedAt: DateTime(2026, 12, 2, 10),
      );
      await assetLinkEnv.repository.save(asset);

      final plan = await assetLinkEnv.taskLinkService.buildPlan(asset);
      expect(plan.categoryId, 'ssl_certificate');
      expect(plan.title, contains('证书更换提醒'));
    });

    test('没有到期时间时拒绝生成提醒', () async {
      final asset = await saveAsset();
      final noExpiry = asset.copyWith(expiresAt: () => null);

      await expectLater(
        env.taskLinkService.buildPlan(noExpiry),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('没有真实到期时间'),
          ),
        ),
      );
    });

    test('提前天数导致提醒时间已过时给出可展示错误', () async {
      final assetLinkEnv = await createAssetTestEnv(
        clock: () => DateTime(2026, 12, 2, 10),
      );
      addTearDown(assetLinkEnv.dispose);

      final asset = Asset(
        id: IdUtils.next(),
        name: '即将到期的证书',
        assetType: AssetType.sslCertificate,
        expiresAt: DateTime(2026, 12, 3),
        advanceReminderDays: 7,
        createdAt: DateTime(2026, 12, 2, 10),
        updatedAt: DateTime(2026, 12, 2, 10),
      );
      await assetLinkEnv.repository.save(asset);

      await expectLater(
        assetLinkEnv.taskLinkService.buildPlan(asset),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('请手动调整提醒时间'),
          ),
        ),
      );
    });
  });
}
