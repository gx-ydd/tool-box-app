import 'dart:io';

import 'package:dio/dio.dart';
import 'package:zodiac/utils/constants.dart';
import 'package:zodiac/utils/sp_utils.dart';

class CookieInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    SpUtils.getStringList(Constants.SP_COOKIE_LIST).then((cookieList){
      options.headers[HttpHeaders.cookieHeader] = cookieList;

      handler.next(options);
    });
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (response.requestOptions.path.contains("user/login")) {
      dynamic list = response.headers[HttpHeaders.setCookieHeader];
      List<String> cookieList = [];
      for (var item in list) {
        cookieList.add(item);
        print("CookieInterceptor cookie=${item.toString()}");
      }
      SpUtils.saveStringList(Constants.SP_COOKIE_LIST, cookieList);
    }
    super.onResponse(response, handler);
  }
}
