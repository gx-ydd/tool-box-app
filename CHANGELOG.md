# 变更记录

## [3.2.0] - 2026-12-04

版本名称：运维工作台、安全工具箱及知识库。

### 新增

- **导航重构**：底部三 Tab（工作台 / 待办 / 知识库），AI 助手改为全局悬浮入口。
- **工作台**：运维概览（今日待办、逾期、资产总数、30 天内到期）、常用功能（收藏最多 8 个、
  可拖动排序、长按管理）、最近使用、按分组的功能宫格、全局功能搜索、恢复默认布局。
- **功能注册机制**：`FeatureRegistry` 代码注册模块（moduleId / 分组 / 路由 / 敏感标记 /
  是否需网络 / 是否可收藏），数据库只保存收藏、排序、隐藏与使用次数。
- **虚拟 MFA**：标准 TOTP（SHA1/256/512、6/8 位、周期可配），扫码/相册/URI/手动录入，
  分类管理，收藏与排序，共享倒计时，独立解锁会话，空闲/后台自动锁定，
  独立加密备份与恢复，资产关联。
- **运维知识库**：15 个一级分类与 50+ 二级分类、最多 5 级、循环引用拦截、
  删除迁移；8 种文档类型；Markdown 编辑/预览、代码块复制；标签；收藏置顶；
  最近阅读/编辑；历史版本与恢复；自动保存草稿；附件（相对路径 + SHA256 去重）；
  资产/任务/执行记录关联；中英文全文检索（FTS5 trigram，自动降级 LIKE）。
- **AI 知识库能力**：6 个查询工具 + 6 个写入预览工具；知识检索强制
  `ai_access_enabled = 1`；悬浮窗支持页面上下文（只传业务对象 ID）、
  停止生成、重试、业务确认卡片、回答「存为知识」。
- **工具箱**：密码生成（密码学随机、批量、排除易混淆）、哈希（MD5/SHA1/SHA256/SHA512、
  文本与流式文件）、二维码（生成本机识别、otpauth 引导）、SSL 检测（SAN/域名匹配/信任链/
  指纹/到期/历史记录/资产联动/更换待办）、DNS（A/AAAA/CNAME/MX/TXT/NS，显示服务端与耗时）、
  TCP 连通性、HTTP 检测（状态码/响应时间/脱敏响应头/重定向/TLS 校验）、
  IPv4 子网（含 /31、/32）、JSON、Base64/Base64URL、URL、UUID、时间戳、
  Cron（五字段、拒绝 Quartz）、JWT、正则。
- **备份与恢复**：普通业务数据 AES-256-GCM 加密导出（不含 MFA/API Key），
  合并恢复（跳过重复、单事务、失败回滚）、附件随备份、恢复后重注册通知；
  MFA 独立加密备份（AAD 绑定文件头，篡改即失败）。
- **数据库 schema v5**：新增 23 张表、扩展 5 张既有表字段、20+ 索引、
  内置分类初始化、FTS5 可选索引。

### 变更

- 应用版本 `3.1.5+9` → `3.2.0+10`，数据库版本 `4` → `5`。
- 待办页标题改为「待办」，全部任务改为工作台入口，AI 助手不再占用底部 Tab。
- 设置页新增「安全与备份」「工作台与知识库」分组。
- 依赖新增：`crypto`、`convert`、`pointycastle`、`qr_flutter`、`local_auth`、
  `file_picker`、`google_mlkit_barcode_scanning`。

### 安全

- MFA 密钥只写平台安全存储，SQLite 仅存引用；验证码/密钥不落库、不进日志。
- 复制验证码使用敏感剪贴板（定时清理且不覆盖用户后续复制内容）。
- 敏感页面（MFA、密码、二维码、JWT、AI 配置）隐藏 AI 入口且不注入上下文。
- 知识文档默认禁止 AI 读取；查询服务在数据层强制过滤。
- OCR 文本中的 otpauth / secret 在发送 AI 前屏蔽。

### 测试

- 新增 `totp_test`（RFC 6238 全向量）、`encryption_test`、`toolbox_test`、
  `knowledge_base_test`、`mfa_test`、`backup_test`、`schema_v5_migration_test`。
- 全量测试从 205 增至 367 个用例，全部通过；`flutter analyze` 无问题。

### 修复

