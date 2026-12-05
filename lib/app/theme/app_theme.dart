import 'package:flutter/material.dart';

import '../../features/tasks/data/models/task_instance.dart';

/// 任务状态对应的语义色。
///
/// 通过 [ThemeExtension] 注入，确保浅色/深色模式下都有足够对比度。
@immutable
class TaskStatusColors extends ThemeExtension<TaskStatusColors> {
  const TaskStatusColors({
    required this.pending,
    required this.overdue,
    required this.snoozed,
    required this.completed,
    required this.cancelled,
  });

  final Color pending;
  final Color overdue;
  final Color snoozed;
  final Color completed;
  final Color cancelled;

  static const TaskStatusColors light = TaskStatusColors(
    pending: Color(0xFF2F5FE0),
    overdue: Color(0xFFC5221F),
    snoozed: Color(0xFFB45309),
    completed: Color(0xFF1E7B4D),
    cancelled: Color(0xFF5F6368),
  );

  static const TaskStatusColors dark = TaskStatusColors(
    pending: Color(0xFF9DB8FF),
    overdue: Color(0xFFFF9A94),
    snoozed: Color(0xFFF5B860),
    completed: Color(0xFF7FD1A4),
    cancelled: Color(0xFFA6ACB4),
  );

  /// 根据状态与是否逾期返回展示颜色。
  Color resolve(TaskStatus status, {bool isOverdue = false}) {
    if (status.isOpen && isOverdue) return overdue;
    switch (status) {
      case TaskStatus.pending:
        return pending;
      case TaskStatus.snoozed:
        return snoozed;
      case TaskStatus.completed:
        return completed;
      case TaskStatus.cancelled:
        return cancelled;
    }
  }

  static TaskStatusColors of(BuildContext context) {
    return Theme.of(context).extension<TaskStatusColors>() ??
        (Theme.of(context).brightness == Brightness.dark ? dark : light);
  }

  @override
  TaskStatusColors copyWith({
    Color? pending,
    Color? overdue,
    Color? snoozed,
    Color? completed,
    Color? cancelled,
  }) {
    return TaskStatusColors(
      pending: pending ?? this.pending,
      overdue: overdue ?? this.overdue,
      snoozed: snoozed ?? this.snoozed,
      completed: completed ?? this.completed,
      cancelled: cancelled ?? this.cancelled,
    );
  }

  @override
  TaskStatusColors lerp(ThemeExtension<TaskStatusColors>? other, double t) {
    if (other is! TaskStatusColors) return this;
    return TaskStatusColors(
      pending: Color.lerp(pending, other.pending, t)!,
      overdue: Color.lerp(overdue, other.overdue, t)!,
      snoozed: Color.lerp(snoozed, other.snoozed, t)!,
      completed: Color.lerp(completed, other.completed, t)!,
      cancelled: Color.lerp(cancelled, other.cancelled, t)!,
    );
  }
}

/// 全局间距与圆角，避免页面中散落魔法数字。
class AppSpacing {
  AppSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 24;
}

/// 应用主题。
class AppTheme {
  AppTheme._();

  static const Color _seed = Color(0xFF2F5FE0);

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  /// 横向无界容器（`Row` 的非 flex 子项、`OverflowBar` 等）里的按钮样式。
  ///
  /// 主题中 `FilledButton` / `OutlinedButton` 的 `minimumSize` 使用
  /// `Size.fromHeight(...)`，其宽度是 `double.infinity`——这是为了让按钮在
  /// `Column` 里占满整行。但 `Row` 会给非 flex 子项**无界**的横向约束，
  /// 此时无限最小宽度会触发
  /// `BoxConstraints forces an infinite width` 断言并让整页渲染失败。
  ///
  /// 因此横向排列的按钮必须显式给出有限宽度：`Expanded` 包裹，
  /// 或使用本方法。
  static ButtonStyle horizontalButtonStyle({
    Size minimumSize = const Size(88, 48),
  }) => ButtonStyle(minimumSize: WidgetStatePropertyAll<Size>(minimumSize));

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: brightness,
    );
    final isDark = brightness == Brightness.dark;
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
    );

    final textTheme = base.textTheme.copyWith(
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      labelLarge: base.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    );

    return base.copyWith(
      textTheme: textTheme,
      scaffoldBackgroundColor: isDark
          ? const Color(0xFF101215)
          : const Color(0xFFF6F7F9),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        backgroundColor: isDark
            ? const Color(0xFF101215)
            : const Color(0xFFF6F7F9),
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: 20,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: isDark ? const Color(0xFF1A1D21) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          side: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: isDark ? 0.35 : 0.6),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF1A1D21) : Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(color: scheme.primary, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(color: scheme.error),
        ),
        hintStyle: TextStyle(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        elevation: 0,
        backgroundColor: isDark ? const Color(0xFF16191D) : Colors.white,
        indicatorColor: scheme.primary.withValues(alpha: isDark ? 0.24 : 0.12),
        labelTextStyle: WidgetStatePropertyAll(
          textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w500),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(textStyle: textTheme.labelLarge),
      ),
      chipTheme: base.chipTheme.copyWith(
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: textTheme.labelMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.6),
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? const Color(0xFF1A1D21) : Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
        ),
        showDragHandle: true,
      ),
      extensions: <ThemeExtension<dynamic>>[
        isDark ? TaskStatusColors.dark : TaskStatusColors.light,
      ],
    );
  }
}
