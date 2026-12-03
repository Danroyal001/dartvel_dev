// Every route's document and the data-page theme from one layout per route.
//
// The routes manifest laid every captured page out twice, once for its
// document and once for its part of the theme, at the same time: 35 seconds
// of a dartvel.dev build, cold or after a one-line edit. Laid out once, the
// documents and the theme must be exactly what the two passes give.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/route_documents.dart';
import 'package:dartvel_cli/src/build/semantic_html.dart';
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
        _text('A paragraph about $heading.', <num>[gutter, 170, width - 2 * gutter, 24], colour: colour),
        _text('A section', <num>[gutter, 230, 200, 30], size: 22, weight: 600, colour: colour),
        _text('More words.', <num>[gutter, 280, 200, 24], colour: colour),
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
  const Map<String, List<DVLayoutFont>> fonts = <String, List<DVLayoutFont>>{
    'Inter': <DVLayoutFont>[DVLayoutFont('assets/fonts/Inter-abc123.woff2', weight: 400)],
  };
  // A route with no capture, one with an empty tree, one with a tree and no
  // layout, and one whose layout has no widths: none has a theme part.
  final List<String> routes = <String>['/', '/about', '/missing', '/empty', '/no-layout', '/no-widths', '/blog/first'];

  void writeRoute(String route, String heading, {int gutter = 16, bool layout = true, bool widths = true}) {
    File(dvSemanticsPathFor(root.path, route))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(route == '/empty'
          ? '[]'
          : jsonEncode(<Object?>[
              <String, Object?>{'role': 'heading', 'level': 1, 'label': heading, 'children': <Object?>[]},
              <String, Object?>{'role': 'text', 'label': 'A paragraph about $heading.', 'children': <Object?>[]},
              <String, Object?>{'role': 'heading', 'level': 2, 'label': 'A section', 'children': <Object?>[]},
              <String, Object?>{'role': 'text', 'label': 'More words.', 'children': <Object?>[]},
            ]));
    if (!layout) return;
    File(dvLayoutCapturePathFor(root.path, route))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(<String, Object?>{
        'widths': widths ? <Object?>[_width(390, gutter, heading), _width(1366, gutter * 6, heading)] : <Object?>[],
      }));
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync('route_documents_theme');
    File('${root.path}/pubspec.yaml').writeAsStringSync('name: app\n');
    writeRoute('/', 'Home');
    writeRoute('/about', 'About us', gutter: 20);
    writeRoute('/empty', '');
    writeRoute('/no-layout', 'No layout', layout: false);
    writeRoute('/no-widths', 'No widths', widths: false);
    writeRoute('/blog/first', 'First post', gutter: 24);
  });
  tearDown(() => root.deleteSync(recursive: true));

  /// What the build wrote before: the documents in parallel, and the theme
  /// from each route's semantic HTML.
  Future<(Map<String, String?>, String?)> twoPasses() async {
    final Map<String, String?> documents =
        await dvRouteSemanticHtmlInParallel(root.path, routes, ssrFirst: true, fonts: fonts, workers: 2);
    final Map<String, String> pages = <String, String>{};
    for (final String route in routes) {
      final File tree = File(dvSemanticsPathFor(root.path, route));
      if (!tree.existsSync()) continue;
      final String html = dvSemanticHtml(DVSemanticNode.listFromJson(tree.readAsStringSync()),
          ownHost: dvOwnHostCheck(root.path));
      if (html.trim().isNotEmpty) pages[route] = html;
    }
    return (documents, await dvSsrFirstThemeInParallel(root.path, pages, fonts, workers: 2));
  }

  test('one layout per route gives the documents and the theme the two passes give', () async {
    final (Map<String, String?> documents, String? theme) = await twoPasses();
    expect(theme, isNotNull, reason: 'the fixture has to produce a theme to compare');
    for (final int workers in <int>[1, 2, 3, 8]) {
      final ({Map<String, String?> documents, String? theme}) once =
          await dvRouteDocumentsAndTheme(root.path, routes, fonts: fonts, workers: workers);
      expect(once.documents, documents, reason: '$workers worker(s)');
      expect(once.documents.keys.toList(), routes, reason: 'in the order asked for');
      expect(once.theme, theme, reason: '$workers worker(s)');
    }
  });

  test('kept between builds: nothing changed lays nothing out; one changed tree re-works the theme', () async {
    DVDocumentCache cache() => DVDocumentCache(Directory('${root.path}/cache'), toolIdentity: 'tool-1');
    final DVDocumentCache first = cache();
    await dvRouteDocumentsAndTheme(root.path, routes, fonts: fonts, workers: 2, cache: first);
    expect(first.reused, 0);

    final DVDocumentCache second = cache();
    final ({Map<String, String?> documents, String? theme}) warm =
        await dvRouteDocumentsAndTheme(root.path, routes, fonts: fonts, workers: 2, cache: second);
    expect(second.computed, 0, reason: 'every document and the theme kept');
    final (Map<String, String?> documents, String? theme) = await twoPasses();
    expect(warm.documents, documents);
    expect(warm.theme, theme);

    writeRoute('/about', 'About the team', gutter: 30);
    final DVDocumentCache third = cache();
    final ({Map<String, String?> documents, String? theme}) edited =
        await dvRouteDocumentsAndTheme(root.path, routes, fonts: fonts, workers: 2, cache: third);
    final (Map<String, String?> editedDocuments, String? editedTheme) = await twoPasses();
    expect(edited.documents, editedDocuments);
    expect(edited.documents['/about'], contains('About the team'));
    expect(edited.theme, editedTheme);
  });
}
