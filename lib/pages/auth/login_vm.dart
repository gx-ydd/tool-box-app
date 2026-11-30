import 'package:flutter/widgets.dart';
import 'package:zodiac/http/http_client.dart';
import 'package:zodiac/repository/login_rsp_data.dart';
import 'package:fluttertoast/fluttertoast.dart';

class LoginViewModel extends ChangeNotifier {
  LoginRequest loginRequest = LoginRequest();

  Future<LoginRsp?> login() async {
    final username = loginRequest.username?.trim() ?? '';
    final password = loginRequest.password ?? '';
    if (username.isEmpty || password.isEmpty) {
      Fluttertoast.showToast(msg: '请填写完整信息');
      return null;
    }
    final result = await HttpClient.instance.postForm<LoginRspData>(
      "/user/login",
      data: loginRequest.toJson(),
      converter: (data) {
        return LoginRspData.fromJson(data);
      },
    );

    return result.data;
  }
}

class LoginRequest {
  String? username;
  String? password;


  Map<String, dynamic> toJson() {
    return {
      'username': username,
      'password': password,
    };
  }
}
