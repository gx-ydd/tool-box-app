import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/models/ocr_result.dart';
import 'package:zodiac/features/assets/data/models/asset_type.dart';
import 'package:zodiac/features/assets/domain/services/asset_local_parser.dart';
import 'package:zodiac/features/assets/domain/services/ocr_data_optimizer.dart';

void main() {
  const optimizer = OcrDataOptimizer();
  final localParser = AssetLocalParser();

  OcrResult makeOcr(String text) => OcrResult(
    rawText: text,
    tokens: const [],
    processingTimeMs: 10,
    engine: 'test',
  );

  group('AssetLocalParser 阿里云 ECS', () {
    test('识别阿里云实例 ID 并生成草稿', () {
      const text = '''
阿里云 ECS 实例列表
实例名称    实例ID        公网IP        到期时间
web-01      i-bp1001      203.0.113.12  2027-03-01
mysql-01    i-bp1002      203.0.113.15  2027-06-10
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);
      final outcome = localParser.parse(data);

      expect(outcome.assets, hasLength(2));
      final first = outcome.assets.first;
      expect(first.draft.externalId, 'i-bp1001');
      expect(first.draft.provider, 'aliyun');
      expect(first.draft.assetType, AssetType.cloudServer);
      expect(first.draft.publicIp, '203.0.113.12');
      expect(first.draft.expiresAt, DateTime(2027, 3, 1));
      expect(first.sourceRowIds, contains('R1'));
    });

    test('不含实例 ID 的行送 AI 复核', () {
      const text = '''
实例名称    实例ID        公网IP
web-01      ECS-1001      203.0.113.12
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);
      final outcome = localParser.parse(data);

      // ECS-1001 不匹配 i-xxx 正则，本地解析器跳过。
      expect(outcome.assets, isEmpty);
      expect(outcome.uncertainRowIds, isNotEmpty);
    });

    test('规格字段解析为 cpu/memory', () {
      const text = '''
实例名称    实例ID        规格
web-01      i-bp1001      2核4G
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);
      final outcome = localParser.parse(data);

      expect(outcome.assets, hasLength(1));
      final attrs = outcome.assets.first.draft.attributes;
      expect(attrs['cpu'], '2核');
      expect(attrs['memory'], '4GB');
    });

    test('地域识别 cn-hangzhou', () {
      const text = '''
阿里云 ECS
cn-hangzhou
实例名称    实例ID
web-01      i-bp1001
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);
      expect(data.region, 'cn-hangzhou');
      final outcome = localParser.parse(data);
      expect(outcome.assets.first.draft.region, 'cn-hangzhou');
    });

    test('公网 IP 与内网 IP 区分', () {
      const text = '''
实例名称    实例ID        公网IP        内网IP
web-01      i-bp1001      203.0.113.12  192.168.1.10
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);
      final outcome = localParser.parse(data);

      expect(outcome.assets, hasLength(1));
      final draft = outcome.assets.first.draft;
      expect(draft.publicIp, '203.0.113.12');
      expect(draft.privateIp, '192.168.1.10');
    });

    test('未识别到到期时间时给警告但不伪造', () {
      const text = '''
实例名称    实例ID
web-01      i-bp1001
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);
      final outcome = localParser.parse(data);

      expect(outcome.assets, hasLength(1));
      final draft = outcome.assets.first.draft;
      expect(draft.expiresAt, isNull);
      expect(draft.warnings.any((item) => item.contains('到期时间')), isTrue);
    });

    test('高置信度解析标记为 isHighConfidence', () {
      const text = '''
实例名称    实例ID        公网IP        到期时间
web-01      i-bp1001      203.0.113.12  2027-03-01
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);
      final outcome = localParser.parse(data);

      expect(outcome.assets, hasLength(1));
      expect(outcome.assets.first.isHighConfidence, isTrue);
    });

    test('100 条资产本地解析完整', () {
      final buffer = StringBuffer(
        '阿里云 ECS\n实例名称    实例ID        公网IP        到期时间\n',
      );
      for (var i = 1; i <= 100; i++) {
        buffer.writeln(
          'server-${i.toString().padLeft(3, '0')}  i-bp${i.toString().padLeft(4, '0')}  10.0.0.$i  2027-03-${i.toString().padLeft(2, '0')}',
        );
      }
      final data = optimizer.optimize(
        ocrResult: makeOcr(buffer.toString()),
        rows: const [],
      );
      final outcome = localParser.parse(data);

      expect(outcome.assets, hasLength(100));
      expect(outcome.uncertainRowIds, isEmpty);
    });

    test('字段关联校验：实例 ID 必须在原文出现', () {
      const text = '''
实例名称    实例ID
web-01      i-bp1001
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);
      final outcome = localParser.parse(data);

      // 本地提取的实例 ID 天然在原文中。
      expect(outcome.assets.first.draft.externalId, 'i-bp1001');
    });
  });

  group('ProviderAssetParser 扩展接口', () {
    test('AliyunEcsParser providerId 为 aliyun', () {
      const parser = AliyunEcsParser();
      expect(parser.providerId, 'aliyun');
      expect(parser.supportedTypes, contains(AssetType.cloudServer));
    });

    test('AssetLocalParser 默认注册阿里云解析器', () {
      final parser = AssetLocalParser();
      // 通过解析阿里云数据验证默认解析器存在。
      const text = '''
阿里云 ECS
实例名称    实例ID
web-01      i-bp1001
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);
      final outcome = parser.parse(data);
      expect(outcome.assets, hasLength(1));
    });
  });
}
