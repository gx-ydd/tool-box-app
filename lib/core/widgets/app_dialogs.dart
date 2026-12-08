import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../localization/l10n_context.dart';

/// 统一的轻量提示，避免直接依赖第三方 Toast 库。
void showAppSnack(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  final scheme = Theme.of(context).colorScheme;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: TextStyle(color: isError ? scheme.onErrorContainer : null),
        ),
        backgroundColor: isError ? scheme.errorContainer : null,
        duration: const Duration(seconds: 3),
      ),
    );
}

/// 弹出确认对话框，返回用户是否确认。
///
/// [confirmText] / [cancelText] 为 null 时使用当前语言的「确定 / 取消」，
/// 调用方只有在需要业务化措辞时才传值。
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmText,
  String? cancelText,
  bool destructive = false,
}) async {
  final scheme = Theme.of(context).colorScheme;
  final l10n = context.l10n;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelText ?? l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                    minimumSize: const Size(88, 40),
                  )
                : FilledButton.styleFrom(minimumSize: const Size(88, 40)),
            child: Text(confirmText ?? l10n.commonOk),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// 表单文本字段配置。
class AppFormField {
  const AppFormField({
    required this.key,
    required this.label,
    this.initialValue = '',
    this.autofocus = false,
  });

  /// 结果 Map 中的键。
  final String key;

  /// 输入框标签。
  final String label;

  /// 初始文本。
  final String initialValue;

  /// 是否自动聚焦（仅建议第一个字段开启）。
  final bool autofocus;
}

/// 弹出带输入框的表单对话框，返回各字段 `trim` 后的文本。
///
/// 取消或点击遮罩返回 `null`。
///
/// `TextEditingController` 由对话框自身的 [State] 创建并在 `dispose()` 中释放，
/// 而不是由调用方在 `await showDialog` 返回后释放：`showDialog` 的 future
/// 在路由开始退出时即完成，但退出动画期间对话框子树（含 `TextField`）仍会
/// rebuild；若此时控制器已被释放，会触发
/// `A TextEditingController was used after being disposed`。把生命周期交给
/// 对话框 State，可保证控制器一直存活到动画结束、子树真正卸载为止。
Future<Map<String, String>?> showTextFormDialog(
  BuildContext context, {
  required String title,
  required List<AppFormField> fields,
  String? confirmText,
  String? cancelText,
}) {
  return showDialog<Map<String, String>>(
    context: context,
    builder: (dialogContext) => _TextFormDialog(
      title: title,
      fields: fields,
      confirmText: confirmText,
      cancelText: cancelText,
    ),
  );
}

class _TextFormDialog extends StatefulWidget {
  const _TextFormDialog({
    required this.title,
    required this.fields,
    this.confirmText,
    this.cancelText,
  });

  final String title;
  final List<AppFormField> fields;
  final String? confirmText;
  final String? cancelText;

  @override
  State<_TextFormDialog> createState() => _TextFormDialogState();
}

class _TextFormDialogState extends State<_TextFormDialog> {
  late final List<TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = <TextEditingController>[
      for (final field in widget.fields)
        TextEditingController(text: field.initialValue),
    ];
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      // 滚动包裹：软键盘弹出或字体放大时内容区可滚动，避免 Column
      // 触发 RenderFlex overflowed。
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < widget.fields.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _controllers[i],
                autofocus: widget.fields[i].autofocus,
                decoration: InputDecoration(labelText: widget.fields[i].label),
              ),
            ],
          ],
        ),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelText ?? l10n.commonCancel),
        ),
        FilledButton(
          // 主题里 FilledButton 的 minimumSize 宽度为 double.infinity，
          // 在 AlertDialog 的 OverflowBar 中必须显式给出有限宽度。
          style: AppTheme.horizontalButtonStyle(),
          onPressed: () => Navigator.of(context).pop(<String, String>{
            for (var i = 0; i < widget.fields.length; i++)
              widget.fields[i].key: _controllers[i].text.trim(),
          }),
          child: Text(widget.confirmText ?? l10n.commonOk),
        ),
      ],
    );
  }
}
