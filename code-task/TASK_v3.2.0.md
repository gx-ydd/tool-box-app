# Flutter IT 运维管理 App V3.2.0 版本迭代开发需求

## 一、版本定位及开发目标

当前项目已经完成基础运维任务管理、IT 资产管理、OCR 本地文字识别、AI 资产分析及 AI 任务管理等功能的开发。

本次版本统一定位为：

- 版本号：V3.2.0
- 版本名称：运维工作台、安全工具箱及知识库
- 产品定位：本地优先的个人 AI 智能运维管理工具

本次迭代主要完成：

1. 重构 App 底部导航及首页工作台。
2. 新增虚拟 MFA 身份验证器。
3. 新增运维知识库及多级知识分类。
4. 将 AI 助手调整为全局悬浮入口。
5. 新增安全工具、网络工具及开发工具。
6. 完善 SSL 证书检测与资产联动。
7. 完善本地数据备份及恢复。
8. 完善工具收藏及最近使用功能。
9. 完善 SQLite 数据库结构及版本迁移。
10. 完善敏感数据保护及应用安全机制。

### 1.1 开发原则

- 必须基于当前项目进行增量开发。
- 禁止删除原有业务代码后重新初始化项目。
- 保留现有 Flutter、Riverpod、SQLite、Dio、Google ML Kit 及 OpenAI Compatible API 技术架构。
- 优先复用现有 Service、Repository、DAO、Provider、工具类及公共组件。
- 禁止重复实现已有功能。
- 禁止删除或清空现有数据库。
- 保留所有历史任务、资产、OCR 导入记录、聊天历史及 AI 配置。
- 除远程 AI 服务及必要网络诊断功能外，其他核心功能必须支持离线运行。
- 不引入独立后端服务，不增加强制注册及登录功能。
- 本次需要直接修改项目代码并完成实际开发，不要仅输出设计方案。
- 涉及安全功能时，优先保证安全性和数据可靠性，其次考虑交互便利性。

开发前必须检查现有项目的实际目录结构、数据库版本、表结构、依赖版本及实现情况。

本文中的表名、字段名、类名为目标设计。如果现有项目存在相同职责的实现，应通过兼容性迁移或扩展原有实现完成需求，不允许重复创建功能相同的数据表或服务。

---

## 二、App 主导航重构

### 2.1 底部导航

底部固定为三个 Tab：

| 序号 | 中文名称 | 英文名称 | 功能职责 |
|---|---|---|---|
| 1 | 工作台 | Workspace | 所有功能模块及快捷入口 |
| 2 | 待办 | Tasks | 当前待处理任务 |
| 3 | 知识库 | Knowledge | 运维知识及技术文档管理 |

AI 助手不再作为独立底部 Tab。

IT 资产及全部任务不再作为独立底部 Tab，调整至工作台功能入口。

### 2.2 导航要求

- 使用现有路由及状态管理框架。
- 切换 Tab 时保留页面滚动位置。
- 保留搜索及筛选状态。
- 保留待办日期分组展开折叠状态。
- 保留知识库当前分类及浏览位置。
- 支持系统返回键正确处理页面栈。
- 支持系统通知点击后直接进入对应任务详情。
- 支持通过资产、任务及知识库之间的关联关系进行页面跳转。
- 不允许切换 Tab 时重复初始化数据库或重复注册通知。

---

## 三、Tab 1：工作台

### 3.1 页面定位

工作台作为整个应用的首页及功能入口中心。

页面采用分组式宫格布局，将所有已有及新增功能模块集中展示。

工作台负责展示数据概览和功能入口，不直接承载复杂业务操作。

### 3.2 顶部区域

包含：

- 应用名称。
- 全局功能搜索。
- 设置按钮。
- 当前日期及星期。
- 可选的简洁问候信息。

右上角设置按钮进入统一应用设置页面。

### 3.3 运维概览

展示以下实时统计：

- 今日待处理任务数量。
- 已逾期任务数量。
- IT 资产总数。
- 未来30天即将到期资产数量。

点击统计卡片进入对应业务列表，并自动应用相关筛选条件。

统计数据必须来源于真实 SQLite 数据，不允许使用静态假数据。

### 3.4 常用功能

展示用户收藏的功能及最近使用的工具。

要求：

- 默认最多展示8个收藏功能。
- 支持长按添加或取消收藏。
- 支持拖动调整收藏顺序。
- 支持最近使用记录。
- 不保存工具的敏感输入内容。
- MFA 入口可以被收藏，但不得在工作台显示真实动态验证码。

### 3.5 运维管理功能分组

包括：

- IT 资产管理。
- 全部任务。
- 新增运维任务。
- OCR 智能识图。
- 资产智能导入。
- 运维日历。
- 任务分类管理。
- 提醒健康检查。
- 数据备份与恢复。

已有功能直接复用现有页面。

运维日历提供月视图及指定日期任务查询功能，点击日期查看当天运维任务。

### 3.6 安全工具分组

包括：

- 虚拟 MFA 身份验证器。
- 安全随机密码生成器。
- 哈希计算。
- 二维码生成及扫描。

### 3.7 网络工具分组

包括：

- SSL/TLS 证书检测。
- DNS 查询。
- TCP 端口连通性检测。
- HTTP 状态检测。
- IP 子网计算。

Ping、Traceroute、SSH、SFTP 预留模块扩展能力，本次不强制实现。

### 3.8 开发工具分组

包括：

- JSON 格式化及校验。
- Base64 编解码。
- URL 编解码。
- UUID 生成。
- Unix 时间戳转换。
- Cron 表达式解析。
- JWT 内容解析。
- 正则表达式测试。

### 3.9 工作台模块注册机制

新增统一的 FeatureRegistry 或 ToolRegistry。

每个模块定义：

- moduleId：模块唯一标识。
- name：模块名称。
- description：模块说明。
- iconKey：图标标识。
- groupId：所属功能分组。
- route：模块路由。
- sortOrder：默认排序。
- requiresNetwork：是否需要网络。
- requiresAuthentication：是否需要身份验证。
- isSensitive：是否属于敏感模块。
- supportsFavorite：是否允许收藏。
- isEnabled：是否启用。

模块基础定义优先通过代码注册，不需要将全部路由和图标配置重复保存至 SQLite。

用户收藏、排序及显示偏好保存至数据库。

不得为每增加一个工具修改整个工作台页面。

---

## 四、Tab 2：当前待办

### 4.1 页面定位

第二个 Tab 专门展示所有尚未处理的运维任务。

包括：

- 已逾期任务。
- 今日待办。
- 明日待办。
- 本周待办。
- 未来待办。
- 已延迟但尚未完成的任务。

已完成及已取消任务不在当前待办页面中展示。

### 4.2 页面交互

页面顶部包含：

- 当前待办标题。
- 搜索按钮。
- 筛选按钮。
- 刷新按钮。
- 新增任务入口。

支持：

- 按自然日分组。
- 日期升序排序。
- 逾期任务优先展示。
- 日期分组展开及折叠。
- 全部展开及全部折叠。
- 根据任务分类筛选。
- 根据关联资产筛选。
- 下拉刷新。
- 分页加载。
- 保留滚动位置及分组状态。

继续沿用原有任务状态、周期任务、延迟提醒及通知调度逻辑。

### 4.3 任务操作

保留以下操作：

- 查看任务详情。
- 编辑任务。
- 标记完成。
- 稍后提醒。
- 生成下次待办。
- 完成并生成下次待办。
- 删除或取消任务。
- 查看关联资产。
- 查看关联知识库文档。

### 4.4 全部任务入口

原有全部任务页面迁移至工作台。

待办页面右上角更多菜单中也可以提供「全部任务」快捷入口。

全部任务继续使用原有 SQLite 分页、历史记录、搜索及筛选机制。

---

## 五、Tab 3：运维知识库

### 5.1 功能定位

新增完整的个人运维知识库，用于记录和管理长期积累的技术知识、常用命令、操作流程、故障案例及技术文档。

知识库需要具备：

- 多级知识分类。
- 标签管理。
- Markdown 文档。
- 代码块及命令片段。
- 全文搜索。
- 收藏及置顶。
- 最近阅读。
- 本地附件。
- 文档版本记录。
- 关联 IT 资产。
- 关联运维任务。
- AI 知识检索及辅助总结。

### 5.2 内置知识分类

系统初始化时预置以下一级分类及建议二级分类。

| 一级分类 | 二级分类 |
|---|---|
| Linux 运维 | 系统管理、文件权限、磁盘管理、进程管理、Shell 脚本 |
| Docker | 镜像管理、容器管理、Docker Compose、故障排查 |
| Kubernetes | Pod、Deployment、Service、Ingress、集群维护 |
| 数据库 | MySQL、PostgreSQL、Redis、MongoDB、SQLite |
| Web 服务 | Nginx、Apache、HTTPS、反向代理 |
| 云计算 | 阿里云、腾讯云、华为云、AWS、Azure |
| 网络技术 | DNS、TCP/IP、防火墙、路由、负载均衡 |
| 安全运维 | SSL证书、MFA、权限管理、漏洞修复、安全加固 |
| CI/CD | Git、GitHub Actions、Jenkins、GitLab CI |
| 监控告警 | Prometheus、Grafana、Zabbix、日志分析 |
| 备份与灾备 | 数据备份、数据恢复、容灾演练 |
| 开发技术 | Java、Python、Go、Dart、Flutter |
| 故障案例 | 生产故障、数据库故障、网络故障、服务异常 |
| 运维规范 | 巡检规范、部署规范、应急流程、操作手册 |
| 其他 | 用户自定义知识内容 |

支持用户新增、修改、移动、排序、停用分类。

分类使用父子节点结构实现，不允许通过写死的一级、二级字段限制扩展能力。

UI 默认最多支持5级分类。

必须阻止分类循环引用以及将父分类移动到自己的子分类下。

删除包含文档或子分类的分类时，应提示用户选择迁移至其他分类或其他安全处理方式，不得静默删除知识文档。

### 5.3 知识库首页

页面顶部展示：

- 知识库标题。
- 全局知识搜索。
- 新增文档按钮。
- 分类管理入口。
- 刷新按钮。

快捷入口包括：

- 全部知识。
- 我的收藏。
- 最近阅读。
- 最近编辑。
- 未归类知识。

分类列表展示：

- 分类名称。
- 分类图标。
- 子分类数量。
- 文档数量。
- 展开或进入分类按钮。

支持列表模式与分类宫格模式。

### 5.4 知识文档类型

支持以下文档类型：

- note：普通笔记。
- command：常用命令。
- script：脚本。
- runbook：运维操作手册。
- incident：故障案例。
- tutorial：技术教程。
- reference：参考资料。
- checklist：检查清单。

