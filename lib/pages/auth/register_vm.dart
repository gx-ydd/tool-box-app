import 'package:flutter/cupertino.dart';

import '../../repository/register_rsp_data.dart';
import '../../http/http_client.dart';
import 'package:fluttertoast/fluttertoast.dart';

class RegisterViewModel extends ChangeNotifier {
  RegisterInfo registerInfo = RegisterInfo();

  Future<bool> register() async {
    final username = registerInfo.username?.trim() ?? '';
    final password = registerInfo.password ?? '';
    final repassword = registerInfo.repassword ?? '';

    if (username.isEmpty || password.isEmpty || repassword.isEmpty) {
      Fluttertoast.showToast(msg: '请填写完整信息');
      return false;
    }

    if (password.length < 6) {
      Fluttertoast.showToast(msg: '密码长度不能小于6位');
      return false;
    }

    if (password != repassword) {
      Fluttertoast.showToast(msg: '两次输入的密码不一致');
      return false;
    }

    try {
      final result = await HttpClient.instance.postForm<RegisterRspData>(
        '/user/register',
        data: {
          'username': username,
          'password': password,
          'repassword': repassword,
        },
        converter: (data) {
          return RegisterRspData.fromJson(
            Map<String, dynamic>.from(data as Map),
          );
        },
      );

      if (result.errorCode != 0) {
        Fluttertoast.showToast(msg: result.errorMsg ?? '注册失败');
        return false;
      }

      Fluttertoast.showToast(msg: '注册成功');

      return true;
    } on ApiException catch (e) {
      Fluttertoast.showToast(msg: e.message);
      return false;
    } catch (e) {
      Fluttertoast.showToast(msg: '注册失败，请稍后重试');
      return false;
    }
  }
}

class RegisterInfo {
  String? username;
  String? password;
  String? repassword;

  Map<String, dynamic> toJson() {
    return {
      'username': username,
      'password': password,
      'repassword': repassword,
    };
  }
}
