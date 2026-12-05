/// 把字节数格式化为便于阅读的容量文本。
///
/// 使用 1024 进制；小于 1 KB 显示字节，保留一位小数并去掉多余的 `.0`。
String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  if (unit == 0) return '$bytes B';
  final text = value >= 100
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return text.endsWith('.0')
      ? '${text.substring(0, text.length - 2)} ${units[unit]}'
      : '$text ${units[unit]}';
}
