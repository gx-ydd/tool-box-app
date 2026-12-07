/// 备份策略清单。
///
/// 「新增数据库表时必须经过备份策略完整性测试」（见
/// `test/business_backup_restore_test.dart` 中的策略完整性用例）：
/// 任何新建表都必须在此明确归类，否则测试失败。
class BusinessBackupPolicy {
  BusinessBackupPolicy._();

  /// 普通业务备份表（顺序即恢复顺序，满足外键依赖）。
  static const List<String> businessTables = <String>[
    'task_categories',
    'tasks',
    'task_instances',
    'task_action_logs',
    'assets',
    'asset_import_batches',
    'asset_task_links',
    'asset_renewal_records',
    'knowledge_categories',
    'knowledge_category_favorites',
    'knowledge_documents',
    'knowledge_tags',
    'knowledge_document_tags',
    'knowledge_document_versions',
    'knowledge_drafts',
    'knowledge_files',
    'knowledge_document_attachments',
    'knowledge_version_attachments',
    'knowledge_asset_relations',
    'knowledge_task_relations',
    'knowledge_task_instance_relations',
    'knowledge_document_links',
    'chat_sessions',
    'chat_messages',
    'ai_task_operations',
    'tool_favorites',
    'tool_usage_stats',
    'tool_module_preferences',
    'ssl_check_records',
    'network_check_records',
    'backup_records',
  ];

  /// MFA 独立备份，禁止进入普通业务备份。
  static const Set<String> mfaTables = <String>{
    'mfa_accounts',
    'mfa_categories',
    'asset_mfa_relations',
  };

  /// 可重建数据：由业务表派生，恢复后重建，绝不直接导入。
  static const Set<String> rebuildableTables = <String>{'knowledge_search_fts'};

  /// 运行时/临时数据：不备份。
  static const Set<String> transientTables = <String>{
    'sqlite_sequence',
    'android_metadata',
  };

  /// 全部已归类表名（含 MFA 与派生表）。
  static Set<String> get allKnownTables => <String>{
    ...businessTables,
    ...mfaTables,
    ...rebuildableTables,
  };
}
