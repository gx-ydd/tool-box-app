import 'package:flutter/cupertino.dart';
import 'package:html/parser.dart' as html_parser;

class HtmlText extends StatelessWidget {
  const HtmlText(
      this.data, {
        super.key,
        this.style,
        this.maxLines,
        this.overflow,
        this.textAlign,
      });

  final String? data;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  String? get _text {
    return html_parser.parseFragment(data ?? '').text;
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _text!,
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}