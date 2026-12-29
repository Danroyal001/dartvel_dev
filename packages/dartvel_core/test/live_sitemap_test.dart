// /sitemap.xml with the pages that exist only at request time: what the
// build wrote, plus each live source's entries (a blog's posts), absolute on
// the site's address, without repeating an address the build already listed.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const String _built = '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
    '<url><loc>https://example.com/</loc></url>\n'
    '<url><loc>https://example.com/blog</loc></url>\n'
    '</urlset>\n';

void main() {
  test('live entries are added before </urlset>, absolute, with lastmod, and an address already listed is not repeated', () async {
    final String merged = await dvSitemapWithLive(_built, origin: 'https://example.com/', sources: <DVSitemapSource>[
      () async => <DVSitemapUrl>[
            const DVSitemapUrl('/blog'),
            DVSitemapUrl('/blog/posts/hello & welcome', lastModified: DateTime.utc(2026, 12, 10, 9)),
          ],
    ]);
    expect('<loc>https://example.com/blog</loc>'.allMatches(merged), hasLength(1));
    expect(merged, contains('<url><loc>https://example.com/blog/posts/hello%20&amp;%20welcome</loc><lastmod>2026-12-10T09:00:00Z</lastmod></url>'));
    expect(merged.trimRight(), endsWith('</urlset>'));
    expect(merged.indexOf('posts/hello'), lessThan(merged.indexOf('</urlset>')));
  });

  test('a source that throws leaves the built sitemap and the other sources whole', () async {
    final String merged = await dvSitemapWithLive(_built, origin: 'https://example.com', sources: <DVSitemapSource>[
      () async => throw StateError('database down'),
      () async => <DVSitemapUrl>[const DVSitemapUrl('/about')],
    ]);
    expect(merged, contains('<loc>https://example.com/about</loc>'));
    expect(merged, contains('<loc>https://example.com/</loc>'));
  });

  test('an address that is not a path of this site is never written', () async {
    final String merged = await dvSitemapWithLive(_built, origin: 'https://example.com', sources: <DVSitemapSource>[
      () async => <DVSitemapUrl>[const DVSitemapUrl('https://evil.example/x'), const DVSitemapUrl('//evil.example/y'), const DVSitemapUrl('relative')],
    ]);
    expect(merged, isNot(contains('evil')));
    expect(merged, isNot(contains('relative')));
  });

  test("a mounted module's entries are under its mount, and none while it is switched off", () async {
    bool on = true;
    final DVSitemapSource source = dvMountedSitemap('blog', '/journal', () async => <DVSitemapUrl>[const DVSitemapUrl('/'), const DVSitemapUrl('/posts/a')],
        enabled: (String id) => on);
    expect([for (final DVSitemapUrl url in await source()) url.path], <String>['/journal', '/journal/posts/a']);
    on = false;
    expect(await source(), isEmpty);
  });

  test("the built entries of a switched-off module's pages are left out, the rest kept as written", () {
    const String built = '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
        '  <url>\n    <loc>https://example.com</loc>\n  </url>\n'
        '  <url>\n    <loc>https://example.com/blog</loc>\n  </url>\n'
        '<url><loc>https://example.com/blog/posts/a%20b</loc><lastmod>2026-12-01T09:00:00Z</lastmod></url>\n'
        '  <url>\n    <loc>https://example.com/blogroll</loc>\n  </url>\n</urlset>\n';
    final List<String> asked = <String>[];
    final String kept = dvSitemapWithout(built, (String path) {
      asked.add(path);
      return path == '/blog' || path.startsWith('/blog/');
    });
    expect(kept, isNot(contains('example.com/blog<')));
    expect(kept, isNot(contains('posts')));
    expect(kept, contains('<loc>https://example.com/blogroll</loc>'));
    expect(kept, contains('<loc>https://example.com</loc>'));
    expect(asked, contains('/blog/posts/a b'));
    expect(asked, contains('/'));
    expect(dvSitemapWithout(built, (String path) => false), built);
  });
}
