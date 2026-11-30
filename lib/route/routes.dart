import 'package:flutter/material.dart';
import 'package:zodiac/pages/auth/login_page.dart';
import 'package:zodiac/pages/auth/register_page.dart';
import 'package:zodiac/pages/tab_page.dart';

import '../pages/home/home_page.dart';
import '../pages/web_view_page.dart';

class Routes {
  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case RoutePath.tab:
        return pageRoute(const TabPage());
      case RoutePath.webViewPage:
        return pageRoute(WebViewPage(title: settings.arguments as String));
      case RoutePath.login:
        return pageRoute(LoginPage());
      case RoutePath.register:
        return pageRoute(RegisterPage());
      default:
        return pageRoute(const HomePage());
    }
  }

  static MaterialPageRoute pageRoute(
    Widget page, {
    RouteSettings? settings,
    bool? fullscreenDialog,
    bool? maintainState,
    bool? allowSnapshotting,
  }) {
    return MaterialPageRoute(
      builder: (context) {
        return page;
      },
      settings: settings,
      fullscreenDialog: fullscreenDialog ?? false,
      maintainState: maintainState ?? true,
      allowSnapshotting: allowSnapshotting ?? true,
    );
  }
}

//路由地址
class RoutePath {
  //首页
  static const String tab = '/';

  //网页页面
  static const String webViewPage = "/web_view_page";

  //登录
  static const String login = "/login_page";

  //注册
  static const String register = "/register_page";
}
