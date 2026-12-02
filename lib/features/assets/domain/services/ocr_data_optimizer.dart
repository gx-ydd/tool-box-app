import 'dart:ui';

import '../../../../core/models/ocr_result.dart';
import '../../../../core/utils/ocr_layout_parser.dart';
import 'asset_field_extractor.dart';

/// 一行候选资产的紧凑表格记录。
///
/// 保留原始字段值（不允许为压缩 Token 修改实例 ID、IP、日期），
/// 仅记录该行的来源编号 [rowId]、文本、按列拆分的单元格。
class AssetRowRecord {
  const AssetRowRecord({
    required this.rowId,
    required this.text,
    required this.cells,
    this.isHeader = false,
    this.filtered = false,
    this.filterReason,
  });

  /// 稳定的来源编号，格式 `R1`、`R2`……整个识别流程内不变，
  /// 用于批次拆分、结果合并与缺失检查时定位资产。
  final String rowId;

  /// 行原始文本（合并后）。
  final String text;

  /// 按列拆分的单元格，顺序与表头一致。
  final List<String> cells;

  /// 是否为表头行。
  final bool isHeader;

  /// 是否被判定为无关内容（导航栏、按钮、分页器）并过滤。
  final bool filtered;

  /// 过滤原因，便于调试与用户查看。
  final String? filterReason;

  AssetRowRecord copyWith({List<String>? cells, bool? isHeader}) {
    return AssetRowRecord(
      rowId: rowId,
      text: text,
      cells: cells ?? this.cells,
      isHeader: isHeader ?? this.isHeader,
      filtered: filtered,
      filterReason: filterReason,
    );
  }
}

/// 优化后的 OCR 数据：紧凑 TSV + 公共信息 + 来源行记录。
///
/// 完整 OCR 数据与坐标仅保存在本地处理流程，[OptimizedOcrData] 只携带
/// 发送给 AI 所必需的最小数据。
class OptimizedOcrData {
  const OptimizedOcrData({
    required this.tsv,
    required this.header,
    required this.provider,
    required this.region,
    required this.assetType,
    required this.records,
    required this.rawChars,
    required this.optimizedChars,
    required this.filteredNoiseRows,
  });

  /// 紧凑 TSV 文本（含表头与公共信息注释），直接作为 AI 用户消息发送。
  final String tsv;

  /// 表头字段名列表（与 records 的 cells 顺序一致）。
  final List<String> header;

  /// 云厂商（公共信息，TSV 注释中只出现一次）。
  final String? provider;

  /// 地域（公共信息，TSV 注释中只出现一次）。
  final String? region;

  /// 资产类型（公共信息，从截图标题或厂商关键词推断）。
  final String? assetType;

  /// 候选资产行记录（含 row_id、文本、单元格）。
  final List<AssetRowRecord> records;

  /// OCR 原始字符数（用于展示压缩比）。
  final int rawChars;

  /// 优化后字符数（TSV 文本长度）。
  final int optimizedChars;

  /// 被过滤的无关行数量。
  final int filteredNoiseRows;

  /// 实际发送给 AI 的资产行数（不含表头与被过滤的行）。
  int get assetRowCount =>
      records.where((item) => !item.isHeader && !item.filtered).length;

  /// 压缩比例（0~1），优化后相对原始的占比。
  double get compressionRatio {
    if (rawChars == 0) return 0;
    return optimizedChars / rawChars;
  }
}

/// OCR 数据清洗与压缩。
///
/// 处理流程：
/// 1. 借助坐标完成本地表格布局解析（已由 [OcrLayoutParser] 完成）；
/// 2. 识别表头行（含「实例名称」「实例ID」「公网IP」等关键字段）；
/// 3. 合并属于同一资产的多行文字；
/// 4. 去除重复识别内容；
/// 5. 清理无意义空白；
/// 6. 去除确认属于导航栏、按钮及分页区域的文字；
/// 7. 为每个资产行生成稳定来源编号 `R1`、`R2`……；
/// 8. 输出紧凑 TSV：表头只出现一次、公共信息只出现一次、空字段保留。
///
/// 默认 AI 输入**不**包含 BoundingBox、cornerPoints、x、y、width、height、
/// processingTimeMs、重复的 raw_text、重复的 tokens。坐标仅用于本地列对齐，
/// 不直接发送给 AI。
class OcrDataOptimizer {
  const OcrDataOptimizer({
    this.fieldExtractor = const AssetFieldExtractor(),
    this.maxHeaderDistance = 4,
  });

  final AssetFieldExtractor fieldExtractor;

  /// 表头识别后，向下查找资产行的最大距离（用于合并跨行的资产记录）。
  final int maxHeaderDistance;

