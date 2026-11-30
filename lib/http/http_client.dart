import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:zodiac/http/rsp_interceptor.dart';

import 'CookieInterceptor.dart';
import 'base_rsp_model.dart';

/// 请求异常
class ApiException implements Exception {
  final int? code;
  final String message;
  final dynamic data;

  ApiException({this.code, required this.message, this.data});

  @override
  String toString() {
    return 'ApiException(code: $code, message: $message, data: $data)';
  }
}

/// Dio 请求工具类
class HttpClient {
  HttpClient._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
        responseType: ResponseType.json,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    _initInterceptors();
  }

  static final HttpClient instance = HttpClient._internal();

  late final Dio _dio;

  /// 修改成你的后端接口地址
  static const String baseUrl = 'https://wanandroid.com';

  String? _token;

  /// 设置 token
  void setToken(String token) {
    _token = token;
  }

  /// 清除 token
  void clearToken() {
    _token = null;
  }

  /// 获取原始 Dio，特殊场景可用
  Dio get dio => _dio;

  void _initInterceptors() {
    // Token、请求日志
    _dio.interceptors.add(
      QueuedInterceptorsWrapper(
        onRequest: (options, handler) {
          if (_token != null && _token!.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $_token';
          }

          if (kDebugMode) {
            debugPrint('--- Request ---');
            debugPrint('url: ${options.uri}');
            debugPrint('method: ${options.method}');
            debugPrint('headers: ${options.headers}');
            debugPrint('query: ${options.queryParameters}');
            debugPrint('data: ${options.data}');
          }

          handler.next(options);
        },
        onResponse: (response, handler) {
          if (kDebugMode) {
            debugPrint('--- Response ---');
            debugPrint('url: ${response.requestOptions.uri}');
            debugPrint('statusCode: ${response.statusCode}');
            debugPrint('data: ${response.data}');
          }

          handler.next(response);
        },
        onError: (error, handler) {
          if (kDebugMode) {
            debugPrint('--- Dio Error ---');
            debugPrint('url: ${error.requestOptions.uri}');
            debugPrint('type: ${error.type}');
            debugPrint('message: ${error.message}');
            debugPrint('response: ${error.response?.data}');
          }

          handler.next(error);
        },
      ),
    );

    // 统一处理业务 errorCode
    _dio.interceptors.add(RspInterceptor());
    _dio.interceptors.add(CookieInterceptor());
  }

  /// GET 请求
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    T Function(dynamic data)? converter,
  }) {
    return request<T>(
      path,
      method: 'GET',
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      converter: converter,
    );
  }

  /// POST 请求
  Future<T> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    T Function(dynamic data)? converter,
  }) {
    return request<T>(
      path,
      method: 'POST',
      data: data,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      converter: converter,
    );
  }

  /// POST application/x-www-form-urlencoded 表单请求
  Future<T> postForm<T>(
    String path, {
    required Map<String, dynamic> data,
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
    T Function(dynamic data)? converter,
  }) {
    return post<T>(
      path,
      data: data,
      queryParameters: queryParameters,
      cancelToken: cancelToken,
      options: Options(contentType: Headers.formUrlEncodedContentType),
      converter: converter,
    );
  }

  /// PUT 请求
  Future<T> put<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    T Function(dynamic data)? converter,
  }) {
    return request<T>(
      path,
      method: 'PUT',
      data: data,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      converter: converter,
    );
  }

  /// DELETE 请求
  Future<T> delete<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    T Function(dynamic data)? converter,
  }) {
    return request<T>(
      path,
      method: 'DELETE',
      data: data,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      converter: converter,
    );
  }

  /// 通用请求
  Future<T> request<T>(
    String path, {
    required String method,
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    T Function(dynamic data)? converter,
  }) async {
    try {
      final response = await _dio.request<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        cancelToken: cancelToken,
        options: (options ?? Options()).copyWith(method: method),
      );

      final statusCode = response.statusCode ?? 0;

      if (statusCode >= 200 && statusCode < 300) {
        final responseData = response.data;

        if (converter != null) {
          return converter(responseData);
        }

        return responseData as T;
      }

      throw ApiException(
        code: statusCode,
        message: response.statusMessage ?? '请求失败',
        data: response.data,
      );
    } on DioException catch (e) {
      throw _handleDioException(e);
    } catch (e) {
      throw ApiException(message: e.toString());
    }
  }

  /// 上传文件
  Future<T> upload<T>(
    String path, {
    required String filePath,
    required String fileKey,
    String? fileName,
    Map<String, dynamic>? data,
    ProgressCallback? onSendProgress,
    T Function(dynamic data)? converter,
  }) async {
    final formData = FormData.fromMap({
      if (data != null) ...data,
      fileKey: await MultipartFile.fromFile(filePath, filename: fileName),
    });

    return post<T>(
      path,
      data: formData,
      options: Options(contentType: 'multipart/form-data'),
      converter: converter,
    );
  }

  /// 下载文件
  Future<Response<dynamic>> download(
    String urlPath,
    String savePath, {
    Map<String, dynamic>? queryParameters,
    ProgressCallback? onReceiveProgress,
    CancelToken? cancelToken,
  }) {
    return _dio.download(
      urlPath,
      savePath,
      queryParameters: queryParameters,
      onReceiveProgress: onReceiveProgress,
      cancelToken: cancelToken,
    );
  }

  ApiException _handleDioException(DioException e) {
    // RspInterceptor 抛出的业务错误
    if (e.error is BaseRspModel) {
      final rsp = e.error as BaseRspModel;

      return ApiException(
        code: rsp.errorCode,
        message: rsp.errorMsg?.toString().isNotEmpty == true
            ? rsp.errorMsg.toString()
            : '请求失败',
        data: rsp.data,
      );
    }

    // 兼容其他地方直接传入 ApiException
    if (e.error is ApiException) {
      return e.error as ApiException;
    }

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
        return ApiException(
          code: e.response?.statusCode,
          message: '连接超时',
          data: e.response?.data,
        );

      case DioExceptionType.sendTimeout:
        return ApiException(
          code: e.response?.statusCode,
          message: '请求发送超时',
          data: e.response?.data,
        );

      case DioExceptionType.receiveTimeout:
        return ApiException(
          code: e.response?.statusCode,
          message: '响应接收超时',
          data: e.response?.data,
        );

      case DioExceptionType.transformTimeout:
        return ApiException(
          code: e.response?.statusCode,
          message: '响应数据解析超时',
          data: e.response?.data,
        );

      case DioExceptionType.badResponse:
        return ApiException(
          code: e.response?.statusCode,
          message: _getHttpErrorMessage(e.response?.statusCode),
          data: e.response?.data,
        );

      case DioExceptionType.cancel:
        return ApiException(
          code: e.response?.statusCode,
          message: '请求已取消',
          data: e.response?.data,
        );

      case DioExceptionType.connectionError:
        return ApiException(
          code: e.response?.statusCode,
          message: '网络连接异常，请检查网络',
          data: e.response?.data,
        );

      case DioExceptionType.badCertificate:
        return ApiException(
          code: e.response?.statusCode,
          message: '证书校验失败',
          data: e.response?.data,
        );

      case DioExceptionType.unknown:
        return ApiException(
          code: e.response?.statusCode,
          message: e.message ?? '未知网络错误',
          data: e.response?.data,
        );
    }
  }

  String _getHttpErrorMessage(int? statusCode) {
    switch (statusCode) {
      case 400:
        return '请求参数错误';
      case 401:
        return '登录已过期，请重新登录';
      case 403:
        return '没有权限访问';
      case 404:
        return '请求地址不存在';
      case 405:
        return '请求方法不被允许';
      case 408:
        return '请求超时';
      case 500:
        return '服务器内部错误';
      case 502:
        return '网关错误';
      case 503:
        return '服务暂不可用';
      case 504:
        return '网关超时';
      default:
        return '请求失败：$statusCode';
    }
  }
}
