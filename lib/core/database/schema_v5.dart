import 'package:sqflite/sqflite.dart';

import '../utils/date_time_utils.dart';
import '../utils/logger_utils.dart';

/// V3.2.0（schema v5）的表结构、字段扩展与内置数据。
///
/// 设计约定：
/// - 全新安装与版本升级共用同一份 DDL，避免两处结构漂移；
/// - 表与索引全部使用 `IF NOT EXISTS`，迁移脚本可重复执行；
/// - 已有表仅通过 `ADD COLUMN` 扩展，不重建、不改历史数据语义；
/// - 新增列全部可空或带默认值，保证旧数据升级后仍然可读。
class SchemaV5 {
  SchemaV5._();

  static const int version = 5;

  /// 全部新增表、字段扩展与索引。
  ///
  /// 顺序要求：先扩展既有表字段，再建索引，否则引用新列的索引会失败。
  static Future<void> apply(DatabaseExecutor db) async {
    for (final statement in _tables) {
      await db.execute(statement);
    }
    await extendExistingTables(db);
    for (final statement in _indexes) {
      await db.execute(statement);
    }
  }

  /// 扩展既有表字段（幂等：不存在的表或列会跳过）。
  static Future<void> extendExistingTables(DatabaseExecutor db) async {
    for (final entry in _columnExtensions.entries) {
      if (!await tableExists(db, entry.key)) continue;
      final existing = await _columnsOf(db, entry.key);
      for (final column in entry.value) {
        if (existing.contains(column.$1)) continue;
        await db.execute(
          'ALTER TABLE ${entry.key} ADD COLUMN ${column.$1} ${column.$2}',
        );
      }
    }
  }