  /// 表头关键词 → 标准列名映射。
  ///
  /// 兼容阿里云、腾讯云、华为云控制台常见列名，不绑定具体厂商。
  static const Map<String, String> _headerAliases = <String, String>{
    '实例名称': 'name',
    '实例名': 'name',
    '名称': 'name',
    '实例id': 'instance_id',
    '实例id/名称': 'instance_id',
    '实例': 'instance_id',
    '公网ip': 'public_ip',
    '公网地址': 'public_ip',
    'ip地址': 'public_ip',
    '内网ip': 'private_ip',
    '私网ip': 'private_ip',
    '内网地址': 'private_ip',
    '到期时间': 'expires_at',
    '到期': 'expires_at',
    '过期时间': 'expires_at',
    '有效期至': 'expires_at',
    '地域': 'region',
    '可用区': 'region',
    '区域': 'region',
    '计费方式': 'billing_type',
    '计费类型': 'billing_type',
    '付费方式': 'billing_type',
    'cpu': 'cpu',
    '内存': 'memory',
    '带宽': 'bandwidth',
    '系统盘': 'disk',
    '磁盘': 'disk',
    '存储': 'disk',
    '规格': 'spec',
    '实例规格': 'spec',
    '状态': 'status',
    '网络': 'network',
  };

  /// 导航栏、按钮、分页器等无关内容关键词。
  ///
  /// **保守过滤**：只过滤明确属于导航/按钮/分页的整行，
  /// 不会因为关键词命中删除资产行中的业务字段。
  static const List<String> _noiseKeywords = <String>[
    '上一页',
    '下一页',
    '首页',
    '末页',
    '尾页',
    '共',
    '条',
    '页',
    '确定',
    '取消',
    '查询',
    '重置',
    '刷新',
    '导出',
    '创建实例',
    '购买',
    '续费',
    '升级',
    '更多',
    '操作',
    '全部操作',
    '批量',
    '登录',
    '退出',
    '设置',
    '帮助',
    '文档',
    '控制台',
    '工作台',
    '概览',
    '费用',
    '账单',
    '订单',
    '工单',
    '备案',
    '消息',
    '通知',
    '搜索',
  ];

  /// 单独成行且长度极短的纯数字/符号（如「1」「2」「>」「<」），通常是分页器。
  static final RegExp _pureNoiseLine = RegExp(r'^[\s<>0-9·•\-_]{1,4}$');

  /// 分页信息行：形如「共 100 条」「1/5 页」「第 2 页」。
  static final RegExp _paginationLine = RegExp(
    r'^[\s]*共?\s*\d+\s*条.*$|^[\s]*第?\s*\d+\s*页.*$|^\s*\d+\s*/\s*\d+\s*页?\s*$',
  );

  /// 把本地识别结果转换为紧凑 TSV。
  ///
  /// [approvedText] 为用户编辑/脱敏后的文本；一旦提供，**不再使用原始坐标**，
  /// 避免被删除的敏感内容通过坐标还原。
  OptimizedOcrData optimize({
    required OcrResult ocrResult,
    required List<OcrRow> rows,
    String? approvedText,
    AssetRuleHints? hints,
  }) {
    final rawText = (approvedText ?? ocrResult.rawText).trim();
    final rawChars = rawText.length;

    // 用户编辑过文本时，丢弃坐标，直接按文本行解析。
    // 这种情况下表格列对齐精度会下降，但保证脱敏有效。
    final useCoordinates = approvedText == null && rows.isNotEmpty;
    final effectiveRows = useCoordinates ? rows : _textToRows(rawText);

    final hints_ = hints ?? fieldExtractor.extractFromText(rawText);
    final headerRow = _detectHeader(effectiveRows);
    final provider = hints_.provider;
    final region = _detectRegion(effectiveRows, hints_);
    final assetType = _detectAssetType(effectiveRows, hints_);

    final header = headerRow != null
        ? _extractHeaderFields(headerRow)
        : _defaultHeader();

    final records = <AssetRowRecord>[];
    var filteredNoise = 0;
    // 数据行计数器：跳过表头行及表头之前的标题行时不递增，
    // 保证 R1、R2、R3… 与表头之后的数据行一一对应。
    var dataRowIndex = 0;

    if (headerRow != null) {
      records.add(
        AssetRowRecord(
          rowId: 'R0',
          text: headerRow.text,
          cells: header,
          isHeader: true,
        ),
      );
    }

    // 表头之前的行（如「阿里云 ECS 实例列表」标题）不分配 rowId，
    // 避免占用资产行编号。
    final headerIndex = headerRow == null
        ? -1
        : effectiveRows.indexOf(headerRow);

    for (var i = 0; i < effectiveRows.length; i++) {
      final row = effectiveRows[i];
      // 表头存在时，只处理表头之后的行。
      if (headerIndex >= 0 && i <= headerIndex) continue;

      if (row.text == headerRow?.text) continue;
      dataRowIndex++;
      final rowId = 'R$dataRowIndex';

      final noiseReason = _classifyNoise(row.text);
      if (noiseReason != null) {
        filteredNoise++;
        records.add(
          AssetRowRecord(
            rowId: rowId,
            text: row.text,
            cells: const <String>[],
            filtered: true,
            filterReason: noiseReason,
          ),
        );
        continue;
      }

      final cells = _splitCells(row, header, headerRow);
      records.add(AssetRowRecord(rowId: rowId, text: row.text, cells: cells));
    }

    final tsv = _buildTsv(
      header: header,
      records: records,
      provider: provider,
      region: region,
      assetType: assetType,
    );

    return OptimizedOcrData(
      tsv: tsv,
      header: header,
      provider: provider,
      region: region,
      assetType: assetType,
      records: records,
      rawChars: rawChars,
      optimizedChars: tsv.length,
      filteredNoiseRows: filteredNoise,
    );
  }

