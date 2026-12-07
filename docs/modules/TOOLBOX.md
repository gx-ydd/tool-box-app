# 模块：工具箱（TOOLBOX）

## 结构

```text
features/toolbox/
├── domain/                     纯 Dart 逻辑（无 Flutter 依赖）
│   ├── dev_text_tools.dart     JSON / Base64 / URL / UUID / 时间戳
│   ├── cron_expression.dart    Cron 五字段解析
│   ├── jwt_decoder.dart        JWT 解码（不验签）
│   ├── password_generator.dart 密码学安全随机
│   ├── dns_resolver.dart       DNS 查询
│   ├── network_probe_service.dart TCP / HTTP 探测
│   └── subnet_calculator.dart  IPv4 子网
├── developer_tools/{tool}/     每个工具一个目录：page + service
├── network_tools/{tool}/
├── security_tools/{tool}/
└── presentation/
    ├── pages/                  兼容导出（旧路径仍可用）
    └── widgets/tool_widgets.dart  ToolPageScaffold / ToolInputCard / ...
```

## 工具清单

| 分组 | 工具 | 页面文件 | 纯逻辑 |
| --- | --- | --- | --- |
| 开发 | JSON 格式化 | `developer_tools/json_formatter/json_formatter_page.dart` | `DevTextTools.formatJson` |
| 开发 | Base64 编解码 | `developer_tools/base64_converter/base64_converter_page.dart` | `DevTextTools` |
| 开发 | URL 编解码 | `developer_tools/url_converter/url_converter_page.dart` | `DevTextTools` |
| 开发 | UUID 生成 | `developer_tools/uuid_generator/uuid_generator_page.dart` | `DevTextTools` |
| 开发 | 时间戳转换 | `developer_tools/timestamp_converter/timestamp_converter_page.dart` | `DateTimeUtils` |
| 开发 | Cron 解析 | `developer_tools/cron_parser/cron_parser_page.dart` | `CronExpression` |
| 开发 | JWT 解析 | `developer_tools/jwt_decoder/jwt_decoder_page.dart` | `JwtDecoder` |
| 开发 | 正则测试 | `developer_tools/regex_tester/regex_tester_page.dart` | 页面内（有大小/超时限制） |
| 安全 | 密码生成 | `security_tools/password_generator/password_generator_page.dart` | `PasswordGenerator` |
| 安全 | 哈希计算 | `security_tools/hash_calculator/hash_calculator_page.dart` | `HashUtils` |
| 安全 | 二维码 | `security_tools/qr_tools/qr_tools_page.dart` | `QrScanService` |
| 网络 | DNS | `network_tools/dns_lookup/dns_lookup_page.dart` | `DnsResolver` |
| 网络 | TCP | `network_tools/tcp_checker/tcp_checker_page.dart` | `NetworkProbeService` |
| 网络 | HTTP | `network_tools/http_checker/http_checker_page.dart` | `NetworkProbeService` |
| 网络 | 子网计算 | `network_tools/subnet_calculator/subnet_calculator_page.dart` | `SubnetCalculator` |
| 网络 | SSL 检测 | `features/ssl_checker/presentation/pages/` | `SslCheckerService` |

## 注册表

`FeatureRegistry`（`core/registry/feature_registry.dart`）是唯一注册源：

- `moduleId` 稳定（如 `dev.json`），**不得**因文件改名而变更；
- 字段：`moduleId` / `name` / `description` / `group` / `iconKey` / `route` /
  `sortOrder` / `requiresNetwork` / `requiresAuthentication` / `isSensitive` / `isCore`；
- 工作台只渲染 `tool_favorites`，用户添加/移除/排序在 `ToolPreferenceService`。

## 公共组件

`ToolPageScaffold`、`ToolInputCard`、`ToolField`、`ToolOutputCard`、
`ToolResultRow`、`ToolSectionLabel`、`ToolErrorBanner`。

组件服务于明确的重复交互，**不要**做成几十个可选参数的万能脚手架；
工具特殊需求保留独立实现。

## 安全约定

- 密码生成必须用安全随机（`Random.secure`）；
- JWT 只解码，不得描述为「签名验证」；
- MD5/SHA1 不得用于密码存储；
- 正则处理有输入大小与执行限制；
- 敏感结果（密码、密钥）走 `SecureClipboardService`；
- 敏感工具页面包 `SensitiveArea`。

## 测试

`test/toolbox_test.dart`、`test/architecture_guard_test.dart`（拆分状态守卫）
