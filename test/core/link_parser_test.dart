import 'package:flutter_test/flutter_test.dart';
import 'package:guzomy/src/core/utils/link_parser.dart';

List<TextSegment> links(String text) =>
    parseLinks(text).where((s) => s.isLink).toList();

void main() {
  test('segments always rebuild the original text', () {
    const text = 'Call +251 91 234 5678 or see https://guzomy.com/help.';
    expect(parseLinks(text).map((s) => s.text).join(), text);
  });

  group('web links', () {
    test('scheme, www and bare domains', () {
      expect(links('see https://a.example.com/x?y=1')
          .single.uri.toString(), 'https://a.example.com/x?y=1');
      expect(links('www.guzomy.com').single.uri.toString(),
          'https://www.guzomy.com');
      expect(links('go to guzomy.com/help now').single.uri.toString(),
          'https://guzomy.com/help');
    });

    test('sentence punctuation and unbalanced brackets are trimmed', () {
      expect(links('Open https://guzomy.com.').single.text,
          'https://guzomy.com');
      expect(links('(see guzomy.com)').single.text, 'guzomy.com');
      expect(links('https://en.wikipedia.org/wiki/Foo_(bar)').single.text,
          'https://en.wikipedia.org/wiki/Foo_(bar)');
    });

    test('things that only look like domains stay plain', () {
      expect(links('It weighs 5.5kg, e.g. a laptop.pdf'), isEmpty);
      expect(links('version 1.2.3'), isEmpty);
    });
  });

  test('emails become mailto and are not split into a domain link', () {
    final l = links('Mail me at abel.t@gmail.com!');
    expect(l.single.kind, LinkKind.email);
    expect(l.single.uri.toString(), 'mailto:abel.t@gmail.com');
  });

  group('phone numbers', () {
    test('international and local formats', () {
      expect(links('+251 91 234 5678').single.uri.toString(),
          'tel:+251912345678');
      expect(links('my number 0912-345-678 thanks').single.uri.toString(),
          'tel:0912345678');
      expect(links('251912345678').single.kind, LinkKind.phone);
    });

    test('dates, times, prices and short numbers stay plain', () {
      expect(links('Flight lands 2026-12-02 10:30'), isEmpty);
      expect(links('on 02/12/2026 at 9'), isEmpty);
      expect(links('Price 1500.00 2300.50 ETB'), isEmpty);
      expect(links('ET 500, 2 bags, 23 kg'), isEmpty);
    });
  });
}