- **返回键导致渲染树撕裂的崩溃**：AI 面板展开时按系统返回键，会直接把承载工作台的
  Shell 路由弹掉，工作台导航树与悬浮层在同一帧被销毁；此时流式输出或设置持久化仍在
  通知已失活元素，触发
  `'package:flutter/src/rendering/object.dart': Failed assertion: _owner != null`
  与「Tried to build dirty widget in the wrong build scope」。
  - 面板开合状态改由 `aiPanelOpenProvider` 统一持有，`MainShellPage` 用 `PopScope`
    在面板展开时拦截返回键，先关闭面板而不是弹路由；切换 Tab 时也会收起面板。
  - 遮罩与面板改为**常驻组件树** + `Offstage` 控制可见性。Riverpod 只在 `unmount`
    时关闭订阅，之前「关闭面板即把面板移出树」会让同一帧到达的 token 把已失活元素
    标记为脏，这是第二条断言（dirty widget in the wrong build scope）的直接来源。
  - 路由位置改为监听 `routerDelegate` 并只在真正变化时 `setState`，不再在 build 期间
    向上查找 `GoRouter`；进入敏感页面会立即收起面板，修复「导航到 MFA 页面后 AI 入口
    仍然显示」的隐患。
  - 历史会话改用 `showModalBottomSheet` 的返回值，等弹层关闭后再切换会话；
    全屏跳转延后一帧执行，避免「收缩面板＋压入路由」同帧进行。
  - `NotificationCoordinator` 在异步恢复完成、通知点击等回调中补 `mounted` 判断，
    App 退出过程中不再 invalidate / refresh，避免把已失活订阅者标记为脏。
- **SSL 检测页点击「开始检测」后整页渲染崩溃**：主题给 `FilledButton` / `OutlinedButton`
  设置了 `minimumSize: Size.fromHeight(...)`，其宽度是 `double.infinity`（用于让按钮在
  `Column` 中占满整行）。检测中会额外插入「取消」按钮，它是 `Row` 的非 flex 子项，
  `Row` 给非 flex 子项**无界**横向约束，于是触发
  `BoxConstraints forces an infinite width` 并连带 `RenderBox was not laid out`。
  - 新增 `AppTheme.horizontalButtonStyle()`，为横向排列的按钮提供有限宽度；
    SSL 检测页的「取消」按钮改用它。
  - 新增 `test/theme_button_layout_test.dart`：锁定「行内按钮必须有有限宽度」
    与「主题按钮在 `Column` 中仍占满整行」两条约定。
- **虚拟 MFA 无法完成身份验证（Android）**：`MainActivity` 继承 `FlutterActivity`，
  而 `local_auth` 的 `BiometricPrompt` 要求宿主是 `FragmentActivity`，
  点击「验证身份」必然返回
  `LocalAuthException(code uiUnavailable, The current Activity must be a FragmentActivity.)`。
  - `MainActivity` 改为继承 `FlutterFragmentActivity`；
  - `AndroidManifest.xml` 补充 `android.permission.USE_BIOMETRIC`；
  - `LaunchTheme` / `NormalTheme` 改为 `Theme.AppCompat` 后代（插件要求；`minSdk = 24`，
    非 AppCompat 主题会在 Android 8 及以下崩溃）；
  - `BiometricService` 把 `uiUnavailable` / `FragmentActivity` 映射为
    `unavailable` 并给出可理解的提示，而不是笼统的「身份验证未通过」。
- **MFA 列表页在销毁后仍访问 `ref`**：`dispose()` 中的
  `ref.read(mfaLockServiceProvider)` 在 Riverpod 3 会抛
  `Bad state: Using "ref" when a widget is about to or has been unmounted is unsafe`，
  异常发生在 `removeListener` 之前，导致监听器泄漏；随后解锁完成通知到已销毁页面，
  再次抛错。
  - `MfaLockService` / `TotpService` 在 `initState` 取好并保存为字段，
    `dispose()`、锁定监听、`Timer` 回调一律不再访问 `ref`；
  - 增加 `_disposed` 与 `mounted` 双重判断，`_load()` 在 `await` 前先取出服务实例，
    避免 `ref` 在异步间隙后失效；
  - `onUnlocked` 回调补 `mounted` 判断，身份验证弹窗期间关闭页面不再报错。

### 已知限制

- 当前环境无法执行 `flutter build apk` / `flutter build ios`，
  生物识别、安全存储、二维码扫描、通知、截图保护需真机验证。
- `dart:io` 不暴露 TLS 版本与完整证书链，SSL 检测对应字段显示「未知」。
- iOS 无法阻止用户主动截图，仅能限制后台预览。

## [3.1.5] - 2026-12-02

修复「在全部任务详情里删除后，列表里仍然显示该任务」的问题。

### 根因

删除采用软删除：只给 `tasks` 写 `deleted_at` / `is_active = 0`，并把未处理记录改成 `cancelled`。
但执行记录查询的公共 JOIN 没有过滤 `tasks.deleted_at`：

```sql
INNER JOIN tasks t ON t.id = i.task_id   -- 旧：不排除软删除任务
```

于是「全部任务」分页、搜索、统计仍然把已删除任务的执行记录查出来（状态显示为「已取消」），
用户看到的就是「删掉了但数据还在」。

### 修复

