import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  test('a site path or an http(s) address is a picture source', () {
    expect(dvSafeImageSource('/_dartvel/media/a.jpg'), isTrue);
    expect(dvSafeImageSource('images/a.jpg'), isTrue);
    expect(dvSafeImageSource('https://cdn.example.com/a.jpg'), isTrue);
    expect(dvSafeImageSource('HTTP://cdn.example.com/a.jpg'), isTrue);
  });

  test('anything that could run, leave the site unseen or is not a picture is refused', () {
    for (final String source in <String>[
      '',
      'javascript:alert(1)',
      'JavaScript:alert(1)',
      'data:image/svg+xml,<svg onload=alert(1)>',
      'mailto:a@example.com',
      '//evil.example/a.jpg',
      ' /a.jpg',
      '/a b.jpg',
      r'/\evil.example',
      'vbscript:x',
    ]) {
      expect(dvSafeImageSource(source), isFalse, reason: source);
    }
  });
}
