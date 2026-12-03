// Every route's SSR document and the data-page theme, kept between builds.
//
// Laying the documents out and working the theme out took 40 seconds of a
// 110-second rebuild of dartvel.dev in which nothing had changed: the same
// pure functions of the same capture files, run again. A kept document is
// reused only while every input it is made from is byte for byte the same
// (the route's semantics tree and layout capture, the fonts, the pubspec that
// says which hosts are the site's own, and the code that lays it out), and
// never when the code cannot be named.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/route_documents.dart';
import 'package:dartvel_cli/src/build/semantics_capture.dart' show dvSemanticsPathFor;
import 'package:dartvel_cli/src/build/ssr_first_capture.dart';
import 'package:dartvel_core/dartvel.dart' show DVLayoutFont;
import 'package:test/test.dart';

Map<String, Object?> _text(String text, List<num> rect, {String colour = '#111111', num size = 16, int weight = 400}) =>
    <String, Object?>{
      'k': 't', 'r': rect, 'z': 1, 's': true, 'text': text,
      'runs': <Map<String, Object?>>[
        <String, Object?>{'t': text, 'f': 'Inter', 'fs': size, 'fw': weight, 'c': colour},
      ],
      'al': 'left', 'lines': 1, 'lh': size * 1.5,
    };

Map<String, Object?> _width(int width, int gutter, String heading) {
  List<Map<String, Object?>> items(String colour) => <Map<String, Object?>>[
        _text(heading, <num>[gutter, 90, width - 2 * gutter, 48], size: 32, weight: 700, colour: colour),
        _text('Next', <num>[gutter, 170, 80, 24], colour: colour),
      ];
  return <String, Object?>{
    'width': width, 'height': 800,
    'light': <String, Object?>{'width': width, 'height': 800, 'items': items('#1a1410')},
    'dark': <String, Object?>{'width': width, 'height': 800, 'items': items('#f0f0f0')},
    'controls': const <Object?>[],
  };
}