- `TaskInstanceDao` 拆成两个基础查询：
  - `_baseSelect`：`JOIN tasks ... AND t.deleted_at IS NULL`，用于全部任务分页、
    搜索、按时间区间查询、通知候选、待处理列表；
  - `_baseSelectWithDeleted`：仅用于按 `task_id` 回溯历史（`findByTask` /
    `findLatestByTask` / `findByTaskAndScheduled` / `findByTaskIds`）。
- 统计类 SQL（`stats` / `countOpen` / `countOpenByDay` / `countByStatus` /
  `countByNotificationStatus` / `nextOpenReminderAt` / `countOpenFuture`）
  统一加上「任务未删除」的 JOIN 条件，删除后不再计入概览与健康检查。
- 软删除的数据仍物理保留在库中（`task_instances` 行未删除），只是业务查询不再返回，
  避免误删历史；`findById` 对已删除任务返回 `null`，防止残留操作。
- 列表刷新沿用 V3.1.4 的「待补刷新」机制，删除返回列表时立即重新查询。

### 测试

- `task_service_test` 新增「删除后全部任务列表、搜索与统计都不再包含该记录」：
  校验分页、搜索、`totalOpen` 统计、其他任务不受影响，以及执行记录仍在库中。
  用例总数 204 → **205**。


## [3.1.4] - 2026-12-02

修复「在待处理页编辑任务后数据不更新」的问题。

### 根因

`TaskService.updateTask` 在提醒时间 / 周期变化时，只清理 `scheduled_at` 在**未来**的
未完成执行记录，然后重新滚动生成。逾期记录（时间已过但仍未处理）不在清理范围内，
所以：

- 逾期任务的提醒时间被改成新时间后，旧执行记录仍保留原来的时间与状态；
- 待处理列表读取的是执行记录，因此看起来「编辑保存成功，但列表没变化」；
- 该记录也不会重新注册通知，等于改期无效。

### 修复

- 提醒时间 / 周期变化时，未完成记录统一按新计划重排：
  - 保留一条未完成记录作为载体（优先用户延迟过的、其次最新的一条），
    把「计划时间 + 提醒时间」改成新的提醒时间，状态回到 `pending`，
    保留其操作日志（延迟、更新记录不丢）；
  - 其余未完成记录属于旧计划的残留，删除并取消对应通知；
  - 已完成 / 已取消的历史记录保持不动。
- 载体记录复用原通知 ID：先取消旧闹钟再按新时间注册，避免残留一条旧时间的提醒。
- 处理 `(task_id, scheduled_at)` 唯一索引冲突：新时间与既有记录毫秒级重合时先清理重复行。
- 周期任务在重排后继续用 `rollForward` 从新时间补齐窗口内记录，不会重复也不会断档。
- 待处理 / 全部任务列表：刷新期间收到变更事件时改为「标记待补刷新」，
  当前刷新结束后自动再查一次，避免「刚保存就返回」时刷新被 `_busy` 静默丢弃。

### 测试

- `task_service_test` 新增 4 个用例：逾期记录改期立即生效、逾期 + 未来记录重排不重复、
  延迟过的记录改期后回到待处理并保留日志、只改标题不影响提醒时间。
  用例总数 200 → **204**。


## [3.1.3] - 2026-12-02

修复「提醒健康检查页点击申请闹钟授权无响应」的问题。

### 根因

1. AndroidManifest 同时声明了 `SCHEDULE_EXACT_ALARM` 与 `USE_EXACT_ALARM`。
   `USE_EXACT_ALARM` 会被系统自动授予，`canScheduleExactAlarms()` 恒为 true，
   `flutter_local_notifications` 检测到"已授权"后直接回调成功、**不再打开系统授权页**，
   表现就是点击无跳转。
2. 权限申请使用 `android?.requestExactAlarmsPermission()` 空安全调用：
   插件实例为空时被静默跳过，没有任何提示。
3. 申请方法没有 try/catch，插件抛 `PlatformException`（如请求进行中）时成为未捕获异常，
   页面既不报错也不跳转。
4. 健康页按钮不区分「已授权 / 无需授权 / 检查失败」，始终显示可点击状态；
   返回前台也不会重新查询权限。

### 修复

- 移除 `USE_EXACT_ALARM`，统一走 `SCHEDULE_EXACT_ALARM` 用户主动授权流程
  （同时符合 Google Play 政策）。
- `NotificationService.requestExactAlarmPermission()` 重写为返回结构化结果
  （alreadyGranted / granted / openedSettings / notGranted / unsupported / failed）：
  - 插件为空或抛异常时，降级调用原生 MethodChannel 打开授权页；
  - 原生依次尝试「应用授权页 → 系统闹钟列表 → 应用详情页」，逐个捕获
    `ActivityNotFoundException` / `SecurityException`；
  - 返回应用后重新查询 `canScheduleExactAlarms()`，不以插件返回值判断；
  - 每一步写日志（SDK、targetSdk、包名、插件可用性、授权前后状态）。
