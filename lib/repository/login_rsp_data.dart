class LoginRspData {
  LoginRspData({
    this.data,
    this.errorCode,
    this.errorMsg,
  });

  factory LoginRspData.fromJson(Map<String, dynamic> json) {
    return LoginRspData(
      data: json['data'] is Map
          ? LoginRsp.fromJson(
        Map<String, dynamic>.from(json['data'] as Map),
      )
          : null,
      errorCode: _parseInt(json['errorCode']),
      errorMsg: json['errorMsg']?.toString(),
    );
  }

  LoginRsp? data;
  int? errorCode;
  String? errorMsg;

  bool get isSuccess => errorCode == 0;

  Map<String, dynamic> toJson() {
    return {
      'data': data?.toJson(),
      'errorCode': errorCode,
      'errorMsg': errorMsg,
    };
  }

  static int? _parseInt(dynamic value) {
    if (value == null) {
      return null;
    }

    if (value is int) {
      return value;
    }

    return int.tryParse(value.toString());
  }
}

class LoginRsp {
  LoginRsp({
    this.admin,
    this.chapterTops,
    this.coinCount,
    this.collectIds,
    this.email,
    this.icon,
    this.id,
    this.nickname,
    this.password,
    this.publicName,
    this.token,
    this.type,
    this.username,
  });

  factory LoginRsp.fromJson(Map<String, dynamic> json) {
    return LoginRsp(
      admin: json['admin'] as bool?,
      chapterTops: _parseIntList(json['chapterTops']),
      coinCount: _parseInt(json['coinCount']),
      collectIds: _parseIntList(json['collectIds']),
      email: json['email']?.toString(),
      icon: json['icon']?.toString(),
      id: _parseInt(json['id']),
      nickname: json['nickname']?.toString(),
      password: json['password']?.toString(),
      publicName: json['publicName']?.toString(),
      token: json['token']?.toString(),
      type: _parseInt(json['type']),
      username: json['username']?.toString(),
    );
  }

  bool? admin;
  List<int>? chapterTops;
  int? coinCount;
  List<int>? collectIds;
  String? email;
  String? icon;
  int? id;
  String? nickname;
  String? password;
  String? publicName;
  String? token;
  int? type;
  String? username;

  Map<String, dynamic> toJson() {
    return {
      'admin': admin,
      'chapterTops': chapterTops,
      'coinCount': coinCount,
      'collectIds': collectIds,
      'email': email,
      'icon': icon,
      'id': id,
      'nickname': nickname,
      'password': password,
      'publicName': publicName,
      'token': token,
      'type': type,
      'username': username,
    };
  }

  static List<int> _parseIntList(dynamic value) {
    if (value is! List) {
      return <int>[];
    }

    return value
        .map(_parseInt)
        .whereType<int>()
        .toList();
  }

  static int? _parseInt(dynamic value) {
    if (value == null) {
      return null;
    }

    if (value is int) {
      return value;
    }

    return int.tryParse(value.toString());
  }
}