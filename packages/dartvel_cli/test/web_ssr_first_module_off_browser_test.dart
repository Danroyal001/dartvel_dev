// A module switched off in Studio leaves the server-rendered page, and in a
// real browser what followed its card is where the app draws it with the
// module off: up in a column at 390, along in a row at 1366, and moving
// linearly between them. It used to keep a gap where the card was until the
// app took over, and then jump (60 px at 390 on a fresh site).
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

const String _doc = '<h1>Welcome</h1>\n'
    '<a data-dv-module="blog" href="/blog" title="Blog" aria-label="Blog">Blog</a>\n'
    '<a href="/about" title="About" aria-label="About">About</a>\n';

Map<String, Object?> _text(String text, List<num> rect) => <String, Object?>{
      'k': 't', 'r': rect, 'z': 2, 's': true, 'text': text,
      'runs': <Object?>[<String, Object?>{'t': text, 'f': null, 'fs': 16, 'fw': 400, 'c': '#111111'}],
      'al': 'left', 'lines': 1, 'lh': 24, 'nw': true,
    };

Map<String, Object?> _box(List<num> rect, String colour) =>
    <String, Object?>{'k': 'b', 'r': rect, 'z': 1, 's': true, 'bg': colour};

/// The blog card, then the about card: a column at 390, a row at 1366.
Map<String, Object?> _width(int width) {
  final bool row = width > 800;
  List<num> slot(int index) => row ? <num>[20 + 320 * index, 100, 300, 120] : <num>[20, 100 + 200 * index, 300, 120];
  List<num> words(int index) => <num>[slot(index)[0] + 24, slot(index)[1] + 24, 100, 24];
  return <String, Object?>{
    'width': width,
    'height': 800,
    'light': <String, Object?>{
      'items': <Object?>[
        _text('Welcome', <num>[20, 20, 300, 40]),
        _box(slot(0), '#eeeeee'),
        _text('Blog', words(0)),
        _box(slot(1), '#dddddd'),
        _text('About', words(1)),
      ],
    },
    'controls': <Object?>[
      <String, Object?>{'k': 'a', 'href': '/blog', 'name': 'Blog', 'm': 'blog', 'r': slot(0)},
      <String, Object?>{'k': 'a', 'href': '/about', 'name': 'About', 'r': slot(1)},
    ],
    'off': <String, Object?>{
      'blog': <String, Object?>{
        'items': <Object?>[
          _text('Welcome', <num>[20, 20, 300, 40]),
          _box(slot(0), '#dddddd'),
          _text('About', words(0)),
        ],
        'controls': <Object?>[
          <String, Object?>{'k': 'a', 'href': '/about', 'name': 'About', 'r': slot(0)},
        ],
      },
    },
  };
}

/// The page as the server sends it, with the blog on or off.
String _page({required bool blogOff}) {
  final String laidOut = dvSsrFirstLayout(_doc, <String, Object?>{
    'widths': <Object?>[_width(390), _width(1366)],
  });
  final String page = dvApplyPageHtml(
    dvWebSplashApply(_shell, DVSplash(color: '#FFFFFF', darkColor: '#0A0A0A', progressColor: '#1D4ED8', ssrFirst: true)),
    blogOff ? dvWithoutModules(laidOut, (String id) => id == 'blog') : laidOut,
    path: '/',
  );
  return dvWithOffModulesMarked(page, blogOff ? <String>['blog'] : const <String>[]);
}

late Browser browser;
late HttpServer server;

Future<List<num>> _boxOf(String selector, int width, {required bool blogOff}) async {
  final Page page = await browser.newPage();
  await page.setViewport(DeviceViewport(width: width, height: 800));
  await page.goto('http://127.0.0.1:${server.port}/${blogOff ? 'off' : 'on'}', wait: Until.load);
  final List<Object?> rect = await page.evaluate<List<Object?>>('''(selector) => {
    const r = document.querySelector(selector).getBoundingClientRect();
    return [Math.round(r.left), Math.round(r.top + scrollY), Math.round(r.width), Math.round(r.height)];
  }''', args: <Object?>[selector]);
  await page.close();
  return rect.cast<num>();
}

/// The about card's surface: the layer's piece painted in its colour.
Future<String> _aboutSurface() async {
  final Page page = await browser.newPage();
  await page.goto('http://127.0.0.1:${server.port}/off', wait: Until.load);
  final String id = await page.evaluate<String>('''() => [...document.querySelectorAll('.dvp > i')]
      .find((e) => getComputedStyle(e).backgroundColor === 'rgb(221, 221, 221)').id''');
  await page.close();
  return '#$id';
}

void main() {
  setUpAll(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) {
      request.response
        ..headers.contentType = ContentType.html
        ..write(_page(blogOff: request.uri.path == '/off'))
        ..close();
    });
    browser = await puppeteer.launch(executablePath: await dvChromeExecutable(), args: dvChromeLaunchArgs);
  });
  tearDownAll(() async {
    await browser.close();
    await server.close(force: true);
  });

  test('with the blog on, the about card is where the app draws it with the blog', () async {
    expect(await _boxOf('a[href="/about"]', 390, blogOff: false), <num>[20, 300, 300, 120]);
    expect(await _boxOf('a[href="/about"]', 1366, blogOff: false), <num>[340, 100, 300, 120]);
  });

  test('with the blog off, the about card takes its place: up at 390, along at 1366', () async {
    expect(await _boxOf('a[href="/about"]', 390, blogOff: true), <num>[20, 100, 300, 120]);
    expect(await _boxOf('a[href="/about"]', 1366, blogOff: true), <num>[20, 100, 300, 120]);
  });

  test('between the two widths it stays where the app draws it too', () async {
    expect(await _boxOf('a[href="/about"]', 878, blogOff: true), <num>[20, 100, 300, 120]);
  });

  test("the card's surface and its words move with it", () async {
    final String surface = await _aboutSurface();
    expect(await _boxOf(surface, 390, blogOff: true), <num>[20, 100, 300, 120]);
    expect(await _boxOf('a[href="/about"] span', 390, blogOff: true), <num>[44, 124, 100, 24]);
  });
}
