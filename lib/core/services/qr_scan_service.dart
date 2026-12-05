import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';

import '../exceptions/app_exception.dart';
import '../utils/logger_utils.dart';

/// 二维码识别结果。
class QrScanResult {
  const QrScanResult({required this.values, this.errorMessage});

  /// 识别到的二维码文本（按识别顺序）。
  final List<String> values;

  /// 识别失败原因；成功时为 `null`。
  final String? errorMessage;

  bool get isEmpty => values.isEmpty;

  String? get first => values.isEmpty ? null : values.first;

  /// 是否包含验证器链接。
  bool get containsOtpUri => values.any(
    (value) =>
        value.toLowerCase().startsWith('otpauth://') ||
        value.toLowerCase().startsWith('otpauth-migration://'),
  );
}

/// 本机二维码识别（Google ML Kit 条码识别）。
///
/// 约定：
/// - 只在本机解码，不上传图片、不走 OCR、不发送给 AI；
/// - 支持相机拍照与相册图片；
/// - 识别结果由业务层判断是否属于敏感内容。
class QrScanService {
  QrScanService({BarcodeScanner? scanner})
    : _scanner =
          scanner ??
          BarcodeScanner(formats: <BarcodeFormat>[BarcodeFormat.qrCode]);

  final BarcodeScanner _scanner;

  Future<QrScanResult> scanImagePath(String path) async {
    try {
      final inputImage = InputImage.fromFilePath(path);
      final barcodes = await _scanner.processImage(inputImage);
      final values = <String>[];
      for (final barcode in barcodes) {
        final value = barcode.rawValue?.trim() ?? '';
        if (value.isNotEmpty) values.add(value);
      }
      if (values.isEmpty) {
        return const QrScanResult(
          values: <String>[],
          errorMessage: '未识别到二维码，请确认图片清晰、二维码完整',
        );
      }
      return QrScanResult(values: values);
    } on PlatformException catch (error, stackTrace) {
      LoggerUtils.e('二维码识别失败', error: error, stackTrace: stackTrace);
      return const QrScanResult(
        values: <String>[],
        errorMessage: '二维码识别失败，请重试',
      );
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('二维码识别异常', error: error, stackTrace: stackTrace);
      return const QrScanResult(
        values: <String>[],
        errorMessage: '二维码识别失败，请重试',
      );
    }
  }

  /// 识别并返回第一条结果；失败时抛出可读异常。
  Future<String> requireFirst(String path) async {
    final result = await scanImagePath(path);
    final value = result.first;
    if (value == null) {
      throw AppException(
        AppErrorType.validation,
        result.errorMessage ?? '未识别到二维码',
      );
    }
    return value;
  }

  Future<void> dispose() => _scanner.close();
}
