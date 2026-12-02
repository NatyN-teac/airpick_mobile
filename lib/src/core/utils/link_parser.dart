/// Finds web links, email addresses and phone numbers in plain chat text.
///
/// Pure Dart (no Flutter) so it can be unit-tested on its own; the widget
/// that turns the result into tappable spans is `LinkifiedText`.
library;

enum LinkKind { url, email, phone }

/// One piece of a message: plain text, or a detected link.
class TextSegment {
  final String text;
  final LinkKind? kind;

  /// What a tap opens (`https://…`, `mailto:…`, `tel:…`); null for plain text.
  final Uri? uri;

  const TextSegment.plain(this.text) : kind = null, uri = null;
  const TextSegment.link(this.text, this.kind, this.uri);

  bool get isLink => kind != null;

  @override
  String toString() => isLink ? '[$kind:$text]' : text;
}

// Bare domains ("guzomy.com/help") only count with a well-known TLD, so
// things like "5.5kg", "e.g." or "file.pdf" stay plain text.
const _bareTlds =
    'com|net|org|io|app|dev|co|me|info|biz|gov|edu|et|uk|us|ca|de|fr|ae|sa|'
    'ke|ng|za|it|es|nl|se|ch|au|in|cn|jp|tv|ly|link|online|store|shop|site';

final _pattern = RegExp(
  [
    // 1. email
    r'(?<email>[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,})',
    // 2. URL with a scheme or www.
    r'|(?<url>(?:https?:\/\/|www\.)[^\s<>]+)',
    // 3. bare domain with a known TLD, optional path
    r'|(?<bare>\b(?:[A-Za-z0-9](?:[A-Za-z0-9\-]*[A-Za-z0-9])?\.)+(?:',
    _bareTlds,
    r')\b(?:\/[^\s<>]*)?)',
    // 4. phone: optional +, digits with spaces/dashes/dots/brackets
    r'|(?<phone>(?<![\w.])\+?\(?\d[\d\s().\-]{6,}\d(?![\w]))',
  ].join(),
  caseSensitive: false,
);

// 2026-12-02, 02/12/2026, 2.12.26 — dates, not phone numbers.
final _datePattern = RegExp(
  r'\d{4}[-./]\d{1,2}[-./]\d{1,2}|\d{1,2}[-./]\d{1,2}[-./]\d{2,4}',
);

// Sentence punctuation that usually ends a sentence, not the link.
const _trailing = '.,!?;:\'"’”…';

/// Splits [text] into plain and link segments, in order. Concatenating every
/// segment's [TextSegment.text] gives back [text] exactly.
List<TextSegment> parseLinks(String text) {
  final out = <TextSegment>[];
  var cursor = 0;

  void addPlain(int end) {
    if (end > cursor) out.add(TextSegment.plain(text.substring(cursor, end)));
  }

  for (final m in _pattern.allMatches(text)) {
    var raw = m.group(0)!;
    final LinkKind kind;
    if (m.namedGroup('email') != null) {
      kind = LinkKind.email;
    } else if (m.namedGroup('phone') != null) {
      kind = LinkKind.phone;
    } else {
      kind = LinkKind.url;
      raw = _trimUrl(raw);
    }
    if (kind == LinkKind.phone) raw = raw.trimRight();

    final uri = _uriFor(kind, raw);
    if (uri == null) continue; // not a real link after all — stays plain

    addPlain(m.start);
    out.add(TextSegment.link(raw, kind, uri));
    cursor = m.start + raw.length;
  }
  addPlain(text.length);
  return out;
}

String _trimUrl(String raw) {
  var s = raw;
  while (s.isNotEmpty) {
    final last = s[s.length - 1];
    if (_trailing.contains(last)) {
      s = s.substring(0, s.length - 1);
    } else if (last == ')' && !_balanced(s, '(', ')')) {
      s = s.substring(0, s.length - 1);
    } else if (last == ']' && !_balanced(s, '[', ']')) {
      s = s.substring(0, s.length - 1);
    } else {
      break;
    }
  }
  return s;
}

bool _balanced(String s, String open, String close) =>
    open.allMatches(s).length >= close.allMatches(s).length;

Uri? _uriFor(LinkKind kind, String raw) {
  switch (kind) {
    case LinkKind.email:
      return Uri(scheme: 'mailto', path: raw);
    case LinkKind.phone:
      final digits = raw.replaceAll(RegExp(r'\D'), '');
      // 9–15 digits (E.164 max 15). Shorter runs are prices, dates, codes.
      if (digits.length < 9 || digits.length > 15) return null;
      if (_datePattern.hasMatch(raw)) return null;
      final s = raw.trimLeft();
      final looksLikePhone =
          s.startsWith('+') || // international
          s.startsWith('0') || // local, e.g. 0912 345 678
          s.startsWith('(') ||
          (!s.contains('.') && digits.length >= 10); // e.g. 251912345678
      if (!looksLikePhone) return null; // e.g. "1500.00 2300" — prices
      final plus = s.startsWith('+') ? '+' : '';
      return Uri(scheme: 'tel', path: '$plus$digits');
    case LinkKind.url:
      final withScheme = RegExp(r'^https?:\/\/', caseSensitive: false)
              .hasMatch(raw)
          ? raw
          : 'https://$raw';
      final uri = Uri.tryParse(withScheme);
      if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) {
        return null;
      }
      return uri;
  }
}
