import '../../repository/hot_key_firend_link_data.dart';
import '../../http/http_client.dart';

import 'package:flutter/cupertino.dart';
import 'package:zodiac/repository/hot_key_data.dart';

class HotKeyViewModel with ChangeNotifier {
  List<HotKeyDataItem>? hotKeyList;
  List<FriendLinkItem>? friendLinkList;


  Future getHotKeyList() async {
    final result = await HttpClient.instance.get<HotKeyData>(
      '/hotkey/json',
      converter: (data) {
        return HotKeyData.fromJson(data as Map<String, dynamic>);
      },
    );
    hotKeyList = result.data;
    notifyListeners();
  }

  Future getHotKeyFriendList() async {
    final result = await HttpClient.instance.get<HotKeyFriendLinkData>(
      '/friend/json',
      converter: (data) {
        return HotKeyFriendLinkData.fromJson(data as Map<String, dynamic>);
      },
    );
    friendLinkList = result.data;
    notifyListeners();
  }
}