void main() {
  late Directory root;
  late Directory cacheDirectory;
  final List<String> routes = <String>['/', '/about', '/missing', '/empty'];
  const Map<String, List<DVLayoutFont>> fonts = <String, List<DVLayoutFont>>{
    'Inter': <DVLayoutFont>[DVLayoutFont('assets/fonts/Inter-abc123.woff2', weight: 400)],
  };

  void writeTree(String route, String heading) {
    File(dvSemanticsPathFor(root.path, route))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(route == '/empty'
          ? '[]'
          : jsonEncode(<Object?>[
              <String, Object?>{'role': 'heading', 'level': 1, 'label': heading, 'children': <Object?>[]},
              <String, Object?>{'role': 'link', 'label': 'Next', 'href': 'https://example.com/next', 'children': <Object?>[]},
            ]));
  }

  void writeLayout(String route, String heading, {int gutter = 16}) {
    File(dvLayoutCapturePathFor(root.path, route))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(<String, Object?>{
        'widths': <Object?>[_width(390, gutter, heading), _width(1366, gutter * 6, heading)],
      }));
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync('route_documents_cache');
    cacheDirectory = Directory('${root.path}/cache');
    File('${root.path}/pubspec.yaml').writeAsStringSync('name: app\ndartvel:\n  seo:\n    siteUrl: https://other.dev\n');
    writeTree('/', 'Home');
    writeLayout('/', 'Home');
    writeTree('/about', 'About us');
    writeLayout('/about', 'About us');
    writeTree('/empty', '');
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<Map<String, String?>> uncached() =>
      dvRouteSemanticHtmlInParallel(root.path, routes, ssrFirst: true, fonts: fonts, workers: 2);

  Future<(Map<String, String?>, DVDocumentCache)> cached({String tool = 'tool-1'}) async {
    final DVDocumentCache cache = DVDocumentCache(cacheDirectory, toolIdentity: tool);
    final Map<String, String?> documents =
        await dvRouteSemanticHtmlInParallel(root.path, routes, ssrFirst: true, fonts: fonts, workers: 2, cache: cache);
    return (documents, cache);
  }

  test('a kept document is the document, and a rebuild with nothing changed lays none out again', () async {
    final Map<String, String?> expected = await uncached();
    expect(expected['/'], contains('Home'), reason: 'the fixture has to produce documents to compare');
    expect(expected['/missing'], isNull);
    expect(expected['/empty'], isNull);

    final (Map<String, String?> first, DVDocumentCache cold) = await cached();
    expect(first, expected);
    expect(first.keys.toList(), routes, reason: 'in the order asked for');
    expect(cold.reused, 0);
    expect(cold.computed, routes.length);

    final (Map<String, String?> second, DVDocumentCache warm) = await cached();
    expect(second, expected);
    expect(second.keys.toList(), routes);
    expect(warm.reused, routes.length, reason: 'a route with no document is kept as having none');
    expect(warm.computed, 0);
  });

  test('an edited tree, layout or pubspec, or other code, lays out again and is never stale', () async {
    await cached();

    writeTree('/about', 'About the team');
    var (Map<String, String?> documents, DVDocumentCache cache) = await cached();
    expect(documents, await uncached());
    expect(documents['/about'], contains('About the team'));
    expect(cache.computed, 1, reason: 'only the route whose tree changed');

    writeLayout('/about', 'About the team', gutter: 40);
    (documents, cache) = await cached();
    expect(documents, await uncached());
    expect(cache.computed, 1, reason: 'only the route whose layout changed');

    // The site's own host decides whether a link opens beside the page.
    File('${root.path}/pubspec.yaml').writeAsStringSync('name: app\ndartvel:\n  seo:\n    siteUrl: https://example.com\n');
    dvForgetOwnHostChecks();
    (documents, cache) = await cached();
    expect(documents, await uncached());
    expect(cache.computed, routes.length);

    (documents, cache) = await cached(tool: 'tool-2');
    expect(cache.reused, 0, reason: 'other code may lay the same capture out otherwise');
    expect(documents, await uncached());
  });

  test('a capture that disappears is not answered from the cache', () async {
    await cached();
    File(dvSemanticsPathFor(root.path, '/about')).deleteSync();
    final (Map<String, String?> documents, DVDocumentCache _) = await cached();
    expect(documents['/about'], isNull);
    expect(documents, await uncached());
  });

  test('no cache without a name for the code', () {
    expect(DVDocumentCache.open(cacheDirectory.path, toolIdentity: null), isNull);
    expect(DVDocumentCache.open(cacheDirectory.path, toolIdentity: 'tool-1', enabled: false), isNull);
    expect(DVDocumentCache.open(cacheDirectory.path, toolIdentity: 'tool-1'), isNotNull);
  });

  test('the data-page theme is kept under every page it is worked out from', () async {
    const String shell = '<!DOCTYPE html><html><head><title>t</title></head><body></body></html>';
    final Map<String, String> pages = <String, String>{
      '/': '<h1>Home</h1>\n<p>Next</p>\n',
      '/about': '<h1>About us</h1>\n<p>Next</p>\n',
    };
    final String expected = await dvWithSsrFirstThemeInParallel(root.path, shell, pages, fonts, workers: 2);
    expect(expected, contains('dv-ssr-theme'), reason: 'the fixture has to produce a theme to compare');

    int worked = 0;
    Future<Map<String, String>> pagesOnce() async {
      worked++;
      return pages;
    }

    Future<String> themed(String tool) async => dvWithSsrFirstThemeCached(
          root.path,
          shell,
          routes: pages.keys.toList(),
          pages: pagesOnce,
          fonts: fonts,
          cache: DVDocumentCache(cacheDirectory, toolIdentity: tool),
          workers: 2,
        );

    expect(await themed('tool-1'), expected);
    expect(worked, 1);
    expect(await themed('tool-1'), expected);
    expect(worked, 1, reason: 'nothing changed: the kept theme');

    writeLayout('/about', 'About us', gutter: 40);
    final String changed = await themed('tool-1');
    expect(worked, 2, reason: 'a layout capture changed');
    expect(changed, await dvWithSsrFirstThemeInParallel(root.path, shell, pages, fonts, workers: 2));

    writeTree('/about', 'About the team');
    await themed('tool-1');
    expect(worked, 3, reason: 'a semantics tree changed, so the page it is worked out from may have');

    await themed('tool-2');
    expect(worked, 4, reason: 'other code');
  });
}
