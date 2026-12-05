# 页面回归报告（V3.3.0）

## 0. 验证环境与结论口径

| 项目 | 状态 |
| --- | --- |
| `dart format .` | 已执行，无改动遗留 |
| `dart analyze`（Dart 3.12 / Flutter 3.44 静态分析） | **0 error / 0 warning / 0 info** |
| `flutter test`（内存 SQLite + 假通知服务） | **409 用例全部通过** |
| 真机 / 模拟器页面巡检 | **未执行**（本机无 Android/iOS 运行环境） |
| Android / iOS 构建 | **未执行**（缓存写入、maven/Xcode 依赖不可用） |

因此下表「结果」列只反映**静态分析 + 自动化测试 + 代码审查**的结论；
「实际运行」列标注为「否」的项目属于未验证，不能视为通过。

## 1. 底部导航（新增回归）

| 页面 | 路由 | 测试场景 | 结果 | 实际运行 |
| --- | --- | --- | --- | --- |
| 待办（默认） | `/pending` | 默认启动进入待办、Tab 顺序、下标与枚举一致 | 通过（`navigation_branding_test`） | 否 |
| 工作 | `/workspace` | 只渲染已添加工具、四列宫格、更多工具入口、空状态、编辑态 | 通过（`page_layout_test` 3 例） | 否 |
| 知识库 | `/knowledge` | 常用分类、快捷入口、最近编辑、空状态 | 通过（`page_layout_test` 2 例） | 否 |
| 快速切换 Tab / 返回键 | Shell | 代码审查：`StatefulShellRoute.indexedStack` 保留分支；`PopScope` 先关 AI 面板 | 无异常路径发现 | 否 |
| 通知点击跳转 | `/task/:id` | 参数缺失/记录已删除 → 提示「任务记录不存在或已被删除」 | 代码审查通过（`task_detail_page.dart`） | 否 |

## 2. 功能页面（含路由可达性校验）

`navigation_branding_test` 断言：`FeatureRegistry` 每个模块的 `route`（去 query 后）
都存在于 `RoutePath.registered`，模块 ID 唯一、名称/图标非空。下表全部页面的路由
均通过该断言；「实际运行」列统一为「否」。

### 2.1 待办与任务

| 页面 | 路由 | 关键场景 | 结果 |
| --- | --- | --- | --- |
| 待办首页 | `/pending` | 今日分组、逾期、折叠状态、加载更多、错误态重试 | 自动化逻辑覆盖（`pending_grouper/pending_page/task_service`）；新增「更多」菜单 |
| 新增任务 | `/task/new` | 校验标题/时间、创建后刷新 | 未变更；`task_service_test` 通过 |
| 任务详情 | `/task/:id` | 不存在记录、完成、延迟、取消、生成下次 | 不存在记录已提示；`task_generation_test` 通过 |
| 编辑任务 | `/task/:id/edit` | 提醒时间/周期变化重排未完成记录 | 未变更；`task_service_test` 覆盖 |
| 全部任务 | `/all` | 搜索、筛选、分页 | 未变更 |
| 任务日历 | `/calendar` | 月视图、日期跳转 | 未变更 |
| 任务分类管理 | `/settings/categories` | 内置分类不可删、停用、提醒策略 | `task_category_test` 通过 |
| 提醒健康检查 | `/settings/notifications` | 权限/精确闹钟/对账、异常态 | `notification_reconcile_test` 通过；异常文案改为兜底提示 |

### 2.2 资产与 OCR

| 页面 | 路由 | 关键场景 | 结果 |
| --- | --- | --- | --- |
| IT 资产 | `/assets` | 列表、搜索、到期提示 | 未变更；`asset_import_test` 通过 |
| 资产详情 | `/assets/:id` | 不存在/已归档、关联任务、MFA 关联 | 不存在资产已有提示 |
| 识别录入 | `/assets/import?source=camera|gallery` | 拍照、相册、裁剪、本地 OCR | 未变更（`OcrService` 依赖平台插件，未实机验证） |
| 识别复核 | `/assets/review` | 分批 AI 分析、去重、导入 | `asset_ai_*` / `asset_result_merger` 测试通过 |

### 2.3 MFA 与安全工具

| 页面 | 路由 | 关键场景 | 结果 |
| --- | --- | --- | --- |
| MFA 首页 | `/mfa` | 解锁、共享倒计时、敏感页隐藏 AI 入口 | `mfa_test` / `totp_test` 通过；生物识别与安全存储需真机 |
| MFA 新增/编辑 | `/mfa/add`、`/mfa/account/:id` | 扫码/相册/URI/手动、账号不存在 | 不存在账号已提示 |
| MFA 分类/备份 | `/mfa/categories`、`/mfa/backup` | 分类必填、加密备份与恢复 | `mfa_test` 通过 |
| 密码/哈希/二维码 | `/tools/password`、`/tools/hash`、`/tools/qr` | 空输入、非法输入、退出重进 | `toolbox_test` 通过（域逻辑） |
| JWT 解析 | `/tools/jwt` | 非法 token、敏感标记 | `toolbox_test` 通过 |

