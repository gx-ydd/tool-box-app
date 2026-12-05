import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/widgets/app_dialogs.dart';

/// 知识文档 Markdown 渲染。
///
/// 安全约定：
/// - 不渲染可执行脚本：HTML 只作为普通文本处理，不注入 WebView；
/// - 远程图片不自动加载（避免泄露阅读行为与内网地址），显示占位；
/// - 外链不自动跳转，只提示并允许复制链接。
class KnowledgeMarkdownView extends StatelessWidget {
  const KnowledgeMarkdownView({
    super.key,
    required this.content,
    this.shrinkWrap = true,
  });

  final String content;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (content.trim().isEmpty) {
      return Text(
        '（暂无正文）',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    return MarkdownBody(
      data: content,
      selectable: false,
      shrinkWrap: shrinkWrap,
      onTapLink: (text, href, title) async {
        if (href == null) return;
        final copy = await showConfirmDialog(
          context,
          title: '外部链接',
          message: '为避免误跳转，应用不会直接打开外部链接。\n\n$href',
          confirmText: '复制链接',
          cancelText: '关闭',
        );
        if (copy) {
          await Clipboard.setData(ClipboardData(text: href));
          if (context.mounted) showAppSnack(context, '链接已复制');
        }
      },
      imageBuilder: (uri, title, alt) {
        final isRemote = uri.scheme == 'http' || uri.scheme == 'https';
        if (isRemote) {
          return Container(
            margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.5,
              ),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Row(
              children: <Widget>[
                const Icon(Icons.image_not_supported_outlined, size: 18),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    '远程图片已阻止加载：${uri.toString()}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          );
        }
        return const SizedBox.shrink();
      },
      styleSheet: MarkdownStyleSheet(
        p: theme.textTheme.bodyMedium?.copyWith(height: 1.65),
        h1: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        h2: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        h3: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        blockquote: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontStyle: FontStyle.italic,
        ),
        blockquoteDecoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: theme.colorScheme.primary, width: 3),
          ),
        ),
        code: theme.textTheme.bodyMedium?.copyWith(
          fontFamily: 'monospace',
          backgroundColor: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.6,
          ),
        ),
        codeblockDecoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.55,
          ),
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
        codeblockPadding: const EdgeInsets.all(AppSpacing.md),
        listBullet: theme.textTheme.bodyMedium,
        tableHead: theme.textTheme.bodySmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        tableBody: theme.textTheme.bodySmall,
        tableBorder: TableBorder.all(
          color: theme.colorScheme.outlineVariant,
          width: 0.8,
        ),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
      ),
    );
  }
}

/// 提取 Markdown 中的围栏代码块，供「一键复制」使用。
class MarkdownCodeBlock {
  const MarkdownCodeBlock({required this.language, required this.code});

  final String language;
  final String code;
}

List<MarkdownCodeBlock> extractCodeBlocks(String markdown) {
  final pattern = RegExp(r'```([\w#+\-.]*)\n?([\s\S]*?)```');
  return pattern
      .allMatches(markdown)
      .map(
        (match) => MarkdownCodeBlock(
          language: match.group(1)?.trim() ?? '',
          code: match.group(2)?.trimRight() ?? '',
        ),
      )
      .where((block) => block.code.trim().isNotEmpty)
      .toList(growable: false);
}

/// 代码块一键复制面板。
Future<void> showCodeCopySheet(
  BuildContext context,
  String markdown, {
  String? fallbackContent,
}) async {
  final blocks = extractCodeBlocks(markdown);
  final content = markdown.trim().isNotEmpty
      ? markdown
      : (fallbackContent ?? '');
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: SizedBox(
        height: MediaQuery.of(sheetContext).size.height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                blocks.isEmpty ? '复制正文' : '代码块（${blocks.length}）',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                children: <Widget>[
                  if (blocks.isEmpty)
                    FilledButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: content));
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                          showAppSnack(context, '正文已复制');
                        }
                      },
                      icon: const Icon(Icons.copy_all_outlined, size: 18),
                      label: const Text('复制全部正文'),
                    )
                  else
                    for (final block in blocks)
                      Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Text(
                                    block.language.isEmpty
                                        ? 'code'
                                        : block.language,
                                    style: Theme.of(
                                      sheetContext,
                                    ).textTheme.labelSmall,
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    tooltip: '复制此代码块',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () async {
                                      await Clipboard.setData(
                                        ClipboardData(text: block.code),
                                      );
                                      if (sheetContext.mounted) {
                                        showAppSnack(context, '代码已复制');
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.copy_rounded,
                                      size: 16,
                                    ),
                                  ),
                                ],
                              ),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 180,
                                ),
                                child: SingleChildScrollView(
                                  child: SelectableText(
                                    block.code,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12,
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
