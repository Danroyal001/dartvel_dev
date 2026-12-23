// Every page is a real, visible, selectable, keyboard-navigable, accessible
// document from the first frame, in the application's theme, and Flutter
// takes over in place without a flash or a jump.
//
// This drives the document both targets send -- the shell with the splash
// and the document theme, and a route rendered by dvRenderRoutePage, the one
// function the static build and the web server share -- in a real Chrome,
// before any application script has run, at a phone's width and a desktop's,
// light and dark. The application half of the handover is in dartvel_flutter
// (document_handover_test.dart); a built site and app are checked end to end
// with the same assertions in a real browser.
//
// It replaces web_boot_splash_browser_test.dart, which held the opposite:
// that the text stay off the screen behind the splash while Flutter boots.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' show Point;

import 'package:dartvel_cli/src/build/chrome_launch.dart';
import 'package:dartvel_cli/src/build/native_splash.dart';
import 'package:dartvel_core/dartvel.dart'
    show DVRoutePage, dvFindableHtml, dvRenderRoutePage;
import 'package:dartvel_core/framework.dart'
    show DVDocumentTheme, dvApplyDocumentTheme, dvDocumentThemeCss;
import 'package:puppeteer/protocol/emulation.dart' as emulation;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

const String _shell = '''
<!DOCTYPE html>
<html>
<head><meta charset="UTF-8"><title>t</title></head>
<body>
  <script>/* flutter_bootstrap.js stands in here */</script>
</body>
</html>
''';

const Map<String, Object?> _light = <String, Object?>{
  'brightness': 'light',
  'background': '#fdf8f6',
  'text': '#1d1b1a',
  'primary': '#00695c',
  'onPrimary': '#ffffff',
  'outline': '#79747e',
};
const Map<String, Object?> _dark = <String, Object?>{
  'brightness': 'dark',
  'background': '#141218',
  'text': '#e6e1e5',
  'primary': '#4fd8c4',
  'onPrimary': '#003731',
  'outline': '#938f99',
};

final String _content = <String>[
  '<h1>Get in touch</h1>',
  '<p>Tell us what you are building and we will answer within a day.</p>',
  '<div class="dv-row"><a href="/" title="Home" aria-label="Home">Home</a>',
  '<a href="/docs" title="Docs" aria-label="Docs">Docs</a></div>',
  for (int i = 0; i < 30; i++)
    '<p>Paragraph $i of the page, long enough to need scrolling to reach.</p>',
  '<h2>Write to us</h2>',
  '<p><label for="dv-field-1">Email address</label> <input id="dv-field-1" '
      'type="email" name="Email address" data-dv-field="Email address"></p>',
  '<button type="button" class="dv-js dv-filled" title="Send message" '
      'aria-label="Send message">Send message</button>',
  '<a href="/privacy" title="Privacy" aria-label="Privacy">Privacy</a>',
].join('\n');

final String html = dvRenderRoutePage(
  dvApplyDocumentTheme(
    dvWebSplashApply(_shell, DVSplash(color: '#FF0000', darkColor: '#FF0000')),
    dvDocumentThemeCss(
      light: DVDocumentTheme.fromJson(_light),
      dark: DVDocumentTheme.fromJson(_dark),
    ),
  ),
  DVRoutePage(route: '/contact', title: 'Contact', html: _content),
);

late Browser browser;
late HttpServer server;

Future<Page> _open({
  int width = 1280,
  String scheme = 'light',
  bool javascript = true,
  bool reducedMotion = false,
}) async {
  final Page page = await browser.newPage();
  await page.setViewport(DeviceViewport(width: width, height: 800));
  await page.devTools.emulation.setEmulatedMedia(features: <emulation.MediaFeature>[
    emulation.MediaFeature(name: 'prefers-color-scheme', value: scheme),
    emulation.MediaFeature(
        name: 'prefers-reduced-motion',
        value: reducedMotion ? 'reduce' : 'no-preference'),
  ]);
  await page.setJavaScriptEnabled(javascript);
  await page.evaluateOnNewDocument('''() => {
    window.__shifts = 0;
    try {
      new PerformanceObserver((list) => {
        for (const e of list.getEntries()) window.__shifts += e.value;
      }).observe({type: 'layout-shift', buffered: true});
    } catch (e) {}
  }''');
  await page.goto('http://127.0.0.1:${server.port}/contact', wait: Until.load);
  return page;
}

/// Whether [selector] is what a reader sees at its own position.
Future<bool> _seen(Page page, String selector) => page.evaluate<bool>('''() => {
  const e = document.querySelector(${jsonEncode(selector)});
  const r = e.getBoundingClientRect();
  if (r.width < 2 || r.height < 2) return false;
  const top = document.elementFromPoint(r.left + 4, r.top + r.height / 2);
  return !!top && (e === top || e.contains(top));
}''');