### 2.4 知识库

| 页面 | 路由 | 关键场景 | 结果 |
| --- | --- | --- | --- |
| 知识库首页 | `/knowledge` | 常用分类添加/移除、空状态、最近编辑 5 篇 | 通过（`page_layout_test`、`knowledge_shortcuts_test`） |
| 更多分类 | `/knowledge/categories/browse` | 搜索、默认折叠、添加/移除、进入详情 | 逻辑覆盖（`knowledge_shortcuts_test`）；UI 未实机运行 |
| 分类详情 | `/knowledge/category/:id` | 面包屑、直接子分类、文档分页/搜索/排序、新增 | 逻辑覆盖；空 ID/不存在分类有提示 |
| 草稿 | `/knowledge/drafts` | 列出草稿、继续编辑、删除 | 逻辑覆盖；编辑页支持指定草稿恢复 |
| 分类管理 | `/knowledge/categories` | 创建/改名/移动/停用/删除迁移 | `knowledge_base_test` 通过 |
| 文档列表/详情/编辑/版本 | `/knowledge/list`、`/knowledge/doc/:id` 等 | 检索、收藏、标签、附件、版本恢复 | `knowledge_base_test` 通过；不存在文档已提示 |
| 关联资产/任务 | 详情页内 | 关联与解除 | `knowledge_base_test` 通过 |

### 2.5 工具与设置

| 页面 | 路由 | 关键场景 | 结果 |
| --- | --- | --- | --- |
| 更多工具 | `/workspace/tools` | 搜索、分组、添加/移除、直接打开 | 通过（`page_layout_test` 2 例） |
| SSL 检测 | `/tools/ssl` | 到期/域名/信任链、无法获取显示「未知」 | `toolbox_test` 通过（DER 解析） |
| DNS/TCP/HTTP/子网 | `/tools/dns`、`tcp`、`http`、`subnet` | 非法输入、超时、取消 | `toolbox_test` 通过 |
| JSON/Base64/URL/UUID/时间戳/Cron/正则 | `/tools/*` | 空输入、非法输入、上限保护 | `toolbox_test` 通过 |
| 设置 | `/settings` | 主题、AI 配置、通知、备份入口、关于页品牌 | 品牌文案已更新；未实机运行 |
| AI 服务配置 | `/settings/ai` | Key 只存安全存储、测试连接 | `ai_assistant_test` / `openai_client_test` 通过 |
| 备份与恢复 | `/settings/backup` | 加密导出、合并恢复、失败回滚 | `backup_test` 通过 |
| AI 助手（悬浮） | `/assistant` + 全局悬浮 | 打开/收起、流式、停止、敏感页隐藏 | `ai_assistant_test` 通过；悬浮层交互未实机运行 |

## 3. 未实际运行的项目（不可视为通过）

1. 全部页面的真机点击巡检（含红屏/闪退观察）。
2. 通知点击跳转、精确闹钟授权、通知渠道显示名的系统侧效果。
3. MFA 生物识别解锁、安全存储读写在真机的行为。
4. OCR（ML Kit 中文模型）、拍照、裁剪、相册权限流程。
5. AI 流式响应在真实网络下的中断/限流表现。
6. Android 升级安装 / 全新安装、iOS 构建与签名。
7. 横竖屏切换、键盘遮挡、系统字体最大档位下的实际观感（仅用小屏 + 1.4x 字体的
   Widget 测试覆盖了溢出问题）。

## 4. 自动化用例清单（本次新增）

| 文件 | 用例数 | 覆盖 |
| --- | --- | --- |
| `test/workspace_shortcuts_test.dart` | 9 | 默认入口一次性初始化、继承、清空保持空、增删、重复拦截、排序、无效 ID、恢复默认、精简提示 |
| `test/knowledge_shortcuts_test.dart` | 13 | 默认常用分类、清空保持空、任意层级添加、重复拦截、聚合计数、排序、移除不影响数据、改名/移动、停用、删除级联、非法添加、最近编辑上限 |
| `test/schema_v6_migration_test.dart` | 4 | 全新安装建表、v5→v6 历史保留、外键级联、脚本幂等 |
| `test/navigation_branding_test.dart` | 10 | Tab 顺序/默认启动/越界回落、注册表路由可达、模块 ID 唯一、品牌文案、版本与库名 |
| `test/page_layout_test.dart` | 7 | 工作页/知识库首页/更多工具页渲染、空状态、小屏 + 字体放大不溢出 |
