import 'dart:convert';

/// 把任意值格式化为便于阅读的 JSON 文本。
///
/// 仅用于**展示**（工具结果、结构化字段预览），不参与数据持久化或协议传输；
/// 无法序列化的对象退化为 `toString()`，绝不因为格式化失败抛错。
String prettyJson(Object? value) {
  try {
    return const JsonEncoder.withIndent('  ').convert(value);
  } on Object {
    return '$value';
  }
}
