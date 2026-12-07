import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/backup/domain/services/business_backup_service.dart';
import '../../features/tasks/domain/services/task_change_notifier.dart';
import 'core_providers.dart';
import 'database_providers.dart';
import 'task_providers.dart';

/// 备份与恢复装配。
///
/// 普通业务备份**不含** MFA 数据与 API Key；MFA 备份单独在 MFA 模块。
/// 恢复完成后必须重新对齐周期记录与系统通知（幂等）。
final Provider<BusinessBackupService> businessBackupServiceProvider =
    Provider<BusinessBackupService>(
      (ref) => BusinessBackupService(
        database: ref.watch(appDatabaseProvider).db,
        fileStorage: ref.watch(fileStorageServiceProvider),
        encryptionService: ref.watch(encryptionServiceProvider),
        recordDao: ref.watch(backupRecordDaoProvider),
        afterRestore: () async {
          // 恢复后重新补齐周期记录并校准系统通知（幂等）。
          await ref.read(taskServiceProvider).recoverOnStartup();
          ref
              .read(taskChangeNotifierProvider)
              .notify(TaskChangeType.taskUpdated);
        },
      ),
    );
