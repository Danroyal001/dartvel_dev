// Two modules switched off at once: what is left is where the app draws it
// with exactly those two off, not where adding each one's own move puts it.
// On a fresh site at 390 the header's links are a row that starts at the
// left while it is full and sits at the right once it is short; with Blog
// and Gallery both off, adding their moves put Contact 59 px left of where
// the app drew it, and it jumped at the handover.
@TestOn('vm')
library;

import 'dart:io';

import 'package:dartvel_cli/src/build/chrome_launch.dart';
import 'package:dartvel_cli/src/build/native_splash.dart';
import 'package:dartvel_core/dartvel.dart' show dvApplyPageHtml, dvSsrFirstLayout, dvWithOffModulesMarked, dvWithoutModules;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

const String _shell = '<!DOCTYPE html><html><head><meta charset="UTF-8"><title>t</title></head>'
    '<body><script>/* flutter_bootstrap.js */</script></body></html>';

const String _doc = '<h1>Site</h1>\n'
    '<a data-dv-module="blog" href="/blog" title="Blog" aria-label="Blog">Blog</a>\n'
    '<a data-dv-module="gallery" href="/gallery" title="Gallery" aria-label="Gallery">Gallery</a>\n'
    '<a href="/contact" title="Contact" aria-label="Contact">Contact</a>\n';

Map<String, Object?> _text(String text, List<num> rect) => <String, Object?>{
      'k': 't', 'r': rect, 'z': 2, 's': true, 'text': text,
      'runs': <Object?>[<String, Object?>{'t': text, 'f': null, 'fs': 16, 'fw': 400, 'c': '#111111'}],
      'al': 'left', 'lines': 1, 'lh': 24, 'nw': true,
    };

/// The header's links with [shown] of Blog, Gallery and Contact: from x=100
/// while there are three, at the right edge (ending at 370) when fewer.
(List<Object?>, List<Object?>) _links(List<String> shown) {
  final List<Object?> items = <Object?>[_text('Site', <num>[20, 20, 60, 24])];
  final List<Object?> controls = <Object?>[];
  final double start = shown.length == 3 ? 100 : 370 - 80 * shown.length + 20;
  for (int i = 0; i < shown.length; i++) {
    final List<num> rect = <num>[start + 80 * i, 20, 60, 24];
    items.add(_text(shown[i], rect));
    controls.add(<String, Object?>{
      'k': 'a',
      'href': '/${shown[i].toLowerCase()}',
      'name': shown[i],
      if (shown[i] != 'Contact') 'm': shown[i].toLowerCase(),
      'r': rect,
    });
  }
  return (items, controls);
}

Map<String, Object?> _width(int width, {required bool withCombination}) {
  Map<String, Object?> snapshot(List<String> shown) {
    final (List<Object?> items, List<Object?> controls) = _links(shown);
    return <String, Object?>{'items': items, 'controls': controls};
  }

  final (List<Object?> items, List<Object?> controls) = _links(<String>['Blog', 'Gallery', 'Contact']);
  return <String, Object?>{
    'width': width,
    'height': 800,
    'light': <String, Object?>{'items': items},
    'controls': controls,
    'off': <String, Object?>{
      'blog': snapshot(<String>['Gallery', 'Contact']),
      'gallery': snapshot(<String>['Blog', 'Contact']),
      if (withCombination) 'blog gallery': snapshot(<String>['Contact']),
    },
  };
}

/// The page as the server sends it with [off] switched off.
String _page(List<String> off, {bool withCombination = true}) {
  final String laidOut = dvSsrFirstLayout(_doc, <String, Object?>{
    'widths': <Object?>[
      _width(390, withCombination: withCombination),
      _width(1366, withCombination: withCombination),
    ],
  });
  final String page = dvApplyPageHtml(
    dvWebSplashApply(_shell, DVSplash(color: '#FFFFFF', darkColor: '#0A0A0A', progressColor: '#1D4ED8', ssrFirst: true)),
    dvWithoutModules(laidOut, off.contains),
    path: '/',
  );
  return dvWithOffModulesMarked(page, off);
}

late Browser browser;
late HttpServer server;

/// The Contact link's box at 390 on the page served at [path].
Future<List<num>> _contact(String path) async {
  final Page page = await browser.newPage();
  await page.setViewport(const DeviceViewport(width: 390, height: 800));
  await page.goto('http://127.0.0.1:${server.port}$path', wait: Until.load);
  final List<Object?> rect = await page.evaluate<List<Object?>>('''() => {
    const r = document.querySelector('a[href="/contact"]').getBoundingClientRect();
    return [Math.round(r.left), Math.round(r.top), Math.round(r.width), Math.round(r.height)];
  }''');
  await page.close();
  return rect.cast<num>();
}

void main() {
  setUpAll(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) {
      final List<String> off = <String>[
        for (final String id in (request.uri.queryParameters['off'] ?? '').split(','))
          if (id.isNotEmpty) id,
      ]..sort();
      request.response
        ..headers.contentType = ContentType.html
        ..write(_page(off, withCombination: request.uri.path != '/singles'))
        ..close();
    });
    browser = await puppeteer.launch(executablePath: await dvChromeExecutable(), args: dvChromeLaunchArgs);
  });
  tearDownAll(() async {
    await browser.close();
    await server.close(force: true);
  });

  test('each module off on its own still puts Contact where the app does', () async {
    expect(await _contact('/?off='), <num>[260, 20, 60, 24]);
    expect(await _contact('/?off=blog'), <num>[310, 20, 60, 24]);
    expect(await _contact('/?off=gallery'), <num>[310, 20, 60, 24]);
  });

  test('both off: Contact is where the app draws it with both off', () async {
    expect(await _contact('/?off=blog,gallery'), <num>[310, 20, 60, 24]);
  });

  test('a module that is not on the page being off changes nothing', () async {
    expect(await _contact('/?off=blog,gallery,shop'), <num>[310, 20, 60, 24]);
    expect(await _contact('/?off=blog,shop'), <num>[310, 20, 60, 24]);
  });

  test('without a read of the two together, their moves still add up', () async {
    // Each one alone moves Contact 50 px right, so the two add up to 100:
    // the old behaviour, kept for a capture that has no read of the pair.
    expect(await _contact('/singles?off=blog,gallery'), <num>[360, 20, 60, 24]);
  });
}
