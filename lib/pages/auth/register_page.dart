import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:zodiac/pages/auth/register_vm.dart';
import 'package:zodiac/route/route_utils.dart';

import '../../common_ui/common_style.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  RegisterViewModel registerViewModel = RegisterViewModel();

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<RegisterViewModel>(
      create: (context) => registerViewModel,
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
                  registerViewModel.registerInfo.username = value;
                },
              ),
              SizedBox(height: 20.h),
              commonInput(
                labelText: "输入密码",
                obscureText: true,
                onChanged: (value) {
                  registerViewModel.registerInfo.password = value;
                },
              ),
              SizedBox(height: 20.h),
              commonInput(
                labelText: "再次输入密码",
                obscureText: true,
                onChanged: (value) {
                  registerViewModel.registerInfo.repassword = value;
                },
              ),
              SizedBox(height: 50.h),
              whiteBorderButton(
                title: '点我注册',
                onTap: () async {
                  bool result = await registerViewModel.register();
                  if (result) {
                    RouteUtils.pop(context);
                  }
                },
              ),
              SizedBox(height: 15.h),
            ],
          ),
        ),
      ),
    );
  }
}
