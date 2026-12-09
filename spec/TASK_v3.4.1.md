# 工具匣 V3.4.1 安全加固及国际化补全

## 一、版本定位

当前版本：V3.4.0

目标版本：V3.4.1

仓库：https://github.com/gx-ydd/tool-box-app

审查基准Commit：

574245fd97137a413f3298901e37fc447df2b6d9

本次根据独立GitHub源码审查结果进行精准修复。

不新增业务模块，不重新设计UI，不进行全项目架构重构，不执行原V3.3.3完整性能优化计划。

开发前阅读AGENTS.md及对应模块规范。

所有问题以当前真实代码为准，源码发生变化时重新确认问题是否仍然存在。

## 二、R01：AI完整请求结构安全检查

检查：

- ai_outbound_guard.dart
- openai_client.dart
- ai_chat_engine.dart
- chat_context_builder.dart
- asset_ai_client.dart

当前sanitizeMessages主要检查message.content及多段消息的text字段。

必须补充完整消息结构的安全检查。

覆盖：

- 普通消息内容。
- System Prompt。
- 历史消息。
- tool_calls。
- function.arguments。
- 工具返回结果。
- OCR业务数据。
- 知识库内容。
- 请求重试。

采用明确的请求字段白名单及必要的递归检查。

保留OpenAI Compatible API协议结构。

不得因脱敏而破坏Tool Call ID、工具名称及正常消息对应关系。

使用Fake HTTP Client验证最终实际发送的请求不包含合成敏感凭证。

## 三、R02：JSON敏感字段脱敏修复

检查AiOutboundGuard.sanitizeJsonString及_sanitizeValue。

当前递归处理仅考虑字段值，没有充分考虑字段名称。

必须同时处理字段名称及字段值。

识别明确的：

- password
- passwd
- secret
- secret_key
- api_key
- access_token
- refresh_token
- client_secret
- authorization
- private_key
- mfa_secret
- totp_secret

根据现有业务模型补充必要字段别名。

检查嵌套Map、List及JSON字符串。

不得通过单纯字符串替换破坏JSON格式。

不得误伤实例ID、任务ID、普通业务数字及IP地址。

对无法安全处理的结构化凭证，优先拒绝发送，而不是保留原始敏感数据。

增加嵌套JSON、工具参数、工具返回值及最终HTTP请求专项测试。

## 四、R03：MFA身份验证时间修复

检查：

- mfa_lock_service.dart
- mfa_backup_service.dart
- mfa_backup_page.dart

当前unlockedAt同时作为身份验证时间及用户活动时间。

拆分为：

- authenticatedAt：最后一次真实身份验证成功时间。
- lastActivityAt：最后一次有效用户操作时间。
- sessionGeneration：当前安全会话代际。

上述字段仅存在于内存，不需要新增数据库字段。

touch只允许更新lastActivityAt。

hasFreshAuthentication必须依据authenticatedAt判断。

空闲锁定依据lastActivityAt。

高风险操作按照安全策略执行重新验证。

建议MFA全部密钥导出必须进行明确的二次身份验证，并检查导出期间会话是否仍然有效。

安全会话超时应优先采用适合计算经过时间的单调时钟机制，避免系统时间调整异常延长安全会话。

保留现有主动锁定Timer及异步代际检查。

增加测试：

1. 用户持续操作不能刷新真实认证时间。
2. 最近认证时间过期后导出必须重新验证。
3. 普通空闲续期正常。
4. 锁定后旧异步结果无效。
5. 系统时间变化不应绕过安全会话过期策略。

## 五、R04：正式签名准备

当前applicationId及namespace已经正确修改为：

io.github.zgx.toolbox

Release仍使用Debug签名。

本次检查并记录现有签名配置。

制定正式签名及数据迁移方案。

未经用户确认，不直接更换现有签名，不生成并提交签名私钥。

不得修改正式包名。

## 六、R05：业务异常国际化

检查AppException、ErrorHandler及所有用户可见业务异常。

优先复用现有国际化基础设施。

业务层使用稳定错误类型、错误标识及必要参数。

UI层根据当前Locale进行显示。

不要在DAO、Repository及业务服务中引入BuildContext。

保留脱敏后的技术错误信息用于诊断。

禁止仅翻译首页而遗漏异常分支。

## 七、R06：历史任务分类国际化

检查TaskCategoryLocalization.snapshotLabel。

禁止仅通过分类中文名称推断该分类属于系统内置分类。

优先通过已有稳定分类ID、系统分类标识及历史快照判断。

无法可靠确认来源时保留原始名称。

用户自定义分类不得自动翻译。

不得批量修改已有数据库分类及快照。

原则上不新增数据库字段。

## 八、R07：基础工程质量检查

保留当前架构及测试体系。

如果当前项目缺少CI，可提供最小GitHub Actions配置建议，覆盖：

