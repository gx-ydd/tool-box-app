import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/app_providers.dart';
import '../router/app_router.dart';
import '../router/route_path.dart';
import '../theme/app_theme.dart';
import '../../core/constants/app_strings.dart';
import '../../core/exceptions/app_exception.dart';
import '../../core/security/sensitive_data_guard.dart';
import '../../core/widgets/app_dialogs.dart';
import '../../features/ai_assistant/data/models/chat_session.dart';
import '../../features/ai_assistant/presentation/providers/ai_panel_provider.dart';
import '../../features/ai_assistant/presentation/providers/chat_providers.dart';
import '../../features/ai_assistant/presentation/widgets/ai_operation_card.dart';
import '../../features/knowledge_base/data/models/knowledge_document.dart';
import '../../features/knowledge_base/domain/services/knowledge_document_service.dart';

/// 全局 AI 悬浮入口与半屏对话面板。
///
/// 实现要点：
/// - 使用 App 内部 Stack，不申请系统悬浮窗权限，不在其他 App 之上显示；
/// - 位置保存为 0~1 相对比例，避免不同屏幕尺寸下移出可视区域；
/// - 敏感页面（MFA、密码、二维码、JWT、AI 配置）自动隐藏入口且不采集上下文；
/// - 面板开合状态放在 `aiPanelOpenProvider`，由 `MainShellPage` 的返回键拦截共用，
///   避免「面板还开着，返回键却把整个工作台页面弹掉」导致的渲染树撕裂；
/// - 关闭面板保留当前会话，已开始的请求可以继续或由用户停止。
class AiFloatingOverlay extends ConsumerStatefulWidget {
  const AiFloatingOverlay({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AiFloatingOverlay> createState() => _AiFloatingOverlayState();
}

class _AiFloatingOverlayState extends ConsumerState<AiFloatingOverlay> {
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();

  double _x = 1;
  double _y = 0.8;
  double _panelHeightRatio = 0.75;
  bool _dragging = false;

  /// 当前路由位置。由 router delegate 监听驱动，不依赖 build 期间向上查找 GoRouter。
  String _location = '';
  GoRouter? _router;

  /// 面板开合 Notifier 与销毁标记。
  ///
  /// 路由监听、拖拽回调都可能在元素失活后触发；Riverpod 3 的 `ref` 依赖
  /// BuildContext，此时 `ref.read` 会直接抛错，因此提前取出 Notifier 实例。
  late final AiPanelNotifier _panelController;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(appSettingsServiceProvider);
    _x = settings.aiFloatingX;
    _y = settings.aiFloatingY;
    _panelHeightRatio = settings.aiPanelHeightRatio;

    _panelController = ref.read(aiPanelOpenProvider.notifier);
    _router = ref.read(routerProvider);
    _location = _readLocation();
    _router?.routerDelegate.addListener(_handleLocationChanged);
  }

  @override
  void dispose() {
    _disposed = true;
    _router?.routerDelegate.removeListener(_handleLocationChanged);
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// 路由变化时同步位置，保证进入敏感页面能立即隐藏入口。
  ///
  /// 只在位置真正变化时 `setState`，避免每次导航都重建包含导航树的 Stack。
  void _handleLocationChanged() {
    if (_disposed || !mounted) return;
    final next = _readLocation();
    if (next == _location) return;
    setState(() => _location = next);
    // 进入敏感页面时立即收起面板，避免验证器等界面上残留 AI 入口。
    if (SensitiveDataGuard.isSensitiveLocation(next)) {
      _focus.unfocus();
      _panelController.close();
    }
  }

  void _closePanel() {
    _focus.unfocus();
    _panelController.close();
  }

  String _readLocation() {
    try {
      return _router?.routerDelegate.currentConfiguration.uri.toString() ?? '';
    } on Object {
      return '';
    }
  }

  /// 页面上下文：只传业务对象 ID，由本地服务按需取数。
  String? _contextNote(String location) {
    final uri = Uri.tryParse(location);
    if (uri == null) return null;
    final segments = uri.pathSegments;
    if (segments.length >= 2 && segments.first == 'task') {
      final id = segments[1];
      if (!RegExp(r'^[0-9a-fA-F\-]{8,}$').hasMatch(id)) return null;
      return '用户当前在任务详情页，任务执行记录 ID = $id。'
          '需要任务内容时请调用 get_task_details（instance_id 传该值）。';
    }
    if (segments.length >= 2 && segments.first == 'assets') {
      final id = segments[1];
      if (!RegExp(r'^[0-9a-fA-F\-]{8,}$').hasMatch(id)) return null;
      return '用户当前在资产详情页，资产 ID = $id。'
          '如需资产信息请通过本地任务/资产查询工具获取，不要臆造。';
    }
    if (segments.length >= 3 &&
        segments[0] == 'knowledge' &&
        segments[1] == 'doc') {
      final id = segments[2];
      if (!RegExp(r'^[0-9a-fA-F\-]{8,}$').hasMatch(id)) return null;
      return '用户当前在知识文档详情页，文档 ID = $id。'
          '仅当用户明确要求时，才可调用 get_knowledge_document 读取内容；'
          '若该文档禁止 AI 读取，工具会返回无权限，必须如实告知用户。';
    }
    return null;
  }

  Future<void> _persistPosition() async {
    await ref.read(appSettingsServiceProvider).setAiFloatingPosition(_x, _y);
  }

  void _snapToEdge(Size size) {
    if (!ref.read(appSettingsServiceProvider).aiFloatingSnapEdge) return;
    _x = _x < 0.5 ? 0.0 : 1.0;
    _y = _y.clamp(0.0, 1.0);
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    final note = _contextNote(_location);
    await ref.read(chatProvider.notifier).send(text, contextNote: note);
  }

  /// 历史会话：用 `showModalBottomSheet` 的返回值回传选中项。
  ///
  /// 不在 `pop()` 之后同步切换会话——那会在同一帧里「移除路由」并「重建祖先树」，
  /// 是触发渲染对象重复 detach 的直接原因；改为等底部弹层完全关闭后再切换。
  Future<void> _showHistory() async {
    final sessions = ref.read(chatProvider).sessions;
    final selected = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  AppStrings.chatHistory,
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
              Expanded(
                child: sessions.isEmpty
                    ? const Center(child: Text(AppStrings.noHistory))
                    : ListView.builder(
                        itemCount: sessions.length,
                        itemBuilder: (context, index) {
                          final session = sessions[index];
                          return ListTile(
                            leading: const Icon(Icons.chat_bubble_outline),
                            title: Text(
                              session.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () =>
                                Navigator.of(sheetContext).pop(session.id),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    await ref.read(chatProvider.notifier).openSession(selected);
  }

  @override
  Widget build(BuildContext context) {
    final sensitive = SensitiveDataGuard.isSensitiveLocation(_location);
    final settings = ref.watch(appSettingsServiceProvider);
    final panelOpen = ref.watch(aiPanelOpenProvider);
    final chat = ref.watch(chatProvider);
    final layerVisible = settings.aiFloatingEnabled && !sensitive;
    final panelVisible = layerVisible && panelOpen;

    return Stack(
      children: <Widget>[
        widget.child,
        // 遮罩与面板常驻树中，只用 Offstage 控制可见性。
        // Riverpod 在 unmount 时才关闭订阅：若在流式输出期间把面板移出树，
        // 同一帧内到达的 token 会把已失活元素标记为脏，触发
        // 「dirty widget in the wrong build scope」及随后的渲染对象重复 detach。
        Positioned.fill(
          child: Offstage(
            offstage: !panelVisible,
            child: GestureDetector(
              onTap: _closePanel,
              child: Container(color: Colors.black.withValues(alpha: 0.25)),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Offstage(
            offstage: !panelVisible,
            child: _buildPanel(context, chat),
          ),
        ),
        if (layerVisible && !panelOpen) _buildFloatingButton(context, chat),
      ],
    );
  }

  Widget _buildFloatingButton(BuildContext context, ChatState chat) {
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final height = media.size.height;
    const size = 52.0;
    // 避免遮挡底部导航：把相对位置限制在可用区域内部。
    final maxTop = height - size - media.padding.bottom - 96;
    final minTop = media.padding.top + 72;
    final left = (_x * (width - size - 16)).clamp(8.0, width - size - 8);
    final top = (_y * (maxTop - minTop) + minTop).clamp(minTop, maxTop);

    return Positioned(
      left: left,
      top: top,
      child: GestureDetector(
        onPanStart: (_) => setState(() => _dragging = true),
        onPanUpdate: (details) {
          setState(() {
            _x = ((left + details.delta.dx) / (width - size - 16)).clamp(
              0.0,
              1.0,
            );
            _y = ((top + details.delta.dy - minTop) / (maxTop - minTop)).clamp(
              0.0,
              1.0,
            );
          });
        },
        onPanEnd: (_) async {
          setState(() => _dragging = false);
          _snapToEdge(media.size);
          await _persistPosition();
        },
        onTap: _panelController.open,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            shape: BoxShape.circle,
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: _dragging ? 0.28 : 0.18),
                blurRadius: _dragging ? 16 : 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            children: <Widget>[
              const Center(
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              if (chat.isGenerating)
                const Positioned(
                  right: 10,
                  top: 10,
                  child: SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 先收起面板，再在下一帧推入全屏页。
  ///
  /// 同一帧内「收缩面板」＋「压入路由」会让导航树在路由动画开始前重建，
  /// 容易出现渲染对象重复 detach，因此统一延后一帧。
  void _openFullScreen() {
    _closePanel();
    final router = _router;
    if (router == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      router.push(RoutePath.assistant);
    });
  }

  Widget _buildPanel(BuildContext context, ChatState chat) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final height = media.size.height * _panelHeightRatio;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpacing.radiusXl),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 20),
        ],
      ),
      child: Column(
        children: <Widget>[
          // 拖动手柄：上下拖动调整高度。
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (details) {
              setState(() {
                _panelHeightRatio =
                    (_panelHeightRatio - details.delta.dy / media.size.height)
                        .clamp(0.4, 1.0);
              });
            },
            onVerticalDragEnd: (_) async {
              await ref
                  .read(appSettingsServiceProvider)
                  .setAiPanelHeightRatio(_panelHeightRatio);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              children: <Widget>[
                const Icon(Icons.auto_awesome_rounded, size: 18),
                const SizedBox(width: 6),
                Text(
                  AppStrings.assistantTitle,
                  style: theme.textTheme.titleSmall,
                ),
                const Spacer(),
                IconButton(
                  tooltip: AppStrings.newChat,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => ref.read(chatProvider.notifier).newSession(),
                  icon: const Icon(Icons.add_comment_outlined, size: 18),
                ),
                IconButton(
                  tooltip: AppStrings.chatHistory,
                  visualDensity: VisualDensity.compact,
                  onPressed: _showHistory,
                  icon: const Icon(Icons.history_rounded, size: 18),
                ),
                IconButton(
                  tooltip: '全屏',
                  visualDensity: VisualDensity.compact,
                  onPressed: _openFullScreen,
                  icon: const Icon(Icons.open_in_full_rounded, size: 18),
                ),
                IconButton(
                  tooltip: AppStrings.close,
                  visualDensity: VisualDensity.compact,
                  onPressed: _closePanel,
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _buildMessages(context, chat)),
          if (chat.errorMessage != null)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 4,
              ),
              child: Text(
                chat.errorMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _input,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: AppStrings.assistantInputHint,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  IconButton.filled(
                    onPressed: chat.isGenerating
                        ? () => ref.read(chatProvider.notifier).stop()
                        : _send,
                    icon: Icon(
                      chat.isGenerating
                          ? Icons.stop_rounded
                          : Icons.send_rounded,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessages(BuildContext context, ChatState chat) {
    final theme = Theme.of(context);
    if (chat.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!chat.configured) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              AppStrings.assistantNotConfigured,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              AppStrings.assistantNotConfiguredMessage,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.tonal(
              onPressed: () async {
                _closePanel();
                final router = _router;
                if (router != null) {
                  await router.push(RoutePath.aiSettings);
                }
                if (!mounted) return;
                await ref.read(chatProvider.notifier).refreshConfiguration();
              },
              child: const Text(AppStrings.configureNow),
            ),
          ],
        ),
      );
    }
    if (chat.messages.isEmpty) {
      final prompts = _quickPrompts(_location);
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: <Widget>[
          Text(
            AppStrings.assistantWelcomeTitle,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            AppStrings.assistantWelcomeMessage,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          for (final prompt in prompts)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: OutlinedButton(
                onPressed: () {
                  _input.text = prompt;
                  _send();
                },
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(prompt),
                ),
              ),
            ),
        ],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: chat.messages.length,
      itemBuilder: (context, index) {
        final message = chat.messages[index];
        final isUser = message.isUser;
        final operations = chat.operationsOf(message.id);
        return Column(
          crossAxisAlignment: isUser
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: isUser
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.45,
                      ),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: isUser
                  ? Text(message.content)
                  : MarkdownBody(
                      data: message.content.isEmpty
                          ? (chat.isGenerating ? '…' : '')
                          : message.content,
                      onTapLink: (text, href, title) {
                        if (href != null) {
                          showAppSnack(context, '已禁用外部链接跳转');
                        }
                      },
                      styleSheet: MarkdownStyleSheet(
                        p: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                        code: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                        ),
                        h1: theme.textTheme.titleMedium,
                        h2: theme.textTheme.titleSmall,
                        h3: theme.textTheme.labelLarge,
                      ),
                    ),
            ),
            for (final operation in operations)
              AiOperationCard(
                operation: operation,
                executing: chat.executingOperationId == operation.id,
                onConfirm: () =>
                    ref.read(chatProvider.notifier).executeOperation(operation),
                onCancel: () =>
                    ref.read(chatProvider.notifier).cancelOperation(operation),
              ),
            if (message.status == ChatMessageStatus.failed)
              TextButton(
                onPressed: () => ref.read(chatProvider.notifier).retryLast(),
                child: const Text(AppStrings.retry),
              ),
            if (!isUser && message.content.trim().isNotEmpty)
              Row(
                children: <Widget>[
                  TextButton.icon(
                    onPressed: () async {
                      final created = await _saveToKnowledge(message.content);
                      if (!created || !context.mounted) return;
                      showAppSnack(context, '已保存到知识库');
                    },
                    icon: const Icon(Icons.bookmark_add_outlined, size: 14),
                    label: const Text('存为知识'),
                  ),
                ],
              ),
            const SizedBox(height: 6),
          ],
        );
      },
    );
  }

  Future<bool> _saveToKnowledge(String content) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '保存为知识文档',
      message: '将把这条回答保存为「其他」分类下的笔记，默认不允许 AI 读取。可稍后在知识库中编辑分类与内容。',
      confirmText: '保存',
    );
    if (!confirmed) return false;
    final title = content
        .replaceAll(RegExp(r'[#*`>]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    try {
      await ref
          .read(knowledgeDocumentServiceProvider)
          .create(
            KnowledgeDocumentInput(
              title: title.isEmpty
                  ? 'AI 回答 ${DateTime.now().month}-${DateTime.now().day}'
                  : (title.length > 40 ? title.substring(0, 40) : title),
              categoryId: 'other',
              content: content,
              sourceType: KnowledgeSourceType.aiMessage,
            ),
          );
      return true;
    } on Object catch (error) {
      if (mounted) {
        showAppSnack(
          context,
          userMessageOf(error, fallback: '保存失败，请稍后重试'),
          isError: true,
        );
      }
      return false;
    }
  }

  List<String> _quickPrompts(String location) {
    final uri = Uri.tryParse(location);
    final segments = uri?.pathSegments ?? const <String>[];
    if (segments.isNotEmpty && segments.first == 'task') {
      return const <String>['帮我分析这个任务', '把当前任务延迟一周', '生成这个任务的操作步骤'];
    }
    if (segments.isNotEmpty && segments.first == 'assets') {
      return const <String>[
        '这个服务器需要安排哪些巡检任务？',
        '根据当前资产创建续费任务',
        '总结这个资产的历史维护记录',
      ];
    }
    if (segments.isNotEmpty && segments.first == 'knowledge') {
      return const <String>['帮我总结当前文档', '根据这篇文档生成运维检查清单', '搜索与当前故障相关的其他知识'];
    }
    return const <String>[
      '今天有哪些运维任务？',
      '最近有哪些资产即将到期？',
      '帮我制定本周巡检计划',
      '搜索「nginx」相关的知识',
    ];
  }
}