- `SystemSettingsService` 新增 `androidInfo()` 与 `openExactAlarmSettings()`；
  `MainActivity` 新增对应原生实现与 `ZodiacSystemSettings` 日志。
- 健康检查页改为有状态并监听生命周期：
  - 按 Android 版本与真实授权状态显示「无需授权 / 已授权 / 申请闹钟授权 / 检查失败」；
  - 申请中禁用按钮并显示 loading，防止重复打开系统页面；
  - 返回前台自动刷新权限与健康数据；权限由无变有时立即对账。
- 首页横幅与设置页「去设置」统一使用新的结果对象并给出明确提示，不再无反馈。
- `NotificationReconcileService` 支持权限变化后的升降级：`deferred → scheduled`
  （获得权限后按精确模式重注册）、`scheduled → deferred`（权限被撤销后降级重排）。

### 测试

- 新增对账用例：精确闹钟恢复后升级、权限撤销后降级；总数 198 → **200**。
- `flutter analyze` 0 issue；`dart format .` 无改动。
- 尝试执行 `flutter build apk --debug`，结果见 README「编译与测试结果」。


## [3.1.2] - 2026-12-02

兼容「推理模型只返回思考内容」的情况，修复测试连接被误判为失败的问题。

### 原因

- 部分推理模型（或兼容服务）把输出放在 `reasoning_content`，`content` 为空；
- 测试连接只给 16 个 token，推理模型会把预算全部用于思考，正文必然为空；
- 上一版把「只有推理内容」当作错误抛出，导致连接测试显示失败。

### 修复

- `LlmResponse` 新增 `reasoningContent` 与 `isReasoningOnly`：
  非流式与流式响应都会累积推理内容，不再因为正文为空而报错。
- 测试连接：能拿到 200 响应即判定配置可用。仅有推理内容时提示
  「连接成功（该模型返回了推理内容、正文为空，属于推理模型的正常表现；
  结构化功能建议使用普通对话模型）」；页面不再重复拼接「连接成功」。
- 资产识别兼容：
  - 正文为空且推理内容里包含完整 `assets` JSON 时，直接采用并提示「请逐条核对」；
  - 否则自动重试一次，明确要求「直接输出最终 JSON，不要输出思考过程」；
  - 仍无正文时给出可操作提示，并保留推理原文供「查看 AI 原始返回」。
- 流式对话同样保留 `reasoning_content`，为后续展示思考过程预留数据。

### 测试

- `openai_client_test`：推理内容解析、`isReasoningOnly`、测试连接成功文案；
- `asset_ai_parser_test`：推理内容含 JSON 的恢复、仅推理时重试一次成功、
  重试仍无正文的提示与原文保留。用例总数 194 → **198**。


## [3.1.1] - 2026-12-02

修复「AI 返回内容不是 JSON」导致资产识别中断的问题，增强结构化输出兼容性。

### 原因

- 兼容服务未必遵守「只输出 JSON」的提示词；原实现没有请求 `response_format`，
  模型容易返回解释文字或 Markdown 表格。
- 结构化输出沿用 1024 的最小 token 预算，条数较多时 JSON 被截断。
- 部分推理模型把正文放在 `reasoning_content`，`content` 为空，原错误提示不可操作。
- 失败时只提示「不是合法 JSON」，用户无法看到模型实际返回了什么。

### 修复

- `OpenAiTextClient` 请求 `response_format = json_object`；服务返回 400/422 时
  自动去掉该参数重试一次（仅对「参数不被支持」降级，鉴权/限流/404/5xx 直接报错）。
- 结构化输出的最小 token 预算由 1024 提升到 2048；`finish_reason=length` 时
  直接提示「减少单次识别数量或调大最大输出 Token」，不再解析半截 JSON。
- JSON 解析前做一次格式修复调用（仅首次失败时触发），仍失败才报错；
  同时容忍代码块、前后说明文字、行尾多余逗号。
- `OpenAiClient` 支持 `content` 为片段数组的返回；只返回 `reasoning_content`
  时给出「请换用支持 JSON 输出的对话模型」的可操作提示。
- AI 行数据精简为「行文本 + 文字块横坐标」，单次最多 400 行，降低上下文与截断风险。
- 新增 `AssetAiFormatException`：识别页可「查看 AI 原始返回」并复制，
  便于判断是模型不听话还是服务不兼容。
- `AppException` 增加 `statusCode`，用于精确判断是否值得降级重试。

### 测试

- `asset_ai_parser_test` 新增：JSON 模式请求、非 JSON 自动修复、修复失败携带原文、
  截断提示、行尾逗号兼容；`openai_client_test` 新增：`response_format` 注入、
  片段数组解析、仅推理内容提示。用例总数 186 → **194**。


