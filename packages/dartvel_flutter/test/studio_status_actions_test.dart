// A data model with a status field -- comments held for a moderator, orders
// to confirm -- is a queue in Studio: how many wait is counted beside the
// model, one press shows only those, and each declared action (Approve,
// Reject) is one click on the row. The rows of the records table are named
// for a screen reader, which they were not: each read as nothing at all.
import 'dart:convert';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Server {
  final Map<String, Map<String, Object?>> comments =
      <String, Map<String, Object?>>{
    for (final (String id, String who, String status) c in const <(String, String, String)>[
      ('c1', 'Ada', 'pending'),
      ('c2', 'Grace', 'pending'),
      ('c3', 'Linus', 'approved'),
    ])
      c.$1: <String, Object?>{
        'key': c.$1,
        'version': 1,
        'values': <String, Object?>{
          'id': c.$1,
          'authorName': c.$2,
          'body': 'Comment from ${c.$2}',
          'status': c.$3,
        },
      },
  };
  final List<String> calls = <String>[];
  final List<Map<String, Object?>> updates = <Map<String, Object?>>[];

  Future<DVStudioReply> call(String method, String path, {Object? body}) async {
    calls.add('$method $path');
    final Uri uri = Uri.parse('http://studio.test/$path');
    DVStudioReply reply(int status, Object? json) =>
        DVStudioReply(status, jsonDecode(jsonEncode(json)));
    switch ('$method ${uri.path}') {
      case 'GET /api/access':
        return reply(200, <String, Object?>{'granted': true});
      case 'GET /api/me':
        return reply(200, <String, Object?>{'userId': 'u', 'email': 'a@b.c'});
      case 'GET /api/models':
        return reply(200, <String, Object?>{
          'models': <Object?>[
            <String, Object?>{
              'model': 'Comment',
              'key': 'id',
              'versioned': true,
              'status': <String, Object?>{
                'field': 'status',
                'waiting': 'pending',
                'actions': <Object?>[
                  <String, Object?>{'label': 'Approve', 'value': 'approved'},
                  <String, Object?>{'label': 'Reject', 'value': 'rejected'},
                ],
              },
              'fields': <Object?>[
                <String, Object?>{'name': 'id', 'type': 'String'},
                <String, Object?>{'name': 'authorName', 'type': 'String'},
                <String, Object?>{'name': 'body', 'type': 'String'},
                <String, Object?>{'name': 'status', 'type': 'String'},
              ],
            },
          ],
        });
      case 'GET /api/models/Comment/records':
        List<Map<String, Object?>> rows = comments.values.toList();
        for (final String filter
            in uri.queryParametersAll['filter'] ?? const <String>[]) {
          final int colon = filter.indexOf(':');
          rows = rows
              .where((Map<String, Object?> r) =>
                  '${(r['values']! as Map)[filter.substring(0, colon)]}' ==
                  filter.substring(colon + 1))
              .toList();
        }
        final int offset =
            int.tryParse(uri.queryParameters['offset'] ?? '') ?? 0;
        final int limit = int.tryParse(uri.queryParameters['limit'] ?? '') ?? 500;
        return reply(200, <String, Object?>{
          'records': rows.skip(offset).take(limit).toList(),
          'total': rows.length,
          'offset': offset,
          'limit': limit,
        });
      case 'POST /api/models/Comment/records/update':
        final Map<String, Object?> sent =
            (jsonDecode(jsonEncode(body)) as Map).cast<String, Object?>();
        updates.add(sent);
        final List<String> updated = <String>[];
        for (final Object? entry in sent['records']! as List) {
          final String key = '${(entry! as Map)['key']}';
          final Map<String, Object?>? row = comments[key];
          if (row == null) continue;
          (row['values']! as Map<String, Object?>)
              .addAll((sent['values']! as Map).cast<String, Object?>());
          row['version'] = (row['version']! as int) + 1;
          updated.add(key);
        }
        return reply(200, <String, Object?>{
          'updated': updated,
          'failed': <String, Object?>{},
        });
      case 'GET /api/site':
      case 'GET /api/pages':
        return reply(200, <String, Object?>{'pages': <Object?>[]});
    }
    return reply(404, <String, Object?>{'error': 'not_found'});
  }
}

