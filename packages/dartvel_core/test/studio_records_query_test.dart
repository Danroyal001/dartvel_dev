// A records list in Studio asks the database for its page.
//
// It used to read every record of the table into memory and search, filter,
// sort and page them there: fine for a hundred records, a stalled screen and
// a server out of memory for a million. The search, each filter, the order
// and the page now go to the database as one query, and a filter can say
// more than "is": is not, less than, more than, contains and is one of,
// every filter applying at once.
//
// The silent failures worth a test:
//  * a page read as the whole table (the regression this replaces);
//  * a number compared as text, "10" before "9";
//  * a filter that quietly matched nothing because its operator was lost;
//  * a sensitive field reachable through an operator.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

class _Recording implements DVDatabaseAdapter {
  _Recording(this.inner);

  final MemoryDVDatabaseAdapter inner;
  final List<String> reads = <String>[];

  @override
  Future<List<Map<String, Object?>>> query(String sql,
      [List<Object?>? params]) {
    reads.add(sql);
    return inner.query(sql, params);
  }

  @override
  Future<int> execute(String sql, [List<Object?>? params]) =>
      inner.execute(sql, params);
}

const DVStudioModelSpec _user = DVStudioModelSpec(
  model: 'User',
  table: 'users',
  key: 'slug',
  fields: <DVStudioFieldSpec>[
    DVStudioFieldSpec(name: 'slug', type: 'String'),
    DVStudioFieldSpec(name: 'name', type: 'String'),
    DVStudioFieldSpec(name: 'age', type: 'int?'),
    DVStudioFieldSpec(name: 'published', type: 'bool'),
    DVStudioFieldSpec(
        name: 'tier', type: 'String', options: <String>['free', 'paid']),
    DVStudioFieldSpec(name: 'password', type: 'String', sensitive: true),
  ],
);

Request _get(String path) => Request(
      method: 'GET',
      url: Uri.parse('http://localhost:8080$path'),
      headers: Headers(<String, String>{}),
      bodyStream: const Stream<List<int>>.empty(),
    );

void main() {
  late Directory root;
  late DVAdminServer server;
  late _Recording database;

  Future<Response> get(String query) async => (await server
      .respond(_get('/__studio/api/models/User/records$query')))!;

  Future<Map<String, Object?>> json(String query) async {
    final Response response = await get(query);
    expect(response.status, 200, reason: query);
    return (jsonDecode(utf8.decode(await response.body!.bytes())) as Map)
        .cast<String, Object?>();
  }

  List<String> keys(Map<String, Object?> body) => <String>[
        for (final Object? record in body['records']! as List)
          '${(record! as Map)['key']}',
      ];

  setUp(() async {
    root = Directory.systemTemp.createTempSync('dartvel_records_query_');
    File('${root.path}/index.html').writeAsStringSync('<title>Studio</title>');
    addTearDown(() => root.deleteSync(recursive: true));
    database = _Recording(MemoryDVDatabaseAdapter());
    server = DVAdminServer(
      mount: const DVAdminMount(
          path: '/__studio', enabled: true, requiresAuth: true),
      root: root.path,
      authenticated: (Request _) async => true,
      models: const <DVStudioModelSpec>[_user],
      database: database,
    );
    final DVRecordTable users = DVRecordTable(
      table: 'users',
      key: 'slug',
      columns: const <String>[
        'slug', 'name', 'age', 'published', 'tier', 'password', //
      ],
      sensitive: const <String>{'password'},
      database: database,
    );
    await users.ensureSchema();
    for (int i = 1; i <= 120; i++) {
      await users.write(<String, Object?>{
        'slug': 'user-${i.toString().padLeft(3, '0')}',
        'name': i == 7 ? 'Ada Lovelace' : 'Person $i',
        // Kept as text, as a designed field is: "10" < "9" as text.
        'age': i == 120 ? null : '${i % 50}',
        'published': i.isEven ? 1 : 0,
        'tier': i % 3 == 0 ? 'paid' : 'free',
        'password': 'secret-$i',
      });
    }
    database.reads.clear();
  });

  test('a page is one query with its filter, order and limit, never the '
      'whole table', () async {
    final Map<String, Object?> body = await json(
        '?q=person&filter=tier:paid&sort=age&order=desc&limit=5&offset=5');
    expect(body['total'], 40);
    expect(keys(body), hasLength(5));
    final List<String> selects = <String>[
      for (final String sql in database.reads)
        if ((sql.toUpperCase().contains('FROM "USERS"') ||
                sql.toUpperCase().contains('FROM USERS')) &&
            // The schema check reads the columns and no row.
            !sql.toUpperCase().endsWith('LIMIT 0'))
          sql,
    ];
    expect(selects, isNotEmpty);
    for (final String sql in selects) {
      final String upper = sql.toUpperCase();
      expect(upper, contains('WHERE'), reason: sql);
      expect(upper.contains('LIMIT') || upper.contains('COUNT('), isTrue,
          reason: 'every read is a page or a count: $sql');
    }
  });

  test('a number field is compared and ordered by its value', () async {
    final Map<String, Object?> older =
        await json('?filter=age.gt:45&sort=age&order=asc');
    expect(<Object?>[
      for (final Object? r in older['records']! as List)
        ((r! as Map)['values'] as Map)['age'],
    ].toSet(), <Object?>{46, 47, 48, 49});
    expect(older['total'], 8, reason: '46-49 and 96-99');
    final Map<String, Object?> young = await json('?filter=age.lt:2');
    expect(young['total'], 5, reason: '50, 100 (0) and 1, 51, 101 (1)');
    final Map<String, Object?> first =
        await json('?sort=age&order=desc&limit=1');
    expect(((first['records']! as List).single as Map)['values']['age'], 49);
    final Map<String, Object?> last =
        await json('?sort=age&order=asc&limit=200');
    expect(keys(last).last, 'user-120',
        reason: 'an empty value goes last whichever way the list runs');
  });

  test('is not, contains, is one of, and every filter at once', () async {
    expect((await json('?filter=tier.ne:paid'))['total'], 80);
    expect(keys(await json('?filter=name.contains:LOVE')), <String>['user-007']);
    expect((await json('?filter=age.in:1,2,3'))['total'], 9,
        reason: '1-3, 51-53 and 101-103');
    expect((await json('?filter=age.ne:1'))['total'], 117,
        reason: 'every record but 1, 51 and 101, the empty one included');
  });

  test('yes and no filter a flag', () async {
    expect((await json('?filter=published:true'))['total'], 60);
    expect((await json('?filter=published:false'))['total'], 60);
    expect(
        (await json('?filter=published:true&filter=tier:paid&filter=age.gt:40'))['total'],
        3,
        reason: '42, 48 and 96');
  });

  test('an operator it does not know, or a word for a number, is refused in '
      'plain words', () async {
    for (final String query in <String>[
      '?filter=age.between:1',
      '?filter=age.gt:old',
      '?filter=password.contains:secret',
      '?filter=password.ne:x',
    ]) {
      final Response response = await get(query);
      expect(response.status, 400, reason: query);
    }
  });
}
