import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../utils/link_parser.dart';

/// Plain text with web links, emails and phone numbers made tappable.
/// What a tap does is up to [onLinkTap].
class LinkifiedText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final TextStyle linkStyle;
  final void Function(TextSegment link) onLinkTap;

  const LinkifiedText(
    this.text, {
    super.key,
    required this.style,
    required this.linkStyle,
    required this.onLinkTap,
  });

  @override
  State<LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<LinkifiedText> {
  late List<TextSegment> _segments;
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(LinkifiedText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _parse();
  }

  void _parse() {
    _disposeRecognizers();
    _segments = parseLinks(widget.text);
    for (final s in _segments) {
      if (s.isLink) {
        _recognizers.add(TapGestureRecognizer()..onTap = () => widget.onLinkTap(s));
      }
    }
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Nothing to link: keep the cheap plain Text.
    if (_recognizers.isEmpty) return Text(widget.text, style: widget.style);

    var r = 0;
    return Text.rich(
      TextSpan(
        style: widget.style,
        children: [
          for (final s in _segments)
            s.isLink
                ? TextSpan(
                    text: s.text,
                    style: widget.linkStyle,
                    recognizer: _recognizers[r++],
                    mouseCursor: SystemMouseCursors.click,
                  )
                : TextSpan(text: s.text),
        ],
      ),
    );
  }
}
