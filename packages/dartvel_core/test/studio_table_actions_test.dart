// What a person does with several records of a list at once, beyond
// deleting them: set one field on all of them (publish, unpublish, move to
// a tier), download them as a spreadsheet, and have the list remember the
// columns they chose, for them and nobody else.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

const DVAdminMount _mount = DVAdminMount(
  path: '/__studio',
  enabled: true,
  requiresAuth: true,
);

const DVStudioModelSpec _post = DVStudioModelSpec(
  model: 'Post',
  table: 'posts',
  key: 'slug',
  fields: <DVStudioFieldSpec>[
    DVStudioFieldSpec(name: 'slug', type: 'String'),
    DVStudioFieldSpec(name: 'title', type: 'String'),
    DVStudioFieldSpec(name: 'published', type: 'bool'),
    DVStudioFieldSpec(
      name: 'tier',
      type: 'String',
      options: <String>['free', 'paid'],
    ),
    DVStudioFieldSpec(name: 'secret', type: 'String', sensitive: true),
  ],
);

Request _request(String method, String path, {Object? json, String? user}) =>
    Request(
      method: method,
      url: Uri.parse('http://localhost:8080$path'),
      headers: Headers(<String, String>{
        if (json != null) 'content-type': 'application/json',
        'x-dartvel-csrf-token': 'abcdefghijklmnopqrstuvwxyz012345',
        if (user != null) 'x-test-user': user,
      }),
      bodyStream: json == null
          ? const Stream<List<int>>.empty()
          : Stream<List<int>>.value(utf8.encode(jsonEncode(json))),
    );

Future<String> _text(Response response) async =>
    utf8.decode(await response.body!.bytes());

Future<Map<String, Object?>> _json(Response response) async =>
    (jsonDecode(await _text(response)) as Map).cast<String, Object?>();