文档类型与知识分类相互独立。

例如：

一篇 Nginx 配置检查命令可以归类至 Web 服务/Nginx，文档类型为 command。

### 5.5 文档编辑器

支持：

- 文档标题。
- 所属知识分类。
- 文档类型。
- 内容摘要。
- Markdown 正文。
- 标签。
- 代码语言。
- 命令片段。
- 附件。
- 关联资产。
- 关联任务。
- 是否收藏。
- 是否置顶。

Markdown 渲染支持：

- 标题。
- 段落。
- 表格。
- 引用。
- 无序及有序列表。
- 任务清单。
- 代码块。
- 本地图片。
- 链接。

提供编辑及预览模式。

代码块支持一键复制。

自动保存草稿，防止用户意外退出导致数据丢失。

禁止自动执行知识库中保存的命令和脚本。

Markdown 内容中的 HTML、链接及远程图片需要进行安全处理，不允许执行任意脚本。

### 5.6 故障案例文档

当文档类型为 incident 时，提供结构化编辑模板：

- 故障标题。
- 故障发生时间。
- 影响范围。
- 故障现象。
- 排查过程。
- 根本原因。
- 解决方案。
- 恢复时间。
- 后续优化措施。
- 关联资产。
- 关联运维任务。

结构化字段可以通过扩展 JSON 保存，同时生成可阅读的 Markdown 正文。

### 5.7 运维操作手册

当文档类型为 runbook 时，提供：

- 操作目的。
- 适用环境。
- 前置条件。
- 操作步骤。
- 验证方式。
- 风险说明。
- 回滚方案。
- 相关命令。

操作手册支持创建后续运维待办。

### 5.8 知识库搜索

支持：

- 标题搜索。
- 正文搜索。
- 摘要搜索。
- 标签搜索。
- 分类筛选。
- 文档类型筛选。
- 收藏筛选。
- 更新时间排序。
- 阅读时间排序。

优先检查当前 SQLite 环境是否支持 FTS5。

如果支持，建立全文搜索索引。

如果不支持，使用参数化 LIKE 查询作为降级方案。

中文搜索需要考虑分词或子串匹配能力，不允许直接假设默认英文 tokenizer 可以满足所有中文检索需求。

所有列表支持分页。

### 5.9 知识版本管理

每次用户正式保存发生实质内容变化时，生成新的知识文档版本。

支持：

- 查看历史版本。
- 查看版本创建时间。
- 查看版本修改说明。
- 比较历史内容。
- 恢复至指定版本。

恢复历史版本时创建一个新版本，不覆盖或删除原版本。

自动保存草稿不生成大量正式历史版本。

默认保留最近20个正式版本，可由用户设置。

### 5.10 AI 知识库能力

AI 助手支持：

- 查询知识分类。
- 搜索知识文档。
- 获取指定文档内容。
- 总结运维知识。
- 根据故障描述检索相关案例。
- 根据需求查找常用命令。
- 根据现有文档生成操作手册。
- 新增知识文档。
- 更新知识文档。
- 将 AI 对话结果保存为知识文档。

AI 写入知识库必须通过用户确认。

AI 不允许直接执行文档中的命令。

AI 查询知识库时仅检索与当前问题相关的内容，禁止发送整个知识库数据库。

用户可以将指定知识文档标记为「禁止 AI 读取」。

AI 查询服务必须在数据库查询层及业务层共同执行访问过滤。

---

## 六、全局悬浮 AI 助手

### 6.1 功能定位

取消原有独立 AI 底部 Tab。

新增全局 AI Assistant Floating Widget。

AI 悬浮入口默认位于页面右下侧，允许用户拖动位置，并支持吸附至屏幕边缘。

### 6.2 悬浮入口交互

支持：

- 点击打开 AI 对话窗口。
- 再次点击收起。
- 拖动调整位置。
- 最小化为小圆形图标。
- 新消息或生成完成状态提示。
- 切换全屏聊天页面。
- 继续当前对话。
- 新建对话。
- 查看历史会话。
- 进入 AI 设置。

悬浮窗口采用 App 内部 Overlay 或全局 Stack 实现。

不申请 Android 系统级悬浮窗权限。

不允许在其他 App 上方显示 AI 悬浮窗。

### 6.3 AI 聊天窗口

默认以半屏或约75%屏幕高度的弹层展示。

支持：

- 拖动扩大或缩小。
- 切换全屏。
- 流式输出。
- Markdown 渲染。
- 代码复制。
- 停止生成。
- 消息重试。
- 原生业务确认卡片。
- 保存回答至知识库。
- 从回答中创建运维任务。

关闭悬浮窗口后保留当前会话状态。

根据现有网络请求管理策略，允许已经开始的 AI 请求继续运行，但用户应可以明确取消。

### 6.4 页面上下文感知

AI 助手可以感知当前页面类型，但不能未经允许读取所有页面数据。

例如：

在任务详情页面：

- 帮我分析这个任务。
- 将这个任务延迟一周。
- 生成相关操作步骤。

在资产详情页面：

- 这个服务器需要安排哪些巡检任务？
- 根据当前资产创建续费任务。
- 总结这个资产的历史维护记录。

在知识库页面：

- 帮我总结当前文档。
- 根据这篇文档生成运维检查清单。
- 搜索与当前故障相关的其他知识。

页面上下文只传递必要的业务对象 ID，由本地查询服务按需获取允许发送的数据。

### 6.5 AI 安全隔离

以下页面必须自动隐藏 AI 悬浮入口，并禁止自动采集页面上下文：

- MFA 验证器。
- MFA 二维码导入页面。
- MFA 加密备份页面。
- MFA 身份验证页面。
- 密码生成器。
- 敏感二维码处理页面。
- JWT 等可能包含认证信息的工具页面。
- API Key 配置页面。
- 安全存储设置页面。

AI 不允许读取：

- MFA Secret Key。
- MFA 动态验证码。
- MFA otpauth URI。
- 备份密码。
- 用户生成的随机密码。
- 安全存储加密密钥。
- 云平台访问凭证。
- SSH 私钥。
- 被标记为禁止 AI 读取的知识文档。

禁止通过截图、OCR、页面上下文、数据库查询工具等方式绕过敏感信息隔离。

在普通 OCR 导入流程中发现 MFA 二维码、密钥或其他认证凭证时，应阻止敏感字段发送至 AI，并引导用户进行本地安全处理。

### 6.6 AI 工具扩展

保留原有任务及资产工具，新增知识库查询工具：

- get_knowledge_categories
- search_knowledge
- get_knowledge_document
- get_related_knowledge
- get_asset_related_knowledge
- get_task_related_knowledge

新增写入预览工具：

- prepare_create_knowledge
- prepare_update_knowledge
- prepare_delete_knowledge
- prepare_create_task_from_knowledge
- prepare_link_knowledge_to_asset
- prepare_link_knowledge_to_task

继续使用现有 AI 操作计划及用户确认机制。

所有写入类操作必须通过本地业务服务执行。

禁止 AI 直接生成 SQL 操作数据库。

---

## 七、虚拟 MFA 身份验证器

### 7.1 功能定位

实现标准 TOTP 身份验证器，兼容常见采用标准 TOTP 协议的平台。

主要面向：

- 阿里云。
- 腾讯云。
- 华为云。
- AWS。
- GitHub。
- GitLab。
- Google。
- 堡垒机。
- 自建业务系统。
- 其他标准 TOTP 服务。

本版本只实现标准 TOTP 动态验证码，不实现厂商专有推送认证、Passkey 或短信验证码接收。

### 7.2 账号录入方式

支持：

1. 摄像头扫描 MFA 二维码。
2. 从本地相册识别二维码。
3. 粘贴标准 otpauth URI。
4. 手动输入 Base32 Secret Key。
5. 从本应用加密备份文件恢复。

使用本地二维码识别库，不通过 OCR 解析二维码，不发送至 AI。

对于不支持的迁移二维码协议，应明确提示，不允许按普通 TOTP URI 错误解析。

### 7.3 MFA 账号参数

支持：

- issuer：发行方。
- account_name：账号名称。
- display_name：自定义显示名称。
- secret：Base32 密钥。
- algorithm：SHA1、SHA256、SHA512。
- digits：6位或8位。
- period：验证码有效周期。
- category：账号分类。
- icon_key：图标。
- is_favorite：是否收藏。
- sort_order：排序。

默认：

- algorithm = SHA1。
- digits = 6。
- period = 30秒。

根据二维码中的合法参数覆盖默认值。

必须使用 RFC 6238 标准实现。

通过标准测试向量验证验证码正确性。

### 7.4 MFA 页面

顶部包含：

- 身份验证器标题。
- 搜索按钮。
- 新增账号按钮。
- 设置按钮。

账号列表展示：

- 服务商图标。
- 服务商名称。
- 账号名称。
- 当前动态验证码。
- 剩余有效时间。
- 倒计时进度。
- 收藏状态。

支持：

- 点击复制验证码。
- 长按进入账号操作菜单。
- 编辑账号信息。
- 删除账号。
- 移动分类。
- 调整排序。
- 收藏账号。

使用单个共享 Timer 更新倒计时。

验证码必须根据设备当前真实 Unix 时间重新计算。

禁止通过递增计数器模拟实际 TOTP 时间。

App 恢复前台时立即重新计算验证码。

### 7.5 MFA 分类

默认分类：

- 云平台。
- 代码托管。
- 生产环境。
- 测试环境。
- 企业系统。
- 个人账号。
- 其他。

支持用户自定义分类、修改名称及排序。

### 7.6 MFA 安全保护

MFA 密钥必须与普通业务数据库隔离。

采用平台安全存储能力保存密钥。

SQLite 仅保存账号元数据及密钥引用 ID。

要求：

- 进入 MFA 页面时进行本地身份验证。
- 支持指纹、Face ID 或设备凭证。
- App 进入后台后立即锁定 MFA。
- 支持配置前台空闲自动锁定时间。
- 支持默认隐藏验证码。
- Android 敏感页面启用截图保护。
- iOS 敏感页面启用后台预览遮挡。
- 明确说明 iOS 截图保护存在平台限制。
- 复制验证码时标记为敏感剪贴板内容（平台支持时）。
- 在平台允许的情况下清理本应用写入且尚未被替换的剪贴板内容。
- 不允许覆盖用户之后主动复制的其他内容。
- 不记录任何密钥及动态验证码日志。

本地身份验证不能仅依赖 UI 状态控制。

密钥读取服务必须检查当前有效解锁会话。

安全存储及本地身份验证需要尽可能结合平台硬件保护能力，不能将简单的指纹弹窗等同于密钥已获得硬件级访问保护。

