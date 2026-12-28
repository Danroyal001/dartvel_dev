// Studio's Activity log: one append-only record of what was done to the
// application and by whom -- Studio edits, publishing, data records created,
// changed and deleted, sign-ins and sign-outs, settings, access and modules.
//
// The silent failures worth a test:
//  * a write that was refused, recorded as if it had happened;
//  * a sensitive field's value, a password or a token in an entry;
//  * a full IP address kept where a truncated one is enough;
//  * the log being down taking the write it records down with it;
//  * a filtered view whose export holds more (or less) than the view;
//  * anybody with a Studio grant shortening the retention, which is how a
//    log is emptied;
//  * another tenant's entries in this tenant's log.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

const DVAdminMount _guarded = DVAdminMount(
  path: '/__studio',
  enabled: true,
  requiresAuth: true,
);

const List<DVStudioModelSpec> _models = <DVStudioModelSpec>[
  DVStudioModelSpec(
    model: 'User',
    table: 'users',
    key: 'slug',
    fields: <DVStudioFieldSpec>[
      DVStudioFieldSpec(name: 'slug', type: 'String'),
      DVStudioFieldSpec(name: 'name', type: 'String'),
      DVStudioFieldSpec(name: 'password', type: 'String', sensitive: true),
    ],
  ),
];

const String _shell =
    '<!DOCTYPE html>\n<html>\n<head>\n<meta charset="UTF-8">\n'
    '<title>Shop</title>\n</head>\n<body>\n'
    '<script src="flutter_bootstrap.js" async></script>\n</body>\n</html>\n';

Request _request(
  String method,
  String path, {
  Object? json,
  Map<String, String> headers = const <String, String>{},
}) =>
    Request(
      method: method,
      url: Uri.parse('http://localhost:8080$path'),
      headers: Headers(<String, String>{
        if (json != null) 'content-type': 'application/json',
        'x-dartvel-csrf-token': 'abcdefghijklmnopqrstuvwxyz012345',
        ...headers,
      }),
      bodyStream: json == null
          ? const Stream<List<int>>.empty()
          : Stream<List<int>>.value(utf8.encode(jsonEncode(json))),
    );

Future<String> _text(Response response) async =>
    utf8.decode(await response.body!.bytes());

Future<Map<String, Object?>> _json(Response response) async =>
    (jsonDecode(await _text(response)) as Map).cast<String, Object?>();

/// A database that refuses every write to the Activity table and answers
/// everything else, so a test can show the log being down does not take the
/// write it records down with it.
class _ActivityRefusingDatabase extends MemoryDVDatabaseAdapter {
  @override
  Future<int> execute(String sql, [List<Object?>? params]) {
    if (sql.contains(dvStudioActivityTable)) {
      throw StateError('the activity table is down');
    }
    return super.execute(sql, params);
  }
}

