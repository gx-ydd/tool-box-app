import 'dart:convert';
import 'dart:io';

import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart' as crypto;

/// 哈希算法。
///
/// MD5 与 SHA1 仅用于兼容性校验，禁止作为密码存储算法。
enum HashAlgorithm {
  md5('MD5'),
  sha1('SHA1'),
  sha256('SHA256'),
  sha512('SHA512');

  const HashAlgorithm(this.label);

  final String label;

  bool get isLegacy => this == HashAlgorithm.md5 || this == HashAlgorithm.sha1;

  crypto.Digest convert(List<int> bytes) {
    switch (this) {
      case HashAlgorithm.md5:
        return crypto.md5.convert(bytes);
      case HashAlgorithm.sha1:
        return crypto.sha1.convert(bytes);
      case HashAlgorithm.sha256:
        return crypto.sha256.convert(bytes);
      case HashAlgorithm.sha512:
        return crypto.sha512.convert(bytes);
    }
  }
}

/// 哈希工具：文本哈希与文件流式哈希。
class HashUtils {
  HashUtils._();

  static String sha256Hex(List<int> bytes) =>
      crypto.sha256.convert(bytes).toString();

  static String sha256OfText(String text) =>
      crypto.sha256.convert(utf8.encode(text)).toString();

  static String hex(HashAlgorithm algorithm, List<int> bytes) =>
      algorithm.convert(bytes).toString();

  static String hexOfText(HashAlgorithm algorithm, String text) =>
      algorithm.convert(utf8.encode(text)).toString();

  /// 文件流式哈希：按块读取，避免大文件一次性载入内存。
  static Future<String> hashFile(
    String path, {
    HashAlgorithm algorithm = HashAlgorithm.sha256,
    void Function(int readBytes, int totalBytes)? onProgress,
  }) async {
    final file = File(path);
    final total = await file.length();
    final output = AccumulatorSink<crypto.Digest>();
    final input = _startSink(algorithm, output);
    var read = 0;
    await for (final chunk in file.openRead()) {
      input.add(chunk);
      read += chunk.length;
      onProgress?.call(read, total);
    }
    input.close();
    if (output.events.isEmpty) return '';
    return output.events.single.toString();
  }

  static ByteConversionSink _startSink(
    HashAlgorithm algorithm,
    AccumulatorSink<crypto.Digest> output,
  ) {
    switch (algorithm) {
      case HashAlgorithm.md5:
        return crypto.md5.startChunkedConversion(output);
      case HashAlgorithm.sha1:
        return crypto.sha1.startChunkedConversion(output);
      case HashAlgorithm.sha256:
        return crypto.sha256.startChunkedConversion(output);
      case HashAlgorithm.sha512:
        return crypto.sha512.startChunkedConversion(output);
    }
  }
}
