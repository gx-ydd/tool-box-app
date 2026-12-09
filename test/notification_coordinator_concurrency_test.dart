import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/app/presentation/notification_coordinator.dart';
import 'package:zodiac/app/providers/app_providers.dart';
import 'package:zodiac/core/security/encryption_service.dart';
import 'package:zodiac/core/services/file_storage_service.dart';
import 'package:zodiac/features/backup/domain/services/business_backup_service.dart';
import 'package:zodiac/features/tasks/presentation/providers/task_list_providers.dart';

import 'helpers/l10n_test_env.dart';
import 'helpers/test_env.dart';

/// 可在恢复过程中暂停的备份服务，用于构造「恢复进行中再次收到请求」。
class _GatedBackupService extends BusinessBackupService {
  _GatedBackupService({
    required super.database,
    required super.fileStorage,
    required super.encryptionService,
    required super.recordDao,
    required super.afterRestore,
  });

  final Completer<void> gate = Completer<void>();
  int calls = 0;

  void release() {
    if (!gate.isCompleted) gate.complete();
  }

  @override
  Future<BackupAttachmentRecovery> recoverInterruptedAttachments() async {
    calls++;
    await gate.future;
    return const BackupAttachmentRecovery();
  }
}

/// 固定返回空数据的通知器，避免组件测试依赖真实查询。
class _FakePendingNotifier extends PendingTasksNotifier {
  @override
  PendingTasksState build() => const PendingTasksState();

  @override
  Future<void> refresh({
    bool silent = false,
    bool syncReminders = false,
  }) async {}
}

void main() {
  late TestEnv env;
  late Directory workDir;
  late _GatedBackupService backup;

  setUp(() async {
    env = await createTestEnv();
    workDir = await Directory.systemTemp.createTemp('zodiac_coordinator');
    backup = _GatedBackupService(
      database: env.database.db,
      fileStorage: FileStorageService(root: workDir),
      encryptionService: EncryptionService(),
      recordDao: BackupRecordDao(env.database.db),
      afterRestore: () async {},
    );
  });

  tearDown(() async {
    await env.dispose();
    if (await workDir.exists()) {
      await workDir.delete(recursive: true);
    }
  });

  Widget wrap() {
    return ProviderScope(
      overrides: [
        notificationServiceProvider.overrideWithValue(env.notifications),
        taskServiceProvider.overrideWithValue(env.service),
        taskChangeNotifierProvider.overrideWithValue(env.changeNotifier),
        businessBackupServiceProvider.overrideWithValue(backup),
        pendingTasksProvider.overrideWith(_FakePendingNotifier.new),
      ],
      child: MaterialApp(
        locale: chineseTestLocale,
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: testSupportedLocales,
        home: const NotificationCoordinator(child: SizedBox.shrink()),
      ),
    );
  }

  /// 让挂起的异步恢复推进到完成。
  ///
  /// 恢复链里有真实 SQLite I/O，必须用 `runAsync` 让出真实事件循环，
  /// 否则 fake async 下数据库 Future 永远不会完成。
  Future<void> settle(WidgetTester tester) async {
    backup.release();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 3));
  }

  testWidgets('恢复进行中收到新请求：登记待补跑而不是丢弃', (tester) async {
    await tester.pumpWidget(wrap());
    // 首帧后的 postFrameCallback 启动恢复，并停在附件续写处。
    await tester.pump();
    expect(backup.calls, 1);
    final queriesAfterStart = env.notifications.pendingQueries;

    // 恢复仍未结束：此时回到前台，必须被记为待处理。
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(
      env.notifications.pendingQueries,
      queriesAfterStart,
      reason: '当前这轮仍在进行，不应并发启动第二轮',
    );

    await settle(tester);

    expect(
      env.notifications.pendingQueries,
      greaterThan(queriesAfterStart),
      reason: '待处理请求必须在本轮结束后补跑',
    );
    expect(backup.calls, 1, reason: '进程内附件续写只做一次');
    expect(env.notifications.pendingQueries, lessThanOrEqualTo(3));
  });

  testWidgets('连续多次触发不会无限补跑', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pump();
    final before = env.notifications.pendingQueries;

    for (var index = 0; index < 5; index++) {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
    }

    await settle(tester);

    final rounds = env.notifications.pendingQueries - before;
    expect(rounds, greaterThanOrEqualTo(1));
    expect(rounds, lessThanOrEqualTo(3), reason: '补跑必须有上限');
  });
}
