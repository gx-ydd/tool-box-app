import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/models/ocr_result.dart';
import 'package:zodiac/core/utils/ocr_layout_parser.dart';

OcrToken token(String text, double left, double top, {double size = 10}) {
  return OcrToken(
    text: text,
    boundingBox: Rect.fromLTWH(left, top, text.length * 8.0, size),
  );
}

void main() {
  const parser = OcrLayoutParser();

  group('OCR 视觉行聚合', () {
    test('同一水平线的文字块合并为一行并按 X 排序', () {
      final tokens = <OcrToken>[
        token('到期时间', 300, 100),
        token('实例ID', 150, 101),
        token('实例名称', 10, 99),
      ];

      final rows = parser.parseRows(tokens);

      expect(rows, hasLength(1));
      expect(rows.first.text, '实例名称 实例ID 到期时间');
    });

    test('不同水平线的文字块分到不同行，按 Y 升序排列', () {
      final tokens = <OcrToken>[
        token('第二行', 10, 140),
        token('第一行', 10, 100),
        token('第三行', 10, 180),
      ];

      final rows = parser.parseRows(tokens);

      expect(rows.map((row) => row.text).toList(), <String>[
        '第一行',
        '第二行',
        '第三行',
      ]);
    });

    test('中文被切分且间距很小时不插入多余空格', () {
      final tokens = <OcrToken>[
        OcrToken(text: '生产', boundingBox: const Rect.fromLTWH(10, 100, 40, 20)),
        OcrToken(
          text: '服务器',
          boundingBox: const Rect.fromLTWH(50, 100, 60, 20),
        ),
      ];

      final rows = parser.parseRows(tokens);

      expect(rows.single.text, '生产服务器');
    });

    test('拉丁文单词之间保留空格', () {
      final tokens = <OcrToken>[
        OcrToken(
          text: 'prod-web-01',
          boundingBox: const Rect.fromLTWH(10, 100, 100, 14),
        ),
        OcrToken(
          text: 'running',
          boundingBox: const Rect.fromLTWH(130, 100, 60, 14),
        ),
      ];

      final rows = parser.parseRows(tokens);

      expect(rows.single.text, 'prod-web-01 running');
    });

    test('空输入返回空结果', () {
      expect(parser.parseRows(const <OcrToken>[]), isEmpty);
    });
  });

  group('结构化文本输出', () {
    test('按行号输出，便于 AI 引用来源行', () {
      final rows = parser.parseRows(<OcrToken>[
        token('实例名称', 10, 100),
        token('prod-web-01', 10, 130),
      ]);

      final text = parser.toStructuredText(rows);

      expect(text, contains('[ROW_1] 实例名称'));
      expect(text, contains('[ROW_2] prod-web-01'));
    });

    test('AI 行数据包含坐标与文字块，不丢字段关系', () {
      final rows = parser.parseRows(<OcrToken>[
        token('i-bp1abc', 200, 120),
        token('203.0.113.12', 400, 121),
      ]);

      final payload = parser.toAiRows(rows);

      expect(payload, hasLength(1));
      expect(payload.first['row_id'], 'ROW_1');
      expect(payload.first['text'], contains('i-bp1abc'));
      expect(payload.first['tokens'], isA<List<dynamic>>());
      expect((payload.first['tokens'] as List<dynamic>).length, 2);
    });
  });
}