### 7.7 MFA 与 IT 资产关联

一个 MFA 账号可以关联多个 IT 资产。

一个 IT 资产也可以关联多个 MFA 账号。

仅保存内部关联 ID。

不允许将密钥或动态验证码写入资产数据。

从资产详情进入关联 MFA 账号时，仍然需要进行身份验证。

删除资产不得级联删除 MFA 账号。

删除 MFA 账号时，应清理关联关系，并提示用户删除本地验证码不会自动解除远程平台的 MFA 绑定。

---

## 八、SSL 证书检测

### 8.1 功能要求

用户输入域名及可选端口后，主动连接目标 TLS 服务，检测证书信息。

默认端口443。

展示：

- 检测域名。
- 实际连接地址。
- 证书 Subject。
- 证书 Common Name。
- SAN 域名。
- 证书签发机构。
- 序列号。
- SHA256 指纹。
- 生效时间。
- 到期时间。
- 剩余有效天数。
- 域名匹配状态。
- 信任校验状态。
- 证书有效状态。
- 检测时间。
- 网络耗时。
- 可获取的 TLS 协议及证书链信息。

无法通过当前平台 API 获取的字段返回 null，并显示未知，不得虚构检测结果。

### 8.2 技术要求

- 正确处理 SNI。
- 正确处理域名解析。
- 正确处理证书链校验。
- 正确处理域名不匹配。
- 正确处理自签名证书。
- 正确处理过期证书。
- 支持连接超时及取消检测。
- 不允许关闭应用全局 TLS 校验。
- 读取无效证书时使用独立诊断连接，不携带业务认证凭证。

### 8.3 资产联动

检测完成后支持：

- 创建 SSL 证书资产。
- 关联已有 SSL 证书资产。
- 更新实际到期时间。
- 创建证书更换待办。
- 更新已有续期提醒。
- 查看历史检测记录。
- 比较证书指纹变化。

默认提前7天提醒，允许用户手动调整。

重复检测时不得重复创建相同资产和相同续期任务。

证书更新后保留之前的检测历史。

不允许依赖 Flutter 常驻后台进程进行长期定时网络检测。

---

## 九、常用工具模块

### 9.1 安全工具

密码生成器：

- 使用密码学安全随机数。
- 支持自定义密码长度。
- 支持大小写字母、数字及特殊字符。
- 支持排除易混淆字符。
- 支持批量生成。
- 支持结果复制。
- 不保存生成历史。

哈希计算：

- MD5。
- SHA1。
- SHA256。
- SHA512。
- 支持文本及本地文件。
- 大文件采用流式读取。
- MD5 和 SHA1 仅用于兼容性及普通校验，不作为密码存储算法。

二维码工具：

- 文本二维码生成。
- URL 二维码生成。
- 本地二维码扫描。
- 本地图片二维码识别。
- 对 MFA URI 自动进行敏感类型识别并引导至 MFA 模块。
- 禁止将敏感二维码内容发送给 AI。

### 9.2 网络工具

DNS 查询：

- A。
- AAAA。
- CNAME。
- MX。
- TXT。
- NS。
- 查询耗时。
- 自定义 DNS 服务配置。
- 明确显示实际查询方式及服务端。

TCP 端口检测：

- 用户指定目标地址及端口。
- 检测 TCP 连接是否成功。
- 显示连接耗时及错误原因。
- 不实现大规模自动化端口扫描。

HTTP 检测：

- GET、HEAD。
- HTTP 状态码。
- 响应时间。
- 响应头。
- 重定向信息。
- TLS 校验状态。
- 超时及取消。
- 响应体大小限制。
- 敏感认证头脱敏。

IP 子网计算：

- IPv4 地址。
- CIDR。
- 子网掩码。
- 网络地址。
- 广播地址。
- 可用地址范围。
- 地址数量。
- 正确处理 /31 和 /32 的特殊语义。

### 9.3 开发工具

JSON 格式化：

- 格式化。
- 压缩。
- 合法性校验。
- 错误位置提示。

Base64：

- 编码。
- 解码。
- 标准 Base64。
- Base64URL。
- UTF-8 支持。

URL 编解码：

- 完整 URL 与 URL 组件模式。
- 正确处理中文及特殊字符。

UUID：

- UUID v4。
- 支持批量生成。
- 使用可靠的随机数实现。

时间戳转换：

- 秒级 Unix 时间戳。
- 毫秒级 Unix 时间戳。
- 本地时间。
- UTC 时间。
- 时区转换。

Cron：

- 明确支持的 Cron 表达式格式。
- 标准五字段格式优先。
- 展示表达式含义。
- 计算未来执行时间。
- 支持时区选择。
- 不允许将不兼容的 Quartz 表达式静默按普通 Cron 处理。

JWT：

- Header 解码。
- Payload 解码。
- exp、iat、nbf 时间解析。
- 明确提示解码不代表签名验证通过。
- 默认不保存历史。
- 禁止发送给 AI。

正则工具：

- 正则表达式输入。
- 测试文本输入。
- 匹配结果。
- 捕获组。
- 匹配位置。
- 输入大小限制。
- 避免复杂正则长时间阻塞 UI。

所有工具支持清空输入、复制结果及异常处理。

敏感工具默认不记录输入、输出及历史内容。

---

## 十、SQLite 数据库总体设计

### 10.1 通用字段规范

所有新增业务表采用统一规范：

| 数据类型 | 使用约定 |
|---|---|
| TEXT | UUID、名称、字符串、JSON |
| INTEGER | 整数、布尔值、UTC时间戳 |
| REAL | 必要的小数及耗时 |
| BLOB | 确实需要的二进制数据 |

统一要求：

- 主键优先使用 UUID 字符串。
- 时间字段使用 UTC Unix 毫秒时间戳。
- UI 展示时转换为本地时区。
- 布尔类型使用 INTEGER，0代表false，1代表true。
- 布尔字段添加 CHECK 约束。
- 状态字段使用稳定英文业务标识。
- JSON 字段在 Dart 业务层进行结构及大小校验。
- 所有 SQL 查询使用参数绑定。
- 每个数据库连接启用 PRAGMA foreign_keys = ON。
- 建立必要外键及索引。
- 核心业务写入使用事务。
- 敏感数据不得明文保存至 SQLite。

以下字段定义为目标结构，实际实施时必须先检查现有表结构，不能盲目执行 ALTER TABLE 或覆盖已有字段。

---

## 十一、新增数据库表详细定义

### 11.1 mfa_categories：MFA 分类表

用途：管理 MFA 账号分类。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 分类ID |
| name | TEXT | NOT NULL | 分类名称 |
| normalized_name | TEXT | NOT NULL, UNIQUE | 规范化分类名称 |
| description | TEXT | NULL | 分类说明 |
| icon_key | TEXT | NULL | 图标标识 |
| color | TEXT | NULL | 分类颜色 |
| sort_order | INTEGER | NOT NULL DEFAULT 0 | 排序 |
| is_system | INTEGER | NOT NULL DEFAULT 0 | 是否内置分类 |
| is_enabled | INTEGER | NOT NULL DEFAULT 1 | 是否启用 |
| created_at | INTEGER | NOT NULL | 创建时间 |
| updated_at | INTEGER | NOT NULL | 更新时间 |

索引：

- idx_mfa_categories_sort：is_enabled, sort_order。

初始化内置分类时使用稳定 ID，并保证重复初始化不会生成重复数据。

「其他」分类必须保留，不能停用。

### 11.2 mfa_accounts：MFA 账号表

用途：保存 MFA 非密钥元数据。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | MFA账号ID |
| category_id | TEXT | NOT NULL, FK | MFA分类ID |
| issuer | TEXT | NOT NULL DEFAULT '' | 发行方 |
| account_name | TEXT | NOT NULL | 账号名称 |
| display_name | TEXT | NOT NULL | 显示名称 |
| secret_ref | TEXT | NOT NULL, UNIQUE | 安全存储引用 |
| otp_type | TEXT | NOT NULL DEFAULT 'totp' | OTP类型 |
| algorithm | TEXT | NOT NULL DEFAULT 'SHA1' | 哈希算法 |
| digits | INTEGER | NOT NULL DEFAULT 6 | 验证码位数 |
| period_seconds | INTEGER | NOT NULL DEFAULT 30 | 验证码周期 |
| icon_key | TEXT | NULL | 图标标识 |
| color | TEXT | NULL | 显示颜色 |
| notes | TEXT | NULL | 非敏感备注 |
| is_favorite | INTEGER | NOT NULL DEFAULT 0 | 是否收藏 |
| sort_order | INTEGER | NOT NULL DEFAULT 0 | 排序 |
| source_type | TEXT | NOT NULL DEFAULT 'manual' | 导入来源 |
| storage_status | TEXT | NOT NULL DEFAULT 'pending' | 安全存储状态 |
| last_used_at | INTEGER | NULL | 最后使用时间 |
| created_at | INTEGER | NOT NULL | 创建时间 |
| updated_at | INTEGER | NOT NULL | 更新时间 |

外键：

- category_id → mfa_categories.id，ON DELETE RESTRICT。

约束：

- otp_type 本版本仅允许 totp。
- algorithm 允许 SHA1、SHA256、SHA512。
- digits 允许6或8。
- period_seconds 必须是业务支持范围内的正整数。
- secret_ref 必须唯一。
- account_name 不允许为空字符串。

source_type 可选值：

- manual
- camera_qr
- gallery_qr
- uri_import
- encrypted_backup

storage_status 可选值：

- pending
- active
- missing
- deleting
- error

索引：

- idx_mfa_accounts_category：category_id, sort_order。
- idx_mfa_accounts_favorite：is_favorite, sort_order。
- idx_mfa_accounts_issuer：issuer。
- idx_mfa_accounts_last_used：last_used_at。

特别要求：

不设置 issuer + account_name 的强制唯一约束，因为同一服务及账号可能存在多个不同的合法 MFA 密钥。

重复检测应在解锁后的本地安全模块中，根据密钥及算法参数进行比较。

禁止新增以下字段：

- secret
- secret_key
- otp_code
- raw_otpauth_uri
- qr_content

禁止以任何明文形式保存 MFA 密钥及验证码。

### 11.3 asset_mfa_relations：资产与 MFA 关联表

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 关联ID |
| asset_id | TEXT | NOT NULL, FK | IT资产ID |
| mfa_account_id | TEXT | NOT NULL, FK | MFA账号ID |
| relation_type | TEXT | NOT NULL DEFAULT 'login' | 关联类型 |
| description | TEXT | NULL | 非敏感关联说明 |
| created_at | INTEGER | NOT NULL | 创建时间 |
| updated_at | INTEGER | NOT NULL | 更新时间 |