  /// 把纯文本按换行拆成伪 OcrRow（无坐标，仅用于用户编辑后的兜底）。
  List<OcrRow> _textToRows(String text) {
    final lines = text.split(RegExp(r'\r?\n'));
    final result = <OcrRow>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      // 用空白拆分作为伪 token，便于后续列拆分。
      final tokens = trimmed
          .split(RegExp(r'\s{2,}|\t'))
          .where((item) => item.isNotEmpty)
          .map((item) => OcrToken(text: item, boundingBox: Rect.zero))
          .toList(growable: false);
      if (tokens.isEmpty) continue;
      result.add(OcrRow(tokens));
    }
    return result;
  }

  /// 检测表头行：含至少 2 个已知表头关键词的行视为表头。
  OcrRow? _detectHeader(List<OcrRow> rows) {
    OcrRow? best;
    var bestScore = 0;
    for (final row in rows.take(maxHeaderDistance)) {
      final lower = row.text.toLowerCase().replaceAll(RegExp(r'\s+'), '');
      var score = 0;
      for (final keyword in _headerAliases.keys) {
        if (lower.contains(keyword)) score++;
      }
      if (score > bestScore) {
        bestScore = score;
        best = row;
      }
    }
    // 至少命中 2 个表头关键词才认定为表头，避免误判。
    return bestScore >= 2 ? best : null;
  }

  /// 从表头行提取标准列名列表。
  List<String> _extractHeaderFields(OcrRow headerRow) {
    final cells = _splitRowByWhitespace(headerRow);
    final result = <String>[];
    final used = <String>{};
    for (final cell in cells) {
      final normalized = cell.toLowerCase().replaceAll(RegExp(r'[\s_/]'), '');
      final standard =
          _headerAliases[normalized] ??
          _headerAliases[cell.toLowerCase().trim()] ??
          _findAliasContains(normalized);
      final name = standard ?? _sanitizeHeaderCell(cell);
      // 列名去重，避免表头重复出现「name name」。
      final unique = _uniqueName(name, used);
      result.add(unique);
      used.add(unique);
    }
    return result.isEmpty ? _defaultHeader() : result;
  }

  String? _findAliasContains(String normalized) {
    for (final entry in _headerAliases.entries) {
      if (normalized.contains(entry.key)) return entry.value;
    }
    return null;
  }

  String _uniqueName(String base, Set<String> used) {
    if (!used.contains(base)) return base;
    var index = 2;
    while (used.contains('$base$index')) {
      index++;
    }
    return '$base$index';
  }

  String _sanitizeHeaderCell(String cell) {
    final cleaned = cell.trim().replaceAll(RegExp(r'[\s/]'), '_');
    return cleaned.isEmpty ? 'col' : cleaned.toLowerCase();
  }

  /// 按列拆分一行：有表头时按列数对齐，无表头时按多空白拆分。
  List<String> _splitCells(OcrRow row, List<String> header, OcrRow? headerRow) {
    final tokens = _splitRowByWhitespace(row);
    if (header.isEmpty || tokens.isEmpty) return tokens;

    // 简单按 token 数量与表头列数对齐：
    // - token 数 == 列数：直接对应；
    // - token 数 > 列数：多出的 token 合并到最后一列（通常是名称带空格）；
    // - token 数 < 列数：缺少的列补空字符串，避免字段错位。
    if (tokens.length == header.length) return tokens;
    if (tokens.length > header.length) {
      final head = tokens.sublist(0, header.length - 1);
      final tail = tokens.sublist(header.length - 1).join(' ');
      return <String>[...head, tail];
    }
    final padded = <String>[...tokens];
    while (padded.length < header.length) {
      padded.add('');
    }
    return padded;
  }

  /// 按多空白或制表符拆分一行为单元格。
  ///
  /// 单个空格不拆分（避免把「web 01」拆成两列），≥2 个空格或制表符才拆分。
  List<String> _splitRowByWhitespace(OcrRow row) {
    final text = row.text.trim();
    if (text.isEmpty) return const <String>[];
    // 优先按多空白/制表符拆分；若结果只有一列，再尝试按单空格拆分（兜底）。
    final cells = text
        .split(RegExp(r'\t|\s{2,}'))
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    if (cells.length >= 2) return cells;
    return text
        .split(RegExp(r'\s+'))
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }

  /// 默认表头（未识别到表头时使用，按常见云主机列表顺序）。
  List<String> _defaultHeader() {
    return const <String>['name', 'instance_id', 'public_ip', 'expires_at'];
  }

  /// 分类无关行：返回过滤原因，null 表示保留。
  String? _classifyNoise(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '空行';
    if (_pureNoiseLine.hasMatch(trimmed)) return '分页器/符号';
    if (_paginationLine.hasMatch(trimmed)) return '分页信息';
    // 单独成行的导航/按钮关键词（整行就是一个关键词）才过滤，
    // 避免误删资产行中包含「续费」等字样的业务字段。
    final lower = trimmed.toLowerCase();
    for (final keyword in _noiseKeywords) {
      if (lower == keyword || lower == '$keyword>' || lower == '<$keyword') {
        return '导航/按钮';
      }
    }
    return null;
  }

  /// 从识别文本或行中提取地域。
  ///
  /// 阿里云 `cn-hangzhou`、腾讯云 `ap-guangzhou`、华为云 `cn-east-3` 等。
  /// 数字部分可选（阿里云地域常为字母结尾，华为云带数字）。
  String? _detectRegion(List<OcrRow> rows, AssetRuleHints hints) {
    // 不使用 \b 边界，避免中文混排时边界判定异常。
    final regionPattern = RegExp(
      r'(?:cn|ap|eu|us|af|me)-[a-z]+(?:-\d+)?',
      caseSensitive: false,
    );
    for (final row in rows.take(10)) {
      final match = regionPattern.firstMatch(row.text);
      if (match != null) return match.group(0);
    }
    // 兼容「华东1」「华北2」这类中文地域写法。
    final cjkRegion = RegExp(r'(华东|华北|华南|西南|华中|华北|华东)[12]');
    for (final row in rows.take(10)) {
      final match = cjkRegion.firstMatch(row.text);
      if (match != null) return match.group(0);
    }
    return null;
  }

  /// 推断资产类型（从截图标题或厂商关键词）。
  String? _detectAssetType(List<OcrRow> rows, AssetRuleHints hints) {
    final text = rows.take(8).map((item) => item.text).join(' ').toLowerCase();
    if (text.contains('ecs') || text.contains('云服务器')) return 'cloud_server';
    if (text.contains('轻量')) return 'virtual_machine';
    if (text.contains('rds') || text.contains('数据库')) return 'database';
    if (text.contains('oss') || text.contains('对象存储') || text.contains('cos')) {
      return 'object_storage';
    }
    if (text.contains('slb') || text.contains('负载均衡')) return 'load_balancer';
    if (text.contains('cdn')) return 'cdn';
    if (text.contains('ssl') || text.contains('证书')) return 'ssl_certificate';
    if (text.contains('域名') || text.contains('domain')) return 'domain';
    return null;
  }

  /// 生成紧凑 TSV：注释公共信息 → 表头 → 资产行。
  ///
  /// 表头只出现一次，公共信息只出现一次，空字段保留为空（不写 null），
  /// 字段中的分隔符与换行符会被转义，避免破坏 TSV 结构。
  String _buildTsv({
    required List<String> header,
    required List<AssetRowRecord> records,
    required String? provider,
    required String? region,
    required String? assetType,
  }) {
    final buffer = StringBuffer();
    if (provider != null) buffer.writeln('# Provider: $provider');
    if (region != null) buffer.writeln('# Region: $region');
    if (assetType != null) buffer.writeln('# AssetType: $assetType');
    buffer.writeln('row_id\t${header.join('\t')}');

    for (final record in records) {
      if (record.isHeader || record.filtered) continue;
      final rowId = record.rowId;
      if (record.cells.isEmpty) {
        buffer.writeln('$rowId\t${_escapeCell(record.text)}');
        continue;
      }
      final escaped = record.cells.map(_escapeCell).join('\t');
      buffer.writeln('$rowId\t$escaped');
    }
    return buffer.toString().trimRight();
  }

  /// 转义 TSV 单元格中的制表符与换行符。
  ///
  /// 不修改实例 ID、IP、日期等业务字段值，只转义会破坏 TSV 结构的控制字符。
  String _escapeCell(String value) {
    if (value.isEmpty) return '';
    return value
        .replaceAll('\t', ' ')
        .replaceAll('\r', ' ')
        .replaceAll('\n', ' ')
        .trim();
  }
}
