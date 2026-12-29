// Studio's Activity screen: the log of what was done to the application, its
// filters carried in the address, one entry at its own address with what
// changed, the exports of the filtered view, and the retention only the owner
// may change.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Object?> _entry(String id, String summary, {String kind = 'record-updated'}) =>
    <String, Object?>{
      'id': id,
      'at': '2026-12-28T10:04:00.000Z',
      'userId': 'u-ada',
      'email': 'ada@example.com',
      'kind': kind,
      'kindLabel': kind == 'sign-in' ? 'Signed in' : 'Record changed',
      'screen': 'models',
      'object': 'Order/o1',
      'href': '/__studio/models/Order/o1',
      'summary': summary,
      'source': '203.0.113.0',
      'changes': <String, Object?>{
        'total': <String, Object?>{'from': 10, 'to': 12},
        'secret': <String, Object?>{'redacted': true},
      },
    };

class _Server {
  _Server({this.canEdit = false});

  final bool canEdit;
  int retention = 90;
  final List<String> calls = <String>[];
  final List<Object?> bodies = <Object?>[];

  Future<DVStudioReply> call(String method, String path, {Object? body}) async {
    calls.add('$method $path');
    bodies.add(body);
    final Uri uri = Uri.parse(path);
    if (method == 'GET' && uri.path == 'api/activity') {
      final String? kind = uri.queryParameters['kind'];
      return DVStudioReply(200, <String, Object?>{
        'entries': <Object?>[
          if (kind == null || kind == 'record-updated') _entry('e2', 'Changed total of the Order record o1.'),
          if (kind == null || kind == 'sign-in') _entry('e1', 'ada@example.com signed in.', kind: 'sign-in'),
        ],
        'total': kind == null ? 2 : 1,
        'page': 1,
        'per': 50,
        'pages': 1,
        'kinds': <Object?>[
          <String, Object?>{'id': 'record-updated', 'label': 'Record changed'},
          <String, Object?>{'id': 'sign-in', 'label': 'Signed in'},
        ],
        'retentionDays': retention,
        'canEdit': canEdit,
      });
    }
    if (method == 'GET' && uri.path == 'api/activity/e2') {
      return DVStudioReply(200, _entry('e2', 'Changed total of the Order record o1.'));
    }
    if (method == 'PUT' && uri.path == 'api/activity/settings') {
      if (!canEdit) {
        return const DVStudioReply(403, <String, Object?>{'error': 'forbidden', 'message': 'Owner only.'});
      }
      retention = (body! as Map<Object?, Object?>)['retentionDays']! as int;
      return DVStudioReply(200, <String, Object?>{'retentionDays': retention, 'canEdit': true});
    }
    return const DVStudioReply(404, <String, Object?>{'error': 'not_found'});
  }
}

Finder _key(String value) => find.byKey(ValueKey<String>(value));

Future<({List<String?> selected, List<String> opened})> _open(
  WidgetTester tester,
  _Server server, {
  String? object,
}) async {
  tester.view.physicalSize = const Size(1366, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final List<String?> selected = <String?>[];
  final List<String> opened = <String>[];
  await tester.pumpWidget(MaterialApp(
    home: Material(
      child: DVStudioActivitySection(
        client: DVStudioClient(server.call),
        object: object,
        onSelect: selected.add,
        mount: '/__studio',
        open: opened.add,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return (selected: selected, opened: opened);
}

void main() {
  testWidgets('lists the entries newest first, with who, what and when', (WidgetTester tester) async {
    await _open(tester, _Server());
    expect(find.text('Changed total of the Order record o1.'), findsOneWidget);
    expect(find.text('ada@example.com signed in.'), findsOneWidget);
    expect(find.textContaining('2026-12-28 10:04 UTC'), findsNWidgets(2));
    expect(find.textContaining('ada@example.com · Record changed'), findsOneWidget);
  });

  testWidgets('a filter from the address is what the server is asked for', (WidgetTester tester) async {
    final _Server server = _Server();
    await _open(tester, server, object: '?kind=sign-in');
    expect(server.calls, contains('GET api/activity?kind=sign-in'));
    expect(find.text('ada@example.com signed in.'), findsOneWidget);
    expect(find.text('Changed total of the Order record o1.'), findsNothing);
    expect(find.text('What: Signed in'), findsOneWidget);
  });

  testWidgets('choosing a filter moves the address to the filtered view', (WidgetTester tester) async {
    final ({List<String?> selected, List<String> opened}) result = await _open(tester, _Server());
    await tester.tap(_key('dv-studio-activity-filter-kind'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Signed in').last);
    await tester.pumpAndSettle();
    expect(result.selected, <String?>['?kind=sign-in']);
  });

  testWidgets('an entry opens at its own address', (WidgetTester tester) async {
    final ({List<String?> selected, List<String> opened}) result = await _open(tester, _Server());
    await tester.tap(_key('dv-studio-activity-open-e2'));
    await tester.pumpAndSettle();
    expect(result.selected, <String?>['e2']);
  });

  testWidgets('one entry shows what changed, a sensitive field only as changed, '
      'and links to the object', (WidgetTester tester) async {
    final ({List<String?> selected, List<String> opened}) result =
        await _open(tester, _Server(), object: 'e2');
    expect(find.text('Changed total of the Order record o1.'), findsOneWidget);
    expect(find.text('10  →  12'), findsOneWidget);
    expect(find.text('Changed (sensitive, so the values are not kept)'), findsOneWidget);
    await tester.tap(_key('dv-studio-activity-object'));
    await tester.pumpAndSettle();
    expect(result.opened, <String>['/__studio/models/Order/o1']);
    await tester.tap(_key('dv-studio-activity-back'));
    await tester.pumpAndSettle();
    expect(result.selected, <String?>[null]);
  });

  testWidgets('the exports download exactly the filtered view', (WidgetTester tester) async {
    final ({List<String?> selected, List<String> opened}) result =
        await _open(tester, _Server(), object: '?kind=sign-in');
    await tester.tap(_key('dv-studio-activity-export-csv'));
    await tester.tap(_key('dv-studio-activity-export-json'));
    expect(result.opened, <String>[
      '/__studio/api/activity/export?format=csv&kind=sign-in',
      '/__studio/api/activity/export?format=json&kind=sign-in',
    ]);
  });

  testWidgets('without the owner\'s right the retention cannot be saved', (WidgetTester tester) async {
    final _Server server = _Server();
    await _open(tester, server);
    expect(find.text("Only the application's owner can change this."), findsOneWidget);
    await tester.tap(_key('dv-studio-activity-retention-save'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(server.calls.where((String c) => c.startsWith('PUT')), isEmpty);
  });

  testWidgets('the owner sets how many days entries are kept', (WidgetTester tester) async {
    final _Server server = _Server(canEdit: true);
    await _open(tester, server);
    await tester.enterText(
        find.descendant(of: find.byKey(const ValueKey<String>('dv-studio-activity-retention-1-90')), matching: find.byType(EditableText)),
        '30');
    await tester.tap(_key('dv-studio-activity-retention-save'));
    await tester.pumpAndSettle();
    final int put = server.calls.indexOf('PUT api/activity/settings');
    expect(put, isNot(-1));
    expect(server.bodies[put], <String, Object?>{'retentionDays': 30});
    // The list is read again, so what is shown is what the server kept.
    expect(server.calls.last, startsWith('GET api/activity'));
    expect(_key('dv-studio-activity-retention-1-30'), findsOneWidget);
    expect(find.text('Entries are now kept for 30 days.'), findsOneWidget);
  });
}
