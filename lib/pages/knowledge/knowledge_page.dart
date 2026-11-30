import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';

import '../../repository/knowledge_tree_data.dart';
import 'knowledge_vm.dart';

/// 体系页面
class KnowledgePage extends StatefulWidget {
  const KnowledgePage({super.key, this.onItemTap});

  /// 点击一级分类时回调
  final ValueChanged<KnowledgeTreeItem>? onItemTap;

  @override
  State<KnowledgePage> createState() => _KnowledgePageState();
}

class _KnowledgePageState extends State<KnowledgePage> {
  KnowledgeViewModel viewModel = KnowledgeViewModel();

  @override
  void initState() {
    super.initState();
    viewModel.getKnowledgeTree();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        return viewModel;
      },
      child: _buildBody(),
    );
  }

  Widget _buildBody() {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async{
            await viewModel.getKnowledgeTree();
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(top: 8.h, bottom: 12.h),
            itemCount: viewModel.knowledgeTreeList.length,
            itemBuilder: (context, index) {
              final item = viewModel.knowledgeTreeList[index];

              return _KnowledgeTreeCard(
                item: item,
                onTap: () {
                  _handleItemTap(item);
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _handleItemTap(KnowledgeTreeItem item) {
    if (widget.onItemTap != null) {
      widget.onItemTap!(item);
      return;
    }

    debugPrint('点击一级分类：${item.name}');
    debugPrint('一级分类 id：${item.id}');
    debugPrint('子分类：${item.children.map((e) => e.name).join(',')}');

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${item.name}，id=${item.id}'),
        duration: const Duration(milliseconds: 800),
      ),
    );

    // 根据你的项目路由进行跳转
    //
    // RouteUtils.push(
    //   context,
    //   SystemArticlePage(
    //     title: item.name,
    //     children: item.visibleChildren,
    //   ),
    // );
  }
}

/// 单个体系卡片
class _KnowledgeTreeCard extends StatelessWidget {
  const _KnowledgeTreeCard({required this.item, required this.onTap});

  final KnowledgeTreeItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final children = item.visibleChildren;

    final childNames = children
        .map((child) => child.name)
        .where((name) => name.isNotEmpty)
        .join('   ');

    return Container(
      margin: EdgeInsets.fromLTRB(8.w, 0, 8.w, 8.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(5.r),
        border: Border.all(color: const Color(0xFFE8E8E8), width: 0.8),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(5.r),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: const Color(0xFF333333),
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (childNames.isNotEmpty) ...[
                        SizedBox(height: 6.h),
                        Text(
                          childNames,
                          style: TextStyle(
                            color: const Color(0xFF666666),
                            fontSize: 11.5.sp,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (children.isNotEmpty) ...[
                  SizedBox(width: 8.w),
                  Icon(
                    Icons.arrow_forward_ios,
                    size: 17.r,
                    color: const Color(0xFF222222),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
