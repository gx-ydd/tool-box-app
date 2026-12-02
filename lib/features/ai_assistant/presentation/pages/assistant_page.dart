import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/ai_task_operation.dart';
import '../../data/models/chat_message.dart';
import '../../data/models/chat_session.dart';
import '../../domain/ai_prompts.dart';
import '../providers/chat_providers.dart';
import '../widgets/ai_operation_card.dart';

/// Tab 3：AI 助手对话页。
///
/// 支持流式输出、Markdown 渲染、停止生成、重新生成、历史会话与隐私提示。
class AssistantPage extends ConsumerStatefulWidget {
  const AssistantPage({super.key});

  @override
  ConsumerState<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends ConsumerState<AssistantPage> {
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  int _lastMessageCount = 0;
  int _lastContentLength = 0;

  @override
  void dispose() {
    _inputController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _maybeScrollToBottom() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final nearBottom = position.maxScrollExtent - position.pixels < 120;
    if (!nearBottom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatProvider);

    ref.listen<ChatState>(chatProvider, (previous, next) {
      final countChanged = next.messages.length != _lastMessageCount;
      final contentLength = next.messages.fold<int>(
        0,
        (sum, message) => sum + message.content.length,
      );
      final contentChanged = contentLength != _lastContentLength;
      _lastMessageCount = next.messages.length;
      _lastContentLength = contentLength;
      if (countChanged) {
        _scrollToBottom();
      } else if (contentChanged) {
        _maybeScrollToBottom();
      }
      if (next.errorMessage != null &&
          next.errorMessage != previous?.errorMessage) {
        showAppSnack(context, next.errorMessage!, isError: true);
      }
      if (next.noticeMessage != null &&
          next.noticeMessage != previous?.noticeMessage) {
        showAppSnack(context, next.noticeMessage!);
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.assistantTitle),
        actions: <Widget>[
          IconButton(
            tooltip: AppStrings.newChat,
            onPressed: () {
              _inputController.clear();
              ref.read(chatProvider.notifier).newSession();
            },
            icon: const Icon(Icons.add_comment_outlined),
          ),
          IconButton(
            tooltip: AppStrings.chatHistory,
            onPressed: () => _showHistory(context),
            icon: const Icon(Icons.history_rounded),
          ),
          IconButton(
            tooltip: AppStrings.aiSettingsTitle,
            onPressed: () async {
              await context.push(RoutePath.aiSettings);
              await ref.read(chatProvider.notifier).refreshConfiguration();
            },
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (!state.privacyAccepted && state.configured)
            _PrivacyBanner(
              onAccept: () => ref.read(chatProvider.notifier).acceptPrivacy(),
            ),
          Expanded(child: _buildBody(context, state)),
          if (state.isGenerating && state.activeTool != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 1.6),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    state.activeTool!,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          _InputBar(
            controller: _inputController,
            focusNode: _inputFocusNode,
            enabled: state.configured,
            isGenerating: state.isGenerating,
            onSend: _send,
            onStop: () => ref.read(chatProvider.notifier).stop(),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, ChatState state) {
    if (state.isLoading) {
      return const LoadingView();
    }

    if (!state.configured) {
      return EmptyState(
        icon: Icons.settings_suggest_outlined,
        title: AppStrings.assistantNotConfigured,
        message: AppStrings.assistantNotConfiguredMessage,
        actionLabel: AppStrings.configureNow,
        onAction: () async {
          await context.push(RoutePath.aiSettings);
          await ref.read(chatProvider.notifier).refreshConfiguration();
        },
      );
    }

    if (state.messages.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: <Widget>[
          const SizedBox(height: 40),
          EmptyState(
            icon: Icons.auto_awesome_outlined,
            title: AppStrings.assistantWelcomeTitle,
            message: AppStrings.assistantWelcomeMessage,
          ),
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children:
                <String>[
                      '我今天有哪些运维任务？',
                      '目前有哪些逾期任务？',
                      '帮我规划一下今天的处理顺序',
                      '最近一个月完成了多少任务？',
                    ]
                    .map(
                      (prompt) => ActionChip(
                        label: Text(prompt),
                        onPressed: () {
                          _inputController.text = prompt;
                          _send();
                        },
                      ),
                    )
                    .toList(growable: false),
          ),
        ],
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      itemCount: state.messages.length,
      itemBuilder: (context, index) {
        final message = state.messages[index];
        final isLast = index == state.messages.length - 1;
        final operations = message.isUser
            ? const <AiTaskOperation>[]
            : state.operationsOf(message.id);
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _MessageBubble(
                message: message,
                isStreaming: state.streamingMessageId == message.id,
                isLast: isLast,
                onCopy: () => _copy(message.content),
                onRegenerate: () =>
                    ref.read(chatProvider.notifier).regenerate(),
                onRetry: () => ref.read(chatProvider.notifier).retryLast(),
              ),
              for (final operation in operations)
                AiOperationCard(
                  operation: operation,
                  executing: state.executingOperationId == operation.id,
                  onConfirm: () => ref
                      .read(chatProvider.notifier)
                      .executeOperation(operation),
                  onCancel: () => ref
                      .read(chatProvider.notifier)
                      .cancelOperation(operation),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _copy(String content) async {
    if (content.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: content));
    if (!mounted) return;
    showAppSnack(context, AppStrings.copied);
  }

  void _send() {
    final text = _inputController.text;
    if (text.trim().isEmpty) return;
    _inputController.clear();
    _inputFocusNode.requestFocus();
    ref.read(chatProvider.notifier).send(text);
  }

  Future<void> _showHistory(BuildContext context) async {
    final state = ref.read(chatProvider);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.xl,
                    AppSpacing.sm,
                  ),
                  child: Row(
                    children: <Widget>[
                      Text(
                        AppStrings.chatHistory,
                        style: Theme.of(sheetContext).textTheme.titleMedium,
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () {
                          ref.read(chatProvider.notifier).newSession();
                          Navigator.of(sheetContext).pop();
                        },
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text(AppStrings.newChat),
                      ),
                    ],
                  ),
                ),
                if (state.sessions.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.xl),
                    child: Text(AppStrings.noHistory),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: state.sessions.length,
                      itemBuilder: (context, index) {
                        final ChatSession session = state.sessions[index];
                        final selected = session.id == state.sessionId;
                        return ListTile(
                          selected: selected,
                          leading: const Icon(
                            Icons.chat_bubble_outline_rounded,
                          ),
                          title: Text(
                            session.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            session.updatedAt.toLocal().toString().substring(
                              0,
                              16,
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: AppStrings.delete,
                            icon: const Icon(Icons.delete_outline_rounded),
                            onPressed: () async {
                              final confirmed = await showConfirmDialog(
                                sheetContext,
                                title: AppStrings.delete,
                                message: '删除后该会话的聊天记录将无法恢复。',
                                confirmText: AppStrings.delete,
                                destructive: true,
                              );
                              if (!confirmed) return;
                              await ref
                                  .read(chatProvider.notifier)
                                  .deleteSession(session.id);
                              if (sheetContext.mounted) {
                                Navigator.of(sheetContext).pop();
                              }
                            },
                          ),
                          onTap: () {
                            ref
                                .read(chatProvider.notifier)
                                .openSession(session.id);
                            Navigator.of(sheetContext).pop();
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PrivacyBanner extends StatelessWidget {
  const _PrivacyBanner({required this.onAccept});

  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        0,
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.privacy_tip_outlined,
                size: 16,
                color: theme.colorScheme.onSecondaryContainer,
              ),
              const SizedBox(width: 6),
              Text(
                AppStrings.privacyTitle,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            AiPrompts.privacyNotice,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onAccept,
              child: const Text(AppStrings.privacyAgree),
            ),
          ),
        ],
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.isGenerating,
    required this.onSend,
    required this.onStop,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final bool isGenerating;
  final VoidCallback onSend;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(
            top: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                enabled: enabled,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) {
                  if (!isGenerating) onSend();
                },
                decoration: const InputDecoration(
                  hintText: AppStrings.assistantInputHint,
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            SizedBox(
              width: 44,
              height: 44,
              child: isGenerating
                  ? IconButton.filledTonal(
                      tooltip: AppStrings.stopGenerating,
                      onPressed: onStop,
                      icon: const Icon(Icons.stop_rounded),
                    )
                  : IconButton.filled(
                      tooltip: '发送',
                      onPressed: enabled ? onSend : null,
                      icon: const Icon(Icons.arrow_upward_rounded),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.isStreaming,
    required this.isLast,
    required this.onCopy,
    required this.onRegenerate,
    required this.onRetry,
  });

  final ChatMessage message;
  final bool isStreaming;
  final bool isLast;
  final VoidCallback onCopy;
  final VoidCallback onRegenerate;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (message.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(AppSpacing.radiusLg),
              topRight: Radius.circular(AppSpacing.radiusLg),
              bottomLeft: Radius.circular(AppSpacing.radiusLg),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(
            message.content,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onPrimary,
              height: 1.4,
            ),
          ),
        ),
      );
    }

    final failed = message.status == ChatMessageStatus.failed;
    final stopped = message.status == ChatMessageStatus.stopped;
    final showPlaceholder = message.content.trim().isEmpty && isStreaming;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            border: Border.all(
              color: failed
                  ? theme.colorScheme.error.withValues(alpha: 0.5)
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          child: showPlaceholder
              ? Row(
                  children: <Widget>[
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 1.8),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      AppStrings.generating,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                )
              : MarkdownBody(
                  data: message.content,
                  selectable: true,
                  styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                    p: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                    code: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                    ),
                    codeblockDecoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    blockquoteDecoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                  ),
                ),
        ),
        if (!isStreaming) ...<Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2, left: 4),
            child: Row(
              children: <Widget>[
                if (failed || stopped)
                  TextButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text(AppStrings.regenerate),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                else ...<Widget>[
                  IconButton(
                    tooltip: AppStrings.copyMessage,
                    visualDensity: VisualDensity.compact,
                    onPressed: onCopy,
                    icon: const Icon(Icons.copy_rounded, size: 16),
                  ),
                  if (isLast)
                    IconButton(
                      tooltip: AppStrings.regenerate,
                      visualDensity: VisualDensity.compact,
                      onPressed: onRegenerate,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                    ),
                ],
                const Spacer(),
                if (message.model != null)
                  Text(
                    message.model!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