Future<void> _at(WidgetTester tester, _Server server, String location) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final GoRouter router = GoRouter(
    initialLocation: location,
    routes: <RouteBase>[
      GoRoute(path: '/', builder: (_, _) => const Text('the site')),
      ...dvStudioRoutes(
        mount: '/__studio',
        title: 'Studio',
        transport: server.call,
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey<String>(key));

Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  late _Server server;
  setUpAll(dvStudioLoadLibrariesForTest);
  setUp(() => server = _Server());

  testWidgets('how many records wait is counted beside the model',
      (WidgetTester tester) async {
    await _at(tester, server, '/__studio/models/Comment');
    expect(
      find.descendant(
          of: _key('dv-studio-model-Comment'), matching: find.text('2 waiting')),
      findsOneWidget,
    );
    // Heard as well as seen: the row says it to a screen reader.
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pump();
    expect(tester.getSemantics(_key('dv-studio-model-Comment')).value,
        contains('2 waiting'));
    semantics.dispose();
  });

  testWidgets('one press lists only the records that wait, and again lists '
      'them all', (WidgetTester tester) async {
    await _at(tester, server, '/__studio/models/Comment');
    expect(find.text('Linus'), findsOneWidget);
    // A chip the size of its words, beside the search, not a bar across
    // the whole table.
    expect(
        tester.getSize(find.byKey(const ValueKey<String>(
            'dv-studio-records-quick-waiting'))).width,
        lessThan(200));

    await _press(tester, 'dv-studio-records-quick-waiting');
    // The page asked for, not the count: a page of 50 of them.
    expect(
      server.calls.lastWhere((String c) =>
          c.startsWith('GET api/models/Comment/records?') &&
          c.contains('limit=50')),
      contains('filter=status%3Apending'),
    );
    expect(find.text('Linus'), findsNothing);
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Grace'), findsOneWidget);

    await _press(tester, 'dv-studio-records-quick-waiting');
    expect(find.text('Linus'), findsOneWidget);
  });

  testWidgets('Approve is one click on the row, and the count follows',
      (WidgetTester tester) async {
    await _at(tester, server, '/__studio/models/Comment');
    // A record already approved is not offered Approve again.
    expect(_key('dv-studio-record-c3-action-approve'), findsNothing);
    expect(_key('dv-studio-record-c3-action-reject'), findsOneWidget);

    await _press(tester, 'dv-studio-record-c1-action-approve');

    expect(server.updates.single['values'],
        <String, Object?>{'status': 'approved'});
    expect(server.updates.single['records'], <Object?>[
      <String, Object?>{'key': 'c1', 'version': 1},
    ]);
    expect(
      find.descendant(
          of: _key('dv-studio-model-Comment'), matching: find.text('1 waiting')),
      findsOneWidget,
    );
    expect(_key('dv-studio-record-c1-action-approve'), findsNothing);
    // Said by what the record is called, and what changed.
    expect(find.text('Ada: status is now approved.'), findsOneWidget);
  });

  testWidgets('Reject is one click too', (WidgetTester tester) async {
    await _at(tester, server, '/__studio/models/Comment');
    await _press(tester, 'dv-studio-record-c2-action-reject');
    expect(server.updates.single['values'],
        <String, Object?>{'status': 'rejected'});
  });

  testWidgets('every row is named for a screen reader, and each action names '
      'the record it acts on', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _at(tester, server, '/__studio/models/Comment');

    expect(find.bySemanticsLabel(RegExp(r'^Open Ada\b')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Open Linus\b')), findsOneWidget);
    expect(find.bySemanticsLabel('Approve Ada'), findsOneWidget);
    expect(find.bySemanticsLabel('Reject Grace'), findsOneWidget);
    semantics.dispose();
  });
}
