import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/features/assets/domain/services/asset_context_error.dart';

void main() {
  const classifier = AssetAiErrorClassifier();

  group('AssetAiErrorClassifier', () {
    test('context_length_exceeded 从 message 识别', () {
      final error = AppException(
        AppErrorType.server,
        'context_length_exceeded: tokens 50000 > 32000',
        statusCode: 400,
      );
      final classified = classifier.fromAppException(error);
      expect(classified.kind, AssetAiErrorKind.contextLengthExceeded);
      expect(classified.shouldShrinkBatch, isTrue);
    });

    test('上下文长度（中文文案）识别', () {
      final error = AppException(AppErrorType.server, '输入超出上下文长度限制');
      final classified = classifier.fromAppException(error);
      expect(classified.kind, AssetAiErrorKind.contextLengthExceeded);
    });

    test('HTTP 413 识别为 payloadTooLarge', () {
      final error = AppException(AppErrorType.server, '请求体过大', statusCode: 413);
      final classified = classifier.fromAppException(error);
      expect(classified.kind, AssetAiErrorKind.payloadTooLarge);
      expect(classified.shouldShrinkBatch, isTrue);
    });

    test('HTTP 429 识别为 rateLimited', () {
      final error = AppException(
        AppErrorType.rateLimited,
        '请求过于频繁',
        statusCode: 429,
      );
      final classified = classifier.fromAppException(error);
      expect(classified.kind, AssetAiErrorKind.rateLimited);
      expect(classified.shouldBackoffRetry, isTrue);
    });

    test('HTTP 401 识别为 unauthorized', () {
      final error = AppException(
        AppErrorType.unauthorized,
        'API Key 无效',
        statusCode: 401,
      );
      final classified = classifier.fromAppException(error);
      expect(classified.kind, AssetAiErrorKind.unauthorized);
      expect(classified.shouldShrinkBatch, isFalse);
      expect(classified.shouldBackoffRetry, isFalse);
    });

    test('超时识别为 timeout', () {
      final error = AppException(AppErrorType.timeout, '请求超时');
      final classified = classifier.fromAppException(error);
      expect(classified.kind, AssetAiErrorKind.timeout);
      expect(classified.shouldBackoffRetry, isTrue);
    });

    test('5xx 识别为 server', () {
      final error = AppException(
        AppErrorType.server,
        '服务暂时不可用',
        statusCode: 503,
      );
      final classified = classifier.fromAppException(error);
      expect(classified.kind, AssetAiErrorKind.server);
      expect(classified.shouldBackoffRetry, isTrue);
    });

    test('普通网络错误不当作上下文超限', () {
      final error = AppException(AppErrorType.network, '无法连接到 AI 服务');
      final classified = classifier.fromAppException(error);
      expect(classified.kind, AssetAiErrorKind.network);
      expect(classified.shouldShrinkBatch, isFalse);
    });

    test('输出截断错误', () {
      final error = classifier.outputTruncated();
      expect(error.kind, AssetAiErrorKind.outputTruncated);
      expect(error.shouldShrinkBatch, isTrue);
    });

    test('从响应体识别上下文超限', () {
      final error = classifier.maybeContextLengthFromBody(
        statusCode: 400,
        body: '{"error": {"message": "context window exceeded"}}',
      );
      expect(error, isNotNull);
      expect(error!.kind, AssetAiErrorKind.contextLengthExceeded);
    });

    test('非上下文超限的响应体返回 null', () {
      final error = classifier.maybeContextLengthFromBody(
        statusCode: 500,
        body: '{"error": {"message": "internal server error"}}',
      );
      expect(error, isNull);
    });

    test('toAppException 保留类型与状态码', () {
      const error = AssetAiError(
        kind: AssetAiErrorKind.rateLimited,
        message: '限流',
        statusCode: 429,
        retryAfterSeconds: 5,
      );
      final appException = error.toAppException();
      expect(appException.type, AppErrorType.rateLimited);
      expect(appException.statusCode, 429);
    });
  });
}