外键：

- asset_id → assets.id，ON DELETE CASCADE。
- mfa_account_id → mfa_accounts.id，ON DELETE CASCADE。

唯一约束：

- UNIQUE(asset_id, mfa_account_id)。

relation_type：

- login
- administrator
- cloud_account
- maintenance
- other

索引：

- idx_asset_mfa_asset：asset_id。
- idx_asset_mfa_account：mfa_account_id。

AI 资产查询 DTO 必须排除 MFA 关联详情，不允许通过普通资产工具反向获取 MFA 账号数据。

### 11.4 knowledge_categories：知识分类表

采用邻接表结构管理多级分类。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 分类ID |
| parent_id | TEXT | NULL, FK | 父分类ID |
| name | TEXT | NOT NULL | 分类名称 |
| normalized_name | TEXT | NOT NULL | 规范化名称 |
| description | TEXT | NULL | 分类说明 |
| icon_key | TEXT | NULL | 分类图标 |
| color | TEXT | NULL | 分类颜色 |
| sort_order | INTEGER | NOT NULL DEFAULT 0 | 同级排序 |
| is_system | INTEGER | NOT NULL DEFAULT 0 | 是否内置分类 |
| is_enabled | INTEGER | NOT NULL DEFAULT 1 | 是否启用 |
| created_at | INTEGER | NOT NULL | 创建时间 |
| updated_at | INTEGER | NOT NULL | 更新时间 |

外键：

- parent_id → knowledge_categories.id。
- ON DELETE RESTRICT。

唯一约束：

- 同一父分类下 normalized_name 唯一。
- 根分类名称使用独立的部分唯一索引保证唯一。
- 注意 SQLite UNIQUE 对 NULL 的处理，不允许产生重复根分类。

索引：

- idx_knowledge_categories_parent：parent_id, sort_order。
- idx_knowledge_categories_enabled：is_enabled。

业务约束：

- parent_id 不允许等于自身ID。
- 不允许形成循环引用。
- 分类深度由业务层校验。
- 默认最多5级。
- 「其他」为固定兜底分类。
- 文档数量通过聚合查询获得，不持久化容易失真的计数字段。

### 11.5 knowledge_documents：知识文档主表

用途：保存知识文档当前正式版本。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 文档ID |
| category_id | TEXT | NOT NULL, FK | 所属分类 |
| title | TEXT | NOT NULL | 文档标题 |
| summary | TEXT | NULL | 文档摘要 |
| content | TEXT | NOT NULL DEFAULT '' | Markdown正文 |
| document_type | TEXT | NOT NULL DEFAULT 'note' | 文档类型 |
| content_format | TEXT | NOT NULL DEFAULT 'markdown' | 内容格式 |
| code_language | TEXT | NULL | 主要代码语言 |
| metadata_json | TEXT | NOT NULL DEFAULT '{}' | 扩展业务字段 |
| source_type | TEXT | NOT NULL DEFAULT 'manual' | 创建来源 |
| source_session_id | TEXT | NULL | 来源AI会话ID |
| source_message_id | TEXT | NULL | 来源AI消息ID |
| source_url | TEXT | NULL | 外部参考链接 |
| revision | INTEGER | NOT NULL DEFAULT 1 | 当前版本号 |
| content_hash | TEXT | NULL | 内容SHA256摘要 |
| is_favorite | INTEGER | NOT NULL DEFAULT 0 | 是否收藏 |
| is_pinned | INTEGER | NOT NULL DEFAULT 0 | 是否置顶 |
| ai_access_enabled | INTEGER | NOT NULL DEFAULT 0 | 是否允许AI读取 |
| is_archived | INTEGER | NOT NULL DEFAULT 0 | 是否归档 |
| sort_order | INTEGER | NOT NULL DEFAULT 0 | 自定义排序 |
| view_count | INTEGER | NOT NULL DEFAULT 0 | 阅读次数 |
| last_viewed_at | INTEGER | NULL | 最后阅读时间 |
| created_at | INTEGER | NOT NULL | 创建时间 |
| updated_at | INTEGER | NOT NULL | 更新时间 |
| deleted_at | INTEGER | NULL | 软删除时间 |

外键：

- category_id → knowledge_categories.id。
- ON DELETE RESTRICT。

document_type：

- note
- command
- script
- runbook
- incident
- tutorial
- reference
- checklist

source_type：

- manual
- ai_generated
- ai_message
- markdown_import
- text_import
- restored_backup

索引：

- idx_knowledge_documents_category：category_id, deleted_at, updated_at。
- idx_knowledge_documents_type：document_type, deleted_at。
- idx_knowledge_documents_favorite：is_favorite, updated_at。
- idx_knowledge_documents_pinned：is_pinned, updated_at。
- idx_knowledge_documents_viewed：last_viewed_at。
- idx_knowledge_documents_updated：updated_at。
- idx_knowledge_documents_ai：ai_access_enabled, deleted_at, is_archived。

业务要求：

- 新建文档默认不允许 AI 读取，用户可主动开启。
- 用户明确授权读取当前文档时，可进行限定范围的单次 AI 分析。
- MFA、密码及认证凭证仍然不得作为 AI 输入。
- 归档及软删除文档默认不参与 AI 查询。
- revision 用于并发修改及版本冲突检测。
- 不允许使用文档标题作为唯一标识。

### 11.6 knowledge_tags：知识标签表

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 标签ID |
| name | TEXT | NOT NULL | 标签名称 |
| normalized_name | TEXT | NOT NULL, UNIQUE | 规范化名称 |
| color | TEXT | NULL | 标签颜色 |
| description | TEXT | NULL | 标签说明 |
| created_at | INTEGER | NOT NULL | 创建时间 |
| updated_at | INTEGER | NOT NULL | 更新时间 |

标签不需要固定分类层级。

支持多个文档复用同一个标签。

### 11.7 knowledge_document_tags：文档标签关联表

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| document_id | TEXT | NOT NULL, FK | 文档ID |
| tag_id | TEXT | NOT NULL, FK | 标签ID |
| created_at | INTEGER | NOT NULL | 关联时间 |

联合主键：

- PRIMARY KEY(document_id, tag_id)。

外键：

- document_id → knowledge_documents.id，ON DELETE CASCADE。
- tag_id → knowledge_tags.id，ON DELETE CASCADE。

索引：

- idx_knowledge_document_tags_tag：tag_id。

### 11.8 knowledge_document_versions：知识历史版本表

保存正式提交的文档版本快照。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 版本ID |
| document_id | TEXT | NOT NULL, FK | 文档ID |
| version_number | INTEGER | NOT NULL | 版本序号 |
| title_snapshot | TEXT | NOT NULL | 标题快照 |
| summary_snapshot | TEXT | NULL | 摘要快照 |
| content_snapshot | TEXT | NOT NULL | 正文快照 |
| document_type_snapshot | TEXT | NOT NULL | 文档类型快照 |
| content_format_snapshot | TEXT | NOT NULL | 内容格式快照 |
| code_language_snapshot | TEXT | NULL | 代码语言快照 |
| category_id_snapshot | TEXT | NULL | 分类ID快照 |
| category_name_snapshot | TEXT | NULL | 分类名称快照 |
| tags_snapshot_json | TEXT | NOT NULL DEFAULT '[]' | 标签快照 |
| metadata_snapshot_json | TEXT | NOT NULL DEFAULT '{}' | 扩展字段快照 |
| attachments_snapshot_json | TEXT | NOT NULL DEFAULT '[]' | 附件引用快照 |
| content_hash | TEXT | NULL | 内容摘要哈希 |
| change_summary | TEXT | NULL | 修改说明 |
| source_type | TEXT | NOT NULL DEFAULT 'manual' | 修改来源 |
| restored_from_version_id | TEXT | NULL | 恢复来源版本 |
| created_at | INTEGER | NOT NULL | 版本创建时间 |

唯一约束：

- UNIQUE(document_id, version_number)。

外键：

- document_id → knowledge_documents.id，ON DELETE CASCADE。

索引：

- idx_knowledge_versions_document：document_id, version_number。

source_type：

- manual
- ai_update
- restore
- import

要求：

- 文档主表及版本表应在同一个数据库事务中更新。
- 正式保存后 revision 与 version_number 一致。
- 恢复版本时创建新版本。
- 历史版本中引用的附件不能被过早清理。
- 恢复分类时如果原分类已不存在，提示用户重新选择。
- 恢复版本不能自动开启 AI 访问权限。

### 11.9 knowledge_drafts：知识编辑草稿表

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 草稿ID |
| document_id | TEXT | NULL, FK | 对应已有文档 |
| base_revision | INTEGER | NULL | 编辑时基础版本 |
| category_id | TEXT | NULL | 草稿分类 |
| title | TEXT | NOT NULL DEFAULT '' | 标题草稿 |
| summary | TEXT | NULL | 摘要草稿 |
| content | TEXT | NOT NULL DEFAULT '' | 正文草稿 |
| document_type | TEXT | NOT NULL DEFAULT 'note' | 文档类型 |
| metadata_json | TEXT | NOT NULL DEFAULT '{}' | 扩展字段 |
| tags_json | TEXT | NOT NULL DEFAULT '[]' | 草稿标签 |
| attachments_json | TEXT | NOT NULL DEFAULT '[]' | 草稿附件引用 |
| created_at | INTEGER | NOT NULL | 创建时间 |
| updated_at | INTEGER | NOT NULL | 最后自动保存时间 |

外键：

- document_id → knowledge_documents.id，ON DELETE CASCADE。

索引及约束：

- 对非空 document_id 建立部分唯一索引，同一正式文档仅保留一个当前编辑草稿。
- 未正式创建的文档允许多个独立草稿。
- idx_knowledge_drafts_updated：updated_at。

正式保存成功后清理对应草稿。

草稿不能被 AI 默认检索。

### 11.10 knowledge_files：知识附件文件表

用途：统一管理应用沙盒中的知识库附件。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 文件ID |
| storage_path | TEXT | NOT NULL, UNIQUE | 相对沙盒路径 |
| original_name | TEXT | NOT NULL | 原始文件名 |
| mime_type | TEXT | NULL | MIME类型 |
| extension | TEXT | NULL | 文件扩展名 |
| file_size_bytes | INTEGER | NOT NULL | 文件大小 |
| sha256 | TEXT | NOT NULL | 文件SHA256 |
| is_sensitive | INTEGER | NOT NULL DEFAULT 0 | 是否敏感 |
| storage_status | TEXT | NOT NULL DEFAULT 'pending' | 文件状态 |
| created_at | INTEGER | NOT NULL | 创建时间 |
| updated_at | INTEGER | NOT NULL | 更新时间 |