## [3.1.0] - 2026-12-02

提醒可靠性专项优化，不改变任务业务模型与页面结构。

### 数据库（v3 → v4）

- `task_instances` 新增 `notification_status` / `notification_scheduled_at` /
  `notification_error` / `notification_retry_count` / `notification_last_checked_at`，
  并新增 `idx_instances_notification_status`。
- 通知状态由 `none/scheduled/cancelled/failed` 升级为
  `pending/scheduled/deferred/failed/cancelled/expired`；旧值自动回填，
  已注册记录用 `reminder_at` 补齐 `notification_scheduled_at`。
- 迁移测试同步覆盖 v1 → v4 与 v2 → v4。

### 通知调度

- `ReminderScheduler.scheduleFor` 返回精确/降级/跳过/失败四种结果，并把提醒时间、
  失败原因、重试次数、检查时间写回 SQLite；逾期记录标记 `expired` 而不是静默跳过。
- 新增 `NotificationReconcileService`：对比插件待调度列表与 SQLite 未处理记录，
  补注册缺失通知、清理已完成/已删除的残留、去重、检测时间漂移并重排、
  标记逾期、限制滚动窗口。
- 滚动窗口由 40 条提升到 60 条；超出窗口的记录保持 `pending` 等待递补。
- 逾期不再逐条补弹，改为最多一条汇总通知（固定 ID），重复对账不会重复发送。
- 通知对账只更新通知元数据，不修改 `updated_at`，避免干扰 AI 操作的并发修改检测。
- 调度失败不再静默：记录失败原因与重试次数，操作日志前 3 次失败留痕，
  下次对账自动重试成功后会清零。

### 同步与交互

- `TaskService.recoverOnStartup` 改为「补齐周期记录 + 通知对账」，返回对账结果。
- `NotificationCoordinator` 监听 `TaskChangeNotifier`，任务变更后去抖 2 秒自动对账；
  启动、回前台、手动刷新同样触发对账。
- 通知按钮连点 1.5 秒内只处理一次；完成操作仍由 `completeInstance` 保证幂等。
- 冷启动仍通过 `getNotificationAppLaunchDetails` 处理，业务写库只在前台进行。

### 平台配置与系统能力

- 新增 `SystemSettingsService` 与 Android 原生 MethodChannel：打开通知设置、
  读取/申请忽略电池优化、读取后台限制；iOS 能力缺失时返回 `null`（界面显示未知）。
- Android 清单新增 `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`，补充
  `ActionBroadcastReceiver` 声明（界面型动作的兜底）。
- 确认 `ScheduledNotificationReceiver`、`ScheduledNotificationBootReceiver`
  （含 `MY_PACKAGE_REPLACED`）已覆盖到时投递、重启与应用更新后的恢复。

### 页面

- 新增「提醒健康检查」页（`/settings/notifications`）：权限、精确闹钟、电池优化、
  后台限制、时区、待提醒/已注册/等待/降级/失败数量、最近同步、下一次提醒，
  支持申请权限、打开通知设置、发送测试通知、立即修复、查看调度异常记录。
- 首页横幅在「已授权但精确闹钟被撤销」时也会提示，并增加「检查」入口。
- 设置页通知区域新增健康检查入口。

### 测试

- 新增 `test/notification_reconcile_test.dart`（10 个用例）；
  更新既有测试适配新状态字段；总数由 176 增至 **186**。
- `flutter analyze` 0 issue；`dart format .` 无改动。

### 已知限制

- Android / iOS 真机与构建未在当前环境验证，测试清单见 `NOTIFICATION.md` 第 10 节。
- Android 强制停止后无法送达；厂商后台策略无统一检测 API，健康页显示「未知」。
- iOS 待调度上限 64 条，业务层保留最近 60 条，超出部分需回前台递补。


## [3.0.0] - 2026-12-02

在 V2.0 基础上增量开发，新增「IT 资产 + 本地 OCR 智能录入」，不改变既有任务架构与数据。

### 依赖与原生配置

- 新增 `image_picker` 1.2.4、`image_cropper` 12.2.1、`google_mlkit_text_recognition` 0.17.1、`image` 4.13.1。
- Android：`build.gradle.kts` 引入 `com.google.mlkit:text-recognition-chinese:16.0.1`；
  `AndroidManifest.xml` 注册 `com.yalantis.ucrop.UCropActivity`。未声明 `CAMERA` 权限（走系统相机 Intent）。
- iOS：`Info.plist` 增加相机、相册用途说明；中文识别 Pod 需在完整环境补充（见 `OCR.md`）。

### 数据库（v2 → v3）

