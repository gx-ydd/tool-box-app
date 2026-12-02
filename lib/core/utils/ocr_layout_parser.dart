import '../models/ocr_result.dart';

/// 由坐标聚合得到的一行文字。
class OcrRow {
  OcrRow(this.tokens);

  final List<OcrToken> tokens;

  static final RegExp _cjk = RegExp(r'[\u4e00-\u9fff]');

  double get centerY {
    if (tokens.isEmpty) return 0;
    return tokens.map((item) => item.centerY).reduce((a, b) => a + b) /
        tokens.length;
  }

  double get left => tokens
      .map((item) => item.boundingBox.left)
      .reduce((a, b) => a < b ? a : b);

  double get right => tokens
      .map((item) => item.boundingBox.right)
      .reduce((a, b) => a > b ? a : b);

  /// 按横坐标拼接本行文字。
  ///
  /// 相邻文字块间距很小时（多为中文被切分）不插入空格，
  /// 避免把「生产服务器」拼成「生产 服务器」。
  String get text {
    final sorted = [...tokens]..sort((a, b) => a.centerX.compareTo(b.centerX));
    final buffer = StringBuffer();
    OcrToken? previous;
    for (final token in sorted) {
      if (previous != null) {
        final gap = token.boundingBox.left - previous.boundingBox.right;
        final hasCjk =
            _cjk.hasMatch(previous.text) || _cjk.hasMatch(token.text);
        // 中文按「明显间隙」才补空格；拉丁文按词间距判断。
        final needSpace = gap >= previous.height * (hasCjk ? 0.9 : 0.35);
        if (needSpace) buffer.write(' ');
      }
      buffer.write(token.text);
      previous = token;
    }
    return buffer.toString().trim();
  }

  Map<String, dynamic> toJson() {
    final sorted = [...tokens]..sort((a, b) => a.centerX.compareTo(b.centerX));
    return <String, dynamic>{
      'y': centerY,
      'left': left,
      'right': right,
      'text': text,
      'tokens': sorted.map((item) => item.toJson()).toList(growable: false),
    };
  }
}

/// 把 OCR 文字元素还原为视觉文本行。
///
/// 这是「表格不错位」的关键一步：同一行的字段按 X 排序，
/// 不同行按 Y 排序，再交给 AI 判断字段对应关系。
/// 算法只依赖坐标与文字高度，不绑定任何具体云厂商。
class OcrLayoutParser {
  const OcrLayoutParser();

  /// 行内 Y 轴容差系数：相对文字高度，兼顾倾斜与基线抖动。
  static const double _toleranceRatio = 0.6;

  List<OcrRow> parseRows(List<OcrToken> tokens) {
    if (tokens.isEmpty) return const <OcrRow>[];

    final sorted = [...tokens]..sort((a, b) => a.centerY.compareTo(b.centerY));

    final heights =
        sorted.map((item) => item.height).where((height) => height > 0).toList()
          ..sort();
    final medianHeight = heights.isEmpty ? 10.0 : heights[heights.length ~/ 2];
    final threshold = (medianHeight * _toleranceRatio).clamp(3.0, 40.0);

    final rows = <OcrRow>[];
    for (final token in sorted) {
      OcrRow? matched;
      var bestDistance = double.infinity;
      for (final row in rows) {
        final distance = (row.centerY - token.centerY).abs();
        if (distance <= threshold && distance < bestDistance) {
          matched = row;
          bestDistance = distance;
        }
      }
      if (matched == null) {
        rows.add(OcrRow(<OcrToken>[token]));
      } else {
        matched.tokens.add(token);
      }
    }

    rows.sort((a, b) => a.centerY.compareTo(b.centerY));
    return rows;
  }

  /// 生成带行号的文本，便于 AI 引用来源行（不暴露坐标噪声）。
  String toStructuredText(List<OcrRow> rows) {
    final buffer = StringBuffer();
    for (var i = 0; i < rows.length; i++) {
      final text = rows[i].text;
      if (text.isEmpty) continue;
      buffer.writeln('[ROW_${i + 1}] $text');
    }
    return buffer.toString();
  }

  /// 供 AI 使用的结构化行数据（含行号、文本与文字块坐标）。
  List<Map<String, dynamic>> toAiRows(List<OcrRow> rows) {
    final result = <Map<String, dynamic>>[];
    for (var i = 0; i < rows.length; i++) {
      final text = rows[i].text;
      if (text.isEmpty) continue;
      result.add(<String, dynamic>{
        'row_id': 'ROW_${i + 1}',
        ...rows[i].toJson(),
      });
    }
    return result;
  }
}
