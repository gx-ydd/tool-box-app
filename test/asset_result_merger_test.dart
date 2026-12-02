import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/utils/id_utils.dart';
import 'package:zodiac/features/assets/data/models/asset_draft.dart';
import 'package:zodiac/features/assets/data/models/asset_type.dart';
import 'package:zodiac/features/assets/domain/services/asset_local_parser.dart';
import 'package:zodiac/features/assets/domain/services/asset_result_merger.dart';

AssetDraft _draft({
  String? externalId,
  String? publicIp,
  String? privateIp,
  DateTime? expiresAt,
  List<String> sourceRows = const <String>['R1'],
  String name = 'web-01',
}) {
  return AssetDraft(
    localId: IdUtils.next(),
    name: name,
    assetType: AssetType.cloudServer,
    provider: 'aliyun',
    externalId: externalId,
    publicIp: publicIp,
    privateIp: privateIp,
    expiresAt: expiresAt,
    sourceRows: sourceRows,
  );
}

void main() {
  const merger = AssetResultMerger();

  group('AssetResultMerger 合并', () {
    test('本地与 AI 结果合并后按 row_id 排序', () {
      final local = LocalParseOutcome(
        assets: <LocalParsedAsset>[
          LocalParsedAsset(
            draft: _draft(externalId: 'i-bp1001', sourceRows: <String>['R1']),
            sourceRowIds: <String>['R1'],
            confidence: 0.9,
          ),
        ],
        uncertainRowIds: <String>['R2'],
        totalCandidates: 2,
      );
      final aiItems = <AssetDraft>[
        _draft(
          externalId: 'ECS-1002',
          sourceRows: <String>['R2'],
          name: 'mysql-01',
        ),
      ];

      final report = merger.merge(
        localOutcome: local,
        aiItems: aiItems,
        expectedRowIds: <String>['R1', 'R2'],
        ocrText: 'web-01 i-bp1001\nmysql-01 ECS-1002',
      );

      expect(report.drafts, hasLength(2));
      // R1 在前，R2 在后。
      expect(report.drafts.first.externalId, 'i-bp1001');
      expect(report.drafts.last.externalId, 'ECS-1002');
    });

    test('AI 编造的 row_id 被标记为虚构并丢弃', () {
      final local = LocalParseOutcome(
        assets: <LocalParsedAsset>[],
        uncertainRowIds: <String>['R1'],
        totalCandidates: 1,
      );
      final aiItems = <AssetDraft>[
        // 正常返回 R1。
        _draft(sourceRows: <String>['R1'], externalId: 'ECS-1001'),
        // 编造 R99（不在 expectedRowIds）。
        _draft(
          sourceRows: <String>['R99'],
          name: 'fake',
          externalId: 'fake-99',
        ),
      ];

      final report = merger.merge(
        localOutcome: local,
        aiItems: aiItems,
        expectedRowIds: <String>['R1'],
        ocrText: 'web-01 ECS-1001',
      );

      expect(report.fabricatedRowIds, contains('R99'));
      // R1 正常合并，虚构的 R99 被丢弃。
      expect(report.drafts, hasLength(1));
      expect(report.drafts.first.externalId, 'ECS-1001');
      expect(report.warnings.any((w) => w.contains('虚构')), isTrue);
    });

    test('AI 漏掉的 row_id 被标记为缺失', () {
      final local = LocalParseOutcome(
        assets: <LocalParsedAsset>[],
        uncertainRowIds: <String>['R1', 'R2'],
        totalCandidates: 2,
      );
      final aiItems = <AssetDraft>[
        _draft(sourceRows: <String>['R1']),
      ];

      final report = merger.merge(
        localOutcome: local,
        aiItems: aiItems,
        expectedRowIds: <String>['R1', 'R2'],
        ocrText: 'web-01\nweb-02',
      );

      expect(report.missingRowIds, contains('R2'));
      expect(report.warnings.any((w) => w.contains('未被识别')), isTrue);
    });

    test('重复资产按 identity_key 检测', () {
      final local = LocalParseOutcome(
        assets: <LocalParsedAsset>[
          LocalParsedAsset(
            draft: _draft(externalId: 'i-bp1001', sourceRows: <String>['R1']),
            sourceRowIds: <String>['R1'],
            confidence: 0.9,
          ),
        ],
        uncertainRowIds: <String>[],
        totalCandidates: 1,
      );
      // AI 也返回了 R1（同一 identity_key）。
      final aiItems = <AssetDraft>[
        _draft(externalId: 'i-bp1001', sourceRows: <String>['R1']),
      ];

      final report = merger.merge(
        localOutcome: local,
        aiItems: aiItems,
        expectedRowIds: <String>['R1'],
        ocrText: 'web-01 i-bp1001',
      );

      // AI 结果覆盖本地（同 row_id），不应产生重复。
      expect(report.drafts, hasLength(1));
    });

    test('冲突字段被标记', () {
      final local = LocalParseOutcome(
        assets: <LocalParsedAsset>[
          LocalParsedAsset(
            draft: _draft(
              externalId: 'i-bp1001',
              publicIp: '203.0.113.12',
              sourceRows: <String>['R1'],
            ),
            sourceRowIds: <String>['R1'],
            confidence: 0.9,
          ),
        ],
        uncertainRowIds: <String>[],
        totalCandidates: 1,
      );
      // AI 返回不同的 IP，视为冲突。
      final aiItems = <AssetDraft>[
        _draft(
          externalId: 'i-bp1001',
          publicIp: '203.0.113.99',
          sourceRows: <String>['R1'],
        ),
      ];

      final report = merger.merge(
        localOutcome: local,
        aiItems: aiItems,
        expectedRowIds: <String>['R1'],
        ocrText: 'web-01 i-bp1001 203.0.113.12 203.0.113.99',
      );

      expect(report.conflictedRowIds, contains('R1'));
    });

    test('超过上限抛出 validation', () {
      final local = LocalParseOutcome(
        assets: <LocalParsedAsset>[],
        uncertainRowIds: <String>[],
        totalCandidates: 0,
      );
      final aiItems = List.generate(
        101,
        (i) => _draft(
          sourceRows: <String>['R${i + 1}'],
          externalId: 'i-bp${i + 1}',
        ),
      );

      expect(
        () => merger.merge(
          localOutcome: local,
          aiItems: aiItems,
          expectedRowIds: List.generate(101, (i) => 'R${i + 1}'),
          ocrText: 'many assets',
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('空结果抛出 server 错误', () {
      final local = LocalParseOutcome(
        assets: <LocalParsedAsset>[],
        uncertainRowIds: <String>['R1'],
        totalCandidates: 1,
      );

      expect(
        () => merger.merge(
          localOutcome: local,
          aiItems: <AssetDraft>[],
          expectedRowIds: <String>['R1'],
          ocrText: 'web-01',
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('证据校验：AI 虚构的 IP 被标记', () {
      final local = LocalParseOutcome(
        assets: <LocalParsedAsset>[],
        uncertainRowIds: <String>['R1'],
        totalCandidates: 1,
      );
      final aiItems = <AssetDraft>[
        _draft(
          externalId: 'ECS-1001',
          publicIp: '999.999.999.999', // 不在原文
          sourceRows: <String>['R1'],
        ),
      ];

      final report = merger.merge(
        localOutcome: local,
        aiItems: aiItems,
        expectedRowIds: <String>['R1'],
        ocrText: 'web-01 ECS-1001',
      );

      final draft = report.drafts.single;
      expect(draft.warnings.any((w) => w.contains('公网 IP')), isTrue);
    });
  });

  group('AssetResultMerger 报告', () {
    test('hasIssues 标记', () {
      final local = LocalParseOutcome(
        assets: <LocalParsedAsset>[],
        uncertainRowIds: <String>['R1', 'R2'],
        totalCandidates: 2,
      );
      // AI 只返回 R1，R2 缺失。
      final report = merger.merge(
        localOutcome: local,
        aiItems: <AssetDraft>[
          _draft(sourceRows: <String>['R1']),
        ],
        expectedRowIds: <String>['R1', 'R2'],
        ocrText: 'web-01 web-02',
      );

      expect(report.hasIssues, isTrue);
    });
  });
}
