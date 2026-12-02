import 'dart:ui';

/// OCR 识别出的最小文字单元（一个词或一段连续文字）。
///
/// 保留坐标信息是表格还原的前提：只保存纯文本会导致
/// 「实例名称 / 实例 ID / 到期时间」错位对应。
class OcrToken {
  const OcrToken({required this.text, required this.boundingBox});

  final String text;
  final Rect boundingBox;

  double get centerX => boundingBox.center.dx;
  double get centerY => boundingBox.center.dy;
  double get width => boundingBox.width;
  double get height => boundingBox.height;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'text': text,
      'x': boundingBox.left,
      'y': boundingBox.top,
      'width': width,
      'height': height,
    };
  }
}

/// 一次完整的本地 OCR 结果。
///
/// 该模型与具体 OCR 引擎解耦，后续替换识别引擎不影响布局解析与业务层。
class OcrResult {
  const OcrResult({
    required this.rawText,
    required this.tokens,
    required this.processingTimeMs,
    this.engine = 'unknown',
  });

  /// 引擎输出的完整文本（按视觉顺序拼装）。
  final String rawText;

  /// 全部文字元素及其坐标。
  final List<OcrToken> tokens;

  final int processingTimeMs;

  /// 引擎标识，例如 `mlkit_zh`。
  final String engine;

  bool get isEmpty => tokens.isEmpty && rawText.trim().isEmpty;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'raw_text': rawText,
      'tokens': tokens.map((item) => item.toJson()).toList(growable: false),
      'processing_time_ms': processingTimeMs,
      'engine': engine,
    };
  }
}
