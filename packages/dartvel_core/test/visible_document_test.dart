// Every page is a real, visible, selectable, keyboard-navigable document from
// the first frame, in the application's theme, and Flutter takes over in
// place. These are the document's own properties, as the build and the web
// server both write it (dvApplyPageHtml / dvApplyPageText, called by
// dvRenderRoutePage for both targets). What a browser does with it is in
// dartvel_cli's visible_document_browser_test.dart.
import 'dart:io' as io;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart'
    show DVDocumentTheme, dvApplyDocumentTheme, dvDocumentThemeCss;
import 'package:test/test.dart';

const String _shell = '<!DOCTYPE html><html><head><title>t</title></head>'
    '<body><script src="flutter_bootstrap.js" async></script></body></html>';

/// The `<style class="dv-fallback-style">` the block carries.
String _css(String html) {
  final int at = html.indexOf('<style class="dv-fallback-style">');
  return html.substring(html.indexOf('>', at) + 1, html.indexOf('</style>', at));
}

/// Every rule in [css] as (media condition, selector list, declarations).
List<(String, String, String)> _rules(String css) {
  final List<(String, String, String)> rules = <(String, String, String)>[];
  void walk(String block, String media) {
    int i = 0;
    while (i < block.length) {
      final int open = block.indexOf('{', i);
      if (open < 0) break;
      final String head = block.substring(i, open).trim();
      int depth = 1;
      int j = open + 1;
      while (j < block.length && depth > 0) {
        if (block[j] == '{') depth++;
        if (block[j] == '}') depth--;
        j++;
      }
      final String body = block.substring(open + 1, j - 1);
      if (head.startsWith('@media')) {
        walk(body, head);
      } else if (!head.startsWith('@')) {
        rules.add((media, head, body));
      }
      i = j;
    }
  }

  walk(css, '');
  return rules;
}

void main() {
  final String page = dvApplyPageHtml(
    _shell,
    '<h1>Pricing</h1><p>Plans for every team.</p>'
    '<a href="/docs">Docs</a><button type="button" class="dv-js">Search</button>',
    path: '/pricing',
  );

  test('on screen by default: nothing clips the document until the handover',
      () {
    // It used to be a one-pixel clipped box on every screen, so the reader
    // saw a splash for four to six seconds with the page already in hand.
    for (final (String media, String selectors, String body)
        in _rules(_css(page))) {
      if (media.contains('print')) continue;
      final bool hides = body.contains('clip-path:inset(50%)') ||
          body.contains('width:1px') ||
          body.contains('display:none');
      if (!hides) continue;
      for (final String selector in selectors.split(',')) {
        if (!selector.contains('.dv-fallback')) continue;
        expect(selector,
            anyOf(contains('.dv-app'), contains('.dv-js'), contains('.dv-reveal'),
                contains('summary')),
            reason: '"$selector" hides the document before Flutter has taken '
                'over: $body');
      }
    }
  });

  test('its paragraphs are not hidden, so Tab and screen readers reach them',
      () {
    // hidden="until-found" is for after the handover, when Flutter's
    // semantics tree is the page and the document is only for find.
    expect(page, isNot(contains('hidden="until-found"')));
    expect(page, contains('data-dv-anchor="0"'));
  });

  test('it is drawn over Flutter until the handover, in the theme colours',
      () {
    final List<(String, String, String)> rules = _rules(_css(page));
    final String base = rules
        .firstWhere(((String, String, String) r) =>
            r.$1.isEmpty && r.$2 == '.dv-fallback')
        .$3;
    expect(base, contains('position:relative'));
    expect(base, contains('z-index:'));
    expect(base, contains('background:var(--dv-bg'));
    expect(base, contains('color:var(--dv-text'));
    // Flutter turns selection off on the whole body while it boots.
    expect(base, contains('user-select:text'));
  });

  test('a page with a document has no splash over it', () {
    expect(_css(page), contains('#dartvel-splash{display:none!important}'));
  });

  test('the loading bar stays above the document', () {
    expect(_css(page), matches(RegExp(r'#dartvel-progress\{z-index:\d+')));
  });

  test('the keyboard focus is drawn, in the theme focus colour', () {
    expect(_css(page),
        contains(':focus-visible{outline:2px solid var(--dv-focus'));
  });

  test('the handover hides it for find and print only', () {
    final String css = _css(page);
    expect(css, contains('.dv-app .dv-fallback{position:fixed'));
    expect(css, contains('clip-path:inset(50%)'));
    // A cross-fade, not a cut.
    expect(css, contains('.dv-leaving .dv-fallback{opacity:0'));
    expect(css, contains('prefers-reduced-motion'));
  });

  test('a control that needs script is not drawn without it', () {
    expect(page, contains('<noscript class="dv-fallback-style">'));
    final String noscript = page.substring(
        page.indexOf('<noscript class="dv-fallback-style">'),
        page.indexOf('</noscript>'));
    expect(noscript, contains('.dv-fallback .dv-js{display:none}'));
  });

  test('the page carries the handover', () {
    expect(page, contains('__dvHandover'));
    expect(page, contains('dv-pinned'));
    // After the block, so the script finds it.
    expect(page.indexOf('__dvHandover'),
        greaterThan(page.indexOf('<div class="dv-fallback"')));
  });

  test('the plain-text fallback is the same document', () {
    final String text =
        dvApplyPageText(_shell, <String>['Pricing', 'Plans.'], path: '/p');
    expect(_css(text), _css(page));
    expect(text, contains('__dvHandover'));
    expect(text, isNot(contains('hidden="until-found"')));
  });

  test('rendering twice changes nothing', () {
    expect(
        dvApplyPageHtml(page, '<h1>Pricing</h1>', path: '/pricing'),
        dvApplyPageHtml(
            dvApplyPageHtml(page, '<h1>Pricing</h1>', path: '/pricing'),
            '<h1>Pricing</h1>',
            path: '/pricing'));
  });

  group('golden', () {
    // The whole page one route renders to, by the function both targets
    // call. Regenerate with DARTVEL_UPDATE_GOLDENS=1 and read the diff.
    test('dvRenderRoutePage', () {
      final String shell = dvApplyDocumentTheme(
        _shell,
        dvDocumentThemeCss(
          light: DVDocumentTheme.fromJson(const <String, Object?>{
            'background': '#ffffff',
            'text': '#111111',
            'primary': '#2f6bff',
            'onPrimary': '#ffffff',
          }),
        ),
      );
      final String html = dvRenderRoutePage(
        shell,
        const DVRoutePage(
          route: '/pricing',
          title: 'Pricing',
          description: 'Plans for every team.',
          html: '<h1 id="pricing">Pricing</h1>\n<p>Plans for every team.</p>\n'
              '<div class="dv-row"><a href="/docs">Docs</a>\n'
              '<a href="/cloud">Cloud</a></div>\n'
              '<button type="button" class="dv-js" title="Search" '
              'aria-label="Search">Search</button>',
        ),
      );
      final io.File golden = io.File('test/goldens/visible_document.html');
      if (io.Platform.environment['DARTVEL_UPDATE_GOLDENS'] == '1') {
        golden
          ..createSync(recursive: true)
          ..writeAsStringSync(html);
      }
      expect(html, golden.readAsStringSync());
    });
  });
}
