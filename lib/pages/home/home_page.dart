import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_swiper_view/flutter_swiper_view.dart';
import 'package:provider/provider.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';
import 'package:zodiac/pages/home/home_vm.dart';
import 'package:zodiac/route/routes.dart';
import 'package:html_unescape/html_unescape.dart';
import '../../common_ui/html_text.dart';
import '../../repository/home_list_data.dart';
import '../../route/route_utils.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<StatefulWidget> createState() {
    return _HomePageState();
  }
}

class _HomePageState extends State<HomePage> {
  HomeViewModel viewModel = HomeViewModel();
  RefreshController refreshController = RefreshController();

  @override
  void initState() {
    super.initState();
    viewModel.getBanner();
    viewModel.getHomeListData(false);
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<HomeViewModel>(
      create: (context) {
        return viewModel;
      },
      child: Scaffold(
        body: SafeArea(
          child: SmartRefresher(
            controller: refreshController,
            enablePullUp: true,
            enablePullDown: true,
            header: ClassicHeader(refreshingText: "正在刷新"),
            footer: ClassicFooter(),
            onLoading: () {
              viewModel.getHomeListData(true).then((value) {
                refreshController.loadComplete();
              });
            },
            onRefresh: () {
              viewModel.getBanner();
              viewModel.getHomeListData(false).then((value) {
                refreshController.refreshCompleted();
              });
            },
            child: SingleChildScrollView(
              child: Column(children: [_banner(), _homeView()]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _homeView() {
    return Consumer<HomeViewModel>(
      builder: (context, vm, child) {
        final list = vm.listDatas ?? [];

        if (list.isEmpty) {
          return Padding(
            padding: EdgeInsets.only(top: 30.h),
            child: const Center(child: CircularProgressIndicator()),
          );
        }

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: list.length,
          itemBuilder: (context, index) {
            return _listItemView(list[index]);
          },
        );
      },
    );
  }

  Widget _banner() {
    return Consumer<HomeViewModel>(
      builder: (context, vm, child) {
        return Container(
          height: 155.h,
          width: double.infinity,
          child: Swiper(
            itemCount: vm.bannerList?.length ?? 0,
            itemBuilder: (context, index) {
              return Container(
                height: 155.h,
                color: Colors.lightBlue,
                child: Image.network(
                  vm.bannerList?[index].imagePath ?? "",
                  fit: BoxFit.cover,
                ),
              );
            },
          ),
        );
      },
    );
  }

  String decodeHtml(String? value) {
    HtmlUnescape _htmlUnescape = HtmlUnescape();
    if (value == null || value.isEmpty) {
      return '';
    }

    return _htmlUnescape.convert(value);
  }

  Widget _listItemView(HomeListItem? itemData) {
    return GestureDetector(
      onTap: () {
        RouteUtils.navigator.pushNamed(RoutePath.webViewPage, arguments: "首页");
      },
      child: Container(
        margin: EdgeInsets.only(top: 5.h, bottom: 5.h, left: 10.w, right: 10.w),
        padding: EdgeInsets.only(
          top: 15.h,
          bottom: 15.h,
          left: 10.w,
          right: 10.w,
        ),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.black12, width: 0.5.r),
          borderRadius: BorderRadius.all(Radius.circular(6.r)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(15.r),
                  child: Image.network(
                    "https://www.imiaomeng.com/uploads/allimg/230302/1-230302194G0953.jpg",
                    width: 30.r,
                    height: 30.r,
                    fit: BoxFit.fill,
                  ),
                ),
                SizedBox(width: 5.w),
                Text(
                  (itemData?.author?.trim().isNotEmpty ?? false)
                      ? itemData!.author!.trim()
                      : (itemData?.shareUser?.trim() ?? ""),
                  style: TextStyle(color: Colors.black, fontSize: 12.sp),
                ),
                Expanded(child: SizedBox()),
                Text(
                  itemData?.niceShareDate ?? "",
                  style: TextStyle(color: Colors.black, fontSize: 12.sp),
                ),
                SizedBox(width: 5.w),
                // Text(
                //   "置顶",
                //   style: TextStyle(
                //     color: Colors.blue,
                //     fontWeight: FontWeight.bold,
                //   ),
                // ),
              ],
            ),
            HtmlText(
              itemData?.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.black, fontSize: 15.sp),
            ),
            Row(
              children: [
                Text(
                  itemData?.tags?.join(" ") ?? "",
                  style: TextStyle(color: Colors.green, fontSize: 14.sp),
                ),
                Expanded(child: SizedBox()),
                GestureDetector(
                  onTap: () {
                    bool flag = itemData?.collect == true;
                    if (flag) {
                      viewModel.unCollect("${itemData?.id}");
                    }else{
                      viewModel.collect("${itemData?.id}");
                    }
                    itemData?.collect = !flag;
                  },
                  child: Image.asset(
                    itemData?.collect == true
                        ? "assets/icons/collect.png"
                        : "assets/icons/unCollect.png",
                    width: 30.r,
                    height: 30.r,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
