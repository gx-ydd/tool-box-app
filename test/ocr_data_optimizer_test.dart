import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/models/ocr_result.dart';
import 'package:zodiac/features/assets/domain/services/ocr_data_optimizer.dart';

void main() {
  const optimizer = OcrDataOptimizer();

  OcrResult makeOcr(String text) => OcrResult(
    rawText: text,
    tokens: const [],
    processingTimeMs: 10,
    engine: 'test',
  );

  group('OcrDataOptimizer TSV 转换', () {
    test('完整表格转换为 TSV 并保留表头与资产行', () {
      const text = '''
实例名称    实例ID        公网IP        到期时间
web-01      i-bp1001      203.0.113.12  2027-03-01
mysql-01    i-bp1002      203.0.113.15  2027-06-10
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);

      expect(data.tsv, contains('row_id'));
      expect(data.tsv, contains('name'));
      expect(data.tsv, contains('instance_id'));
      expect(data.tsv, contains('R1'));
      expect(data.tsv, contains('web-01'));
      expect(data.tsv, contains('i-bp1001'));
      expect(data.tsv, contains('203.0.113.12'));
      expect(data.tsv, contains('2027-03-01'));
      // 表头只出现一次。
      expect('row_id'.allMatches(data.tsv), hasLength(1));
      expect(data.assetRowCount, 2);
    });

    test('公共信息只出现一次', () {
      const text = '''
阿里云 ECS 实例列表
cn-hangzhou
实例名称    实例ID        公网IP
web-01      i-bp1001      203.0.113.12
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);

      expect(data.provider, 'aliyun');
      expect(data.region, 'cn-hangzhou');
      // Provider 注释只出现一次。
      expect('# Provider: aliyun'.allMatches(data.tsv), hasLength(1));
    });

    test('空字段补齐避免字段错位', () {
      const text = '''
实例名称    实例ID        公网IP        到期时间
web-01      i-bp1001      203.0.113.12  2027-03-01
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);

      // R1 行字段数应补齐到表头列数 + row_id。
      expect(data.tsv, contains('R1'));
      final r1Line = data.tsv
          .split('\n')
          .firstWhere((line) => line.startsWith('R1'));
      // 字段数应与表头一致（row_id + 4 列 = 5 个 tab 分隔字段）。
      expect(r1Line.split('\t').length, 5);
    });

    test('中英文混合数据正确保留', () {
      const text = '''
实例名称    实例ID        规格
生产web服务器 i-bp1001     2核4G
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);

      expect(data.tsv, contains('生产web服务器'));
      expect(data.tsv, contains('2核4G'));
    });

    test('重复识别文字在 TSV 中只保留结构化行', () {
      const text = '''
实例名称    实例ID
web-01      i-bp1001
web-01      i-bp1001
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);

      // TSV 不应包含完整的 rawText（只有结构化行）。
      expect(data.tsv.contains(text), isFalse);
      // TSV 应包含 row_id 列与表头。
      expect(data.tsv, contains('row_id'));
      expect(data.tsv, contains('name'));
    });

    test('导航栏、按钮、分页器文字被过滤', () {
      const text = '''
实例名称    实例ID
web-01      i-bp1001
上一页
下一页
共 100 条
1/5 页
刷新
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);

      expect(data.filteredNoiseRows, greaterThan(0));
      // 资产行只应保留 1 条。
      expect(data.assetRowCount, 1);
    });

    test('来源行编号 row_id 稳定且递增', () {
      const text = '''
实例名称    实例ID
web-01      i-bp1001
web-02      i-bp1002
web-03      i-bp1003
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);

      final assetRecords = data.records.where(
        (r) => !r.isHeader && !r.filtered,
      );
      final rowIds = assetRecords.map((r) => r.rowId).toList();
      expect(rowIds, containsAll(<String>['R1', 'R2', 'R3']));
    });

    test('不包含 BoundingBox、坐标、宽高、processingTimeMs', () {
      const text = '''
实例名称    实例ID
web-01      i-bp1001
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);

      expect(data.tsv.contains('boundingBox'), isFalse);
      expect(data.tsv.contains('cornerPoints'), isFalse);
      expect(data.tsv.contains('processingTimeMs'), isFalse);
      expect(data.tsv.contains('"x"'), isFalse);
      expect(data.tsv.contains('"y"'), isFalse);
      expect(data.tsv.contains('"width"'), isFalse);
      expect(data.tsv.contains('"height"'), isFalse);
    });

    test('字段中的分隔符与换行符被转义', () {
      const text = '''
实例名称    实例ID
web\t01      i-bp1001
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);

      // 制表符被替换为空格，不破坏 TSV 结构。
      final lines = data.tsv.split('\n');
      for (final line in lines.skip(1)) {
        if (line.startsWith('R')) {
          // 每行字段数应与表头一致。
          expect(line.split('\t').length, lessThanOrEqualTo(3));
        }
      }
    });

    test('压缩比例正确计算', () {
      const text = '''
实例名称    实例ID        公网IP        到期时间
web-01      i-bp1001      203.0.113.12  2027-03-01
mysql-01    i-bp1002      203.0.113.15  2027-06-10
''';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);

      expect(data.rawChars, greaterThan(0));
      expect(data.optimizedChars, greaterThan(0));
      expect(data.compressionRatio, greaterThan(0));
      expect(data.compressionRatio, lessThanOrEqualTo(1.0));
    });

    test('用户编辑后的文本不使用原始坐标', () {
      const text = '''
实例名称    实例ID
web-01      i-bp1001
''';
      final data = optimizer.optimize(
        ocrResult: makeOcr(text),
        rows: const [],
        approvedText: '实例名称    实例ID\nedited-01      i-bp1001',
      );

      expect(data.tsv, contains('edited-01'));
      // 用户编辑后的文本不包含原始 rawText 中的内容。
      expect(data.tsv.contains('web-01'), isFalse);
    });

    test('未识别到表头时使用默认表头', () {
      const text = 'web-01 i-bp1001 203.0.113.12 2027-03-01';
      final data = optimizer.optimize(ocrResult: makeOcr(text), rows: const []);

      // 即使没有表头，也应输出 row_id 列。
      expect(data.tsv, contains('row_id'));
    });
  });

  group('大量资产行（100 条）', () {
    test('100 条资产行完整保留且 row_id 连续', () {
      final buffer = StringBuffer('实例名称    实例ID        公网IP        到期时间\n');
      for (var i = 1; i <= 100; i++) {
        buffer.writeln(
          'server-${i.toString().padLeft(3, '0')}  i-bp${i.toString().padLeft(4, '0')}  10.0.0.$i  2027-03-${i.toString().padLeft(2, '0')}',
        );
      }
      final data = optimizer.optimize(
        ocrResult: makeOcr(buffer.toString()),
        rows: const [],
      );

      expect(data.assetRowCount, 100);
      expect(
        data.records.where((r) => !r.isHeader && !r.filtered).last.rowId,
        'R100',
      );
    });
  });
}
