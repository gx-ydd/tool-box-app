import '../../../core/utils/date_time_utils.dart';
import '../../../core/utils/logger_utils.dart';
import '../data/models/chat_message.dart';
import '../data/models/chat_session.dart';
import 'ai_prompts.dart';
import 'local_task_query_service.dart';

/// 组装每次请求所需上下文：System Prompt、分类摘要、历史消息范围。
///
/// 单独抽出（V3.3.2）的原因：
/// - 上下文策略（保留多少轮历史、注入哪些业务数据）是业务规则，
///   不应该埋在 `ChatNotifier` 里，也不应该由页面决定；
/// - 安全上只注入**业务对象 ID 与名称**，正文由工具按权限查询；
/// - 可以脱离 Riverpod 直接做单元测试。
class ChatContextBuilder {
  ChatContextBuilder({required LocalTaskQueryService queryService})
    : _queryService = queryService;

  /// 历史消息最多保留的轮数（user+assistant 合计）。
  static const int historyLimit = 20;

  final LocalTaskQueryService _queryService;

  /// 构造 System Prompt；[contextNote] 为页面注入的业务对象 ID 说明。
  ///
  /// 纯函数：不依赖业务服务，便于在任意入口复用与单独测试。
  static String buildSystemPrompt({
    required String timezoneName,
    String? categorySummary,
    String? contextNote,
  }) {
    final now = DateTime.now();
    final base = AiPrompts.system(
      now: now,
      weekday: DateTimeUtils.weekdayLabel(now.weekday),
      timezone: timezoneName,
      categorySummary: categorySummary,
    );
    if (contextNote == null || contextNote.trim().isEmpty) return base;
    return '$base\n\n当前页面上下文（由本地应用注入，仅包含业务对象 ID）：\n'
        '${contextNote.trim()}\n'
        '如需读取对象内容，必须调用本地查询工具；查不到时必须如实说明。';
  }

  /// 分类列表摘要，用于让模型知道有哪些分类可选。
  Future<String?> buildCategorySummary() async {
    try {
      final categories = await _queryService.categories();
      if (categories.isEmpty) return null;
      final buffer = StringBuffer();
      for (final item in categories) {
        buffer.writeln(
          '- ${item['name']}（id=${item['category_id']}）：${item['strategy_label']}',
        );
      }
      return buffer.toString();
    } on Object catch (error) {
      LoggerUtils.w('构建分类摘要失败：$error');
      return null;
    }
  }

  /// 取最近若干条已完成/已停止的消息作为对话历史。
  ///
  /// 失败与流式中的消息不进入历史，避免把半截内容发给模型。
  static List<Map<String, dynamic>> buildHistory(List<ChatMessage> messages) {
    final finished = messages
        .where(
          (item) =>
              item.role == ChatRole.user || item.role == ChatRole.assistant,
        )
        .where(
          (item) =>
              item.status == ChatMessageStatus.done ||
              item.status == ChatMessageStatus.stopped,
        )
        .where((item) => item.content.trim().isNotEmpty)
        .toList(growable: false);

    final recent = finished.length > historyLimit
        ? finished.sublist(finished.length - historyLimit)
        : finished;

    return recent
        .map(
          (item) => <String, dynamic>{
            'role': item.role.wire,
            'content': item.content,
          },
        )
        .toList(growable: false);
  }

  /// 用首条用户消息生成会话标题（单行、最多 20 字）。
  static String deriveTitle(String content) {
    final singleLine = content.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLine.length <= 20) return singleLine;
    return '${singleLine.substring(0, 20)}…';
  }
}