storage_status：

- pending
- available
- missing
- deleting
- error

索引：

- idx_knowledge_files_hash：sha256, file_size_bytes。
- idx_knowledge_files_status：storage_status。

附件文件保存至应用私有目录。

SQLite 不直接保存大体积图片、PDF 或其他二进制附件。

保存相对路径，不保存依赖当前设备的绝对路径。

导入时必须校验文件大小、文件类型及路径安全性。

### 11.11 knowledge_document_attachments：文档附件关联表

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 关联ID |
| document_id | TEXT | NOT NULL, FK | 文档ID |
| file_id | TEXT | NOT NULL, FK | 文件ID |
| display_name | TEXT | NULL | 自定义附件名称 |
| sort_order | INTEGER | NOT NULL DEFAULT 0 | 排序 |
| created_at | INTEGER | NOT NULL | 关联时间 |

外键：

- document_id → knowledge_documents.id，ON DELETE CASCADE。
- file_id → knowledge_files.id，ON DELETE RESTRICT。

唯一约束：

- UNIQUE(document_id, file_id)。

索引：

- idx_knowledge_attachments_document：document_id, sort_order。
- idx_knowledge_attachments_file：file_id。

### 11.12 knowledge_version_attachments：历史版本附件关联表

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| version_id | TEXT | NOT NULL, FK | 历史版本ID |
| file_id | TEXT | NOT NULL, FK | 文件ID |
| sort_order | INTEGER | NOT NULL DEFAULT 0 | 排序 |
| created_at | INTEGER | NOT NULL | 关联时间 |

联合主键：

- PRIMARY KEY(version_id, file_id)。

外键：

- version_id → knowledge_document_versions.id，ON DELETE CASCADE。
- file_id → knowledge_files.id，ON DELETE RESTRICT。

只有当前文档、历史版本及草稿均不再引用文件时，才允许清理实际文件。

草稿附件引用需要在清理服务中显式检查。

### 11.13 knowledge_asset_relations：知识与资产关联表

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 关联ID |
| document_id | TEXT | NOT NULL, FK | 知识文档ID |
| asset_id | TEXT | NOT NULL, FK | 资产ID |
| relation_type | TEXT | NOT NULL DEFAULT 'reference' | 关联类型 |
| description | TEXT | NULL | 关联说明 |
| created_at | INTEGER | NOT NULL | 创建时间 |
| updated_at | INTEGER | NOT NULL | 更新时间 |

relation_type：

- reference
- maintenance
- deployment
- incident
- runbook
- other

唯一约束：

- UNIQUE(document_id, asset_id)。

外键：

- document_id → knowledge_documents.id，ON DELETE CASCADE。
- asset_id → assets.id，ON DELETE CASCADE。

索引：

- idx_knowledge_asset_document：document_id。
- idx_knowledge_asset_asset：asset_id。

### 11.14 knowledge_task_relations：知识与任务定义关联表

用于将知识文档关联至长期任务定义。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 关联ID |
| document_id | TEXT | NOT NULL, FK | 文档ID |
| task_id | TEXT | NOT NULL, FK | 任务定义ID |
| relation_type | TEXT | NOT NULL DEFAULT 'reference' | 关联类型 |
| description | TEXT | NULL | 关联说明 |
| created_at | INTEGER | NOT NULL | 创建时间 |

唯一约束：

- UNIQUE(document_id, task_id)。

外键：

- document_id → knowledge_documents.id，ON DELETE CASCADE。
- task_id → tasks.id，ON DELETE CASCADE。

索引：

- idx_knowledge_task_document：document_id。
- idx_knowledge_task_task：task_id。

### 11.15 knowledge_task_instance_relations：知识与任务执行记录关联表

用于关联具体某一次任务执行记录，例如本次数据库故障处理文档。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 关联ID |
| document_id | TEXT | NOT NULL, FK | 文档ID |
| task_instance_id | TEXT | NOT NULL, FK | 任务执行记录ID |
| relation_type | TEXT | NOT NULL DEFAULT 'reference' | 关联类型 |
| description | TEXT | NULL | 关联说明 |
| created_at | INTEGER | NOT NULL | 创建时间 |

唯一约束：

- UNIQUE(document_id, task_instance_id)。

外键：

- document_id → knowledge_documents.id，ON DELETE CASCADE。
- task_instance_id → task_instances.id，ON DELETE CASCADE。

索引：

- idx_knowledge_instance_document：document_id。
- idx_knowledge_instance_task：task_instance_id。

任务定义关联及单次执行记录关联必须区分，避免周期任务的故障记录错误关联至所有执行周期。

### 11.16 knowledge_document_links：知识文档关联表

用于实现知识库内部的相关文章及知识引用。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 关联ID |
| source_document_id | TEXT | NOT NULL, FK | 来源文档 |
| target_document_id | TEXT | NOT NULL, FK | 目标文档 |
| relation_type | TEXT | NOT NULL DEFAULT 'related' | 关系类型 |
| created_at | INTEGER | NOT NULL | 创建时间 |

relation_type：

- related
- reference
- prerequisite
- follow_up

约束：

- 来源文档不得等于目标文档。
- UNIQUE(source_document_id, target_document_id, relation_type)。

外键：

- source_document_id → knowledge_documents.id，ON DELETE CASCADE。
- target_document_id → knowledge_documents.id，ON DELETE CASCADE。

### 11.17 knowledge_search_fts：知识全文检索虚拟表

仅在 SQLite 支持 FTS5 的情况下创建。

建议索引字段：

- document_id：UNINDEXED。
- title。
- summary。
- content。
- tags_text。

知识主表仍然是最终事实来源。

全文搜索表属于可重新生成的索引数据，不作为正式业务数据存储。

文档新增、更新、删除及标签修改后同步更新索引。

AI 检索必须通过正式文档表进行二次访问权限过滤，不允许直接将全文检索结果发送给 AI。

不支持 FTS5 时自动降级。

### 11.18 tool_favorites：功能收藏表

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| module_id | TEXT | PRIMARY KEY | 功能注册ID |
| sort_order | INTEGER | NOT NULL DEFAULT 0 | 收藏排序 |
| created_at | INTEGER | NOT NULL | 收藏时间 |
| updated_at | INTEGER | NOT NULL | 更新时间 |

module_id 必须对应 FeatureRegistry 中存在的模块。

模块被移除时清理无效收藏。

索引：

- idx_tool_favorites_sort：sort_order。

### 11.19 tool_usage_stats：工具使用统计表

仅记录使用统计，不记录用户输入内容。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| module_id | TEXT | PRIMARY KEY | 功能ID |
| usage_count | INTEGER | NOT NULL DEFAULT 0 | 使用次数 |
| first_used_at | INTEGER | NOT NULL | 首次使用时间 |
| last_used_at | INTEGER | NOT NULL | 最后使用时间 |

索引：

- idx_tool_usage_recent：last_used_at。

禁止保存密码、JWT、验证码、密钥、剪贴板内容等敏感数据。

敏感功能应支持关闭使用统计。

### 11.20 tool_module_preferences：功能显示偏好表

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| module_id | TEXT | PRIMARY KEY | 模块ID |
| is_hidden | INTEGER | NOT NULL DEFAULT 0 | 是否隐藏 |
| sort_order | INTEGER | NULL | 用户自定义排序 |
| updated_at | INTEGER | NOT NULL | 更新时间 |

核心业务入口不能被全部隐藏。

恢复默认工作台布局时清除自定义偏好，而不是删除模块定义。

### 11.21 ssl_check_records：SSL 证书检测记录表

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 检测记录ID |
| asset_id | TEXT | NULL, FK | 关联证书资产 |
| hostname | TEXT | NOT NULL | 检测域名 |
| port | INTEGER | NOT NULL DEFAULT 443 | 检测端口 |
| resolved_ip | TEXT | NULL | 实际连接IP |
| subject | TEXT | NULL | 证书Subject |
| common_name | TEXT | NULL | 证书CN |
| issuer | TEXT | NULL | 签发机构 |
| serial_number | TEXT | NULL | 证书序列号 |
| fingerprint_sha256 | TEXT | NULL | 证书指纹 |
| san_json | TEXT | NOT NULL DEFAULT '[]' | SAN域名列表 |
| valid_from | INTEGER | NULL | 生效时间 |
| valid_until | INTEGER | NULL | 到期时间 |
| hostname_match | INTEGER | NULL | 是否匹配域名 |
| chain_trusted | INTEGER | NULL | 证书链是否可信 |
| tls_version | TEXT | NULL | TLS版本 |
| certificate_chain_json | TEXT | NULL | 可获取的证书链信息 |
| check_status | TEXT | NOT NULL | 检测执行状态 |
| validity_status | TEXT | NOT NULL DEFAULT 'unknown' | 证书时间状态 |
| elapsed_ms | INTEGER | NULL | 检测耗时 |
| error_code | TEXT | NULL | 错误类型 |
| error_message | TEXT | NULL | 脱敏错误信息 |
| checked_at | INTEGER | NOT NULL | 检测时间 |

外键：

- asset_id → assets.id，ON DELETE SET NULL。

约束：

- port 范围1至65535。
- hostname_match、chain_trusted 允许 NULL，表示未能检测。
- elapsed_ms 不允许负数。

check_status：

- success
- timeout
- dns_error
- connection_error
- tls_error
- cancelled
- unknown_error

validity_status：

- valid
- expired
- not_yet_valid
- unknown

注意：

证书在有效期内不代表证书链可信或域名匹配。

必须分别展示证书时间状态、域名校验状态及信任状态。

索引：

- idx_ssl_records_asset：asset_id, checked_at。
- idx_ssl_records_host：hostname, port, checked_at。
- idx_ssl_records_fingerprint：fingerprint_sha256。

### 11.22 network_check_records：网络诊断记录表

网络诊断历史默认关闭，用户可以主动启用。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 检测ID |
| asset_id | TEXT | NULL, FK | 关联资产 |
| tool_type | TEXT | NOT NULL | 检测工具 |
| target | TEXT | NOT NULL | 脱敏检测目标 |
| port | INTEGER | NULL | 检测端口 |
| request_method | TEXT | NULL | HTTP请求方法 |
| query_type | TEXT | NULL | DNS查询类型 |
| result_summary_json | TEXT | NOT NULL DEFAULT '{}' | 检测摘要 |
| status | TEXT | NOT NULL | 检测状态 |
| http_status_code | INTEGER | NULL | HTTP状态码 |
| elapsed_ms | INTEGER | NULL | 耗时 |
| error_code | TEXT | NULL | 错误代码 |
| error_message | TEXT | NULL | 脱敏错误 |
| checked_at | INTEGER | NOT NULL | 检测时间 |

