import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zodiac/pages/auth/login_page.dart';
import 'package:zodiac/repository/login_rsp_data.dart';
import 'package:zodiac/route/route_utils.dart';
import 'package:zodiac/utils/constants.dart';
import 'package:zodiac/utils/sp_utils.dart';

import '../../route/routes.dart';

class PersonalPage extends StatefulWidget {

  const PersonalPage({super.key});

  @override
  State<StatefulWidget> createState() {
    return _PersonalPageSate();
  }
}

class _PersonalPageSate extends State<PersonalPage> {
  LoginRsp? userInfo ;
  @override
  void initState() {
    super.initState();
    _loadUserInfo();
  }
  Future<void> _loadUserInfo() async {
    final info = await SpUtils.getObject<LoginRsp>(
      Constants.UESR_INFO_KEY,
      LoginRsp.fromJson,
    );

    // 异步结束时页面可能已经被销毁
    if (!mounted) return;

    setState(() {
      userInfo = info;
    });
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            _settingItem("我的收藏", () {}),
            _settingItem("检查更新", () {}),
            _settingItem("关于我们", () {}),
          ],
        ),
      ),
    );
  }

  Widget _settingItem(String? title, GestureTapCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 15.w, vertical: 15.h),
        margin: EdgeInsets.only(left: 10.w, right: 10.w),
        width: double.infinity,
        height: 50.h,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey, width: 0.5.r),
          borderRadius: BorderRadius.all(Radius.circular(5.r)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title ?? "",
              style: TextStyle(fontSize: 13.sp, color: Colors.black),
            ),
            Icon(Icons.arrow_forward_ios, weight: 20.r),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      alignment: Alignment.center,
      color: Colors.teal,
      width: double.infinity,
      height: 200,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: () {
              if(userInfo == null){
                RouteUtils.push(context, LoginPage());
              }
            },
            child: ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(35.r)),
              child: Image.asset(
                "assets/icons/avatar.png",
                width: 70.r,
                height: 70,
                fit: BoxFit.fill,
              ),
            ),
          ),
          GestureDetector(
            onTap: () {
              RouteUtils.push(context, LoginPage());
            },
            child: Text(
              userInfo?.username??"未登录",
              style: TextStyle(color: Colors.white, fontSize: 13.sp),
            ),
          ),
        ],
      ),
    );
  }
}