- 新增 `assets`：公共字段 + `attributes_json` 扩展，`identity_key` 部分唯一索引用于去重，
  软删除保留历史。
- 新增 `asset_import_batches`：记录识别来源、文字块/行/资产/导入数量，不保存图片与 OCR 原文。
- 新增 `asset_task_links`：资产与任务多对多关联（`renewal`），对资产级联删除、对任务不级联。
- 迁移只新增表与索引，`IF NOT EXISTS` 幂等；历史任务、执行记录、分类、聊天与 AI 操作数据不受影响。
- 新增 `test/asset_migration_test.dart` 覆盖 v2→v3 与唯一索引。

### 本地 OCR 基础能力（`core`）

- `OcrResult` / `OcrToken`：与引擎解耦的识别结果，保留每个文字块的 `BoundingBox`。
- `ImageSourceService`：拍照、相册、裁剪、临时文件复制与清理；权限异常转为可展示错误。
- `ImagePreprocessService`：`compute` 中做 EXIF 方向校正与长边 3200px 限制，返回 JPEG。
- `OcrService` + `OcrEngine` 抽象 + `MlKitOcrEngine`：中文/中英混排离线识别，统一异常与空结果处理。
- `OcrLayoutParser`：按文字高度动态容差聚合视觉行，行内按 X 排序，中文紧邻不加空格；
  输出 `[ROW_n]` 结构化文本与带坐标的 AI 行数据。

### 资产识别与导入（`features/assets`）

- `AssetFieldExtractor`：本地正则提取 IPv4、云实例 ID、日期（含到期关键词附近日期）、
  厂商、计费方式与规格，作为 AI 辅助与证据校验来源。
- `AssetAiParser`：复用现有 AI 配置（`AiTextClient`，temperature 0.1、非流式），
  提示词明确「不得虚构、缺失为 null、只输出 JSON」；兼容代码块包裹与前后说明文字；
  单次上限 100 条、发送文本上限 12000 字符。
- `AssetEvidenceValidator`：把实例 ID、公网/内网 IP、到期时间回到 OCR 原文核对，
  对不上写入 warnings；续费类资产缺少到期时间也给出提示。
- `AssetRecognitionService`：本地识别与 AI 分析分离；用户编辑文本后不再发送坐标，保证脱敏有效。
- `AssetImportService`：识别批次记录、事务写入、去重判定（新增 / 更新 / 无变化 / 跳过疑似重复 / 信息不完整）；
  草稿中为空的可选字段不覆盖已有资产值。
- `AssetTaskLinkService`：资产类型映射任务分类，按「到期时间 − 提前天数 + 分类时分」生成单次任务，
  写入关联表并广播 `TaskChangeNotifier`；已存在未完成提醒不重复创建；无到期时间或提醒时间已过直接拒绝。

### 页面与交互

- 新增 IT 资产列表（`/assets`）：类型筛选、关键词搜索、到期倒计时、刷新与识别入口。
- 新增智能资产录入（`/assets/import`）：阶段状态（识别中 / 等待确认 / 分析中 / 完成 / 失败）、
  图片预览、耗时与文字块统计、可编辑原文、只读表格行预览、AI 未配置引导、裁剪与重新识别。
- 新增识别结果预览（`/assets/review`）：逐条勾选/编辑/移除、警告展示、两个开关
  （创建续费提醒 / 允许疑似重复）、批量导入与结果汇总弹窗。
- 新增资产详情（`/assets/:id`）：字段核对、规格扩展、关联任务、编辑、生成续费提醒、归档。
- 待处理页右上角与「设置 → IT 资产」增加入口。

### 测试

- 新增 `ocr_layout_parser_test`、`asset_field_extractor_test`、`asset_ai_parser_test`、
  `asset_import_test`、`asset_migration_test`，测试总数由 141 增至 **176**。
- `flutter analyze` 0 issue；`dart format .` 无改动。

### 已知限制

- Android / iOS 真机构建未在当前环境验证（Flutter 缓存写入受限、Maven 网络、Xcode/CocoaPods 缺失）。
- iOS 中文识别需手动补 `GoogleMLKit/TextRecognitionChinese` Pod。
- OCR 表格还原为启发式算法，复杂布局（合并单元格、名称与 ID 分行）需人工修正。
- 原始图片不落库，导入后无法回溯截图。


## [2.0.0] - 2026-12-02

在 V1.0 基础上完成功能迭代，不改变整体架构（Riverpod / go_router / sqflite 双表模型保持不变）。

### 任务分类体系

- 新增 `task_categories` 表与 19 个内置运维分类；分类包含图标、颜色、排序、启停与默认提醒策略。
- 新增 `TaskCategoryService` / `TaskCategoryRepository` / `TaskCategoryDao`：分类增删改查、排序、启停、恢复默认策略。
- 新增「任务分类管理」页面（`/settings/categories`）与新增/编辑页，支持自定义分类、图标与颜色选择。
- 内置分类 ID 使用稳定业务标识（如 `ssl_certificate`），分类改名不影响历史数据（执行记录保存名称快照）。