void main() {
  late Directory root;
  late DVAdminServer server;
  late MemoryDVDatabaseAdapter database;

  Future<Response> send(String method, String path,
          {Object? json, String? user = 'ada'}) async =>
      (await server.respond(
          _request(method, '/__studio/api/$path', json: json, user: user)))!;

  Future<Map<String, Object?>> record(String key) async =>
      _json(await send('GET', 'models/Post/records/$key'));

  setUp(() async {
    root = Directory.systemTemp.createTempSync('dartvel_table_actions_');
    File('${root.path}/index.html').writeAsStringSync('<title>Studio</title>');
    addTearDown(() => root.deleteSync(recursive: true));
    database = MemoryDVDatabaseAdapter();
    server = DVAdminServer(
      mount: _mount,
      root: root.path,
      authenticated: (Request _) async => true,
      caller: (Request request) async => request.headers.get('x-test-user'),
      models: const <DVStudioModelSpec>[_post],
      database: database,
    );
    final DVRecordTable posts = DVRecordTable(
      table: 'posts',
      key: 'slug',
      columns: const <String>['slug', 'title', 'published', 'tier', 'secret'],
      sensitive: const <String>{'secret'},
      database: database,
    );
    await posts.ensureSchema();
    for (int i = 1; i <= 30; i++) {
      await posts.write(<String, Object?>{
        'slug': 'post-${i.toString().padLeft(2, '0')}',
        'title': switch (i) {
          1 => 'Hello, "world"',
          2 => '=HYPERLINK("http://evil.example")',
          _ => 'Post $i',
        },
        'published': 0,
        'tier': i % 3 == 0 ? 'paid' : 'free',
        'secret': 'hidden-$i',
      });
    }
  });

  group('one field set on several records', () {
    test('publishes the records named, each answered for itself', () async {
      final Map<String, Object?> one = await record('post-01');
      final Response response = await send(
        'POST',
        'models/Post/records/update',
        json: <String, Object?>{
          'records': <Object?>[
            <String, Object?>{'key': 'post-01', 'version': one['version']},
            <String, Object?>{'key': 'post-02', 'version': 1},
            <String, Object?>{'key': 'post-03', 'version': 99},
            <String, Object?>{'key': 'nobody', 'version': 1},
          ],
          'values': <String, Object?>{'published': true},
        },
      );
      expect(response.status, 200);
      final Map<String, Object?> body = await _json(response);
      expect(body['updated'], <Object?>['post-01', 'post-02']);
      expect((body['failed']! as Map).keys,
          unorderedEquals(<String>['post-03', 'nobody']));
      expect(((await record('post-01'))['values'] as Map)['published'], true);
      expect(((await record('post-02'))['values'] as Map)['published'], true);
      expect(((await record('post-03'))['values'] as Map)['published'], false,
          reason: 'a record changed since the list was read is left alone');
      expect(((await record('post-01'))['values'] as Map)['title'],
          'Hello, "world"',
          reason: 'only the field asked for changes');
    });

    test('a value the field cannot hold is refused before anything is written',
        () async {
      final Response response = await send(
        'POST',
        'models/Post/records/update',
        json: <String, Object?>{
          'records': <Object?>[
            <String, Object?>{'key': 'post-01', 'version': 1},
          ],
          'values': <String, Object?>{'tier': 'platinum'},
        },
      );
      expect(response.status, 400);
      expect(((await record('post-01'))['values'] as Map)['tier'], 'free');
    });

    test('the key and a private field are never set in bulk', () async {
      for (final Map<String, Object?> values in <Map<String, Object?>>[
        <String, Object?>{'slug': 'same-for-all'},
        <String, Object?>{'secret': 'one-password-for-all'},
      ]) {
        final Response response = await send(
          'POST',
          'models/Post/records/update',
          json: <String, Object?>{
            'records': <Object?>[
              <String, Object?>{'key': 'post-01', 'version': 1},
            ],
            'values': values,
          },
        );
        expect(response.status, 400, reason: '$values');
      }
    });
  });

  group('downloaded as a spreadsheet', () {
    test('the list as filtered, every page, without the private field',
        () async {
      final Response response =
          await send('GET', 'models/Post/records/export?filter=tier:paid');
      expect(response.status, 200);
      expect(response.headers.get('content-type'), contains('text/csv'));
      expect(response.headers.get('content-disposition'),
          contains('attachment; filename="Post.csv"'));
      final List<String> lines = const LineSplitter()
          .convert(await _text(response))
          .where((String line) => line.isNotEmpty)
          .toList();
      expect(lines.first, 'slug,title,published,tier');
      expect(lines, hasLength(1 + 10));
      expect(lines.join('\n'), isNot(contains('hidden-')));
    });

    test('only the records chosen, quoted as a spreadsheet reads them',
        () async {
      final String csv = await _text(await send(
          'GET', 'models/Post/records/export?key=post-01&key=post-02'));
      final List<String> lines = const LineSplitter()
          .convert(csv)
          .where((String line) => line.isNotEmpty)
          .toList();
      expect(lines, hasLength(3));
      expect(lines[1], 'post-01,"Hello, ""world""",false,free');
      expect(lines[2], startsWith("post-02,\"'=HYPERLINK"),
          reason: 'a cell that starts like a formula is not run by the '
              'spreadsheet that opens the file');
    });
  });

  group('a list remembers the columns its reader chose', () {
    test('kept for that reader only', () async {
      final Response saved = await send('PUT', 'preferences/table:Post',
          json: <String, Object?>{
            'value': <String, Object?>{
              'hidden': <String>['tier'],
            },
          });
      expect(saved.status, 200);
      final Map<String, Object?> mine =
          await _json(await send('GET', 'preferences/table:Post'));
      expect(mine['value'], <String, Object?>{
        'hidden': <Object?>['tier'],
      });
      final Map<String, Object?> theirs = await _json(
          await send('GET', 'preferences/table:Post', user: 'grace'));
      expect(theirs['value'], isNull,
          reason: 'one reader hiding a column hides it for nobody else');
    });

    test('kept as one key in Studio\'s settings, not a table of its own',
        () async {
      await send('PUT', 'preferences/table:Post', json: <String, Object?>{
        'value': <String, Object?>{
          'hidden': <String>['tier'],
        },
      });
      final List<Map<String, Object?>> kept =
          await DVRecordAdapter.over(database).find(dvStudioSettingsTable,
              where: DVFilter.equals('key', 'preferences.ada.table%3APost'));
      expect(kept, hasLength(1));
      expect(jsonDecode('${kept.single['value']}'), <String, Object?>{
        'hidden': <Object?>['tier'],
      });
    });

    test('nobody signed in has nothing to remember', () async {
      final Response response = await send('PUT', 'preferences/table:Post',
          json: <String, Object?>{'value': <String, Object?>{}}, user: null);
      expect(response.status, 403);
    });
  });
}
