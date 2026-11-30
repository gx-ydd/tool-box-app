class BaseRspModel<T> {
  final T? data;
  final int errorCode;
  final String errorMsg;

  const BaseRspModel({
    this.data,
    required this.errorCode,
    required this.errorMsg,
  });

  /// errorCode 为 0 时表示请求成功
  bool get isSuccess => errorCode == 0;

  factory BaseRspModel.fromJson(
      Map<String, dynamic> json,
      T Function(dynamic json) dataParser,
      ) {
    final dynamic rawData = json['data'];

    return BaseRspModel<T>(
      data: rawData == null ? null : dataParser(rawData),
      errorCode: _parseInt(json['errorCode']),
      errorMsg: json['errorMsg']?.toString() ?? '',
    );
  }
  factory BaseRspModel.fromRsp(Map<String, dynamic> json) {
    return BaseRspModel(
      errorCode: _parseInt(json['errorCode']),
      errorMsg: json['errorMsg']?.toString() ?? '',
    );
  }

  static int _parseInt(dynamic value) {
    if (value is int) {
      return value;
    }

    return int.tryParse(value?.toString() ?? '') ?? -1;
  }

  @override
  String toString() {
    return 'BaseRspModel(data: $data, '
        'errorCode: $errorCode, '
        'errorMsg: $errorMsg)';
  }
}