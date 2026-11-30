import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:zodiac/pages/auth/register_page.dart';
import 'package:zodiac/route/route_utils.dart';

import '../../common_ui/common_style.dart';
import '../../repository/login_rsp_data.dart';
import '../../utils/constants.dart';
import '../../utils/sp_utils.dart';
import 'login_vm.dart';
import 'package:fluttertoast/fluttertoast.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  LoginViewModel loginViewModel = LoginViewModel();

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<LoginViewModel>(
      create: (context) => loginViewModel,
      child: Scaffold(
        backgroundColor: Colors.teal,
        body: Container(
          padding: EdgeInsets.only(left: 20.w, right: 20.w),
          alignment: Alignment.center,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              commonInput(
                labelText: "输入账号",
                onChanged: (value) {
                  loginViewModel.loginRequest.username = value;
                },
              ),
              SizedBox(height: 20.h),
              commonInput(
                labelText: "输入密码",
                obscureText: true,
                onChanged: (value) {
                  loginViewModel.loginRequest.password = value;
                },
              ),
              SizedBox(height: 50.h),
              whiteBorderButton(
                title: '开始登录',
                onTap: () async {
                  LoginRsp? logRes = await loginViewModel.login();
                  if (logRes == null) {
                    Fluttertoast.showToast(msg: '登录失败');
                    return;
                  }
                  await SpUtils.saveObject(
                    Constants.UESR_INFO_KEY,
                    logRes,
                    (value) => value.toJson(),
                  );
                  RouteUtils.pop(context);
                },
              ),
              SizedBox(height: 15.h),
              registerButton(() {
                RouteUtils.push(context, RegisterPage());
              }),
            ],
          ),
        ),
      ),
    );
  }

  GestureDetector registerButton(GestureTapCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        width: 100.w,
        height: 45.h,
        child: Text(
          "注册",
          style: TextStyle(color: Colors.white, fontSize: 13.sp),
        ),
      ),
    );
  }
}
