import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'navigation_bar_item.dart';

class NavigationBarWidget extends StatefulWidget {
  final List<Widget> pages;

  final List<String> labels;

  final List<Widget> icons;

  final List<Widget> activeIcons;

  final ValueChanged<int>? onTabChanged;

  int? currentIndex;

  NavigationBarWidget({
    super.key,
    required this.pages,
    required this.labels,
    required this.icons,
    required this.activeIcons,
    this.onTabChanged,
    this.currentIndex,
  }) {
    assert(pages.length == icons.length);
    assert(pages.length == activeIcons.length);
    assert(pages.length == labels.length);
  }

  @override
  State<StatefulWidget> createState() {
    return _NavigationBarWidgetState();
  }
}

class _NavigationBarWidgetState extends State<NavigationBarWidget> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: widget.currentIndex ?? 0,
          children: widget.pages,
        ),
      ),
      bottomNavigationBar: Theme(
        data: Theme.of(context).copyWith(
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
        ),
        child: BottomNavigationBar(
          type: BottomNavigationBarType.fixed,
          selectedLabelStyle: TextStyle(fontSize: 14.sp, color: Colors.black),
          unselectedLabelStyle: TextStyle(
            fontSize: 12.sp,
            color: Colors.blueGrey,
          ),
          currentIndex: widget.currentIndex ?? 0,
          items: _barItemList(),
          onTap: (index) {
            widget.currentIndex = index;
            widget.onTabChanged?.call(index);
            setState(() {});
          },
        ),
      ),
    );
  }

  List<BottomNavigationBarItem> _barItemList() {
    List<BottomNavigationBarItem> items = [];

    for (int i = 0; i < widget.labels.length; i++) {
      items.add(
        BottomNavigationBarItem(
          label: widget.labels[i],
          icon: widget.icons[i],
          activeIcon: NavigationBarItem(builder:(context){
            return widget.activeIcons[i];
          },),
        ),
      );
    }

    return items;
  }
}
