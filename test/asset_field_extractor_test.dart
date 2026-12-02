import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/features/assets/domain/services/asset_field_extractor.dart';

void main() {
  const extractor = AssetFieldExtractor();

  group('IP 与实例 ID 提取', () {
    test('提取合法 IPv4 并过滤非法地址', () {
      const text = '公网IP 203.0.113.12 内网 192.168.1.10 非法 999.1.1.1';

      final ips = AssetFieldExtractor.extractIpv4(text);

      expect(ips, containsAll(<String>['203.0.113.12', '192.168.1.10']));
      expect(ips, isNot(contains('999.1.1.1')));
    });

    test('识别阿里云与腾讯云实例 ID', () {
      const text = 'i-bp1abc123 ins-9x8y7z lhins-abc999 无关内容 2027-03-01';

      final ids = AssetFieldExtractor.extractExternalIds(text);

      expect(
        ids,
        containsAll(<String>['i-bp1abc123', 'ins-9x8y7z', 'lhins-abc999']),
      );
      expect(ids, isNot(contains('2027-03-01')));
    });
  });

  group('日期提取', () {
    test('多种日期写法统一归一化', () {
      const text = '到期 2027-03-01，另一个 2027/4/5，还有 2027年6月7日';

      final dates = AssetFieldExtractor.extractDates(text);

      expect(
        dates,
        containsAll(<String>['2027-03-01', '2027-04-05', '2027-06-07']),
      );
    });

    test('不存在的日期被丢弃', () {
      final dates = AssetFieldExtractor.extractDates('2027-02-30');

      expect(dates, isEmpty);
    });

    test('只把到期关键词附近的日期作为到期候选', () {
      const text = '创建时间 2026-01-01\n到期时间 2027-03-01\n其他 2027-05-05';

      final expiring = AssetFieldExtractor.extractExpiringDates(text);

      expect(expiring, <String>['2027-03-01']);
    });
  });

  group('厂商与计费方式线索', () {
    test('命中厂商关键词', () {
      final hints = extractor.extractFromText('阿里云 ECS 控制台');

      expect(hints.provider, 'aliyun');
    });

    test('识别计费方式与规格', () {
      final hints = extractor.extractFromText('包年包月 2核4G 华东1');

      expect(hints.billingType, '包年包月');
      expect(hints.specs, contains('2核4G'));
    });

    test('无任何线索时 isEmpty 为真', () {
      final hints = extractor.extractFromText('随便一段文字');

      expect(hints.isEmpty, isTrue);
    });
  });
}
