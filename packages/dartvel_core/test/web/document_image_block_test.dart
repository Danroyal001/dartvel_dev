// An image in a page's server-rendered document: a gallery's photos, a
// post's cover. Typed like the other blocks, so the framework escapes the alt
// text and decides which sources are safe -- a resolver reads untrusted rows.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const String _shell = '<!DOCTYPE html><html><head><title>App</title></head><body><div id="app"></div></body></html>';

String _render(List<DVDocumentBlock> blocks) =>
    dvRenderPage(shell: _shell, path: '/', data: DVPageData(title: 'Album', document: blocks));

void main() {
  test('an image is written with its alt text, its size and lazy loading', () {
    final String html = _render(const <DVDocumentBlock>[
      DVDocumentBlock.image('A red door', '/media/door.jpg', width: 800, height: 600),
    ]);
    expect(html, contains('<img src="/media/door.jpg" alt="A red door" width="800" height="600" loading="lazy" decoding="async">'));
  });

  test('the alt text is escaped as an attribute', () {
    final String html = _render(const <DVDocumentBlock>[
      DVDocumentBlock.image('"><script>x</script>', 'https://cdn.example.com/a.png'),
    ]);
    expect(html, isNot(contains('<script>x</script>')));
    expect(html, contains('alt="&quot;&gt;&lt;script&gt;x&lt;/script&gt;"'));
  });

  test('an image source that is not http, https or relative is written as its alt text alone', () {
    for (final String src in <String>['javascript:alert(1)', '//evil.example/a.png', 'data:image/svg+xml,<svg onload=alert(1)>']) {
      final String html = _render(<DVDocumentBlock>[DVDocumentBlock.image('Door', src)]);
      expect(html, isNot(contains('<img')), reason: src);
      expect(html, contains('<p>Door</p>'), reason: src);
    }
  });

  test('a mailto address is a link, never an image source', () {
    final String html = _render(const <DVDocumentBlock>[DVDocumentBlock.image('Door', 'mailto:a@example.com')]);
    expect(html, isNot(contains('<img')));
  });

  test('an image block survives the page cache', () {
    const DVPageData data = DVPageData(title: 'T', document: <DVDocumentBlock>[
      DVDocumentBlock.image('Door', '/media/door.jpg', width: 10, height: 20),
    ]);
    final DVPageData back = DVPageData.fromJson(data.toJson());
    expect(back.document.single.toJson(), data.document.single.toJson());
    expect(back.document.single.kind, 'image');
  });
}
