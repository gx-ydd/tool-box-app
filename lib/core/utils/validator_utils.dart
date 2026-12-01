/// 表单校验工具。
///
/// 所有方法在校验通过时返回 `null`，失败时返回可直接展示的中文错误提示。
class ValidatorUtils {
  ValidatorUtils._();

  static final RegExp _httpUrlPattern = RegExp(
    r'^https?:\/\/[\w\-]+(\.[\w\-]+)+([\w\-.,@?^=%&:/~+#]*)?$',
    caseSensitive: false,
  );

  /// 必填校验。
  static String? required(String? value, {String label = '该项'}) {
    if (value == null || value.trim().isEmpty) {
      return '请输入$label';
    }
    return null;
  }

  /// 最大长度校验。
  static String? maxLength(String? value, int max, {String label = '内容'}) {
    if (value != null && value.trim().length > max) {
      return '$label不能超过 $max 个字符';
    }
    return null;
  }

  /// HTTP(S) 地址校验。
  static String? url(String? value, {String label = '地址'}) {
    final requiredError = required(value, label: label);
    if (requiredError != null) return requiredError;
    if (!_httpUrlPattern.hasMatch(value!.trim())) {
      return '请输入合法的 $label（需以 http:// 或 https:// 开头）';
    }
    return null;
  }

  /// 正整数校验。
  static String? positiveInt(String? value, {String label = '数值'}) {
    final requiredError = required(value, label: label);
    if (requiredError != null) return requiredError;
    final parsed = int.tryParse(value!.trim());
    if (parsed == null || parsed <= 0) {
      return '$label必须为大于 0 的整数';
    }
    return null;
  }

  /// 组合多个校验器，返回第一个错误。
  static String? compose(String? value, List<String? Function(String?)> rules) {
    for (final rule in rules) {
      final error = rule(value);
      if (error != null) return error;
    }
    return null;
  }
}
