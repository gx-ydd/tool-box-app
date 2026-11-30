import 'package:flutter/foundation.dart';

import '../../repository/home_banner_data.dart';
import '../../repository/home_list_data.dart';
import '../../http/http_client.dart';

class HomeViewModel with ChangeNotifier {
  List<BannerData>? bannerList;
  List<HomeListItem>? listDatas;
  int pageCount = 1;

  Future getBanner() async {
    final result = await HttpClient.instance.get<HomeBannerData>(
      '/banner/json',
      converter: (data) {
        return HomeBannerData.fromJson(data as Map<String, dynamic>);
      },
    );
    if (result.data != null) {
      bannerList = result.data;
    } else {
      bannerList = [];
    }
    notifyListeners();
  }

  Future getHomeListData(bool loadMore) async {
    if (!loadMore) {
      pageCount = 1;
    } else {
      pageCount++;
    }
    final result = await HttpClient.instance.get<HomeListData>(
      '/article/list/$pageCount/json',
      converter: (data) {
        return HomeListData.fromJson(data as Map<String, dynamic>);
      },
    );
    if (result.data != null) {
      if (loadMore) {
        listDatas?.addAll(result.data!.datas!);
      }else{
        listDatas = result.data!.datas;
      }
    } else {
      listDatas = [];
    }
    notifyListeners();
  }

  Future collect(String id) async{
    final result = await HttpClient.instance.post<dynamic>(
      '/lg/collect/$id/json',
      converter: (data) {
        return data;
      },
    );
    notifyListeners();

  }
  Future unCollect(String id) async{
    final result = await HttpClient.instance.post<dynamic>(
      '/lg/uncollect_originId/$id/json',
      converter: (data) {
        return data;
      },
    );
    notifyListeners();

  }
}
