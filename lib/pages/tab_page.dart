import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:zodiac/pages/home/home_page.dart';
import 'package:zodiac/pages/hot_key/hot_key_page.dart';
import 'package:zodiac/pages/knowledge/knowledge_page.dart';
import 'package:zodiac/pages/personal/personal_page.dart';

import '../common_ui/navigation/navigation_bar_widget.dart';

class TabPage extends StatefulWidget {
  const TabPage({super.key});

  @override
  State<StatefulWidget> createState() {
    return _TabPageState();
  }
}

class _TabPageState extends State<TabPage> {
  late List<Widget> pages;

  late List<String> labels;

  late List<Widget> icons;

  late List<Widget> activeIcons;

  late ValueChanged<int>? onTabChanged;

  late int currentIndex;

  void initTabData() {
    pages = [HomePage(), HotKeyPage(), KnowledgePage(), PersonalPage()];
    labels = ["首页", "热门", "知识", "我的"];
    icons = [
      Image.asset("assets/icons/home.png", width: 32.r, height: 32.r),
      Image.asset("assets/icons/icon_hot.png", width: 32.r, height: 32.r),
      Image.asset("assets/icons/knowledge.png", width: 32.r, height: 32.r),
      Image.asset("assets/icons/person.png", width: 32.r, height: 32.r),
    ];
    activeIcons = [
      Image.asset("assets/icons/home_selected.png", width: 32.r, height: 32.r),
      Image.asset("assets/icons/icon_hot_selected.png", width: 32.r, height: 32.r),
      Image.asset("assets/icons/knowledge_selected.png", width: 32.r, height: 32.r),
      Image.asset("assets/icons/person_selected.png", width: 32.r, height: 32.r),
    ];
    currentIndex = 0;
  }
  @override
  void initState() {
    super.initState();
    initTabData();
  }

  @override
  Widget build(BuildContext context) {
    return NavigationBarWidget(
      pages: pages,
      labels: labels,
      icons: icons,
      activeIcons: activeIcons,
      currentIndex: currentIndex,
      onTabChanged: (index) {
        setState(() {
          currentIndex = index;
        });
      },
    );
  }
}