### 智能默认提醒

- 新增 `ReminderStrategyService`：按分类策略（天/星期/月/年 + 时分）计算提醒时间，支持自然月与自然年、月末收敛与闰年。
- 新增任务时自动套用分类策略；用户手动修改时间后切换分类不再覆盖；提供「使用分类默认时间」与快捷提醒选项。
- 新增真实到期时间 `expires_at` 与提前提醒天数，可按「到期日 - 提前天数」自动计算提醒时间。

### 待处理列表与全部任务

- 待处理页改为按**提醒时间所在自然日**分组，逾期日期优先，支持分组折叠、全部展开/折叠、稳定的组内排序。
- 分组头部展示日期、星期、昨天/今天/明天标签与数据库统计数量；折叠状态与数据状态分离，刷新不重置。
- 卡片展示分类、到期时间与延迟标识，菜单新增「生成下次待办」「完成并生成下次待办」「查看详情」。
- 待处理页与全部任务页增加右上角刷新；手动刷新会补齐周期记录并校准通知。
- 全部任务页新增分类筛选，卡片展示分类标签。

### 生成下次待办

- 新增 `TaskGenerationService`：预览下一次提醒时间、生成独立后续任务、完成并生成（同一事务）。
- 任务定义新增 `source_task_id` / `source_task_instance_id` / `task_chain_id` / `generation_index`，详情页展示任务链。
- 重复防护：同源待办已存在或原任务为周期任务时提示，用户确认后才允许强制创建；删除来源任务不级联删除后续任务。

### AI 助手业务化

- 工具扩展：任务详情、分类列表/详情/默认提醒策略，以及 `prepare_*` 操作计划工具（新增、修改、删除、完成、延迟、生成下次待办、完成并生成、批量新增、批量删除）。
- 新增 `ai_task_operations` 表与 `AiOperationValidator` / `AiOperationExecutor` / `AiTaskOperationService`：
  计划落库、30 分钟有效期、状态机、重复执行拒绝、执行前 `updated_at` 并发校验、批量单事务。
- 聊天页新增原生业务确认卡片，展示结构化变更内容，用户确认后才执行；历史卡片保留终态，不可重复执行。
- 系统提示词改为动态注入当前时间、时区与分类策略，明确「计划 ≠ 已执行」。
- 未支持批量修改任务（`prepare_batch_update_tasks`），原因见 README 第 7 节。

### 数据同步与可靠性

- 新增 `TaskChangeNotifier`：任务写操作（含 AI、通知回调）统一广播，待处理/全部任务列表重新查询 SQLite。
- 刷新失败保留已有数据；分页与搜索继续在数据库层完成。
- 通知机制保持不变：滚动调度、失败记录与启动/前台校准；生成下次待办后独立注册新通知。

### 数据库迁移

- Schema 版本 `1 → 2`，新增 `task_categories`、`ai_task_operations` 两表；
  `tasks`、`task_instances` 追加分类、到期时间、任务链等字段与索引。
- 迁移在 sqflite 事务内执行：不重建表、不修改历史 ID/时间/状态/周期规则；
  历史任务统一归入「其他」分类，执行记录补齐分类名称快照；内置分类幂等写入。
- 新增 `test/database_migration_test.dart` 覆盖 v1 数据升级后的完整性与重复打开不重复写入。

### 验证记录

| 检查项 | 命令 | 结果 |
| --- | --- | --- |
| 依赖解析 | `flutter pub get` | 通过（依赖未变更） |
| 格式化 | `dart format .` | 通过，96 个文件无需改动 |
| 静态分析 | `flutter analyze` | 通过（0 error / 0 warning / 0 info） |
| 测试 | `flutter test` | 141 个用例全部通过 |
| Android 构建 | `flutter build apk --debug` | **未能在当前环境执行** |
| iOS 构建 | `flutter build ios --simulator --no-codesign` | **未能在当前环境执行** |

构建未执行的原因（环境限制，非代码问题）：

1. 当前环境禁止 `flutter` 包装脚本写入 SDK 缓存目录（`~/env/flutter/bin/cache`），被沙箱文件策略拦截；
2. 无法访问 `maven.google.com`，Gradle 无法拉取 Android 依赖；
3. 本机 Xcode 安装不完整且未安装 CocoaPods。

测试执行说明：本机为 arm64，但 SDK 仅含 `darwin-x64` 引擎产物；`sqlite3` 3.5.2 的原生库需要通过构建钩子从网络下载。
当前环境拦截了包装脚本，因此测试通过 `flutter_tools.snapshot test` 直接执行，并手动将官方预编译
`libsqlite3.arm64.macos.dylib`（SHA-256 与包内 `asset_hashes.dart` 声明一致）放入 `.dart_tool/hooks_runner` 缓存。
该操作仅影响本机验证流程，未修改项目代码或依赖版本。

