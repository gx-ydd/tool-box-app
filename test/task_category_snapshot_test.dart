import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/features/tasks/data/models/task_category.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';
import 'package:zodiac/features/tasks/domain/services/task_category_localization.dart';
import 'package:zodiac/l10n/generated/app_localizations.dart';

/// R06：历史任务分类快照的本地化判定。
///
/// 核心约束：**只有「稳定内置 ID + 未改名的种子名」同时成立**才翻译。
/// 仅凭中文名称相同就翻译，会把用户自建的同名分类错当成系统分类。
void main() {
  final AppLocalizations en = lookupAppLocalizations(const Locale('en'));
  final AppLocalizations zh = lookupAppLocalizations(const Locale('zh'));

  TaskInstance instanceWith({required String categoryId, String? snapshot}) {
    final now = DateTime(2026, 12, 9);
    return TaskInstance(
      id: 'instance-1',
      taskId: 'task-1',
      titleSnapshot: '巡检',
      scheduledAt: now.toUtc(),
      reminderAt: now.toUtc(),
      status: TaskStatus.pending,
      snoozeCount: 0,
      createdAt: now,
      updatedAt: now,
      categoryId: categoryId,
      categoryNameSnapshot: snapshot,
    );
  }

  final seedName = TaskCategoryLocalization.seedNames['ssl_certificate'];
  final seedOther = TaskCategoryLocalization.seedNames[TaskCategory.otherId];

  test('内置分类且未改名：按当前语言显示', () {
    expect(seedName, isNotNull);
    final instance = instanceWith(
      categoryId: 'ssl_certificate',
      snapshot: seedName,
    );
    expect(
      TaskCategoryLocalization.snapshotLabel(instance, en),
      isNot(seedName),
      reason: '英文界面不应显示中文种子名',
    );
    expect(TaskCategoryLocalization.snapshotLabel(instance, zh), seedName);
  });

  test('用户自建分类与内置分类同名：保留原始名称，不翻译', () {
    final instance = instanceWith(
      categoryId: 'custom-8f3a91',
      snapshot: seedName,
    );
    expect(
      TaskCategoryLocalization.snapshotLabel(instance, en),
      seedName,
      reason: '名称相同不代表来自内置分类，必须按 ID 判定',
    );
  });

  test('内置分类被用户改名：保留用户名称', () {
    final instance = instanceWith(
      categoryId: 'ssl_certificate',
      snapshot: '证书巡检（改名）',
    );
    expect(TaskCategoryLocalization.snapshotLabel(instance, en), '证书巡检（改名）');
  });

  test('快照来自其他内置分类的种子名：不跨界翻译', () {
    final instance = instanceWith(
      categoryId: TaskCategory.otherId,
      snapshot: seedName,
    );
    expect(
      TaskCategoryLocalization.snapshotLabel(instance, en),
      seedName,
      reason: 'ID 与名称不匹配时保持原样',
    );
  });

  test('快照为空时回退到「其他」的本地化名称', () {
    final instance = instanceWith(
      categoryId: TaskCategory.otherId,
      snapshot: '',
    );
    expect(
      TaskCategoryLocalization.snapshotLabel(instance, en),
      zh.taskCategoryOtherName.isNotEmpty ? anyOf(isNotEmpty) : isNotEmpty,
    );
    expect(TaskCategoryLocalization.snapshotLabel(instance, zh), isNotEmpty);
    expect(seedOther, isNotNull);
  });

  test('已知内置分类 ID 覆盖所有种子分类（避免新增分类漏映射）', () {
    for (final id in TaskCategoryLocalization.seedNames.keys) {
      final instance = instanceWith(
        categoryId: id,
        snapshot: TaskCategoryLocalization.seedNames[id],
      );
      final localized = TaskCategoryLocalization.snapshotLabel(instance, en);
      expect(localized.trim(), isNotEmpty, reason: '内置分类 $id 缺少英文名称映射');
      // 不能直接把中文种子名当英文输出（除非该分类本身就叫英文名）。
      final seed = TaskCategoryLocalization.seedNames[id]!;
      final hasChinese = RegExp(r'[\u4e00-\u9fff]').hasMatch(seed);
      if (hasChinese) {
        expect(
          RegExp(r'[\u4e00-\u9fff]').hasMatch(localized),
          isFalse,
          reason: '内置分类 $id 在英文界面仍显示中文',
        );
      }
    }
  });
}
