import 'dart:io';

import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/models/ocr_result.dart';
import '../../../../core/services/ocr_service.dart';
import '../../../../core/utils/ocr_layout_parser.dart';
import 'asset_ai_parser.dart';
import 'asset_field_extractor.dart';

/// 识别流程阶段，用于页面展示明确的进度状态并防止重复提交。
enum RecognitionStage {
  /// 未开始 / 已结束。
  idle,

  /// 本地 OCR 识别中。
  recognizing,

  /// 本地布局解析中。
  parsingLayout,

  /// 等待用户确认发送哪些文字给 AI。
  awaitingApproval,

  /// AI 结构化分析中。
  analyzing,

  /// 分析完成，进入资产预览。
  completed,

  /// 失败。
  failed,
}

/// 本地识别产物：OCR 结果 + 视觉行结构 + 规则线索。
class LocalRecognitionResult {
  const LocalRecognitionResult({
    required this.ocrResult,
    required this.rows,
    required this.structuredText,
    required this.hints,
  });

  final OcrResult ocrResult;
  final List<OcrRow> rows;

  /// 带行号的结构化文本，供页面预览。
  final String structuredText;
  final AssetRuleHints hints;

  int get tokenCount => ocrResult.tokens.length;
  int get rowCount => rows.length;
  int get processingTimeMs => ocrResult.processingTimeMs;
}

/// 资产识别服务：串联「本地 OCR → 布局解析 → 用户确认 → AI 结构化」。
///
/// 刻意把本地识别与 AI 分析拆成两个方法：
/// OCR 完全离线，用户可以先查看、修改、删除敏感内容，
/// 确认后才把必要的文字发送给外部 AI 服务。
class AssetRecognitionService {
  AssetRecognitionService({
    required OcrService ocrService,
    required AssetAiParser aiParser,
    OcrLayoutParser layoutParser = const OcrLayoutParser(),
    AssetFieldExtractor fieldExtractor = const AssetFieldExtractor(),
  }) : _ocrService = ocrService,
       _aiParser = aiParser,
       _layoutParser = layoutParser,
       _fieldExtractor = fieldExtractor;

  final OcrService _ocrService;
  final AssetAiParser _aiParser;
  final OcrLayoutParser _layoutParser;
  final AssetFieldExtractor _fieldExtractor;

  /// 阶段一 + 二：本地识别与布局解析，全程不联网。
  Future<LocalRecognitionResult> recognizeLocal(String imagePath) async {
    if (!await File(imagePath).exists()) {
      throw const AppException(AppErrorType.validation, '图片不存在，请重新选择');
    }
    final ocrResult = await _ocrService.recognize(imagePath);
    final rows = _layoutParser.parseRows(ocrResult.tokens);
    return LocalRecognitionResult(
      ocrResult: ocrResult,
      rows: rows,
      structuredText: _layoutParser.toStructuredText(rows),
      hints: _fieldExtractor.extract(ocrResult, rows: rows),
    );
  }

  /// 阶段三：用户确认后调用 AI。
  ///
  /// [approvedText] 为用户在预览页编辑/脱敏后的文本。一旦文本被修改，
  /// **不再发送原始坐标**，否则被删除的敏感内容仍可能通过文字块坐标还原。
  Future<AssetParseResult> analyze({
    required LocalRecognitionResult local,
    required bool userApproved,
    String? approvedText,
  }) async {
    if (!userApproved) {
      throw const AppException(AppErrorType.validation, '请先确认要发送给 AI 的识别内容');
    }

    final original = local.ocrResult.rawText.trim();
    final effectiveText = (approvedText ?? original).trim();
    if (effectiveText.isEmpty) {
      throw const AppException(AppErrorType.validation, '识别文本为空，无法进行 AI 分析');
    }

    final edited = effectiveText != original;
    final effectiveResult = edited
        ? OcrResult(
            rawText: effectiveText,
            tokens: const <OcrToken>[],
            processingTimeMs: local.ocrResult.processingTimeMs,
            engine: local.ocrResult.engine,
          )
        : local.ocrResult;

    return _aiParser.parse(
      ocrResult: effectiveResult,
      rows: edited ? const <OcrRow>[] : local.rows,
    );
  }
}