  /// 判断表是否存在（迁移中用于兼容历史结构差异）。
  static Future<bool> tableExists(DatabaseExecutor db, String table) async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
      <Object?>[table],
    );
    return rows.isNotEmpty;
  }

  static Future<Set<String>> _columnsOf(
    DatabaseExecutor db,
    String table,
  ) async {
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return <String>{for (final row in rows) (row['name'] as String?) ?? ''};
  }

  /// 写入内置知识分类、MFA 分类。幂等：已存在的 ID 不覆盖用户修改。
  static Future<void> seed(DatabaseExecutor db) async {
    final now = DateTimeUtils.toUtcMs(DateTime.now());
    for (final category in builtinKnowledgeCategories(now)) {
      await db.insert(
        'knowledge_categories',
        category,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    for (final category in builtinMfaCategories(now)) {
      await db.insert(
        'mfa_categories',
        category,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  // ------------------------------------------------------------ 内置数据

  /// 内置知识分类：一级分类 + 建议二级分类。
  ///
  /// `id` 使用稳定的英文业务标识，禁止依赖中文名称做关联。
  static List<Map<String, Object?>> builtinKnowledgeCategories(int now) {
    final result = <Map<String, Object?>>[];
    for (var i = 0; i < _knowledgeSeed.length; i++) {
      final root = _knowledgeSeed[i];
      result.add(<String, Object?>{
        'id': root.id,
        'parent_id': null,
        'name': root.name,
        'normalized_name': root.name.toLowerCase(),
        'description': null,
        'icon_key': root.icon,
        'color': null,
        'sort_order': i,
        'is_system': 1,
        'is_enabled': 1,
        'created_at': now,
        'updated_at': now,
      });
      for (var j = 0; j < root.children.length; j++) {
        final child = root.children[j];
        result.add(<String, Object?>{
          'id': '${root.id}.${child.id}',
          'parent_id': root.id,
          'name': child.name,
          'normalized_name': child.name.toLowerCase(),
          'description': null,
          'icon_key': null,
          'color': null,
          'sort_order': j,
          'is_system': 1,
          'is_enabled': 1,
          'created_at': now,
          'updated_at': now,
        });
      }
    }
    return result;
  }

  /// MFA 内置分类，“其他”为兜底分类，不允许停用。
  static List<Map<String, Object?>> builtinMfaCategories(int now) {
    const seeds = <({String id, String name, String icon})>[
      (id: 'mfa_cloud', name: '云平台', icon: 'cloud'),
      (id: 'mfa_code_hosting', name: '代码托管', icon: 'code'),
      (id: 'mfa_production', name: '生产环境', icon: 'dns'),
      (id: 'mfa_test', name: '测试环境', icon: 'science'),
      (id: 'mfa_enterprise', name: '企业系统', icon: 'business'),
      (id: 'mfa_personal', name: '个人账号', icon: 'person'),
      (id: 'mfa_other', name: '其他', icon: 'more'),
    ];
    return <Map<String, Object?>>[
      for (var i = 0; i < seeds.length; i++)
        <String, Object?>{
          'id': seeds[i].id,
          'name': seeds[i].name,
          'normalized_name': seeds[i].name.toLowerCase(),
          'description': null,
          'icon_key': seeds[i].icon,
          'color': null,
          'sort_order': i,
          'is_system': 1,
          'is_enabled': 1,
          'created_at': now,
          'updated_at': now,
        },
    ];
  }

  static const List<_KnowledgeSeed> _knowledgeSeed = <_KnowledgeSeed>[
    _KnowledgeSeed('linux', 'Linux 运维', 'terminal', <_SeedChild>[
      _SeedChild('system', '系统管理'),
      _SeedChild('permission', '文件权限'),
      _SeedChild('disk', '磁盘管理'),
      _SeedChild('process', '进程管理'),
      _SeedChild('shell', 'Shell 脚本'),
    ]),
    _KnowledgeSeed('docker', 'Docker', 'deployed_code', <_SeedChild>[
      _SeedChild('image', '镜像管理'),
      _SeedChild('container', '容器管理'),
      _SeedChild('compose', 'Docker Compose'),
      _SeedChild('troubleshoot', '故障排查'),
    ]),
    _KnowledgeSeed('kubernetes', 'Kubernetes', 'grid_view', <_SeedChild>[
      _SeedChild('pod', 'Pod'),
      _SeedChild('deployment', 'Deployment'),
      _SeedChild('service', 'Service'),
      _SeedChild('ingress', 'Ingress'),
      _SeedChild('cluster', '集群维护'),
    ]),
    _KnowledgeSeed('database', '数据库', 'storage', <_SeedChild>[
      _SeedChild('mysql', 'MySQL'),
      _SeedChild('postgresql', 'PostgreSQL'),
      _SeedChild('redis', 'Redis'),
      _SeedChild('mongodb', 'MongoDB'),
      _SeedChild('sqlite', 'SQLite'),
    ]),
    _KnowledgeSeed('web', 'Web 服务', 'language', <_SeedChild>[
      _SeedChild('nginx', 'Nginx'),
      _SeedChild('apache', 'Apache'),
      _SeedChild('https', 'HTTPS'),
      _SeedChild('proxy', '反向代理'),
    ]),
    _KnowledgeSeed('cloud', '云计算', 'cloud', <_SeedChild>[
      _SeedChild('aliyun', '阿里云'),
      _SeedChild('tencent', '腾讯云'),
      _SeedChild('huawei', '华为云'),
      _SeedChild('aws', 'AWS'),
      _SeedChild('azure', 'Azure'),
    ]),
    _KnowledgeSeed('network', '网络技术', 'lan', <_SeedChild>[
      _SeedChild('dns', 'DNS'),
      _SeedChild('tcpip', 'TCP/IP'),
      _SeedChild('firewall', '防火墙'),
      _SeedChild('route', '路由'),
      _SeedChild('lb', '负载均衡'),
    ]),
    _KnowledgeSeed('security', '安全运维', 'shield', <_SeedChild>[
      _SeedChild('ssl_certificate', 'SSL 证书'),
      _SeedChild('mfa', 'MFA'),
      _SeedChild('permission', '权限管理'),
      _SeedChild('vulnerability', '漏洞修复'),
      _SeedChild('hardening', '安全加固'),
    ]),
    _KnowledgeSeed('cicd', 'CI/CD', 'account_tree', <_SeedChild>[
      _SeedChild('git', 'Git'),
      _SeedChild('github_actions', 'GitHub Actions'),
      _SeedChild('jenkins', 'Jenkins'),
      _SeedChild('gitlab_ci', 'GitLab CI'),
    ]),
    _KnowledgeSeed('monitor', '监控告警', 'monitoring', <_SeedChild>[
      _SeedChild('prometheus', 'Prometheus'),
      _SeedChild('grafana', 'Grafana'),
      _SeedChild('zabbix', 'Zabbix'),
      _SeedChild('log', '日志分析'),
    ]),
    _KnowledgeSeed('backup', '备份与灾备', 'backup', <_SeedChild>[
      _SeedChild('data', '数据备份'),
      _SeedChild('restore', '数据恢复'),
      _SeedChild('drill', '容灾演练'),
    ]),
    _KnowledgeSeed('development', '开发技术', 'code', <_SeedChild>[
      _SeedChild('java', 'Java'),
      _SeedChild('python', 'Python'),
      _SeedChild('go', 'Go'),
      _SeedChild('dart', 'Dart'),
      _SeedChild('flutter', 'Flutter'),
    ]),
    _KnowledgeSeed('incident', '故障案例', 'report', <_SeedChild>[
      _SeedChild('production', '生产故障'),
      _SeedChild('database', '数据库故障'),
      _SeedChild('network', '网络故障'),
      _SeedChild('service', '服务异常'),
    ]),
    _KnowledgeSeed('standard', '运维规范', 'rule', <_SeedChild>[
      _SeedChild('inspection', '巡检规范'),
      _SeedChild('deployment', '部署规范'),
      _SeedChild('emergency', '应急流程'),
      _SeedChild('manual', '操作手册'),
    ]),
    _KnowledgeSeed('other', '其他', 'folder', <_SeedChild>[]),
  ];

  // ------------------------------------------------------------ 字段扩展

  static const Map<String, List<(String, String)>> _columnExtensions =
      <String, List<(String, String)>>{
        'assets': <(String, String)>[
          ('purchase_price_minor', 'INTEGER'),
          ('renewal_price_minor', 'INTEGER'),
          ('currency_code', 'TEXT'),
          ('billing_cycle_unit', 'TEXT'),
          ('billing_cycle_value', 'INTEGER'),
          ('auto_renew_enabled', 'INTEGER'),
          ('last_renewed_at', 'INTEGER'),
          ('last_checked_at', 'INTEGER'),
          ('health_status', "TEXT NOT NULL DEFAULT 'unknown'"),
          ('expiry_source', 'TEXT'),
          ('expiry_verified_at', 'INTEGER'),
        ],
        'tasks': <(String, String)>[
          ('source_type', "TEXT NOT NULL DEFAULT 'manual'"),
          ('priority', "TEXT NOT NULL DEFAULT 'normal'"),
          ('asset_id', 'TEXT'),
        ],
        'chat_sessions': <(String, String)>[
          ('session_type', "TEXT NOT NULL DEFAULT 'general'"),
          ('context_type', 'TEXT'),
          ('context_id', 'TEXT'),
          ('is_pinned', 'INTEGER NOT NULL DEFAULT 0'),
          ('is_archived', 'INTEGER NOT NULL DEFAULT 0'),
          ('last_message_at', 'INTEGER'),
        ],
        'chat_messages': <(String, String)>[
          ('message_type', "TEXT NOT NULL DEFAULT 'text'"),
          ('metadata_json', 'TEXT'),
          ('input_tokens', 'INTEGER'),
          ('output_tokens', 'INTEGER'),
          ('finish_reason', 'TEXT'),
          ('error_code', 'TEXT'),
        ],
        'ai_task_operations': <(String, String)>[
          ('target_type', "TEXT NOT NULL DEFAULT 'task'"),
          ('target_id', 'TEXT'),
          ('base_revision', 'INTEGER'),
          ('context_json', 'TEXT'),
        ],
      };

  // ------------------------------------------------------------ 建表语句

  static const List<String> _tables = <String>[
    // ---- MFA 分类
    '''
    CREATE TABLE IF NOT EXISTS mfa_categories (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      normalized_name TEXT NOT NULL UNIQUE,
      description TEXT,
      icon_key TEXT,
      color TEXT,
      sort_order INTEGER NOT NULL DEFAULT 0,
      is_system INTEGER NOT NULL DEFAULT 0 CHECK (is_system IN (0, 1)),
      is_enabled INTEGER NOT NULL DEFAULT 1 CHECK (is_enabled IN (0, 1)),
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
    ''',
    // ---- MFA 账号（仅元数据，密钥保存在平台安全存储）
    '''
    CREATE TABLE IF NOT EXISTS mfa_accounts (
      id TEXT PRIMARY KEY,
      category_id TEXT NOT NULL,
      issuer TEXT NOT NULL DEFAULT '',
      account_name TEXT NOT NULL CHECK (length(account_name) > 0),
      display_name TEXT NOT NULL,
      secret_ref TEXT NOT NULL UNIQUE,
      otp_type TEXT NOT NULL DEFAULT 'totp' CHECK (otp_type IN ('totp')),
      algorithm TEXT NOT NULL DEFAULT 'SHA1'
        CHECK (algorithm IN ('SHA1', 'SHA256', 'SHA512')),
      digits INTEGER NOT NULL DEFAULT 6 CHECK (digits IN (6, 8)),
      period_seconds INTEGER NOT NULL DEFAULT 30
        CHECK (period_seconds BETWEEN 10 AND 600),
      icon_key TEXT,
      color TEXT,
      notes TEXT,
      is_favorite INTEGER NOT NULL DEFAULT 0 CHECK (is_favorite IN (0, 1)),
      sort_order INTEGER NOT NULL DEFAULT 0,
      source_type TEXT NOT NULL DEFAULT 'manual'
        CHECK (source_type IN ('manual', 'camera_qr', 'gallery_qr',
          'uri_import', 'encrypted_backup')),
      storage_status TEXT NOT NULL DEFAULT 'pending'
        CHECK (storage_status IN ('pending', 'active', 'missing',
          'deleting', 'error')),
      last_used_at INTEGER,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      FOREIGN KEY (category_id) REFERENCES mfa_categories(id)
        ON DELETE RESTRICT
    )
    ''',
    // ---- 资产与 MFA 关联
    '''
    CREATE TABLE IF NOT EXISTS asset_mfa_relations (
      id TEXT PRIMARY KEY,
      asset_id TEXT NOT NULL,
      mfa_account_id TEXT NOT NULL,
      relation_type TEXT NOT NULL DEFAULT 'login'
        CHECK (relation_type IN ('login', 'administrator', 'cloud_account',
          'maintenance', 'other')),
      description TEXT,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      UNIQUE (asset_id, mfa_account_id),
      FOREIGN KEY (asset_id) REFERENCES assets(id) ON DELETE CASCADE,
      FOREIGN KEY (mfa_account_id) REFERENCES mfa_accounts(id)
        ON DELETE CASCADE
    )
    ''',
    // ---- 知识分类（邻接表）
    '''
    CREATE TABLE IF NOT EXISTS knowledge_categories (
      id TEXT PRIMARY KEY,
      parent_id TEXT,
      name TEXT NOT NULL,
      normalized_name TEXT NOT NULL,
      description TEXT,
      icon_key TEXT,
      color TEXT,
      sort_order INTEGER NOT NULL DEFAULT 0,
      is_system INTEGER NOT NULL DEFAULT 0 CHECK (is_system IN (0, 1)),
      is_enabled INTEGER NOT NULL DEFAULT 1 CHECK (is_enabled IN (0, 1)),
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      CHECK (parent_id IS NULL OR parent_id <> id),
      FOREIGN KEY (parent_id) REFERENCES knowledge_categories(id)
        ON DELETE RESTRICT
    )
    ''',
    // ---- 知识文档
    '''
    CREATE TABLE IF NOT EXISTS knowledge_documents (
      id TEXT PRIMARY KEY,
      category_id TEXT NOT NULL,
      title TEXT NOT NULL CHECK (length(title) > 0),
      summary TEXT,
      content TEXT NOT NULL DEFAULT '',
      document_type TEXT NOT NULL DEFAULT 'note'
        CHECK (document_type IN ('note', 'command', 'script', 'runbook',
          'incident', 'tutorial', 'reference', 'checklist')),
      content_format TEXT NOT NULL DEFAULT 'markdown',
      code_language TEXT,
      metadata_json TEXT NOT NULL DEFAULT '{}',
      source_type TEXT NOT NULL DEFAULT 'manual'
        CHECK (source_type IN ('manual', 'ai_generated', 'ai_message',
          'markdown_import', 'text_import', 'restored_backup')),
      source_session_id TEXT,
      source_message_id TEXT,
      source_url TEXT,
      revision INTEGER NOT NULL DEFAULT 1 CHECK (revision > 0),
      content_hash TEXT,
      is_favorite INTEGER NOT NULL DEFAULT 0 CHECK (is_favorite IN (0, 1)),
      is_pinned INTEGER NOT NULL DEFAULT 0 CHECK (is_pinned IN (0, 1)),
      ai_access_enabled INTEGER NOT NULL DEFAULT 0
        CHECK (ai_access_enabled IN (0, 1)),
      is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
      sort_order INTEGER NOT NULL DEFAULT 0,
      view_count INTEGER NOT NULL DEFAULT 0 CHECK (view_count >= 0),
      last_viewed_at INTEGER,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      deleted_at INTEGER,
      FOREIGN KEY (category_id) REFERENCES knowledge_categories(id)
        ON DELETE RESTRICT
    )
    ''',
    // ---- 知识标签
    '''
    CREATE TABLE IF NOT EXISTS knowledge_tags (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      normalized_name TEXT NOT NULL UNIQUE,
      color TEXT,
      description TEXT,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
    ''',
    // ---- 文档标签关联
    '''
    CREATE TABLE IF NOT EXISTS knowledge_document_tags (
      document_id TEXT NOT NULL,
      tag_id TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      PRIMARY KEY (document_id, tag_id),
      FOREIGN KEY (document_id) REFERENCES knowledge_documents(id)
        ON DELETE CASCADE,
      FOREIGN KEY (tag_id) REFERENCES knowledge_tags(id) ON DELETE CASCADE
    )
    ''',
    // ---- 历史版本
    '''
    CREATE TABLE IF NOT EXISTS knowledge_document_versions (
      id TEXT PRIMARY KEY,
      document_id TEXT NOT NULL,
      version_number INTEGER NOT NULL,
      title_snapshot TEXT NOT NULL,
      summary_snapshot TEXT,
      content_snapshot TEXT NOT NULL,
      document_type_snapshot TEXT NOT NULL,
      content_format_snapshot TEXT NOT NULL,
      code_language_snapshot TEXT,
      category_id_snapshot TEXT,
      category_name_snapshot TEXT,
      tags_snapshot_json TEXT NOT NULL DEFAULT '[]',
      metadata_snapshot_json TEXT NOT NULL DEFAULT '{}',
      attachments_snapshot_json TEXT NOT NULL DEFAULT '[]',
      content_hash TEXT,
      change_summary TEXT,
      source_type TEXT NOT NULL DEFAULT 'manual'
        CHECK (source_type IN ('manual', 'ai_update', 'restore', 'import')),
      restored_from_version_id TEXT,
      created_at INTEGER NOT NULL,
      UNIQUE (document_id, version_number),
      FOREIGN KEY (document_id) REFERENCES knowledge_documents(id)
        ON DELETE CASCADE
    )
    ''',
    // ---- 编辑草稿
    '''
    CREATE TABLE IF NOT EXISTS knowledge_drafts (
      id TEXT PRIMARY KEY,
      document_id TEXT,
      base_revision INTEGER,
      category_id TEXT,
      title TEXT NOT NULL DEFAULT '',
      summary TEXT,
      content TEXT NOT NULL DEFAULT '',
      document_type TEXT NOT NULL DEFAULT 'note',
      metadata_json TEXT NOT NULL DEFAULT '{}',
      tags_json TEXT NOT NULL DEFAULT '[]',
      attachments_json TEXT NOT NULL DEFAULT '[]',
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      FOREIGN KEY (document_id) REFERENCES knowledge_documents(id)
        ON DELETE CASCADE
    )
    ''',
    // ---- 附件文件
    '''
    CREATE TABLE IF NOT EXISTS knowledge_files (
      id TEXT PRIMARY KEY,
      storage_path TEXT NOT NULL UNIQUE,
      original_name TEXT NOT NULL,
      mime_type TEXT,
      extension TEXT,
      file_size_bytes INTEGER NOT NULL CHECK (file_size_bytes >= 0),
      sha256 TEXT NOT NULL,
      is_sensitive INTEGER NOT NULL DEFAULT 0 CHECK (is_sensitive IN (0, 1)),
      storage_status TEXT NOT NULL DEFAULT 'pending'
        CHECK (storage_status IN ('pending', 'available', 'missing',
          'deleting', 'error')),
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
    ''',
    // ---- 文档附件关联
    '''
    CREATE TABLE IF NOT EXISTS knowledge_document_attachments (
      id TEXT PRIMARY KEY,
      document_id TEXT NOT NULL,
      file_id TEXT NOT NULL,
      display_name TEXT,
      sort_order INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      UNIQUE (document_id, file_id),
      FOREIGN KEY (document_id) REFERENCES knowledge_documents(id)
        ON DELETE CASCADE,
      FOREIGN KEY (file_id) REFERENCES knowledge_files(id) ON DELETE RESTRICT
    )
    ''',
    // ---- 版本附件关联
    '''
    CREATE TABLE IF NOT EXISTS knowledge_version_attachments (
      version_id TEXT NOT NULL,
      file_id TEXT NOT NULL,
      sort_order INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      PRIMARY KEY (version_id, file_id),
      FOREIGN KEY (version_id) REFERENCES knowledge_document_versions(id)
        ON DELETE CASCADE,
      FOREIGN KEY (file_id) REFERENCES knowledge_files(id) ON DELETE RESTRICT
    )
    ''',
    // ---- 知识与资产关联
    '''
    CREATE TABLE IF NOT EXISTS knowledge_asset_relations (
      id TEXT PRIMARY KEY,
      document_id TEXT NOT NULL,
      asset_id TEXT NOT NULL,
      relation_type TEXT NOT NULL DEFAULT 'reference'
        CHECK (relation_type IN ('reference', 'maintenance', 'deployment',
          'incident', 'runbook', 'other')),
      description TEXT,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      UNIQUE (document_id, asset_id),
      FOREIGN KEY (document_id) REFERENCES knowledge_documents(id)
        ON DELETE CASCADE,
      FOREIGN KEY (asset_id) REFERENCES assets(id) ON DELETE CASCADE
    )
    ''',
    // ---- 知识与任务定义关联
    '''
    CREATE TABLE IF NOT EXISTS knowledge_task_relations (
      id TEXT PRIMARY KEY,
      document_id TEXT NOT NULL,
      task_id TEXT NOT NULL,
      relation_type TEXT NOT NULL DEFAULT 'reference'
        CHECK (relation_type IN ('reference', 'runbook', 'incident',
          'follow_up', 'other')),
      description TEXT,
      created_at INTEGER NOT NULL,
      UNIQUE (document_id, task_id),
      FOREIGN KEY (document_id) REFERENCES knowledge_documents(id)
        ON DELETE CASCADE,
      FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE
    )
    ''',
    // ---- 知识与任务执行记录关联
    '''
    CREATE TABLE IF NOT EXISTS knowledge_task_instance_relations (
      id TEXT PRIMARY KEY,
      document_id TEXT NOT NULL,
      task_instance_id TEXT NOT NULL,
      relation_type TEXT NOT NULL DEFAULT 'reference'
        CHECK (relation_type IN ('reference', 'runbook', 'incident',
          'follow_up', 'other')),
      description TEXT,
      created_at INTEGER NOT NULL,
      UNIQUE (document_id, task_instance_id),
      FOREIGN KEY (document_id) REFERENCES knowledge_documents(id)
        ON DELETE CASCADE,
      FOREIGN KEY (task_instance_id) REFERENCES task_instances(id)
        ON DELETE CASCADE
    )
    ''',
    // ---- 知识文档内部关联
    '''
    CREATE TABLE IF NOT EXISTS knowledge_document_links (
      id TEXT PRIMARY KEY,
      source_document_id TEXT NOT NULL,
      target_document_id TEXT NOT NULL,
      relation_type TEXT NOT NULL DEFAULT 'related'
        CHECK (relation_type IN ('related', 'reference', 'prerequisite',
          'follow_up')),
      created_at INTEGER NOT NULL,
      CHECK (source_document_id <> target_document_id),
      UNIQUE (source_document_id, target_document_id, relation_type),
      FOREIGN KEY (source_document_id) REFERENCES knowledge_documents(id)
        ON DELETE CASCADE,
      FOREIGN KEY (target_document_id) REFERENCES knowledge_documents(id)
        ON DELETE CASCADE
    )
    ''',
    // ---- 功能收藏
    '''
    CREATE TABLE IF NOT EXISTS tool_favorites (
      module_id TEXT PRIMARY KEY,
      sort_order INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
    ''',
    // ---- 工具使用统计
    '''
    CREATE TABLE IF NOT EXISTS tool_usage_stats (
      module_id TEXT PRIMARY KEY,
      usage_count INTEGER NOT NULL DEFAULT 0 CHECK (usage_count >= 0),
      first_used_at INTEGER NOT NULL,
      last_used_at INTEGER NOT NULL
    )
    ''',
    // ---- 功能显示偏好
    '''
    CREATE TABLE IF NOT EXISTS tool_module_preferences (
      module_id TEXT PRIMARY KEY,
      is_hidden INTEGER NOT NULL DEFAULT 0 CHECK (is_hidden IN (0, 1)),
      sort_order INTEGER,
      updated_at INTEGER NOT NULL
    )
    ''',
    // ---- SSL 检测记录
    '''
    CREATE TABLE IF NOT EXISTS ssl_check_records (
      id TEXT PRIMARY KEY,
      asset_id TEXT,
      hostname TEXT NOT NULL,
      port INTEGER NOT NULL DEFAULT 443 CHECK (port BETWEEN 1 AND 65535),
      resolved_ip TEXT,
      subject TEXT,
      common_name TEXT,
      issuer TEXT,
      serial_number TEXT,
      fingerprint_sha256 TEXT,
      san_json TEXT NOT NULL DEFAULT '[]',
      valid_from INTEGER,
      valid_until INTEGER,
      hostname_match INTEGER,
      chain_trusted INTEGER,
      tls_version TEXT,
      certificate_chain_json TEXT,
      check_status TEXT NOT NULL
        CHECK (check_status IN ('success', 'timeout', 'dns_error',
          'connection_error', 'tls_error', 'cancelled', 'unknown_error')),
      validity_status TEXT NOT NULL DEFAULT 'unknown'
        CHECK (validity_status IN ('valid', 'expired', 'not_yet_valid',
          'unknown')),
      elapsed_ms INTEGER CHECK (elapsed_ms IS NULL OR elapsed_ms >= 0),
      error_code TEXT,
      error_message TEXT,
      checked_at INTEGER NOT NULL,
      FOREIGN KEY (asset_id) REFERENCES assets(id) ON DELETE SET NULL
    )
    ''',
    // ---- 网络诊断记录
    '''
    CREATE TABLE IF NOT EXISTS network_check_records (
      id TEXT PRIMARY KEY,
      asset_id TEXT,
      tool_type TEXT NOT NULL CHECK (tool_type IN ('dns', 'tcp', 'http')),
      target TEXT NOT NULL,
      port INTEGER,
      request_method TEXT,
      query_type TEXT,
      result_summary_json TEXT NOT NULL DEFAULT '{}',
      status TEXT NOT NULL
        CHECK (status IN ('success', 'failed', 'timeout', 'cancelled')),
      http_status_code INTEGER,
      elapsed_ms INTEGER CHECK (elapsed_ms IS NULL OR elapsed_ms >= 0),
      error_code TEXT,
      error_message TEXT,
      checked_at INTEGER NOT NULL,
      FOREIGN KEY (asset_id) REFERENCES assets(id) ON DELETE SET NULL
    )
    ''',
    // ---- 备份记录
    '''
    CREATE TABLE IF NOT EXISTS backup_records (
      id TEXT PRIMARY KEY,
      operation_type TEXT NOT NULL CHECK (operation_type IN ('export', 'restore')),
      backup_type TEXT NOT NULL
        CHECK (backup_type IN ('business_data', 'knowledge', 'mfa_encrypted')),
      backup_format_version INTEGER NOT NULL,
      database_schema_version INTEGER,
      app_version TEXT NOT NULL,
      file_name TEXT,
      file_size_bytes INTEGER,
      file_sha256 TEXT,
      is_encrypted INTEGER NOT NULL DEFAULT 1 CHECK (is_encrypted IN (0, 1)),
      item_count_json TEXT NOT NULL DEFAULT '{}',
      status TEXT NOT NULL
        CHECK (status IN ('pending', 'processing', 'success', 'failed',
          'cancelled')),
      error_message TEXT,
      started_at INTEGER NOT NULL,
      completed_at INTEGER
    )
    ''',
    // ---- 资产续费历史
    '''
    CREATE TABLE IF NOT EXISTS asset_renewal_records (
      id TEXT PRIMARY KEY,
      asset_id TEXT NOT NULL,
      task_instance_id TEXT,
      previous_expires_at INTEGER,
      new_expires_at INTEGER,
      amount_minor INTEGER,
      currency_code TEXT,
      renewed_at INTEGER NOT NULL,
      source_type TEXT NOT NULL DEFAULT 'manual',
      notes TEXT,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      FOREIGN KEY (asset_id) REFERENCES assets(id) ON DELETE RESTRICT,
      FOREIGN KEY (task_instance_id) REFERENCES task_instances(id)
        ON DELETE SET NULL
    )
    ''',
  ];

  static const List<String> _indexes = <String>[
    'CREATE INDEX IF NOT EXISTS idx_mfa_categories_sort '
        'ON mfa_categories(is_enabled, sort_order)',
    'CREATE INDEX IF NOT EXISTS idx_mfa_accounts_category '
        'ON mfa_accounts(category_id, sort_order)',
    'CREATE INDEX IF NOT EXISTS idx_mfa_accounts_favorite '
        'ON mfa_accounts(is_favorite, sort_order)',
    'CREATE INDEX IF NOT EXISTS idx_mfa_accounts_issuer '
        'ON mfa_accounts(issuer)',
    'CREATE INDEX IF NOT EXISTS idx_mfa_accounts_last_used '
        'ON mfa_accounts(last_used_at)',
    'CREATE INDEX IF NOT EXISTS idx_asset_mfa_asset '
        'ON asset_mfa_relations(asset_id)',
    'CREATE INDEX IF NOT EXISTS idx_asset_mfa_account '
        'ON asset_mfa_relations(mfa_account_id)',
    // 同一父分类下名称唯一；根分类（parent_id IS NULL）单独保证唯一。
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_knowledge_categories_parent_name '
        'ON knowledge_categories(parent_id, normalized_name) '
        'WHERE parent_id IS NOT NULL',
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_knowledge_categories_root_name '
        'ON knowledge_categories(normalized_name) WHERE parent_id IS NULL',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_categories_parent '
        'ON knowledge_categories(parent_id, sort_order)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_categories_enabled '
        'ON knowledge_categories(is_enabled)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_documents_category '
        'ON knowledge_documents(category_id, deleted_at, updated_at)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_documents_type '
        'ON knowledge_documents(document_type, deleted_at)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_documents_favorite '
        'ON knowledge_documents(is_favorite, updated_at)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_documents_pinned '
        'ON knowledge_documents(is_pinned, updated_at)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_documents_viewed '
        'ON knowledge_documents(last_viewed_at)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_documents_updated '
        'ON knowledge_documents(updated_at)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_documents_ai '
        'ON knowledge_documents(ai_access_enabled, deleted_at, is_archived)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_document_tags_tag '
        'ON knowledge_document_tags(tag_id)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_versions_document '
        'ON knowledge_document_versions(document_id, version_number)',
    // 同一正式文档仅保留一个当前编辑草稿。
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_knowledge_drafts_document '
        'ON knowledge_drafts(document_id) WHERE document_id IS NOT NULL',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_drafts_updated '
        'ON knowledge_drafts(updated_at)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_files_hash '
        'ON knowledge_files(sha256, file_size_bytes)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_files_status '
        'ON knowledge_files(storage_status)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_attachments_document '
        'ON knowledge_document_attachments(document_id, sort_order)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_attachments_file '
        'ON knowledge_document_attachments(file_id)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_asset_document '
        'ON knowledge_asset_relations(document_id)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_asset_asset '
        'ON knowledge_asset_relations(asset_id)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_task_document '
        'ON knowledge_task_relations(document_id)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_task_task '
        'ON knowledge_task_relations(task_id)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_instance_document '
        'ON knowledge_task_instance_relations(document_id)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_instance_task '
        'ON knowledge_task_instance_relations(task_instance_id)',
    'CREATE INDEX IF NOT EXISTS idx_tool_favorites_sort '
        'ON tool_favorites(sort_order)',
    'CREATE INDEX IF NOT EXISTS idx_tool_usage_recent '
        'ON tool_usage_stats(last_used_at)',
    'CREATE INDEX IF NOT EXISTS idx_ssl_records_asset '
        'ON ssl_check_records(asset_id, checked_at)',
    'CREATE INDEX IF NOT EXISTS idx_ssl_records_host '
        'ON ssl_check_records(hostname, port, checked_at)',
    'CREATE INDEX IF NOT EXISTS idx_ssl_records_fingerprint '
        'ON ssl_check_records(fingerprint_sha256)',
    'CREATE INDEX IF NOT EXISTS idx_network_records_type '
        'ON network_check_records(tool_type, checked_at)',
    'CREATE INDEX IF NOT EXISTS idx_network_records_asset '
        'ON network_check_records(asset_id, checked_at)',
    'CREATE INDEX IF NOT EXISTS idx_backup_records_type '
        'ON backup_records(backup_type, started_at)',
    'CREATE INDEX IF NOT EXISTS idx_backup_records_status '
        'ON backup_records(status)',
    'CREATE INDEX IF NOT EXISTS idx_asset_renewal_asset '
        'ON asset_renewal_records(asset_id, renewed_at)',
    'CREATE INDEX IF NOT EXISTS idx_asset_renewal_date '
        'ON asset_renewal_records(renewed_at)',
    'CREATE INDEX IF NOT EXISTS idx_tasks_asset ON tasks(asset_id)',
    'CREATE INDEX IF NOT EXISTS idx_tasks_source_type ON tasks(source_type)',
    'CREATE INDEX IF NOT EXISTS idx_assets_health ON assets(health_status)',
  ];
}

/// 知识全文检索虚拟表。
///
/// FTS5 属于可重建的索引数据，不是业务事实来源：
/// - 仅在 SQLite 支持 FTS5 时创建；
/// - 中文场景优先使用 `trigram` 分词器（支持子串匹配）；
/// - 不支持时由业务层降级为参数化 LIKE 查询。
class KnowledgeFts {
  KnowledgeFts._();

  static const String table = 'knowledge_search_fts';

  /// 实际使用的分词器；`null` 表示当前环境不支持 FTS5。
  static String? tokenizerHint;

  static bool get supported => tokenizerHint != null;

  /// 尝试创建 FTS5 虚拟表，失败时静默降级。
  static Future<void> ensure(DatabaseExecutor db) async {
    for (final tokenizer in const <String>['trigram', 'unicode61']) {
      try {
        await db.execute(
          'CREATE VIRTUAL TABLE IF NOT EXISTS $table USING fts5('
          'document_id UNINDEXED, title, summary, content, tags_text, '
          "tokenize='$tokenizer')",
        );
        tokenizerHint = tokenizer;
        LoggerUtils.i('知识全文检索已启用（FTS5 / $tokenizer）');
        return;
      } on Object catch (error) {
        LoggerUtils.w('FTS5 分词器 $tokenizer 不可用：$error');
      }
    }
    tokenizerHint = null;
    LoggerUtils.w('当前 SQLite 不支持 FTS5，知识检索降级为 LIKE 查询');
  }

  /// 重建索引内容（用于迁移或备份恢复后自愈）。
  static Future<void> rebuild(DatabaseExecutor db) async {
    if (!supported) return;
    await db.execute('DELETE FROM $table');
    final rows = await db.rawQuery('''
      SELECT d.id, d.title, d.summary, d.content,
             COALESCE((
               SELECT group_concat(t.name, ' ')
               FROM knowledge_document_tags dt
               JOIN knowledge_tags t ON t.id = dt.tag_id
               WHERE dt.document_id = d.id
             ), '') AS tags_text
      FROM knowledge_documents d
      WHERE d.deleted_at IS NULL AND d.is_archived = 0
    ''');
    final batch = db.batch();
    for (final row in rows) {
      batch.insert(table, <String, Object?>{
        'document_id': row['id'],
        'title': row['title'],
        'summary': row['summary'],
        'content': row['content'],
        'tags_text': row['tags_text'],
      });
    }
    await batch.commit(noResult: true);
  }
}

class _KnowledgeSeed {
  const _KnowledgeSeed(this.id, this.name, this.icon, this.children);

  final String id;
  final String name;
  final String icon;
  final List<_SeedChild> children;
}

class _SeedChild {
  const _SeedChild(this.id, this.name);

  final String id;
  final String name;
}
