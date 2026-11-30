

import 'package:flutter/cupertino.dart';

class NavigationBarItem  extends StatefulWidget{
  final WidgetBuilder builder;

  const NavigationBarItem({super.key, required this.builder});
  @override
  State<StatefulWidget> createState() {
    return _NavigationBarItemState();
  }
}
//  从小变大的缩放的动画
class _NavigationBarItemState extends State<NavigationBarItem> with TickerProviderStateMixin{

  late AnimationController controller;
  late Animation<double> animation;
  @override
  void initState() {
    super.initState();
    controller = AnimationController(duration: const Duration(milliseconds: 200), vsync: this);
    controller.forward();
    animation=Tween(begin: 0.0, end: 1.0).animate(controller);
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(scale: animation,child:widget.builder(context));
  }
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}