import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/features/ai_assistant/data/models/chat_message.dart';
import 'package:zodiac/features/ai_assistant/data/models/chat_session.dart';
import 'package:zodiac/features/ai_assistant/domain/chat_context_builder.dart';
import 'package:zodiac/features/ai_assistant/domain/operations/ai_operation_payload.dart';
import 'package:zodiac/features/ai_assistant/presentation/providers/chat_tool_labels.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/domain/services/task_rules.dart';

/// V3.3.2 拆分出的纯逻辑单元的行为保护测试。
///
/// 这些规则在重构前散落在 `TaskService`、`ChatNotifier` 与
/// `AiOperationExecutor` 内部，只能通过上层复杂对象间接验证；
/// 拆出后直接断言规则本身，后续修改不会悄悄改变业务行为。
void main() {
  group('TaskRules 标题与描述', () {
    test('标题去空格后不能为空', () {
      expect(TaskRules.normalizeTitle('  续费  '), '续费');
      expect(
        () => TaskRules.normalizeTitle('   '),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('请输入任务标题'),
          ),
        ),
      );
    });

    test('空描述归一为 null，超长描述报错', () {
      expect(TaskRules.normalizeDescription('   '), isNull);
      expect(TaskRules.normalizeDescription(null), isNull);
      expect(TaskRules.normalizeDescription(' 巡检 '), '巡检');
      expect(
        () => TaskRules.normalizeDescription('x' * 5000),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('TaskRules 时间与周期', () {
    test('提醒时间必须晚于当前时间', () {
      expect(
        () => TaskRules.requireFutureReminder(
          DateTime.now().subtract(const Duration(minutes: 1)),
        ),
        throwsA(isA<AppException>()),
      );
      expect(
        () => TaskRules.requireFutureReminder(
          DateTime.now().add(const Duration(hours: 1)),
        ),
        returnsNormally,
      );
    });

    test('周/月重复必须给出具体规则', () {
      expect(
        () => TaskRules.validateRepeatRule(RepeatType.weekly, null),
        throwsA(isA<AppException>()),
      );
      expect(
        () => TaskRules.validateRepeatRule(
          RepeatType.weekly,
          RepeatRule.weekly(3),
        ),
        returnsNormally,
      );
      // 单次任务不需要规则
      expect(
        () => TaskRules.validateRepeatRule(RepeatType.none, null),
        returnsNormally,
      );
    });

    test('提前提醒天数必须在 0~365 之间', () {
      expect(
        () => TaskRules.validateExpiry(null, -1),
        throwsA(isA<AppException>()),
      );
      expect(
        () => TaskRules.validateExpiry(null, 366),
        throwsA(isA<AppException>()),
      );
      expect(() => TaskRules.validateExpiry(null, 7), returnsNormally);
      expect(
        () => TaskRules.validateExpiry(DateTime(1999, 12, 31), null),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('AiOperationPayload 解析', () {
    test('UTC 时间转本地，空格分隔也支持', () {
      final parsed = AiOperationPayload.parseNullableTime(
        '2026-12-08 09:30:00',
      );
      expect(parsed, isNotNull);
      expect(parsed!.hour, 9);

      final utc = AiOperationPayload.parseNullableTime('2026-12-08T01:30:00Z');
      expect(utc!.isUtc, isFalse);
      expect(utc.toUtc().hour, 1);
    });

    test('非法与空值返回 null，不抛错', () {
      expect(AiOperationPayload.parseNullableTime(''), isNull);
      expect(AiOperationPayload.parseNullableTime(42), isNull);
      expect(AiOperationPayload.parseNullableTime('not-a-date'), isNull);
      expect(
        () => AiOperationPayload.parseTime(null),
        throwsA(isA<AppException>()),
      );
    });

    test('整数兼容字符串与 num', () {
      expect(AiOperationPayload.intOf(7), 7);
      expect(AiOperationPayload.intOf(' 7 '), 7);
      expect(AiOperationPayload.intOf(7.9), 7);
      expect(AiOperationPayload.intOf('x'), isNull);
      expect(AiOperationPayload.intOf(null), isNull);
    });

    test('周期规则只按类型解析，非周期任务返回 null', () {
      expect(
        AiOperationPayload.ruleOf(RepeatType.none, <String, Object?>{
          'weekday': 2,
        }),
        isNull,
      );
      final weekly = AiOperationPayload.ruleOf(
        RepeatType.weekly,
        <String, Object?>{'weekday': 2},
      );
      expect(weekly?.weekday, 2);
      final monthly = AiOperationPayload.ruleOf(
        RepeatType.monthly,
        <String, Object?>{'day': 15},
      );
      expect(monthly?.dayOfMonth, 15);
    });
  });

  group('ChatContextBuilder', () {
    test('历史只保留已完成的用户/助手消息，最多 20 条', () {
      final messages = <ChatMessage>[
        for (var i = 0; i < 30; i++)
          ChatMessage(
            id: 'm$i',
            sessionId: 's1',
            role: i.isEven ? ChatRole.user : ChatRole.assistant,
            content: '内容$i',
            createdAt: DateTime(2026, 1, 1).add(Duration(minutes: i)),
            status: ChatMessageStatus.done,
          ),
        ChatMessage(
          id: 'failed',
          sessionId: 's1',
          role: ChatRole.assistant,
          content: '失败内容',
          createdAt: DateTime(2026, 1, 2),
          status: ChatMessageStatus.failed,
        ),
      ];
      final history = ChatContextBuilder.buildHistory(messages);
      expect(history.length, ChatContextBuilder.historyLimit);
      expect(history.last['content'], '内容29');
      expect(
        history.any((item) => item['content'] == '失败内容'),
        isFalse,
        reason: '失败消息不得进入上下文',
      );
    });

    test('页面上下文只在非空时拼接，并提示必须调用工具', () {
      final base = ChatContextBuilder.buildSystemPrompt(
        timezoneName: 'Asia/Shanghai',
      );
      final withContext = ChatContextBuilder.buildSystemPrompt(
        timezoneName: 'Asia/Shanghai',
        contextNote: 'task_id=abc；asset_id=def',
      );
      expect(withContext.length, greaterThan(base.length));
      expect(withContext, contains('task_id=abc'));
      expect(withContext, contains('必须调用本地查询工具'));
      // 空上下文不应产生额外段落
      expect(
        ChatContextBuilder.buildSystemPrompt(
          timezoneName: 'Asia/Shanghai',
          contextNote: '   ',
        ),
        base,
      );
    });

    test('会话标题单行且最多 20 字', () {
      expect(ChatContextBuilder.deriveTitle('  查\n今天 的任务 '), '查 今天 的任务');
      expect(ChatContextBuilder.deriveTitle('x' * 40).length, 21);
      expect(ChatContextBuilder.deriveTitle('x' * 40).endsWith('…'), isTrue);
    });
  });

  group('聊天工具提示文案', () {
    test('已知工具返回专属文案，未知工具回落到通用文案', () {
      expect(chatToolLabel('get_pending_tasks'), isNotEmpty);
      expect(chatToolLabel('unknown_tool_xyz'), isNotEmpty);
    });
  });
}
