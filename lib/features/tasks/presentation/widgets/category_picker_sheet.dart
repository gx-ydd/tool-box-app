import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../data/models/task_category.dart';
import 'category_icon.dart';

/// 任务分类选择弹层。
///
/// 分类数量较多（内置 19 个 + 自定义）时，使用带搜索的底部弹层，
/// 避免过长的下拉菜单。
Future<TaskCategory?> showCategoryPicker(
  BuildContext context, {
  required List<TaskCategory> categories,
  String? selectedId,
  bool includeDisabled = false,
}) {
  return showModalBottomSheet<TaskCategory>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _CategoryPickerSheet(
      categories: categories
          .where((item) => includeDisabled || item.isEnabled)
          .toList(growable: false),
      selectedId: selectedId,
    ),
  );
}

class _CategoryPickerSheet extends StatefulWidget {
  const _CategoryPickerSheet({required this.categories, this.selectedId});

  final List<TaskCategory> categories;
  final String? selectedId;

  @override
  State<_CategoryPickerSheet> createState() => _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends State<_CategoryPickerSheet> {
  final TextEditingController _controller = TextEditingController();
  String _keyword = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _keyword.isEmpty
        ? widget.categories
        : widget.categories
              .where(
                (item) =>
                    item.name.toLowerCase().contains(_keyword.toLowerCase()) ||
                    (item.description ?? '').contains(_keyword),
              )
              .toList(growable: false);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.72,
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
              child: Text('选择任务分类', style: theme.textTheme.titleMedium),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: TextField(
                controller: _controller,
                autofocus: false,
                onChanged: (value) => setState(() => _keyword = value.trim()),
                decoration: const InputDecoration(
                  hintText: '搜索分类名称',
                  prefixIcon: Icon(Icons.search_rounded),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(AppSpacing.xl),
                      child: Text('没有匹配的分类'),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final category = filtered[index];
                        final selected = category.id == widget.selectedId;
                        return ListTile(
                          selected: selected,
                          leading: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Color(
                                category.color,
                              ).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusSm,
                              ),
                            ),
                            child: Icon(
                              CategoryIcons.of(category.icon),
                              size: 18,
                              color: Color(category.color),
                            ),
                          ),
                          title: Text(category.name),
                          subtitle: Text(
                            category.strategyLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: selected
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: theme.colorScheme.primary,
                                )
                              : null,
                          onTap: () => Navigator.of(context).pop(category),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
