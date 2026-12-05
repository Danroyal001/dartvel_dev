// What a page says, without the styling and navigation its server-rendered
// HTML carries.
//
// 5 Dec 2026: dartvel.dev's search snippets read "...h:auto;height:auto;
// overflow:visible;clip-path:none... Search the site Dartvel, home Docs
// Features...". The SSR-first document opens with an inline <style>, whose
// CSS survived tag stripping, and every navigation link carries an id the
// layout capture numbers per page (dva1, dvr87), so the same link was a
// different line on each page and was never recognised as chrome.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

String _page(int n, String body) => '<div class="dvl"><style class="dvl-style">'
    '@font-face{font-family:"Mono"}.dvl{height:auto;overflow:visible;clip-path:none}</style>'
    '<div class="dvp" aria-hidden="true">${'<i id="dvp$n"></i>' * n}</div>'
    '<span id="dvr${n}0">Search the site</span><span id="dvr${n}9">SECTION$n</span>\n'
    '<a id="dva${n}1" href="/" title="Dartvel, home"><span id="dvr${n}1">Dartvel</span></a>\n'
    '<a id="dva${n}2" href="/docs" title="Docs"><span id="dvr${n}2">Docs</span></a>\n'
    '<script>window.dv = {"x": "y"};</script>\n'
    '<h1><span id="dvr${n}3">Page $n</span></h1>\n'
    '<p><span id="dvr${n}4">$body</span></p>\n'
    '</div>';

String _manifest() => jsonEncode(<String, Object?>{
      'routes': <String, Object?>{
        for (int n = 1; n <= 3; n++)
          '/p$n': <String, Object?>{
            'title': 'Page $n',
            'page': <String, Object?>{'html': _page(n, 'Body words of page $n.')},
          },
      },
    });

void main() {
  final List<DVSitePage> pages = DVSitePages.parse(_manifest());
  String text(DVSitePage page) => page.sections
      .map((DVSitePageSection s) => '${s.heading} ${s.text}')
      .join(' ');

  test('no CSS and no script reach the page text', () {
    for (final DVSitePage page in pages) {
      expect(text(page), isNot(contains('overflow')));
      expect(text(page), isNot(contains('font-family')));
      expect(text(page), isNot(contains('window.dv')));
    }
  });

  test('navigation shared by the pages is chrome even with per-page ids', () {
    for (final DVSitePage page in pages) {
      expect(text(page), isNot(contains('Search the site')));
      expect(text(page), isNot(contains('Docs')));
    }
  });

  test("a shared phrase is chrome even on a line with the page's own words", () {
    final DVSitePage page = pages.firstWhere((DVSitePage p) => p.path == '/p3');
    expect(text(page), isNot(contains('Search the site')));
    expect(text(page), contains('SECTION3'));
    expect(text(page), isNot(startsWith(' Search')));
  });

  test('each page keeps its own heading and words', () {
    expect(text(pages.firstWhere((DVSitePage p) => p.path == '/p2')),
        allOf(contains('Page 2'), contains('Body words of page 2.')));
  });
}
