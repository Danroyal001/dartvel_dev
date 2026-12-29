// A data model whose records have an order -- `@DVModel.sortOrder()` on a
// number -- lists them in that order in Studio, and a person sets it by
// dragging a row by its handle or, from the keyboard, by moving the focused
// handle with the arrow keys. Each move writes the new numbers.
import 'dart:convert';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Server {
  final Map<String, Map<String, Object?>> slides = <String, Map<String, Object?>>{
    for (final (String key, String title, int position) in <(String, String, int)>[
      ('s1', 'Sunrise', 1),
      ('s2', 'Harbour', 2),
      ('s3', 'Market', 3),
    ])
      key: <String, Object?>{
        'key': key,
        'version': 1,
        'values': <String, Object?>{'id': key, 'deckId': 'deck-1', 'image': '/_dartvel/media/uploads/$key.jpg', 'title': title, 'position': position},
      },
  };
  final List<String> calls = <String>[];
  final Map<String, Object?> writes = <String, Object?>{};

  Future<DVStudioReply> call(String method, String path, {Object? body}) async {
    calls.add('$method $path');
    final Uri uri = Uri.parse('http://studio.test/$path');
    DVStudioReply reply(int status, Object? json) => DVStudioReply(status, jsonDecode(jsonEncode(json)));
    if (method == 'PUT' && uri.path.startsWith('/api/models/Slide/records/')) {
      final String key = uri.pathSegments.last;
      final Map<String, Object?> slide = slides[key]!;
      final Map<String, Object?> values = ((body! as Map)['values'] as Map).cast<String, Object?>();
      writes[key] = values['position'];
      (slide['values']! as Map<String, Object?>).addAll(values);
      slide['version'] = (slide['version']! as int) + 1;
      return reply(200, slide);
    }
    switch ('$method ${uri.path}') {
      case 'GET /api/access':
        return reply(200, <String, Object?>{'granted': true});
      case 'GET /api/me':
        return reply(200, <String, Object?>{'userId': 'u', 'email': 'a@b.c'});
      case 'GET /api/models':
        return reply(200, <String, Object?>{
          'models': <Object?>[
            <String, Object?>{
              'model': 'Slide',
              'key': 'id',
              'versioned': true,
              'fields': <Object?>[
                <String, Object?>{'name': 'id', 'type': 'String'},
                <String, Object?>{'name': 'deckId', 'type': 'String', 'relation': 'Deck'},
                <String, Object?>{'name': 'image', 'type': 'String'},
                <String, Object?>{'name': 'title', 'type': 'String'},
                <String, Object?>{'name': 'position', 'type': 'int', 'sortOrder': true},
              ],
            },
          ],
        });
      case 'GET /api/models/Slide/records':
        List<Map<String, Object?>> rows = slides.values.toList();
        final String? sort = uri.queryParameters['sort'];
        if (sort != null) {
          rows.sort((Map<String, Object?> a, Map<String, Object?> b) =>
              Comparable.compare((a['values']! as Map)[sort] as Comparable, (b['values']! as Map)[sort] as Comparable));
          if (uri.queryParameters['order'] == 'desc') rows = rows.reversed.toList();
        }
        return reply(200, <String, Object?>{'records': rows, 'total': rows.length, 'offset': 0, 'limit': 50});
      case 'GET /api/preferences/table:Slide':
        return reply(200, <String, Object?>{'value': null});
      case 'PUT /api/preferences/table:Slide':
        return reply(200, <String, Object?>{'value': (body! as Map)['value']});
      case 'GET /api/site':
      case 'GET /api/pages':
        return reply(200, <String, Object?>{'pages': <Object?>[]});
    }
    return reply(404, <String, Object?>{'error': 'not_found'});
  }

  Map<String, String> get lastList {
    final String call = calls.lastWhere((String c) => c.startsWith('GET api/models/Slide/records'));
    return Uri.parse('http://studio.test/${call.substring(4)}').queryParameters;
  }
}

