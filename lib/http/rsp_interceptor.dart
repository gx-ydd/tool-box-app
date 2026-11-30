import 'package:dio/dio.dart';
import 'package:fluttertoast/fluttertoast.dart';

import 'base_rsp_model.dart';

class RspInterceptor extends Interceptor {
  /// 这些业务码不在拦截器中报错，交给调用方处理
  static const Set<int> passErrorCodes = {
    -1001, // 例如：未登录，由页面跳转登录
    10001, // 示例：需要业务页面特殊处理
  };

  @override
  void onResponse(
      Response<dynamic> response,
      ResponseInterceptorHandler handler,
      ) {
    try {
      final statusCode = response.statusCode ?? 0;

      // HTTP 非成功状态，交给 Dio 的错误流程处理
      if (statusCode < 200 || statusCode >= 300) {
        handler.next(response);
        return;
      }

      // 不是统一 Map 响应，直接放行
      if (response.data is! Map) {
        handler.next(response);
        return;
      }

      final rsp = BaseRspModel.fromRsp(response.data);
      final errorCode = rsp.errorCode ?? -1;
      final errorMsg = rsp.errorMsg?.toString() ?? '';

      // 业务成功
      if (errorCode == 0) {
        handler.next(response);
        return;
      }

      // 指定错误码放行，让 ViewModel 自己判断
      if (passErrorCodes.contains(errorCode)) {
        handler.next(response);
        return;
      }

      // 其余业务错误统一提示
      Fluttertoast.showToast(
        msg: errorMsg.isNotEmpty ? errorMsg : '请求失败',
      );

      // 同时终止正常响应流程
      handler.reject(
        DioException(
          requestOptions: response.requestOptions,
          response: response,
          type: DioExceptionType.badResponse,
          message: errorMsg.isNotEmpty ? errorMsg : '请求失败',
          error: rsp,
        ),
      );
    } catch (e) {
      Fluttertoast.showToast(msg: '响应数据解析失败');

      handler.reject(
        DioException(
          requestOptions: response.requestOptions,
          response: response,
          type: DioExceptionType.unknown,
          message: '响应数据解析失败',
          error: e,
        ),
      );
    }
  }
}