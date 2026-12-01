import 'dart:math';

import 'package:uuid/uuid.dart';

/// 唯一标识生成工具。
class IdUtils {
  IdUtils._();

  static const Uuid _uuid = Uuid();
  static final Random _random = Random.secure();

  /// 生成业务实体 ID（任务、执行记录、日志、会话、消息等）。
  static String next() => _uuid.v4();

  /// 生成系统通知 ID。
  ///
  /// Android 通知 ID 为 32 位有符号整数，这里限制在 `1 ~ 2^31-2` 区间，
  /// 避免 0 及负数带来的平台差异。
  static int notificationId() => _random.nextInt(0x7FFFFFFE) + 1;
}