void main() {
  late Directory root;
  late MemoryDVDatabaseAdapter database;
  late DVAdminServer server;
  late String caller;
  late DateTime now;

  DVAdminServer serverOver(MemoryDVDatabaseAdapter db) => DVAdminServer(
        mount: _guarded,
        root: root.path,
        webRoot: root.path,
        authenticated: (Request _) async => true,
        caller: (Request _) async => caller,
        models: _models,
        database: db,
      );

  setUp(() async {
    root = Directory.systemTemp.createTempSync('dartvel_studio_activity_');
    File('${root.path}/index.html').writeAsStringSync(_shell);
    addTearDown(() => root.deleteSync(recursive: true));
    database = MemoryDVDatabaseAdapter();
    caller = 'u-ada';
    now = DateTime.utc(2026, 12, 28, 10);
    DVStudioActivity.clock = () => now;
    addTearDown(() => DVStudioActivity.clock = DateTime.now);
    server = serverOver(database);
    await DVRecordTable(
      table: 'users',
      key: 'slug',
      columns: const <String>['slug', 'name', 'password'],
      sensitive: const <String>{'password'},
      database: database,
    ).ensureSchema();
  });

  tearDown(() {
    const DVEvents().clear();
    DVAuthAuthorization.reset();
  });

  Future<Response> call(String method, String path, {Object? json}) async =>
      (await server.respond(_request(method, path, json: json)))!;

  Future<List<Map<String, Object?>>> entries([String query = '']) async {
    final Response list = await call('GET', '/__studio/api/activity$query');
    expect(list.status, 200);
    return <Map<String, Object?>>[
      for (final Object? entry in (await _json(list))['entries']! as List)
        (entry! as Map).cast<String, Object?>(),
    ];
  }

  group('recording Studio writes', () {
    test('a record created, changed and deleted is three entries, newest '
        'first, each naming who, what and where it is in Studio', () async {
      expect(
          (await call('POST', '/__studio/api/models/User/records', json: <String, Object?>{
            'values': <String, Object?>{'slug': 'ada', 'name': 'Ada', 'password': 'p@ss-secret'},
          }))
              .status,
          201);
      now = now.add(const Duration(minutes: 1));
      expect(
          (await call('PUT', '/__studio/api/models/User/records/ada', json: <String, Object?>{
            'version': 1,
            'values': <String, Object?>{'name': 'Ada Lovelace', 'password': 'another-secret'},
          }))
              .status,
          200);
      now = now.add(const Duration(minutes: 1));
      expect((await call('DELETE', '/__studio/api/models/User/records/ada?version=2')).status, 200);

      final List<Map<String, Object?>> log = await entries();
      expect(log.map((Map<String, Object?> e) => e['kind']),
          <String>['record-deleted', 'record-updated', 'record-created']);
      final Map<String, Object?> updated = log[1];
      expect(updated['userId'], 'u-ada');
      expect(updated['screen'], 'models');
      expect(updated['object'], 'User/ada');
      expect(updated['href'], '/__studio/models/User/ada');
      expect(updated['summary'], contains('User'));
      final Map<Object?, Object?> changes = updated['changes']! as Map;
      expect(changes['name'], <String, Object?>{'from': 'Ada', 'to': 'Ada Lovelace'});
      expect(changes['password'], <String, Object?>{'redacted': true});

      // No secret anywhere: not in the list, not in the entry, not in the
      // export.
      final String everything = <String>[
        jsonEncode(log),
        await _text(await call('GET', '/__studio/api/activity/${updated['id']}')),
        await _text(await call('GET', '/__studio/api/activity/export?format=csv')),
        await _text(await call('GET', '/__studio/api/activity/export?format=json')),
      ].join();
      expect(everything, isNot(contains('p@ss-secret')));
      expect(everything, isNot(contains('another-secret')));
    });

    test('a refused write records nothing', () async {
      final Response refused = await call('PUT', '/__studio/api/models/User/records/nobody',
          json: <String, Object?>{'version': 1, 'values': <String, Object?>{'name': 'x'}});
      expect(refused.status, 404);
      expect(await entries(), isEmpty);
    });

    test('pages, grants and modules are named for what they are', () async {
      expect(
          (await call('PUT', '/__studio/api/pages', json: <String, Object?>{
            'document': <String, Object?>{'route': '/hello', 'title': 'Hello', 'children': <Object?>[]},
          }))
              .status,
          200);
      expect(
          (await call('POST', '/__studio/api/grants', json: <String, Object?>{'account': 'u-grace'}))
              .status,
          201);
      expect((await call('DELETE', '/__studio/api/grants?userId=u-grace&confirm=true')).status,
          200);
      final List<Map<String, Object?>> log = await entries();
      expect(log.map((Map<String, Object?> e) => e['kind']),
          <String>['access-revoked', 'access-granted', 'publish']);
      expect(log.last['object'], '/hello');
      expect(log.last['href'], '/__studio/pages/hello');
      expect(log.first['summary'], contains('u-grace'));
    });

    test('the log being down does not fail the write it records', () async {
      final _ActivityRefusingDatabase broken = _ActivityRefusingDatabase();
      server = serverOver(broken);
      await DVRecordTable(
        table: 'users',
        key: 'slug',
        columns: const <String>['slug', 'name', 'password'],
        database: broken,
      ).ensureSchema();
      final Response created = await call('POST', '/__studio/api/models/User/records',
          json: <String, Object?>{
            'values': <String, Object?>{'slug': 'ada', 'name': 'Ada', 'password': 'x'},
          });
      expect(created.status, 201);
    });

    test('reading the log is not itself an entry', () async {
      await entries();
      await call('GET', '/__studio/api/models');
      expect(await entries(), isEmpty);
    });
  });

  group('sign-ins', () {
    test('a sign-in, a refused one and a sign-out are recorded with the '
        'address cut short', () async {
      const DVEvents events = DVEvents();
      await events.dispatch(DVLoggedIn(
          at: now, userId: 'u-ada', email: 'ada@example.com', source: '203.0.113.77'));
      await events.dispatch(DVLoginFailed(
          at: now, email: 'mallory@example.com', source: '2001:db8:85a3:8d3:1319:8a2e:370:7348'));
      await events.dispatch(DVLoggedOut(at: now, userId: 'u-ada', source: '203.0.113.77'));
      final List<Map<String, Object?>> log = await entries();
      expect(log.map((Map<String, Object?> e) => e['kind']).toSet(),
          <String>{'sign-in', 'sign-in-failed', 'sign-out'});
      final Map<String, Object?> signIn =
          log.firstWhere((Map<String, Object?> e) => e['kind'] == 'sign-in');
      expect(signIn['email'], 'ada@example.com');
      expect(signIn['source'], '203.0.113.0');
      final Map<String, Object?> failed =
          log.firstWhere((Map<String, Object?> e) => e['kind'] == 'sign-in-failed');
      expect(failed['source'], '2001:db8:85a3::');
      expect(jsonEncode(log), isNot(contains('.77')));
      expect(jsonEncode(log), isNot(contains('7348')));
    });

    test('a second Studio server in the process does not record each sign-in twice', () async {
      serverOver(database);
      await const DVEvents().dispatch(DVLoggedIn(
          at: now, userId: 'u-ada', email: 'ada@example.com', source: '203.0.113.77'));
      expect(await entries(), hasLength(1));
    });
  });

  group('filters, paging and export', () {
    setUp(() async {
      final DVStudioActivity activity = DVStudioActivity(database);
      for (int i = 0; i < 5; i++) {
        await activity.record(DVStudioActivityEntry(
          at: DateTime.utc(2026, 12, 20 + i, 9),
          userId: i.isEven ? 'u-ada' : 'u-grace',
          email: i.isEven ? 'ada@example.com' : 'grace@example.com',
          kind: i < 3 ? DVStudioActivityKind.recordUpdated : DVStudioActivityKind.settingChanged,
          screen: i < 3 ? 'models' : 'platforms',
          object: i < 3 ? 'Order/o$i' : 'web',
          summary: i < 3 ? 'Changed Order o$i' : 'Changed the HTML every page carries',
        ));
      }
    });

    test('by kind, by who, by object, by text and by date', () async {
      expect(await entries('?kind=record-updated'), hasLength(3));
      expect(await entries('?who=grace'), hasLength(2));
      expect(await entries('?who=u-ada'), hasLength(3));
      expect(await entries('?object=models/Order/o1'), hasLength(1));
      expect(await entries('?object=platforms'), hasLength(2));
      expect(await entries('?q=html'), hasLength(2));
      expect((await entries('?from=2026-12-21&to=2026-12-22')).map((Map<String, Object?> e) => e['summary']),
          <String>['Changed Order o2', 'Changed Order o1']);
    });

    test('pages, newest first, with the total', () async {
      final Map<String, Object?> first =
          await _json(await call('GET', '/__studio/api/activity?per=2'));
      expect(first['total'], 5);
      expect((first['entries']! as List).map((Object? e) => (e! as Map)['summary']),
          <String>['Changed the HTML every page carries', 'Changed the HTML every page carries']);
      final Map<String, Object?> third =
          await _json(await call('GET', '/__studio/api/activity?per=2&page=3'));
      expect((third['entries']! as List).single, containsPair('summary', 'Changed Order o0'));
    });

    test('the export holds exactly the filtered view, as CSV and as JSON', () async {
      final Response csv = await call('GET', '/__studio/api/activity/export?format=csv&who=grace');
      expect(csv.status, 200);
      expect(csv.headers.get('content-type'), startsWith('text/csv'));
      expect(csv.headers.get('content-disposition'), contains('attachment'));
      final List<String> lines = const LineSplitter().convert(await _text(csv));
      expect(lines.first, startsWith('When,'));
      expect(lines, hasLength(3));
      expect(lines.skip(1).every((String line) => line.contains('grace@example.com')), isTrue);

      final Response json = await call('GET', '/__studio/api/activity/export?format=json&kind=setting-changed');
      final Map<String, Object?> body = await _json(json);
      expect(body['entries'], hasLength(2));
      expect(body['filters'], containsPair('kind', 'setting-changed'));
    });

    test('a CSV cell a spreadsheet would run as a formula is not one', () async {
      await DVStudioActivity(database).record(DVStudioActivityEntry(
        at: now,
        kind: DVStudioActivityKind.studioEdit,
        summary: '=HYPERLINK("http://evil.example")',
      ));
      final String csv = await _text(await call('GET', '/__studio/api/activity/export?format=csv'));
      expect(csv, isNot(contains(',=HYPERLINK')));
      expect(csv, isNot(contains(',"=HYPERLINK')));
    });

    test('one entry has its own address, and an unknown one is 404', () async {
      final String id = (await entries()).first['id']! as String;
      final Response one = await call('GET', '/__studio/api/activity/$id');
      expect(one.status, 200);
      expect((await _json(one))['id'], id);
      expect((await call('GET', '/__studio/api/activity/no-such-entry')).status, 404);
    });

    test('another tenant\'s entries are not in this tenant\'s log', () async {
      await DVStudioActivity(database).record(DVStudioActivityEntry(
        at: now,
        tenant: 'acme',
        kind: DVStudioActivityKind.studioEdit,
        summary: 'Something on acme',
      ));
      expect((await entries()).map((Map<String, Object?> e) => e['summary']),
          isNot(contains('Something on acme')));
    });
  });

  group('retention', () {
    test('is 90 days unless changed, and old entries are pruned', () async {
      final Map<String, Object?> settings =
          await _json(await call('GET', '/__studio/api/activity/settings'));
      expect(settings['retentionDays'], 90);

      final DVStudioActivity activity = DVStudioActivity(database);
      await activity.record(DVStudioActivityEntry(
          at: now.subtract(const Duration(days: 100)),
          kind: DVStudioActivityKind.studioEdit,
          summary: 'Long ago'));
      await activity.record(DVStudioActivityEntry(
          at: now.subtract(const Duration(days: 10)),
          kind: DVStudioActivityKind.studioEdit,
          summary: 'Last week or so'));
      expect(await activity.prune(), 1);
      expect((await entries()).map((Map<String, Object?> e) => e['summary']), <String>['Last week or so']);
    });

    test('only the owner may change it, and changing it is itself recorded', () async {
      const DVAuthAuthorization().registerAction(
          dvStudioActivitySettingsAction, (Object? who, Object? _) => who == 'u-owner');
      final Response refused = await call('PUT', '/__studio/api/activity/settings',
          json: <String, Object?>{'retentionDays': 1});
      expect(refused.status, 403);
      expect((await _json(await call('GET', '/__studio/api/activity/settings')))['retentionDays'], 90);

      caller = 'u-owner';
      final Response saved = await call('PUT', '/__studio/api/activity/settings',
          json: <String, Object?>{'retentionDays': 30});
      expect(saved.status, 200);
      expect((await _json(await call('GET', '/__studio/api/activity/settings')))['retentionDays'], 30);
      // Kept among Studio's own settings, not in a table of its own.
      expect(await dvStudioSetting(database, 'activity.retentionDays'), '30');
      expect(dvStudioActivityTable, startsWith('dartvel_'));
      final List<Map<String, Object?>> log = await entries();
      expect(log.single['kind'], 'setting-changed');
      expect(log.single['summary'], contains('30'));
    });

    test('a nonsense number of days is refused', () async {
      for (final Object? days in <Object?>[0, -5, 'soon', 100000]) {
        expect(
            (await call('PUT', '/__studio/api/activity/settings',
                    json: <String, Object?>{'retentionDays': days}))
                .status,
            400);
      }
    });
  });

  group('the screen\'s document', () {
    setUp(() async {
      await DVStudioActivity(database).record(DVStudioActivityEntry(
        at: now,
        userId: 'u-ada',
        email: 'ada@example.com',
        kind: DVStudioActivityKind.recordUpdated,
        screen: 'models',
        object: 'Order/o1',
        summary: 'Changed Order o1',
        changes: const <String, DVFieldChange>{
          'total': DVFieldChange(from: 10, to: 12),
        },
      ));
      await DVStudioActivity(database).record(DVStudioActivityEntry(
        at: now,
        kind: DVStudioActivityKind.signInFailed,
        email: 'mallory@example.com',
        summary: 'A sign-in was refused',
      ));
    });

    test('is a screen with its own URL', () {
      expect(dvStudioScreens.map((DVStudioScreenSpec s) => s.id), contains('activity'));
      expect(dvStudioTargetFor('/__studio/activity', mount: '/__studio')?.screen.id, 'activity');
      expect(dvStudioScreenFor('activity')!.query, isTrue);
    });

    test('the first page is a table in the server-rendered page, each entry '
        'linking to its own address and the object it is about', () async {
      final Response page = await call('GET', '/__studio/activity');
      expect(page.status, 200);
      final String html = await _text(page);
      expect(html, contains('<caption>Activity</caption>'));
      expect(html, contains('Changed Order o1'));
      expect(html, contains('ada@example.com'));
      expect(html, contains('/__studio/activity/'));
      expect(html, contains('/__studio/api/activity/export?format=csv'));
    });

    test('a filtered address renders the filtered view', () async {
      final String html = await _text(await call('GET', '/__studio/activity?kind=sign-in-failed'));
      expect(html, contains('A sign-in was refused'));
      expect(html, isNot(contains('Changed Order o1')));
      expect(html, contains('/__studio/api/activity/export?format=csv&amp;kind=sign-in-failed'));
    });

    test('one entry is a document of its own, with what changed and a link '
        'to the object', () async {
      final String id = (await entries('?kind=record-updated')).single['id']! as String;
      final String html = await _text(await call('GET', '/__studio/activity/$id'));
      expect(html, contains('Changed Order o1'));
      expect(html, contains('href="/__studio/models/Order/o1"'));
      expect(html, contains('total'));
      expect(html, contains('12'));
    });
  });
}
