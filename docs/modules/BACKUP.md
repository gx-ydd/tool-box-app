# 模块：备份与恢复（BACKUP）

## 结构（V3.3.2 拆分）

```text
features/backup/
├── data/
│   ├── models/
│   │   ├── backup_record.dart          备份记录
│   │   ├── backup_preview.dart         文件头预览
│   │   └── backup_restore_result.dart  恢复结果（success / partial_success）
│   └── dao/backup_record_dao.dart      备份记录访问
├── domain/
│   ├── backup_policy_registry.dart     表归类清单（BusinessBackupPolicy）
│   └── services/business_backup_service.dart  导出/预览/恢复
└── presentation/pages/                 备份页面
```

`business_backup_service.dart` 仍 `export` 上述模型/DAO/策略，旧导入路径可用。

## 备份策略清单

| 分类 | 含义 | 表 |
| --- | --- | --- |
| 普通业务备份 | 随普通备份导出，恢复时合并导入 | 任务、资产、知识库、聊天、工具偏好、检测记录、`backup_records` |
| MFA 独立备份 | 禁止进入普通备份 | `mfa_accounts`、`mfa_categories`、`asset_mfa_relations` |
| 可重建 | 恢复后重建，绝不导入 | `knowledge_search_fts` |
| 临时 | 不备份 | `sqlite_sequence`、`android_metadata` |

新增业务表必须归类，否则 `test/business_backup_restore_test.dart`
的「备份策略完整性」用例失败。

## 恢复流程（V3.3.1 一致性，不得破坏）

```text
读取文件头 → 校验格式/版本
  → 预检查（表名白名单、字段类型、外键顺序、附件路径/大小/SHA256）
  → 附件写入临时目录并校验
  → 单事务合并写库（主键冲突则跳过，不覆盖）
  → 提交附件到正式目录并二次校验
  → 重建 FTS
  → 重新调度通知（TaskService.recoverOnStartup）
  → 记录结果（success / partial_success / failed + notification_status）
```

- 数据写入失败：整体回滚，`failed`；
- 附件部分失败：数据已恢复，`partial_success` + warnings；
- 通知同步失败单独记录 `notification_status=failed`，不判为数据失败。

## 格式兼容

- 格式标识 `ops_backup`、格式版本、加密算法标识、KDF 参数读取方式不得修改；
- 新备份 PBKDF2 600000 次，旧 120000 次按文件头识别继续可读；
- 已发布的 V3.2.0 / V3.3.0 / V3.3.1 备份按其支持范围继续兼容；
- 校验用合成数据，不使用真实生产凭证。

## 禁止

- 普通业务备份读取 MFA 密钥或 API Key；
- 恢复时整库覆盖或删除未知表数据；
- 把「数据已恢复、附件待重试」报成整体失败；
- 拆分后破坏原子性或错误统计成功数量。

## 测试

`test/backup_test.dart`、`test/business_backup_restore_test.dart`、
`test/mfa_backup_security_test.dart`
