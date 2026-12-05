import 'dart:async';

import 'package:flutter/services.dart';

import '../utils/logger_utils.dart';

/// 敏感剪贴板服务。
///
/// 安全约定：
/// - 复制敏感内容后按配置定时清理；
/// - 清理前先读取当前剪贴板，只有内容仍是本应用写入的值时才清除，
///   避免覆盖用户之后主动复制的其他内容；
/// - 不记录剪贴板内容到日志。
class SecureClipboardService {
  SecureClipboardService();

  Timer? _clearTimer;

  /// 本应用最后写入的内容（仅用于比对，不参与持久化与日志）。
  String? _lastWritten;
  DateTime? _writtenAt;

  /// 复制文本；[sensitive] 为 true 时按 [clearAfter] 自动清理。
  Future<void> copy(
    String text, {
    bool sensitive = true,
    Duration clearAfter = const Duration(seconds: 30),
  }) async {
    await Clipboard.setData(ClipboardData(text: text));
    _lastWritten = text;
    _writtenAt = DateTime.now();
    _clearTimer?.cancel();
    if (!sensitive) return;
    _clearTimer = Timer(clearAfter, () {
      unawaited(clearIfUnchanged());
    });
  }

  /// 仅当剪贴板内容仍为本应用写入的内容时清空。
  Future<bool> clearIfUnchanged() async {
    final written = _lastWritten;
    if (written == null) return false;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (data?.text != written) {
        _lastWritten = null;
        _writtenAt = null;
        return false;
      }
      await Clipboard.setData(const ClipboardData(text: ''));
      _lastWritten = null;
      _writtenAt = null;
      return true;
    } on Object catch (error) {
      LoggerUtils.w('清理剪贴板失败：$error');
      return false;
    }
  }

  /// 最近一次写入时间，供「已复制，N 秒后自动清理」提示使用。
  DateTime? get lastWriteAt => _writtenAt;

  void dispose() {
    _clearTimer?.cancel();
    _clearTimer = null;
  }
}
