import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:zodiac/pages/hot_key/hot_key_vm.dart';
import 'package:zodiac/pages/web_view_page.dart';
import 'package:zodiac/repository/hot_key_data.dart';
import 'package:zodiac/repository/hot_key_firend_link_data.dart';
import 'package:zodiac/route/route_utils.dart';

class HotKeyPage extends StatefulWidget {
  const HotKeyPage({super.key});

  @override
  State<StatefulWidget> createState() {
    return _HotKeyPageState();
  }
}

class _HotKeyPageState extends State<HotKeyPage> {
  HotKeyViewModel hotKeyViewModel = HotKeyViewModel();

  @override
  void initState() {
    super.initState();
    hotKeyViewModel.getHotKeyList();
    hotKeyViewModel.getHotKeyFriendList();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        return hotKeyViewModel;
      },
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              children: [
                Container(
                  height: 45.h,
                  margin: EdgeInsets.only(top: 10.h),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(width: 0.5.r, color: Colors.grey),
                      bottom: BorderSide(width: 0.5.r, color: Colors.grey),
                    ),
                  ),
                  padding: EdgeInsets.only(
                    left: 20.w,
                    right: 20.w,
                  ),
                  child: Row(
                    children: [
                      Text(
                        "搜索热词",
                        style: TextStyle(fontSize: 14.sp, color: Colors.black),
                      ),
                      const Spacer(),
                      Image.asset(
                        "assets/icons/search.png",
                        width: 30.r,
                        height: 30.r,
                      ),
                    ],
                  ),
                ),
                Consumer<HotKeyViewModel>(
                  builder: (context, vm, child) {
                    return _gridView(
                      false,
                      hotKeyList: vm.hotKeyList,
                      itemTap: (value) {},
                    );
                  },
                ),
                Container(
                  height: 45.h,

                  alignment: Alignment.centerLeft,
                  margin: EdgeInsets.only(top: 10.h),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(width: 0.5.r, color: Colors.grey),
                      bottom: BorderSide(width: 0.5.r, color: Colors.grey),
                    ),
                  ),
                  padding: EdgeInsets.only(
                    left: 20.w,
                    right: 20.w,
                  ),
                  child:   Text(
                    "常用网站",
                    style: TextStyle(fontSize: 14.sp, color: Colors.black),
                  ),
                ),
                Consumer<HotKeyViewModel>(
                  builder: (context, vm, child) {
                    return _gridView(
                      true,
                      friendLinkList: vm.friendLinkList,
                      itemTap: (value) {
                        RouteUtils.push(context, WebViewPage(title: "常用网站", url: value));
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _gridView(
      bool isWebsite, {
        List<HotKeyDataItem>? hotKeyList,
        List<FriendLinkItem>? friendLinkList,
        ValueChanged<String>? itemTap,
      }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w),
      margin: EdgeInsets.only(top: 10.h,bottom: 10.h),
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          mainAxisSpacing: 8.r,
          maxCrossAxisExtent: 120.w,
          childAspectRatio: 3,
          crossAxisSpacing: 8.r,
        ),
        itemBuilder: (context, index) {
          if (!isWebsite) {
            return _item(
              hotKeyList?[index].name,
              itemTap,
              link: hotKeyList?[index].link,
            );
          }

          return _item(
            friendLinkList?[index].name,
            itemTap,
          );
        },
        itemCount: isWebsite
            ? friendLinkList?.length ?? 0
            : hotKeyList?.length ?? 0,
      ),
    );
  }

  Widget _item(String? name, ValueChanged<String>? itemTap, {String? link}) {
    return GestureDetector(
      onTap: () {
        if (link != null) {
          itemTap?.call(link);
        } else {
          itemTap?.call(name ?? "");
        }
      },
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey, width: 1.r),
          borderRadius: BorderRadius.all(Radius.circular(10.r)),
        ),
        child: Text(name ?? ""),
      ),
    );
  }
}
