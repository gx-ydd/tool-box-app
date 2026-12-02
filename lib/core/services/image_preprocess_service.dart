import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../exceptions/app_exception.dart';
import '../utils/logger_utils.dart';

/// 图片预处理：方向校正、超大图缩放与格式统一。
///
/// 说明：
/// - 不做二值化/锐化等激进处理，控制台截图本身对比度足够，
///   过度处理反而会破坏小字号文字；
/// - 解码与编码在独立 Isolate 中执行，避免阻塞 UI。
class ImagePreprocessService {
  const ImagePreprocessService();

  /// 长边上限。超过时等比缩放，兼顾识别率与内存占用。
  static const int maxDimension = 3200;

  Future<String> preprocess(String sourcePath, {String? outputPath}) async {
    if (!await File(sourcePath).exists()) {
      throw const AppException(AppErrorType.validation, '图片文件不存在或已被清理');
    }
    final target = outputPath ?? await _tempOutputPath();
    try {
      return await compute(_preprocessImage, <String, String>{
        'source': sourcePath,
        'output': target,
        'maxDimension': '$maxDimension',
      });
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('图片预处理失败', error: error, stackTrace: stackTrace);
      throw const AppException(AppErrorType.unknown, '图片处理失败，请重新拍摄或选择图片');
    }
  }

  Future<String> _tempOutputPath() async {
    final directory = await getTemporaryDirectory();
    return p.join(
      directory.path,
      'asset_ocr_pre_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
  }
}

/// 顶层函数：可被 `compute` 调度到后台 Isolate。
String _preprocessImage(Map<String, String> args) {
  final sourcePath = args['source']!;
  final outputPath = args['output']!;
  final limit = int.tryParse(args['maxDimension'] ?? '') ?? 3200;

  final bytes = File(sourcePath).readAsBytesSync();
  var image = img.decodeImage(bytes);
  if (image == null) {
    throw StateError('无法解析图片');
  }

  // 依据 EXIF 修正拍照方向，否则侧拍的控制台截图会整体倒转。
  image = img.bakeOrientation(image);

  final longSide = image.width > image.height ? image.width : image.height;
  if (longSide > limit) {
    image = image.width >= image.height
        ? img.copyResize(
            image,
            width: limit,
            interpolation: img.Interpolation.average,
          )
        : img.copyResize(
            image,
            height: limit,
            interpolation: img.Interpolation.average,
          );
  }

  File(outputPath).writeAsBytesSync(img.encodeJpg(image, quality: 92));
  return outputPath;
}
