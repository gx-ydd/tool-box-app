/// data : {"admin":false,"chapterTops":[],"coinCount":0,"collectIds":[],"email":"","icon":"","id":172935,"nickname":"1111112121ds","password":"","publicName":"1111112121ds","token":"","type":0,"username":"1111112121ds"}
/// errorCode : 0
/// errorMsg : ""

class RegisterRspData {
  RegisterRspData({
      this.data, 
      this.errorCode, 
      this.errorMsg,});

  RegisterRspData.fromJson(dynamic json) {
    data = json['data'] != null ? RegisterData.fromJson(json['data']) : null;
    errorCode = json['errorCode'];
    errorMsg = json['errorMsg'];
  }
  RegisterData? data;
  num? errorCode;
  String? errorMsg;

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    if (data != null) {
      map['data'] = data?.toJson();
    }
    map['errorCode'] = errorCode;
    map['errorMsg'] = errorMsg;
    return map;
  }

}

/// admin : false
/// chapterTops : []
/// coinCount : 0
/// collectIds : []
/// email : ""
/// icon : ""
/// id : 172935
/// nickname : "1111112121ds"
/// password : ""
/// publicName : "1111112121ds"
/// token : ""
/// type : 0
/// username : "1111112121ds"

class RegisterData {
  RegisterData({
      this.admin, 
      this.coinCount,
      this.email,
      this.icon, 
      this.id, 
      this.nickname, 
      this.password, 
      this.publicName, 
      this.token, 
      this.type, 
      this.username,});

  RegisterData.fromJson(dynamic json) {
    admin = json['admin'];
    coinCount = json['coinCount'];
    email = json['email'];
    icon = json['icon'];
    id = json['id'];
    nickname = json['nickname'];
    password = json['password'];
    publicName = json['publicName'];
    token = json['token'];
    type = json['type'];
    username = json['username'];
  }
  bool? admin;
  List<dynamic>? chapterTops;
  num? coinCount;
  List<dynamic>? collectIds;
  String? email;
  String? icon;
  num? id;
  String? nickname;
  String? password;
  String? publicName;
  String? token;
  num? type;
  String? username;

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    map['admin'] = admin;
    map['coinCount'] = coinCount;
    map['email'] = email;
    map['icon'] = icon;
    map['id'] = id;
    map['nickname'] = nickname;
    map['password'] = password;
    map['publicName'] = publicName;
    map['token'] = token;
    map['type'] = type;
    map['username'] = username;
    return map;
  }

}