tool_type：

- dns
- tcp
- http

status：

- success
- failed
- timeout
- cancelled

外键：

- asset_id → assets.id，ON DELETE SET NULL。

索引：

- idx_network_records_type：tool_type, checked_at。
- idx_network_records_asset：asset_id, checked_at。

禁止保存：

- Authorization 请求头。
- Cookie。
- API Key。
- 带认证参数的完整 URL。
- 请求体中的敏感数据。
- 完整敏感响应正文。

默认历史保留期限30天，用户可以清理。

### 11.23 backup_records：备份及恢复记录表

仅保存备份操作元数据。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 操作ID |
| operation_type | TEXT | NOT NULL | 导出或恢复 |
| backup_type | TEXT | NOT NULL | 备份类型 |
| backup_format_version | INTEGER | NOT NULL | 备份格式版本 |
| database_schema_version | INTEGER | NULL | 数据库版本 |
| app_version | TEXT | NOT NULL | 应用版本 |
| file_name | TEXT | NULL | 备份文件名 |
| file_size_bytes | INTEGER | NULL | 文件大小 |
| file_sha256 | TEXT | NULL | 文件校验摘要 |
| is_encrypted | INTEGER | NOT NULL DEFAULT 1 | 是否加密 |
| item_count_json | TEXT | NOT NULL DEFAULT '{}' | 各类数据数量 |
| status | TEXT | NOT NULL | 操作状态 |
| error_message | TEXT | NULL | 脱敏错误信息 |
| started_at | INTEGER | NOT NULL | 开始时间 |
| completed_at | INTEGER | NULL | 完成时间 |

operation_type：

- export
- restore

backup_type：

- business_data
- knowledge
- mfa_encrypted

status：

- pending
- processing
- success
- failed
- cancelled

索引：

- idx_backup_records_type：backup_type, started_at。
- idx_backup_records_status：status。

禁止保存备份密码、明文密钥及解密后的备份内容。

---

## 十二、现有数据库表字段扩展

### 12.1 assets：IT 资产表

检查并补充以下字段。

已有同等语义字段时直接复用，不重复添加。

| 字段 | 类型 | 默认值 | 说明 |
|---|---|---|---|
| purchase_price_minor | INTEGER | NULL | 购买金额最小货币单位 |
| renewal_price_minor | INTEGER | NULL | 预计续费金额 |
| currency_code | TEXT | NULL | ISO 4217货币代码 |
| billing_cycle_unit | TEXT | NULL | 计费周期单位 |
| billing_cycle_value | INTEGER | NULL | 计费周期数值 |
| auto_renew_enabled | INTEGER | NULL | 是否自动续费 |
| last_renewed_at | INTEGER | NULL | 最后续费时间 |
| last_checked_at | INTEGER | NULL | 最近检测时间 |
| health_status | TEXT | 'unknown' | 最近已知健康状态 |
| expires_at | INTEGER | NULL | 真实到期时间，已有则复用 |
| expiry_source | TEXT | NULL | 到期日期数据来源 |
| expiry_verified_at | INTEGER | NULL | 到期信息验证时间 |

billing_cycle_unit：

- day
- week
- month
- year

health_status：

- unknown
- healthy
- warning
- critical

expiry_source：

- manual
- ocr
- ssl_check
- import
- cloud_api

注意：

- 金额不得直接使用浮点数进行精确财务计算。
- 不同货币不得直接相加。
- 未知费用使用 NULL，不使用0代替。
- 自动续费状态未知时使用 NULL。
- 资产健康状态必须基于最近检测结果，不允许显示为实时监控状态。

### 12.2 asset_renewal_records：资产续费历史表

如果现有项目没有续费历史表，则新增。

| 字段 | 类型 | 约束及默认值 | 说明 |
|---|---|---|---|
| id | TEXT | PRIMARY KEY | 续费记录ID |
| asset_id | TEXT | NOT NULL, FK | 资产ID |
| task_instance_id | TEXT | NULL, FK | 关联运维任务 |
| previous_expires_at | INTEGER | NULL | 旧到期时间 |
| new_expires_at | INTEGER | NULL | 新到期时间 |
| amount_minor | INTEGER | NULL | 实际续费金额 |
| currency_code | TEXT | NULL | 货币代码 |
| renewed_at | INTEGER | NOT NULL | 实际续费时间 |
| source_type | TEXT | NOT NULL DEFAULT 'manual' | 数据来源 |
| notes | TEXT | NULL | 备注 |
| created_at | INTEGER | NOT NULL | 创建时间 |
| updated_at | INTEGER | NOT NULL | 更新时间 |

外键：

- asset_id → assets.id，ON DELETE RESTRICT。
- task_instance_id → task_instances.id，ON DELETE SET NULL。

索引：

- idx_asset_renewal_asset：asset_id, renewed_at。
- idx_asset_renewal_date：renewed_at。

完成服务器续费任务时，可提示用户填写新到期时间及实际续费金额。

用户未填写时不得自动编造金额及实际到期时间。

### 12.3 tasks：任务定义表

检查现有任务表并补充：

| 字段 | 类型 | 默认值 | 说明 |
|---|---|---|---|
| source_type | TEXT | 'manual' | 任务创建来源 |
| priority | TEXT | 'normal' | 任务优先级 |
| asset_id | TEXT | NULL | 关联资产，已有则复用 |

source_type：

- manual
- ai
- asset_expiry
- ssl_check
- knowledge
- ocr
- next_task
- import

priority：

- low
- normal
- high
- urgent

已有任务 source_type 默认迁移为 manual，除非现有可靠数据能够证明真实来源。

知识库关联使用独立关联表，不在 tasks 表中重复保存多个文档 ID。

任务优先级只用于业务排序及显示，不自动提高系统通知权限或绕过免打扰机制。

### 12.4 chat_sessions：AI 会话表

检查并补充：

| 字段 | 类型 | 默认值 | 说明 |
|---|---|---|---|
| session_type | TEXT | 'general' | 会话类型 |
| context_type | TEXT | NULL | 来源页面业务类型 |
| context_id | TEXT | NULL | 来源业务对象ID |
| is_pinned | INTEGER | 0 | 是否置顶 |
| is_archived | INTEGER | 0 | 是否归档 |
| last_message_at | INTEGER | NULL | 最后消息时间 |

session_type：

- general
- task
- asset
- knowledge

context_type：

- task
- task_instance
- asset
- knowledge_document

禁止增加 MFA 类型的 AI 会话上下文。

### 12.5 chat_messages：AI 消息表

检查并补充：

| 字段 | 类型 | 默认值 | 说明 |
|---|---|---|---|
| message_type | TEXT | 'text' | 消息类型 |
| metadata_json | TEXT | NULL | 结构化卡片数据 |
| input_tokens | INTEGER | NULL | 实际输入Token |
| output_tokens | INTEGER | NULL | 实际输出Token |
| finish_reason | TEXT | NULL | 模型结束原因 |
| error_code | TEXT | NULL | 请求错误类型 |

message_type：

- text
- tool_call
- tool_result
- operation_card
- knowledge_card
- asset_card
- error

Token 字段必须来源于 AI 服务真实 usage 数据。

未返回时保存 NULL，不允许将估算值当成实际 Token。

### 12.6 AI 操作记录表

复用现有 ai_task_operations 或其他实际操作计划表。

建议逐步扩展为通用 AI 业务操作记录机制。

新增或复用字段：

| 字段 | 类型 | 默认值 | 说明 |
|---|---|---|---|
| target_type | TEXT | 'task' | 操作对象类型 |
| target_id | TEXT | NULL | 操作对象ID |
| base_revision | INTEGER | NULL | 操作前数据版本 |
| context_json | TEXT | NULL | 必要业务上下文 |

target_type：

- task
- task_instance
- asset
- knowledge_document
- knowledge_relation

禁止增加 MFA 操作类型。

必须兼容原有任务操作卡片及历史操作状态。

---

## 十三、非 SQLite 配置及安全存储设计

### 13.1 普通配置

低敏感性的应用配置继续使用现有 SharedPreferences 或统一配置服务。

新增建议配置：

| 配置Key | 类型 | 默认值 |
|---|---|---|
| workspace.show_overview | bool | true |
| workspace.show_recent_tools | bool | true |
| workspace.show_favorites | bool | true |
| workspace.layout_mode | string | grid |
| knowledge.layout_mode | string | category |
| knowledge.default_sort | string | updated_desc |
| knowledge.page_size | int | 20 |
| knowledge.auto_save_seconds | int | 5 |
| knowledge.version_retention | int | 20 |
| knowledge.ai_access_default | bool | false |
| knowledge.max_attachment_bytes | int | 20971520 |
| ai.floating_enabled | bool | true |
| ai.floating_position_x | double | 1.0 |
| ai.floating_position_y | double | 0.8 |
| ai.floating_snap_edge | bool | true |
| ai.panel_height_ratio | double | 0.75 |
| mfa.mask_codes | bool | true |
| mfa.lock_on_background | bool | true |
| mfa.idle_lock_seconds | int | 60 |
| mfa.clipboard_clear_seconds | int | 30 |
| network.save_history | bool | false |
| network.history_retention_days | int | 30 |
| ssl.default_port | int | 443 |
| ssl.default_reminder_days | int | 7 |
| ssl.connect_timeout_seconds | int | 10 |
| backup.reminder_enabled | bool | false |
| backup.reminder_interval_days | int | 30 |

悬浮按钮位置保存为0至1的相对比例，避免不同设备屏幕尺寸导致按钮移出可视区域。

锁定策略属于安全控制，不能仅依赖普通配置中的布尔值决定是否允许读取 MFA 密钥。

### 13.2 MFA 安全存储

安全存储 Key 使用独立命名空间。

建议：

mfa.secret.v1.{account_uuid}

SQLite 的 secret_ref 保存对应引用，不保存实际密钥。

解锁会话仅保留在内存中。

禁止将以下内容持久化为普通配置：

- mfa_unlocked = true。
- MFA 实际密钥。
- 动态验证码。
- 解锁会话令牌。
- 备份密码。
- 加密密钥。

AI API Key 继续使用原有安全存储，不得因新增 MFA 模块而迁移至普通数据库。

### 13.3 MFA 密钥与数据库一致性

由于 SQLite 与平台安全存储无法共享同一个事务，必须实现可恢复的跨存储操作流程。

新增账号时：

1. 创建 pending 状态的 MFA 元数据记录。
2. 写入平台安全存储。
3. 验证密钥引用是否可用。
4. 将元数据状态更新为 active。

任一步骤失败时执行补偿清理或保留可恢复状态。