- flutter gen-l10n
- flutter analyze
- flutter test

使用与项目实际SDK兼容的版本。

本次不强制启用复杂CI/CD，不自动发布应用。

不擅自修改GitHub仓库分支保护及权限设置。

## 九、R08：全应用国际化补全

重点检查：

mfa_backup_page.dart

当前存在大量硬编码中文页面标题、按钮及安全提示。

补全：

- MFA备份恢复页面。
- MFA身份验证提示。
- 密钥安全警告。
- 备份密码校验。
- 文件选择提示。
- 导出及导入结果。
- 错误提示。

随后对整个lib目录执行用户可见文本检查。

检查Text、TextSpan、AppBar、Dialog、SnackBar、Tooltip、InputDecoration、错误状态及所有工具页面。

保留技术协议、标准标识、用户输入、数据库字段及业务枚举。

所有新增翻译Key同步维护英文及中文ARB。

不得修改自动生成的国际化代码。

## 十、R09：通知国际化补全

检查：

- notification_service.dart
- reminder_scheduler.dart
- notification_reconcile_service.dart
- notification_health_page.dart
- notification_coordinator.dart

补全：

- 通知渠道名称。
- 通知渠道描述。
- 通知标题及正文系统文字。
- 通知操作按钮。
- 精确闹钟权限提示。
- 通知对账摘要。
- 通知健康检查。

后台通知不得依赖BuildContext。

复用AppL10n及当前语言配置。

保持原channelId、通知ID及计划提醒时间不变。

检查语言切换后已注册未来通知的处理策略。

禁止重复注册通知，禁止取消后未重新注册有效通知。

## 十一、R10：通知对账数量限制

检查notification_reconcile_service.dart。

当前findOpen(limit: 1000)的有限结果被用于判断已注册通知是否仍属于有效任务。

必须区分：

1. 通知调度窗口。
2. 有效任务存在性查询。
3. 已注册通知对应任务真实状态。

不能因为任务不在有限查询结果中就取消其通知。

增加超过1000条未处理任务的专项测试。

确保：

- 有效通知不会被误判为残留通知。
- 已删除及已完成任务的通知正确取消。
- 最近需要提醒的任务得到正确调度。
- iOS滚动窗口限制保持有效。
- Android及iOS平台限制如实说明。
- 并发对账不会遗漏必要的后续同步。

## 十二、R11：MFA密钥恢复一致性

检查mfa_account_service.dart中的密钥替换及启动修复流程。

当前新密钥引用缺失时可能直接回退至历史密钥引用，但没有同步恢复历史算法及参数。

禁止在无法验证一致性的情况下将旧密钥与新参数组合，并标记为active。

要求：

- 密钥引用与算法参数始终一致。
- 恢复旧密钥时必须能够恢复匹配的旧参数。
- 无法确认一致性时标记为需要修复。
- 不删除仍可用于恢复的有效密钥。
- 不扩大明文密钥访问范围。
- 不修改已有安全存储命名空间。
- 检查并发密钥替换及应用异常退出场景。

如需要持久化恢复状态，优先复用已有机制。

确需新增字段时提供兼容迁移方案。

增加新旧算法、位数及周期不同的故障恢复测试。

## 十三、R12：备份恢复状态修复

检查business_backup_service.dart。

当前全文索引重建失败时仅记录warning，最终状态可能仍然为success。

明确区分：

- 正式业务数据恢复状态。
- 附件恢复状态。
- 全文索引重建状态。
- 通知重新调度状态。
- 已存在记录跳过情况。

不得将部分失败描述为所有内容均完整恢复。

验证数据库提交后应用异常退出时的附件恢复及补偿机制。

如现有设计允许部分恢复，必须提供真实结果及可重试能力。

禁止删除用户原有数据。

## 十四、测试及验收

执行：

- flutter pub get
- flutter gen-l10n
- flutter analyze
- flutter test
- flutter build apk --release --split-per-abi

重点增加对应问题的反向测试。

不允许删除失败测试或放宽安全断言。

所有测试及构建结果必须真实记录。

使用合成凭证及临时数据库，不使用真实MFA密钥或真实用户数据。

保持原包名、业务数据、路由及功能兼容。

## 十五、交付要求

更新版本号至3.4.1。

新增V3.4.1_REVIEW_FIX_REPORT.md。

逐项记录R01至R12：

- 实际问题是否存在。
- 源码位置。
- 修改文件。
- 修复方案。
- 新增测试。
- 修复前后结果。
- 未完成原因。
- 剩余风险。

更新CHANGELOG、AGENTS.md及必要国际化文档。

不执行无关重构。

不自动推送或合并主分支。

最终交付以安全性、实际功能正确性及国际化完整性为目标，而不是增加更多文件或代码。

请直接基于当前源码完成实际修复，不要只输出修改建议。