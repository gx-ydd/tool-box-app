import 'dart:io';

import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../exceptions/app_exception.dart';
import '../models/ocr_result.dart';
import '../utils/logger_utils.dart';
import 'image_preprocess_service.dart';

/// OCR 引擎抽象。
///
/// 业务层只依赖该接口：未来替换识别引擎（或接入端侧大模型）时，
/// 布局解析、AI 结构化与资产导入逻辑无需改动。
abstract class OcrEngine {
  Future<OcrResult> recognize(String imagePath);

  Future<void> dispose();
}

/// Google ML Kit 本地文字识别。
///
/// 使用中文识别模型（同时支持中英文混排），全程离线，不产生图片上传。
class MlKitOcrEngine implements OcrEngine {
  MlKitOcrEngine();

  static const String engineName = 'mlkit_zh';

  /// 单张图片保留的文字元素上限，防止极端截图产生超大 JSON。
  static const int maxTokens = 4000;

  @override
  Future<OcrResult> recognize(String imagePath) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
    final stopwatch = Stopwatch()..start();
    try {
      final inputImage = InputImage.fromFilePath(imagePath);
      final recognized = await recognizer.processImage(inputImage);
      stopwatch.stop();

      final tokens = <OcrToken>[];
      for (final block in recognized.blocks) {
        for (final line in block.lines) {
          if (line.elements.isEmpty) {
            // 极少数情况下只有行文本，没有元素级坐标，退化为整行。
            if (line.text.trim().isNotEmpty) {
              tokens.add(
                OcrToken(text: line.text.trim(), boundingBox: line.boundingBox),
              );
            }
            continue;
          }
          for (final element in line.elements) {
            final text = element.text.trim();
            if (text.isEmpty) continue;
            tokens.add(OcrToken(text: text, boundingBox: element.boundingBox));
            if (tokens.length >= maxTokens) break;
          }
          if (tokens.length >= maxTokens) break;
        }
        if (tokens.length >= maxTokens) break;
      }

      return OcrResult(
        rawText: recognized.text,
        tokens: tokens,
        processingTimeMs: stopwatch.elapsedMilliseconds,
        engine: engineName,
      );
    } finally {
      await recognizer.close();
    }
  }

  @override
  Future<void> dispose() async {}
}

/// OCR 基础服务：文件校验 → 图片预处理 → 本地识别 → 统一异常。
///
/// 该服务是项目通用的能力，资产管理、任务录入、文档识别均可复用。
class OcrService {
  OcrService({
    OcrEngine? engine,
    ImagePreprocessService preprocess = const ImagePreprocessService(),
  }) : _engine = engine ?? MlKitOcrEngine(),
       _preprocess = preprocess;

  final OcrEngine _engine;
  final ImagePreprocessService _preprocess;

  /// 识别图片中的中英文文字。
  ///
  /// [normalizeImage] 为 `true` 时会先做方向校正与超大图缩放。
  /// 识别不到任何文字时抛出可直接展示的 [AppException]。
  Future<OcrResult> recognize(
    String imagePath, {
    bool normalizeImage = true,
  }) async {
    if (!await File(imagePath).exists()) {
      throw const AppException(AppErrorType.validation, '图片不存在，请重新选择');
    }

    var workingPath = imagePath;
    var preprocessed = false;
    if (normalizeImage) {
      workingPath = await _preprocess.preprocess(imagePath);
      preprocessed = workingPath != imagePath;
    }

    try {
      final result = await _engine.recognize(workingPath);
      if (result.isEmpty) {
        throw const AppException(
          AppErrorType.validation,
          '未识别到文字，请确认图片清晰、文字完整后重试',
        );
      }
      return result;
    } on AppException {
      rethrow;
    } on PlatformException catch (error, stackTrace) {
      LoggerUtils.e('本地 OCR 失败', error: error, stackTrace: stackTrace);
      throw const AppException(
        AppErrorType.unknown,
        '本地文字识别失败，请确认系统支持中文识别模型后重试',
      );
    } on MissingPluginException {
      throw const AppException(AppErrorType.unknown, '当前设备不支持离线文字识别');
    } finally {
      if (preprocessed) {
        await _deleteQuietly(workingPath);
      }
    }
  }

  Future<void> dispose() => _engine.dispose();

  Future<void> _deleteQuietly(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error) {
      LoggerUtils.w('预处理临时文件清理失败：${error.message}');
    }
  }
}
