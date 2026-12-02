import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/services/image_source_service.dart';
import '../../../../core/widgets/app_states.dart';
import '../../../../core/utils/debounce_utils.dart';
import '../../data/models/asset_type.dart';
import '../providers/asset_providers.dart';
import '../widgets/asset_card.dart';

/// IT 资产列表。
///
/// 支持类型筛选、关键词搜索与下拉刷新；
/// 右下角入口进入「拍照识别 → AI 结构化 → 确认导入」流程。
class AssetListPage extends ConsumerStatefulWidget {
  const AssetListPage({super.key});

  @override
  ConsumerState<AssetListPage> createState() => _AssetListPageState();
}

class _AssetListPageState extends ConsumerState<AssetListPage> {
  final TextEditingController _search = TextEditingController();
  final Debouncer _debounce = Debouncer();
  AssetType? _type;
  bool _showSearch = false;
  String _keyword = '';

  @override
  void dispose() {
    _debounce.dispose();
    _search.dispose();
    super.dispose();
  }

  AssetFilter get _filter => AssetFilter(type: _type, keyword: _keyword);

  @override
  Widget build(BuildContext context) {
    final assetsAsync = ref.watch(assetListProvider(_filter));
    final counts =
        ref.watch(assetTypeCountsProvider).value ?? const <AssetType, int>{};

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.assetsTitle),
        actions: <Widget>[
          IconButton(
            tooltip: _showSearch ? '关闭搜索' : AppStrings.searchHint,
            onPressed: () {
              setState(() {
                _showSearch = !_showSearch;
                if (!_showSearch) {
                  _search.clear();
                  _keyword = '';
                }
              });
            },
            icon: Icon(
              _showSearch ? Icons.close_rounded : Icons.search_rounded,
            ),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_showSearch)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: TextField(
                controller: _search,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: AppStrings.assetSearchHint,
                  prefixIcon: Icon(Icons.search_rounded, size: 20),
                ),
                onChanged: (value) => _debounce.run(() {
                  if (mounted) setState(() => _keyword = value.trim());
                }),
              ),
            ),
          _TypeFilterBar(
            counts: counts,
            selected: _type,
            onSelect: (type) => setState(() => _type = type),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: assetsAsync.when(
                loading: () => const LoadingView(message: '正在加载资产…'),
                error: (error, stackTrace) => ErrorState(
                  message: AppStrings.loadFailed,
                  onRetry: _refresh,
                ),
                data: (assets) {
                  if (assets.isEmpty) {
                    return ListView(
                      children: <Widget>[
                        SizedBox(
                          height: MediaQuery.of(context).size.height * 0.55,
                          child: EmptyState(
                            title: AppStrings.assetEmptyTitle,
                            message: AppStrings.assetEmptyMessage,
                            icon: Icons.inventory_2_outlined,
                            actionLabel: AppStrings.assetTakePhoto,
                            onAction: () =>
                                _startImport(AssetImageSource.camera),
                          ),
                        ),
                      ],
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      AppSpacing.xxl * 2,
                    ),
                    itemCount: assets.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final asset = assets[index];
                      return AssetCard(
                        key: ValueKey<String>(asset.id),
                        asset: asset,
                        onTap: () =>
                            context.push(RoutePath.assetDetailOf(asset.id)),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showSourceSheet(),
        icon: const Icon(Icons.document_scanner_outlined),
        label: const Text('识别资产'),
      ),
    );
  }

  Future<void> _refresh() async {
    ref.invalidate(assetListProvider);
    ref.invalidate(assetTypeCountsProvider);
    await ref.read(assetListProvider(_filter).future);
  }

  Future<void> _showSourceSheet() async {
    final source = await showModalBottomSheet<AssetImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text(AppStrings.assetTakePhoto),
              subtitle: const Text('对着屏幕拍照，注意避免反光'),
              onTap: () =>
                  Navigator.of(sheetContext).pop(AssetImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text(AppStrings.assetPickGallery),
              subtitle: const Text('选择已截好的控制台或证书截图'),
              onTap: () =>
                  Navigator.of(sheetContext).pop(AssetImageSource.gallery),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    await _startImport(source);
  }

  Future<void> _startImport(AssetImageSource source) async {
    await context.push<void>('${RoutePath.assetImport}?source=${source.name}');
    if (!mounted) return;
    ref.invalidate(assetListProvider);
    ref.invalidate(assetTypeCountsProvider);
  }
}

/// 横向类型筛选条。
class _TypeFilterBar extends StatelessWidget {
  const _TypeFilterBar({
    required this.counts,
    required this.selected,
    required this.onSelect,
  });

  final Map<AssetType, int> counts;
  final AssetType? selected;
  final ValueChanged<AssetType?> onSelect;

  @override
  Widget build(BuildContext context) {
    final total = counts.values.fold<int>(0, (sum, item) => sum + item);
    final types = AssetType.values
        .where((type) => (counts[type] ?? 0) > 0)
        .toList(growable: false);

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: ChoiceChip(
              label: Text('全部 $total'),
              selected: selected == null,
              onSelected: (_) => onSelect(null),
            ),
          ),
          for (final type in types)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: ChoiceChip(
                label: Text('${type.label} ${counts[type]}'),
                selected: selected == type,
                onSelected: (_) => onSelect(selected == type ? null : type),
              ),
            ),
        ],
      ),
    );
  }
}