Future<void> _at(WidgetTester tester, _Server server, String location) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final GoRouter router = GoRouter(
    initialLocation: location,
    routes: <RouteBase>[
      GoRoute(path: '/', builder: (_, _) => const Text('the shop')),
      ...dvStudioRoutes(mount: '/__studio', title: 'Studio', transport: server.call),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey<String>(key));

/// The titles in the table, top to bottom.
List<String> _order(WidgetTester tester) {
  final List<(double, String)> rows = <(double, String)>[
    for (final String title in <String>['Sunrise', 'Harbour', 'Market'])
      (tester.getTopLeft(find.text(title).first).dy, title),
  ]..sort(((double, String) a, (double, String) b) => a.$1.compareTo(b.$1));
  return <String>[for (final (double, String) row in rows) row.$2];
}

void main() {
  setUpAll(dvStudioLoadLibrariesForTest);

  test('a reorder keeps the numbers already there, and makes ties distinct', () {
    expect(dvReorderPositions(<int>[1, 2, 3], <int>[2, 0, 1]), <int>[1, 2, 3]);
    expect(dvReorderPositions(<int>[10, 20, 30], <int>[1, 0, 2]), <int>[10, 20, 30]);
    // Every record new and at the default 0: numbered from the first.
    expect(dvReorderPositions(<int>[0, 0, 0], <int>[2, 0, 1]), <int>[0, 1, 2]);
  });

  testWidgets('the records are listed in their order', (WidgetTester tester) async {
    final _Server server = _Server()..slides['s1']!['values'] = <String, Object?>{'id': 's1', 'title': 'Sunrise', 'position': 9};
    await _at(tester, server, '/__studio/models/Slide');
    expect(server.lastList['sort'], 'position');
    expect(server.lastList['order'], 'asc');
    expect(_order(tester), <String>['Harbour', 'Market', 'Sunrise']);
  });

  testWidgets('the arrow keys move the focused row, and the new order is written', (WidgetTester tester) async {
    final _Server server = _Server();
    await _at(tester, server, '/__studio/models/Slide');
    final Finder handle = _key('dv-studio-record-move-s1');
    expect(handle, findsOneWidget);
    expect(find.byWidgetPredicate((Widget w) => w is DVTooltipTarget && w.label == 'Move Sunrise: drag, or press the up and down arrow keys'), findsOneWidget);

    // Reached with Tab, as a keyboard user reaches it.
    bool onHandle() {
      final BuildContext? focused = FocusManager.instance.primaryFocus?.context;
      if (focused == null) return false;
      bool inside = false;
      focused.visitAncestorElements((Element ancestor) {
        if (ancestor.widget.key == const ValueKey<String>('dv-studio-record-move-s1')) inside = true;
        return !inside;
      });
      return inside;
    }
    for (int tab = 0; tab < 80 && !onHandle(); tab++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(onHandle(), isTrue, reason: 'Tab never reached the handle');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    expect(_order(tester), <String>['Harbour', 'Sunrise', 'Market']);
    expect(server.writes, <String, Object?>{'s2': 1, 's1': 2});
    // The handle keeps the focus, so it can keep moving.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(_order(tester), <String>['Harbour', 'Market', 'Sunrise']);
  });

  testWidgets('a row dragged by its handle moves, and the new order is written', (WidgetTester tester) async {
    final _Server server = _Server();
    await _at(tester, server, '/__studio/models/Slide');
    final Offset from = tester.getCenter(_key('dv-studio-record-move-s3'));
    final Offset to = tester.getCenter(_key('dv-studio-record-move-s1'));
    final TestGesture drag = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 100));
    for (int step = 1; step <= 10; step++) {
      await drag.moveTo(Offset.lerp(from, to - const Offset(0, 12), step / 10)!);
      await tester.pump(const Duration(milliseconds: 20));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(_order(tester), <String>['Market', 'Sunrise', 'Harbour']);
    expect(server.writes, <String, Object?>{'s3': 1, 's1': 2, 's2': 3});
  });

  testWidgets('sorted by another column, the rows have no handles', (WidgetTester tester) async {
    final _Server server = _Server();
    await _at(tester, server, '/__studio/models/Slide?sort=title');
    expect(_key('dv-studio-record-move-s1'), findsNothing);
  });

  testWidgets('a screen reader can move a row', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final _Server server = _Server();
    await _at(tester, server, '/__studio/models/Slide');
    final SemanticsNode node = tester.getSemantics(_key('dv-studio-record-move-s2'));
    expect(node.label, contains('Move Harbour'));
    const CustomSemanticsAction moveUp = CustomSemanticsAction(label: 'Move up');
    tester.binding.pipelineOwner.semanticsOwner!.performAction(node.id, SemanticsAction.customAction, CustomSemanticsAction.getIdentifier(moveUp));
    await tester.pumpAndSettle();
    expect(_order(tester), <String>['Harbour', 'Sunrise', 'Market']);
    semantics.dispose();
  });
}