删除账号时：

1. 标记为 deleting。
2. 删除安全存储中的密钥。
3. 确认删除结果。
4. 删除元数据及关联记录。

App 启动时检查：

- 元数据存在但密钥缺失。
- pending 状态未完成。
- deleting 状态未完成。
- 可安全识别的孤立密钥引用。

发现异常时不得生成虚假的 MFA 验证码。

修复操作不得未经用户确认删除可能仍然有效的 MFA 密钥。

---

## 十四、备份与恢复

### 14.1 普通业务数据备份

支持：

- 运维任务。
- 任务执行记录。
- 任务分类。
- 任务操作日志。
- IT 资产。
- 资产续费记录。
- OCR 导入记录。
- 知识文档。
- 知识分类及标签。
- 知识历史版本。
- 知识附件。
- AI 聊天历史。
- 非敏感应用配置。
- 工具收藏。

默认采用加密备份。

普通业务备份不得包含：

- MFA Secret Key。
- MFA 动态验证码。
- MFA 安全存储内容。
- AI API Key。
- 安全存储加密密钥。
- 其他认证凭证。

MFA 元数据及资产 MFA 关联关系不应混入默认普通业务备份，避免恢复后出现无法使用的虚假 MFA 账号。

### 14.2 MFA 独立加密备份

MFA 必须使用独立备份格式。

导出前：

- 重新进行本地身份验证。
- 用户设置高强度备份密码。
- 明确提示备份文件包含敏感身份验证密钥。
- 明确提示备份密码丢失后无法恢复。

采用成熟密码学库实现认证加密。

建议使用 AES-256-GCM，结合成熟的密码派生算法及随机 Salt、唯一 Nonce。

密码派生优先使用平台及依赖可靠支持的 Argon2id 或 scrypt；如使用 PBKDF2，必须根据实际安全要求和设备性能选择合适参数。

禁止使用固定 Salt、固定 Nonce、硬编码加密密钥或自定义加密算法。

### 14.3 备份文件格式

建议定义统一外层备份容器，普通业务及 MFA 使用不同的类型标识。

文件头包含：

```json
{
  "format": "ops_backup",
  "format_version": 1,
  "backup_type": "mfa_encrypted",
  "app_version": "3.2.0",
  "created_at": 0,
  "encryption": {
    "algorithm": "AES-256-GCM",
    "kdf": "Argon2id",
    "kdf_params": {},
    "salt": "",
    "nonce": ""
  },
  "ciphertext": "",
  "authentication_tag": ""
}
```

以上仅为格式定义示例，不是真实备份数据。

实际加密参数必须由密码学库正确生成。

必要的文件头元数据应纳入认证范围，防止被恶意篡改。

导入前必须限制文件大小、密码派生参数上限及数据数量，避免恶意备份文件导致内存耗尽或长时间阻塞。

### 14.4 恢复机制

支持：

- 查看备份基本信息。
- 验证备份文件完整性。
- 验证备份密码。
- 预览恢复数量。
- 重复数据检测。
- 数据合并。
- 用户确认后恢复。
- 恢复失败回滚。
- 恢复后重新注册任务通知。

默认采用合并恢复，不允许直接覆盖整个现有数据库。

普通数据恢复使用 SQLite 事务。

涉及 MFA 安全存储时，使用分阶段导入及补偿回滚机制。

数据库恢复后必须重新检查所有待提醒任务，而不是简单沿用旧设备的系统通知注册状态。

---

## 十五、主要数据表关联关系

```text
mfa_categories
    └── mfa_accounts
          └── asset_mfa_relations
                └── assets

knowledge_categories
    ├── knowledge_categories（子分类）
    └── knowledge_documents
          ├── knowledge_document_tags
          │     └── knowledge_tags
          ├── knowledge_document_versions
          │     └── knowledge_version_attachments
          │           └── knowledge_files
          ├── knowledge_document_attachments
          │     └── knowledge_files
          ├── knowledge_drafts
          ├── knowledge_asset_relations
          │     └── assets
          ├── knowledge_task_relations
          │     └── tasks
          ├── knowledge_task_instance_relations
          │     └── task_instances
          └── knowledge_document_links
                └── knowledge_documents

assets
    ├── tasks
    │     └── task_instances
    ├── asset_renewal_records
    ├── ssl_check_records
    └── network_check_records

FeatureRegistry
    ├── tool_favorites
    ├── tool_usage_stats
    └── tool_module_preferences

chat_sessions
    └── chat_messages
          └── AI业务操作记录

backup_records
    └── 本地加密备份文件操作记录
```

所有关联表仅保存业务关系，不复制完整业务对象。

对于软删除资产、任务及知识文档，普通查询应过滤已删除对象，但允许历史记录按照业务规则查看。

---

## 十六、数据库迁移要求

### 16.1 版本管理

应用版本统一为：

3.2.0

检查 pubspec.yaml 中现有 build number，在原值基础上递增。

SQLite schema version 必须独立管理，不能直接使用3.2.0作为数据库版本号。

### 16.2 迁移执行流程

1. 检查当前数据库版本。
2. 检查 sqlite_master。
3. 检查 PRAGMA table_info。
4. 检查现有索引及外键。
5. 生成实际迁移方案。
6. 创建必要的新表。
7. 扩展已有表字段。
8. 初始化内置分类。
9. 初始化新增默认配置。
10. 创建必要索引。
11. 验证旧数据兼容性。
12. 执行外键及完整性检查。
13. 完成数据库版本升级。

迁移应在数据库框架支持的事务机制中执行。

不要在已有升级事务内错误开启嵌套事务。

### 16.3 历史数据兼容

必须保留：

- 原任务ID。
- 原资产ID。
- 原任务状态。
- 原提醒时间。
- 原周期规则。
- 原通知ID及可恢复映射关系。
- 原OCR导入记录。
- 原聊天历史。
- 原AI配置。
- 原用户任务分类。

不允许因为新增字段默认值而改变历史业务语义。

迁移后的通知同步必须具备幂等性。

### 16.4 索引及性能

根据实际查询使用 EXPLAIN QUERY PLAN 检查索引效果。

避免为每个字段无条件创建索引。

避免大量冗余索引影响 SQLite 写入性能。

知识库附件不进入全文索引。

全文索引内容不包含 MFA 及安全存储数据。

---

## 十七、建议项目目录结构

```text
lib/
├── app/
│   ├── app.dart
│   ├── router/
│   ├── theme/
│   └── shell/
│       ├── app_shell.dart
│       └── ai_floating_overlay.dart
│
├── core/
│   ├── database/
│   │   ├── database_service.dart
│   │   ├── database_schema.dart
│   │   └── migrations/
│   ├── security/
│   │   ├── secure_storage_service.dart
│   │   ├── biometric_service.dart
│   │   ├── encryption_service.dart
│   │   ├── sensitive_data_guard.dart
│   │   └── secure_clipboard_service.dart
│   ├── registry/
│   │   ├── feature_registry.dart
│   │   └── feature_descriptor.dart
│   ├── services/
│   ├── utils/
│   └── widgets/
│
├── features/
│   ├── workspace/
│   ├── tasks/
│   ├── assets/
│   ├── asset_import/
│   │
│   ├── authenticator/
│   │   ├── data/
│   │   │   ├── models/
│   │   │   ├── dao/
│   │   │   └── repositories/
│   │   ├── domain/
│   │   │   └── services/
│   │   │       ├── totp_service.dart
│   │   │       ├── mfa_uri_parser.dart
│   │   │       ├── mfa_secret_store.dart
│   │   │       ├── mfa_lock_service.dart
│   │   │       └── mfa_backup_service.dart
│   │   └── presentation/
│   │       ├── pages/
│   │       ├── providers/
│   │       └── widgets/
│   │
│   ├── knowledge_base/
│   │   ├── data/
│   │   │   ├── models/
│   │   │   ├── dao/
│   │   │   └── repositories/
│   │   ├── domain/
│   │   │   └── services/
│   │   │       ├── knowledge_category_service.dart
│   │   │       ├── knowledge_document_service.dart
│   │   │       ├── knowledge_search_service.dart
│   │   │       ├── knowledge_version_service.dart
│   │   │       ├── knowledge_attachment_service.dart
│   │   │       └── knowledge_ai_service.dart
│   │   └── presentation/
│   │       ├── pages/
│   │       ├── providers/
│   │       └── widgets/
│   │
│   ├── toolbox/
│   │   ├── security_tools/
│   │   ├── network_tools/
│   │   └── developer_tools/
│   │
│   ├── ssl_checker/
│   ├── backup/
│   ├── settings/
│   │
│   └── ai_assistant/
│       ├── data/
│       ├── domain/
│       │   ├── tools/
│       │   └── services/
│       └── presentation/
│           ├── floating/
│           ├── pages/
│           ├── providers/
│           └── widgets/
│
└── main.dart
```

所有模块保持现有项目的分层及命名风格。

如果现有项目目录结构不同，以当前实际架构为准，不进行无意义的全局文件搬迁。

---

## 十八、技术依赖建议

| 功能 | 推荐技术方案 |
|---|---|
| 状态管理 | 复用 flutter_riverpod |
| 路由 | 复用 go_router |
| 数据库 | 复用 sqflite |
| TOTP生成 | otp |
| 二维码扫描 | mobile_scanner |
| 二维码生成 | qr_flutter |
| 安全存储 | flutter_secure_storage |
| 本地身份验证 | local_auth |
| 加密备份 | cryptography 或成熟兼容库 |
| 哈希计算 | crypto |
| Markdown渲染 | flutter_markdown 或现有实现 |
| 文件导入 | file_picker |
| UUID生成 | uuid |
| 本地文件 | path_provider、path |
| 网络请求 | 复用 dio |
| TCP及TLS检测 | dart:io 或必要原生接口 |
| 日期及时间 | intl、timezone |
| OCR | 复用 Google ML Kit |
| 系统通知 | 复用 flutter_local_notifications |

实际开发前检查 pubspec.lock 及当前 Flutter SDK。

不允许为了新增功能无条件升级所有已有依赖。

重点验证 Android、iOS 平台兼容性、安全配置及插件维护状态。

---

## 十九、UI及交互统一要求

- 继续使用现有 Material Design 3 风格。
- 支持深色模式及浅色模式。
- 保持统一的间距、圆角、图标及字体规范。
- 工作台采用分类宫格布局。
- 知识库采用分类浏览与文档列表结合的方式。
- MFA 采用简洁的动态验证码卡片。
- AI 悬浮按钮不得遮挡底部导航、输入框及主要操作按钮。
- 键盘弹出时自动调整悬浮窗口。
- 横竖屏切换时保持安全布局。
- 所有业务页面具备加载、空数据、失败及重试状态。
- 所有删除、恢复、密钥导出等敏感操作必须提供明确确认。
- 禁止通过假数据展示功能已经完成。