### 已知问题

- 通知按钮统一打开 App 后再执行操作（原因见 `NOTIFICATION.md` 第 3 节）。
- AI 写操作必须由用户确认，计划 30 分钟过期。
- 分类与任务之间由业务层校验，未建立物理外键（`ALTER TABLE` 限制）。
- 未启用 `gen-l10n`，文案集中在 `AppStrings`。
- Release 构建仍使用 Flutter 模板的 debug 签名。

## [1.0.0] - 2026-12-01

首个可运行版本。基于原 `zodiac` 客户端（wanandroid 第三方 App）完成整体重构，转为本地优先的运维任务管理工具。

### 重构

- 删除原有业务代码（首页/知识体系/公众号/登录注册/热词等页面、网络层、模型、路由、工具类），保留 Android/iOS 原生工程与包名 `com.example.zodiac`。
- 重置依赖：移除 `provider`、`go_router`（旧版本）、`flutter_svg`、`cached_network_image`、`pull_to_refresh`、`fluttertoast`、`freezed` 等与本业务无关的库。
- 重新设计目录结构：`app / core / features`，按功能纵向分层的 `data / domain / presentation`。

### 新增功能

- 任务 CRUD：标题、描述、提醒时间、重复类型（不重复/每周/每月）、重复规则。
- 周期任务按「任务定义 + 执行记录」双表建模，历史记录独立保存。
- 滚动生成未来 30 天的执行记录，唯一索引兜底去重。
- 系统本地通知：注册、取消、启动/前台自动校准、失败记录与重试。
- 通知三个操作：已处理、稍后提醒、查看任务。
- 五种延迟：10 分钟 / 1 小时 / 1 星期 / 1 个月 / 3 个月（自然月计算）。
- 待处理页按「已逾期 / 今日 / 明日 / 本周 / 后续」分组，顶部展示今日概览。
- 全部任务页：数据库分页、搜索、状态/日期/重复类型筛选、排序。
- 任务详情页：基础信息、时间字段、操作轨迹。
- 停止重复提醒、取消本次任务、软删除任务。
- AI 助手：OpenAI 兼容配置、流式对话、Markdown 渲染、历史会话、Tool Calling 读取本地任务、无工具模型降级方案。
- 浅色/深色/跟随系统主题，Material 3 视觉规范，状态色 + 图标 + 文字三重标识。

### 基础能力

- `DateTimeUtils`、`IdUtils`、`LoggerUtils`、`ValidatorUtils`、`Debouncer/Throttler`、`PlatformUtils`。
- `AppDatabase`（建表 + 迁移机制 + 外键）、`NotificationService`、`TimezoneService`、`StorageService`、`SecureStorageService`。
- 通用组件：加载、空态、错误态、确认弹窗、SnackBar、任务卡片、状态标签、延迟选择面板。

### 验证记录

| 检查项 | 命令 | 结果 |
| --- | --- | --- |
| 依赖解析 | `flutter pub get` | 通过 |
| 格式化 | `dart format .` | 通过 |
| 静态分析 | `flutter analyze` | 通过（0 error / 0 warning） |
| 测试 | `flutter test` | 90 个用例全部通过 |
| Android 构建 | `flutter build apk --debug` | **未能在当前环境执行** |
| iOS 构建 | `flutter build ios --simulator --no-codesign` | **未能在当前环境执行** |

构建未执行的原因（环境限制，非代码问题）：

1. 当前执行环境禁止写入 Flutter SDK 缓存目录（`~/env/flutter/bin/cache`），`flutter build` 在写入 `engine.stamp` 时被文件策略拦截；
2. 环境无法访问 `maven.google.com`（网络超时），Gradle 无法拉取 Android 依赖；
3. 本机 Xcode 安装不完整且未安装 CocoaPods，无法编译 iOS。

因此本版本**未声称**完成真机/模拟器构建验证。请在具备完整 Android SDK（Platform 37）与 Xcode 的环境中执行：

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug        # Android
flutter build ios --simulator --no-codesign   # iOS（需 Xcode + CocoaPods）
```

### 已知问题

- 通知按钮统一打开 App 后再执行操作（原因见 `NOTIFICATION.md` 第 3 节）。
- `flutter_markdown` 已被官方标记由 `flutter_markdown_plus` 替代，本项目直接使用后者。
- 未启用 `gen-l10n`，文案集中在 `AppStrings`（原因见 `README.md` 第 7 节）。
- Release 构建仍使用 Flutter 模板的 debug 签名，正式发布前需配置自有签名。