Future<String> _background(Page page) => page.evaluate<String>(
    '() => getComputedStyle(document.querySelector(".dv-fallback")).backgroundColor');

/// What has the keyboard focus, and whether its ring is drawn.
Future<Map<String, Object?>> _focused(Page page) =>
    page.evaluate<Map<String, Object?>>('''() => {
  const a = document.activeElement;
  const s = getComputedStyle(a);
  return {
    name: a.getAttribute('aria-label') || a.getAttribute('data-dv-field') ||
        a.textContent.trim(),
    ring: s.outlineStyle + ' ' + s.outlineWidth,
  };
}''');

void main() {
  setUpAll(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) {
      request.response.headers.contentType = ContentType.html;
      request.response
        ..write(html)
        ..close();
    });
    browser = await puppeteer.launch(
      executablePath: await dvChromeExecutable(),
      args: dvChromeLaunchArgs,
    );
  });

  tearDownAll(() async {
    await browser.close();
    await server.close(force: true);
  });

  for (final int width in <int>[360, 1280]) {
    for (final String scheme in <String>['light', 'dark']) {
      test('$width px, $scheme: the page is on the screen in the theme, '
          'not a splash', () async {
        final Page page = await _open(width: width, scheme: scheme);
        expect(await _seen(page, '.dv-fallback h1'), isTrue,
            reason: 'the heading is what a reader sees where it is');
        expect(await _seen(page, '.dv-fallback p'), isTrue);
        expect(
            await page.evaluate<String>(
                '() => getComputedStyle(document.getElementById("dartvel-splash")).display'),
            'none');
        expect(await _background(page),
            scheme == 'light' ? 'rgb(253, 248, 246)' : 'rgb(20, 18, 24)');
        // No sideways scrolling at a phone's width.
        expect(
            await page.evaluate<bool>(
                '() => document.documentElement.scrollWidth <= innerWidth'),
            isTrue);
        await page.close();
      });
    }
  }

  test('Tab reaches every link, field and button, in order, with a ring',
      () async {
    final Page page = await _open();
    final List<String> names = <String>[];
    for (int i = 0; i < 5; i++) {
      await page.keyboard.press(Key.tab);
      final Map<String, Object?> focused = await _focused(page);
      names.add('${focused['name']}');
      expect('${focused['ring']}', startsWith('solid 2px'),
          reason: '${focused['name']} has no visible focus ring');
    }
    expect(names.take(5),
        <String>['Home', 'Docs', 'Email address', 'Send message', 'Privacy']);
    await page.close();
  });

  test('find and selection work on it', () async {
    final Page page = await _open();
    expect(await page.evaluate<bool>('() => window.find("answer within a day")'),
        isTrue);
    expect(
        await page.evaluate<String>('() => getSelection().toString()'),
        'answer within a day');
    await page.evaluate<void>('() => getSelection().removeAllRanges()');
    final Map<String, Object?> box = await page.evaluate<Map<String, Object?>>('''() => {
      const r = document.querySelector('.dv-fallback p').getBoundingClientRect();
      return {x: r.left + 1, y: r.top + r.height / 2};
    }''');
    final num x = box['x']! as num;
    final num y = box['y']! as num;
    await page.mouse.move(Point<num>(x, y));
    await page.mouse.down();
    await page.mouse.move(Point<num>(x + 160, y), steps: 5);
    await page.mouse.up();
    expect(await page.evaluate<String>('() => getSelection().toString()'),
        startsWith('Tell us'));
    await page.close();
  });

  test('with scripting off it is the page, without the controls that need it',
      () async {
    final Page page = await _open(javascript: false);
    expect(await _seen(page, '.dv-fallback h1'), isTrue);
    expect(
        await page.evaluate<String>(
            '() => getComputedStyle(document.querySelector(".dv-js")).display'),
        'none');
    await page.close();
  });

  test('when the engine fixes the body, the document keeps its place', () async {
    // Flutter makes the body a fixed, unscrollable box as it starts, a second
    // or more before it paints. Without the pin the reader is thrown back to
    // the top of the page they were reading.
    final Page page = await _open(width: 360);
    await page.evaluate<void>('() => window.scrollTo(0, 600)');
    final num before = await page.evaluate<num>(
        '() => document.querySelectorAll(".dv-fallback p")[12].getBoundingClientRect().top');
    await page.evaluate<void>('''() => {
      document.body.setAttribute('style',
          'position: fixed; inset: 0; overflow: hidden; user-select: none;');
    }''');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(
        await page.evaluate<bool>(
            '() => document.documentElement.classList.contains("dv-pinned")'),
        isTrue);
    final num after = await page.evaluate<num>(
        '() => document.querySelectorAll(".dv-fallback p")[12].getBoundingClientRect().top');
    expect((after - before).abs(), lessThan(2));
    // Still selectable under the engine's user-select:none.
    expect(
        await page.evaluate<String>(
            '() => getComputedStyle(document.querySelector(".dv-fallback p")).userSelect'),
        'text');
    await page.close();
  });

  test('the handover hands over the place, then clips the document for find',
      () async {
    final Page page = await _open();
    await page.evaluate<void>('() => window.scrollTo(0, 500)');
    final Map<String, Object?> anchorBefore =
        await page.evaluate<Map<String, Object?>>('''() => {
      for (const s of document.querySelectorAll('.dv-fallback [data-dv-anchor]')) {
        const r = s.firstElementChild.getBoundingClientRect();
        if (r.bottom > 1) return {text: s.textContent.trim(), top: Math.round(r.top)};
      }
    }''');
    await page.click('#dv-field-1');
    await page.keyboard.type('ada@example.com');
    await page.click('.dv-js');
    final String state = await page.evaluate<String>('''() => new Promise((resolve) => {
      window.__dvHandover((s) => resolve(s));
    })''');
    final Map<String, Object?> handed = jsonDecode(state) as Map<String, Object?>;
    expect(handed['pending'], 'Send message');
    expect((handed['fields']! as List<Object?>).single,
        <String, Object?>{'label': 'Email address', 'value': 'ada@example.com', 'password': false});
    expect((handed['focus']! as Map<String, Object?>)['label'], 'Send message');
    final Map<String, Object?> anchor = handed['anchor']! as Map<String, Object?>;
    expect(anchor['text'], isNotEmpty);
    expect(anchor['offset'], isA<num>());

    await Future<void>.delayed(const Duration(milliseconds: 400));
    final Map<String, Object?> after = await page.evaluate<Map<String, Object?>>('''() => {
      const f = document.querySelector('.dv-fallback');
      const r = f.getBoundingClientRect();
      const sections = [...f.querySelectorAll('[data-dv-anchor]')];
      return {
        app: document.documentElement.classList.contains('dv-app'),
        width: r.width,
        hidden: sections.every((s) => s.getAttribute('hidden') === 'until-found'),
        ariaHidden: f.getAttribute('aria-hidden'),
        typed: document.getElementById('dv-field-1').value,
        shifts: window.__shifts,
      };
    }''');
    expect(after['app'], isTrue);
    expect(after['width'], lessThanOrEqualTo(1));
    expect(after['hidden'], isTrue, reason: 'find reaches it as until-found');
    expect(after['ariaHidden'], 'true',
        reason: "a screen reader reads Flutter's semantics now, not both");
    expect(after['typed'], '', reason: 'nothing typed is left in the page');
    expect(after['shifts'], lessThan(0.01), reason: 'no layout shift');
    expect(anchorBefore['text'], isNotNull);
    await page.close();
  });

  test("Flutter's view cannot take the focus while the document is the page",
      () async {
    // The engine moves the DOM focus into its own tree as it boots. With the
    // document on the screen that took the keyboard from a reader typing in
    // it, a second before the page they could see became the app.
    final Page page = await _open();
    await page.click('#dv-field-1');
    await page.evaluate<void>('''() => {
      const view = document.createElement('flutter-view');
      const own = document.createElement('input');
      view.appendChild(own);
      document.body.appendChild(view);
    }''');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(await page.evaluate<bool>('() => document.querySelector("flutter-view").inert'),
        isTrue);
    await page.evaluate<void>('() => document.querySelector("flutter-view input").focus()');
    expect(await page.evaluate<String>('() => document.activeElement.id'), 'dv-field-1');
    // Tab does not wander into it either.
    await page.keyboard.press(Key.tab);
    expect(
        await page.evaluate<bool>(
            '() => document.activeElement.closest("flutter-view") === null'),
        isTrue);
    await page.evaluate<void>('() => window.__dvHandover(() => {})');
    expect(await page.evaluate<bool>('() => document.querySelector("flutter-view").inert'),
        isFalse, reason: 'the application is the page now');
    await page.close();
  });

  test('a reader selecting text is not interrupted', () async {
    final Page page = await _open();
    await page.evaluate<bool>('() => window.find("answer within a day")');
    await page.evaluate<void>('() => { window.__state = null; '
        'window.__dvHandover((s) => window.__state = s); }');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(
        await page.evaluate<bool>(
            '() => document.documentElement.classList.contains("dv-app")'),
        isFalse);
    expect(await page.evaluate<String>('() => getSelection().toString()'),
        'answer within a day');
    await page.evaluate<void>('() => getSelection().removeAllRanges()');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(
        await page.evaluate<bool>(
            '() => document.documentElement.classList.contains("dv-app")'),
        isTrue);
    expect(await page.evaluate<Object?>('() => window.__state'), isNotNull);
    await page.close();
  });

  test('the findable sections are the ones the build wrote', () {
    // The same writer, so the anchors the handover reads are the ones the
    // runtime's find maps back to paragraphs.
    expect(html, contains(dvFindableHtml('<h1>Get in touch</h1>')));
  });
}