---

## 二十、安全及隐私要求

本次版本涉及身份验证密钥，必须执行专项安全检查。

重点要求：

1. MFA 密钥不进入 SQLite。
2. MFA 动态验证码不进入日志。
3. MFA 二维码不经过 AI。
4. AI 工具不具备 MFA 读取权限。
5. 敏感页面隐藏 AI 悬浮入口。
6. 敏感工具数据不记录历史。
7. 不默认上传知识库内容。
8. 用户授权后仅发送必要知识片段。
9. 加密备份使用成熟密码学实现。
10. 不允许保存明文备份密码。
11. 不允许关闭全局 HTTPS 证书校验。
12. 所有外部输入均进行格式校验及大小限制。
13. 所有数据库操作使用参数绑定。
14. 正确处理 Android 自动备份及 iOS 数据备份策略。
15. 敏感密钥不得通过普通系统备份意外迁移。
16. 导出附件及恢复文件时防止路径穿越。
17. AI 不允许执行运维命令。
18. AI 不允许访问安全存储服务。
19. OCR 敏感内容必须在发送 AI 前过滤。
20. 应用卸载、设备更换及安全存储丢失等场景必须有清晰提示。

不得仅依赖 AI System Prompt 实现安全边界。

必须通过本地服务访问控制、工具白名单、数据模型隔离及实际请求过滤实现。

---

## 二十一、测试要求

### 21.1 导航测试

- 三个底部 Tab 正常切换。
- 工作台模块入口正常。
- 原有全部任务及资产页面正常。
- 页面状态保留。
- AI 悬浮窗口展开及收起。
- AI 悬浮按钮拖动及位置恢复。
- 键盘及屏幕尺寸变化。
- 敏感页面正确隐藏悬浮入口。

### 21.2 MFA 测试

- RFC 6238 标准测试向量。
- SHA1、SHA256、SHA512。
- 六位及八位验证码。
- 周期边界计算。
- Base32 格式校验。
- 标准二维码解析。
- URI 编码处理。
- 错误及不支持的二维码。
- 断网生成验证码。
- 系统时间变化。
- App 后台及恢复。
- 生物识别失败及取消。
- 安全存储异常。
- 密钥写入与数据库一致性。
- 账号删除。
- 资产关联关系。
- 加密备份导出及恢复。
- 错误备份密码。
- 备份文件被篡改。
- MFA 数据不会进入 AI 请求或日志。

### 21.3 知识库测试

- 多级分类新增及移动。
- 分类循环引用拦截。
- 同级分类重复名称。
- 文档 CRUD。
- Markdown 渲染。
- 草稿自动保存。
- 版本生成及恢复。
- 标签管理。
- 中文及英文搜索。
- FTS5 降级。
- 收藏及置顶。
- 附件保存及清理。
- 历史版本附件保留。
- 资产及任务关联。
- AI 检索。
- 禁止 AI 读取文档的访问控制。
- AI 新增及修改文档确认机制。

### 21.4 工具测试

- JSON 格式化及错误输入。
- Base64 及 Base64URL。
- UUID 格式。
- 安全密码生成。
- 哈希标准测试向量。
- URL 编解码。
- 时间戳转换。
- Cron 执行时间计算。
- JWT 解析。
- IPv4 子网边界。
- 正则复杂输入。
- DNS 查询。
- TCP 连接。
- HTTP 状态检测。
- SSL 正常证书、过期证书、域名不匹配及自签名证书。
- 网络超时及取消。

### 21.5 数据库及备份测试

- 使用实际旧版本数据库结构进行迁移测试。
- 旧任务数量保持不变。
- 旧资产数量保持不变。
- 旧聊天记录保持不变。
- 数据库外键约束正确。
- 唯一约束正确。
- 迁移失败回滚。
- 普通数据备份与恢复。
- 知识附件备份。
- MFA 独立加密备份。
- 重复数据合并。
- 恢复失败补偿及回滚。
- 恢复后通知重新调度。

### 21.6 原有功能回归测试

确保原有功能仍然正常：

- 新增任务。
- 编辑及删除任务。
- 日期分组。
- 周期提醒。
- 延迟提醒。
- 生成下次待办。
- Android 精确闹钟授权。
- 系统本地通知。
- IT 资产管理。
- OCR 离线识别。
- OCR 数据压缩及分批 AI 分析。
- AI 任务及资产操作。
- SQLite 数据持久化。

---

## 二十二、开发实施顺序

### 第一阶段：现有项目检查及数据库设计

- 分析现有源码。
- 检查实际数据库结构。
- 确定新表及字段迁移方案。
- 完成数据库升级及初始化。
- 编写数据库迁移测试。

### 第二阶段：主导航及工作台

- 调整为三个底部 Tab。
- 完成功能注册机制。
- 完成工作台分类宫格。
- 迁移原有功能入口。
- 完成收藏及最近使用。

### 第三阶段：虚拟 MFA

- 完成安全存储及解锁服务。
- 完成 TOTP 标准实现。
- 完成二维码导入。
- 完成 MFA 分类及账号管理。
- 完成资产关联。
- 完成独立加密备份。
- 完成专项安全测试。

### 第四阶段：知识库

- 完成多级分类及标签。
- 完成文档管理。
- 完成 Markdown 编辑及预览。
- 完成草稿及版本管理。
- 完成附件管理。
- 完成知识搜索。
- 完成资产及任务关联。

### 第五阶段：全局 AI 助手

- 移除原底部 AI Tab。
- 增加全局 AI 悬浮窗口。
- 保留现有聊天功能。
- 增加知识库工具。
- 完善业务上下文管理。
- 完善敏感页面及数据隔离。
- 完善 AI 写入确认机制。

### 第六阶段：运维工具

- 完成离线安全工具。
- 完成离线开发工具。
- 完成 SSL 证书检测。
- 完成基础网络诊断。
- 完成 SSL 与资产及任务联动。

### 第七阶段：备份及交付

- 完成普通业务备份。
- 完成知识附件备份。
- 完善 MFA 独立备份。
- 完成恢复及通知同步。
- 执行完整回归测试。
- 更新版本号及项目文档。

每个阶段完成后执行必要测试，不允许积累大量编译错误后统一处理。

---

## 二十三、开发优先级

P0 必须优先保证：

- 三个底部 Tab 重构。
- 工作台统一入口。
- 虚拟 MFA。
- MFA 安全存储及解锁。
- MFA 加密备份。
- 知识分类及文档管理。
- 全局 AI 悬浮窗口。
- 数据库迁移。
- 原有功能兼容。

P1：

- Markdown 文档及知识版本。
- 知识标签及附件。
- AI 知识库查询及写入。
- SSL 证书检测。
- 离线开发工具。
- 普通业务加密备份。

P2：

- 基础网络诊断。
- 运维日历。
- 知识文档内部引用。
- 资产续费历史及费用基础字段。

本次最终目标包含上述明确列出的功能。开发优先级用于确定实施顺序，不代表未完成的功能可以直接标记为已交付。

如实际平台能力或开发环境存在限制，必须列出未完成项及原因。

---

## 二十四、V3.2.0 验收标准

1. App 底部仅保留工作台、待办、知识库三个 Tab。
2. 所有原有业务功能可通过工作台或对应快捷入口访问。
3. 工作台功能采用统一模块注册机制。
4. 支持功能收藏及最近使用。
5. 当前待办保持原有日期分组及操作能力。
6. 知识库支持多级分类。
7. 知识库支持标签、搜索、收藏及置顶。
8. 知识库支持 Markdown 文档。
9. 支持知识文档历史版本及草稿恢复。
10. 支持知识附件。
11. 支持知识与资产及任务关联。
12. AI 助手通过全局悬浮入口使用。
13. AI 可以检索授权的知识内容。
14. AI 可以经过确认新增及修改知识。
15. MFA 支持标准 TOTP 动态验证码。
16. MFA 支持二维码导入及手动录入。
17. MFA 支持完全离线使用。
18. MFA 支持独立身份验证。
19. MFA 密钥未保存至普通 SQLite。
20. MFA 数据不会发送给 AI。
21. MFA 支持加密备份及恢复。
22. SSL 检测能够获取真实证书到期信息。
23. SSL 检测能够关联资产及运维任务。
24. 常用离线工具可正常使用。
25. 基础网络工具可正确处理异常。
26. 普通业务数据支持备份及恢复。
27. 所有旧版本数据完整保留。
28. 所有原有系统提醒功能正常。
29. 数据库迁移经过测试。
30. 应用版本号更新为3.2.0。

---

## 二十五、交付及项目文档

完成开发后执行：

```bash
flutter pub get
dart format .
flutter analyze
flutter test
flutter build apk --debug
```

根据当前环境执行必要的 iOS 构建验证。

涉及原生安全存储、二维码扫描、生物识别、系统通知等功能时，必须进行必要真机测试。

未实际测试的场景不允许标记为测试通过。

更新现有文档并新增必要文档：

- README.md
- ARCHITECTURE.md
- DATABASE.md
- DATABASE_ERD.md
- SECURITY.md
- MFA.md
- KNOWLEDGE_BASE.md
- BACKUP.md
- NOTIFICATION.md
- AI_ASSISTANT.md
- CHANGELOG.md

DATABASE.md 必须包含：

- 实际数据库版本。
- 全部数据表。
- 每张表全部字段。
- 字段数据类型。
- 是否允许NULL。
- 默认值。
- 主键。
- 外键。
- 唯一约束。
- CHECK约束。
- 索引。
- 删除策略。
- 数据迁移说明。

DATABASE_ERD.md 必须包含实际数据库表关系图。

SECURITY.md 必须说明：

- MFA 密钥存储方式。
- 平台身份验证方式。
- 密钥访问控制。
- AI 数据隔离。
- 敏感信息处理。
- 备份加密方式。
- 已知平台限制。

最终交付报告需要包含：

1. V3.2.0 实际完成的功能。
2. 新增及修改的文件清单。
3. 新增数据表及字段清单。
4. 实际执行的数据库迁移。
5. 最终数据库结构。
6. MFA 安全设计及测试结果。
7. 知识库实现说明。
8. AI 悬浮窗口及工具调用说明。
9. 构建及测试结果。
10. 未完成事项及已知限制。

请直接读取当前项目源码并按照上述要求完成实际开发。

优先保证历史数据安全、MFA 凭证安全、业务正确性、架构可维护性及原有功能兼容性。

禁止为了快速交付而使用静态假数据、空方法、伪代码或未实现的 TODO 替代核心功能。