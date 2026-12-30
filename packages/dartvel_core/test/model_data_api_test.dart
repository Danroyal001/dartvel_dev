// The model data API opened to other sites and apps: keys, paging, filters,
// sort and an OpenAPI document on /_dartvel/data/<Model>, and the same
// handler at a stable alias, /api/v1, off unless a project and the model
// both open it.
//
// Rustavel and every headless content system give other sites and apps a
// stable, documented API to read content with, and keys an owner can take
// back. Dartvel's data API served only the models designed in Studio, had
// no paging, filter or sort, and no key a partner could be given. These
// tests hold what it gained to the rules it already had (who may read,
// sensitive fields, refused reads that look like nothing is there), and
// hold what it already did unchanged.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/config.dart' show DartvelPubspecConfig;
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart' show DVRecordTable;
import 'package:test/test.dart';

const DVAdminMount _guarded = DVAdminMount(
  path: '/__studio',
  enabled: true,
  requiresAuth: true,
);

const String _csrf = 'abcdefghijklmnopqrstuvwxyz012345';

Request _request(
  String method,
  String path, {
  Object? json,
  String? key,
  bool csrf = false,
}) => Request(
  method: method,
  url: Uri.parse('http://localhost:8080$path'),
  headers: Headers(<String, String>{
    if (json != null) 'content-type': 'application/json',
    if (csrf) 'x-dartvel-csrf-token': _csrf,
    if (key != null) 'authorization': 'Bearer $key',
  }),
  bodyStream: json == null
      ? const Stream<List<int>>.empty()
      : Stream<List<int>>.value(utf8.encode(jsonEncode(json))),
);

Future<Map<String, Object?>> _json(Response response) async =>
    (jsonDecode(utf8.decode(await response.body!.bytes())) as Map)
        .cast<String, Object?>();

/// A model written in code, with a sensitive field.
const DVStudioModelSpec _author = DVStudioModelSpec(
  model: 'Author',
  table: 'authors',
  key: 'slug',
  fields: <DVStudioFieldSpec>[
    DVStudioFieldSpec(name: 'slug', type: 'String'),
    DVStudioFieldSpec(name: 'name', type: 'String'),
    DVStudioFieldSpec(name: 'payoutAccount', type: 'String?', sensitive: true),
    DVStudioFieldSpec(name: 'books', type: 'int?'),
  ],
);

/// A model written in code that nobody opened.
const DVStudioModelSpec _invoice = DVStudioModelSpec(
  model: 'Invoice',
  table: 'invoices',
  key: 'id',
  fields: <DVStudioFieldSpec>[
    DVStudioFieldSpec(name: 'id', type: 'String'),
    DVStudioFieldSpec(name: 'total', type: 'String'),
  ],
);

/// An article, as Studio's designer sends one.
Map<String, Object?> _article({String view = 'anyone', String create = 'team'}) =>
    <String, Object?>{
  'key': 'id',
  'fields': <Object?>[
    <String, Object?>{'name': 'id', 'type': 'String'},
    <String, Object?>{'name': 'title', 'type': 'String'},
    <String, Object?>{
      'name': 'status',
      'type': 'ArticleStatus',
      'options': <String>['draft', 'published'],
    },
  ],
  'access': <String, Object?>{
    'view': view,
    'create': create,
    'update': 'team',
    'delete': 'team',
  },
};

void main() {
  late Directory root;
  late SqliteDVDatabaseAdapter database;
  late DVAdminServer studio;
  bool team = true;

  DVModelDataApi api({
    DVDataApiConfig config = const DVDataApiConfig(enabled: true),
    DVRateLimiter? limiter,
  }) => DVModelDataApi(
    database: () => database,
    models: const <DVStudioModelSpec>[_author, _invoice],
    config: config,
    team: (Request _) async => team,
    limiter: limiter ?? DVRateLimiter(),
  );

  Future<Response> admin(String method, String path, {Object? json}) async {
    final bool asked = team;
    team = true;
    final Response? response = await studio.respond(
      _request(method, '/__studio/api/$path', json: json, csrf: true),
    );
    team = asked;
    expect(response, isNotNull, reason: '$method $path went unanswered');
    // Read only when it failed: the caller reads the body of an answer.
    if (response!.status >= 300) {
      fail('$method $path: ${response.status} '
          '${utf8.decode(await response.body!.bytes())}');
    }
    return response;
  }

  Future<void> seedAuthors() async {
    final DVRecordTable table = DVRecordTable(
      table: 'authors',
      key: 'slug',
      columns: const <String>['slug', 'name', 'payoutAccount', 'books'],
      types: const <String, String>{
        'slug': 'TEXT',
        'name': 'TEXT',
        'payoutAccount': 'TEXT',
        'books': 'TEXT',
      },
      sensitive: const <String>{'payoutAccount'},
      database: database,
    );
    await table.ensureSchema();
    for (final (String slug, String name, int books) in <(String, String, int)>[
      ('ada', 'Ada Lovelace', 3),
      ('bola', 'Bola Ige', 7),
      ('chi', 'Chimamanda Adichie', 9),
      ('dan', 'Dan Brown', 12),
      ('efe', 'Efe Paul', 1),
    ]) {
      await table.write(<String, Object?>{
        'slug': slug,
        'name': name,
        'payoutAccount': 'NG-$slug-0001',
        'books': '$books',
      });
    }
  }

  setUp(() async {
    root = Directory.systemTemp.createTempSync('dartvel_data_api_');
    File('${root.path}/index.html').writeAsStringSync('<title>Studio</title>');
    addTearDown(() => root.deleteSync(recursive: true));
    database = SqliteDVDatabaseAdapter.memory();
    addTearDown(database.close);
    team = true;
    DVModelDataApi.installed = null;
    studio = DVAdminServer(
      mount: _guarded,
      root: root.path,
      authenticated: (Request _) async => team,
      models: const <DVStudioModelSpec>[_author, _invoice],
      database: database,
    );
  });

  group('off by default', () {
    test('a project that did not turn it on answers nothing under /api/v1',
        () async {
      await seedAuthors();
      final DVModelDataApi off = api(config: DVDataApiConfig.off);
      expect(await off.respond(_request('GET', '/api/v1/Author')), isNull);
      expect(await off.respond(_request('GET', '/api/v1/openapi.json')), isNull);
      // Nor is a model written in code served at /_dartvel/data, to anyone.
      expect(await off.respond(_request('GET', '/_dartvel/data/Author')), isNull);
      await admin('PUT', 'data-api/models/Author',
          json: <String, Object?>{'enabled': true, 'public': true});
      expect(await off.respond(_request('GET', '/_dartvel/data/Author')), isNull);
    });

    test('a model nobody opened answers as a path nobody serves, even to the '
        'team', () async {
      await seedAuthors();
      expect(await api().respond(_request('GET', '/api/v1/Author')), isNull);
      expect(await api().respond(_request('GET', '/api/v1/Invoice')), isNull);
      expect(await api().respond(_request('GET', '/_dartvel/data/Invoice')), isNull);
    });

    test('the section reads and writes the same in YAML and in Dart', () {
      const DVDataApiConfig declared = DVDataApiConfig(
        enabled: true,
        models: <String, DVDataApiModelConfig>{
          'Article': DVDataApiModelConfig(public: true),
          'Product': DVDataApiModelConfig(writes: true),
          'Note': DVDataApiModelConfig(),
        },
        publicRateLimit: '100/minute',
      );
      final Map<String, Object?> yaml = declared.toPubspec();
      expect(yaml, <String, Object?>{
        'enabled': true,
        'publicRateLimit': '100/minute',
        'models': <String, Object?>{
          'Article': <String, Object?>{'public': true},
          'Product': <String, Object?>{'writes': true},
          'Note': true,
        },
      });
      expect(DVDataApiConfig.fromPubspec(yaml), declared);
      expect(DVDataApiConfig.fromPubspec(null), DVDataApiConfig.off);
      expect(
        () => DVDataApiConfig.fromPubspec(<String, Object?>{'publicRateLimit': 'lots'}),
        throwsArgumentError,
      );
      // A key's allowance is its platform API rate plan, not a second
      // setting here.
      expect(
        () => DVDataApiConfig.fromPubspec(<String, Object?>{'rateLimit': '10/minute'}),
        throwsA(isA<ArgumentError>().having((ArgumentError e) => '${e.message}',
            'message', contains('dartvel.platformApi.ratePlans'))),
      );
      // A DartvelConfig class says the same thing.
      final DartvelPubspecConfig read = DartvelPubspecConfig.fromPubspec(
        <String, Object?>{'dataApi': yaml},
      );
      expect(read.dataApi, declared);
      expect(read.toPubspec()['dataApi'], yaml);
      expect(DartvelPubspecConfig.fromPubspec(const <String, Object?>{})
          .toPubspec()
          .containsKey('dataApi'), isFalse);
    });
  });

  group('reading', () {
    setUp(() async {
      await seedAuthors();
      expect(
        (await admin('PUT', 'data-api/models/Author', json: <String, Object?>{
          'enabled': true,
          'public': true,
        })).status,
        200,
      );
    });

    test('keeps the switch in Studio\'s own settings, not a table of its own',
        () async {
      final List<Map<String, Object?>> kept = await database.query(
          "SELECT value FROM dartvel_studio_settings WHERE key = 'dataApi.models.Author'");
      expect(jsonDecode('${kept.single['value']}'),
          <String, Object?>{'enabled': true, 'public': true, 'writes': false});
      final List<Map<String, Object?>> tables = await database.query(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE '%api_models%'");
      expect(tables, isEmpty);
    });

    test('lists a public model to anybody, a page at a time, with the total',
        () async {
      team = false;
      final Response? page = await api().respond(
        _request('GET', '/api/v1/Author?limit=2&offset=2&sort=slug'),
      );
      expect(page?.status, 200);
      final Map<String, Object?> body = await _json(page!);
      final List<Object?> data = body['records']! as List<Object?>;
      expect(<Object?>[for (final Object? r in data) (r! as Map)['key']],
          <Object?>['chi', 'dan']);
      expect((body['meta']! as Map)['total'], 5);
      expect((body['links']! as Map)['next'],
          '/api/v1/Author?limit=2&offset=4&sort=slug');
    });

    test('is one handler at two addresses: /_dartvel/data answers what the '
        'alias does', () async {
      team = false;
      final Map<String, Object?> alias = await _json((await api().respond(
          _request('GET', '/api/v1/Author?limit=2&offset=2&sort=slug')))!);
      final Map<String, Object?> data = await _json((await api().respond(
          _request('GET', '/_dartvel/data/Author?limit=2&offset=2&sort=slug')))!);
      expect(data['records'], alias['records']);
      expect(data['meta'], alias['meta']);
      // Each address links to itself.
      expect((data['links']! as Map)['next'],
          '/_dartvel/data/Author?limit=2&offset=4&sort=slug');
      // Asking for no page at /_dartvel/data is every record, as it was.
      final Map<String, Object?> every = await _json((await api()
          .respond(_request('GET', '/_dartvel/data/Author')))!);
      expect((every['records']! as List).length, 5);
      expect(every.containsKey('meta'), isFalse);
      // The alias always pages.
      final Map<String, Object?> first = await _json((await api()
          .respond(_request('GET', '/api/v1/Author')))!);
      expect((first['meta']! as Map)['limit'], DVModelDataApi.defaultLimit);
    });

    test('never sends a sensitive field, and will not filter or sort by one',
        () async {
      final Map<String, Object?> body = await _json(
          (await api().respond(_request('GET', '/api/v1/Author')))!);
      expect(jsonEncode(body), isNot(contains('NG-')));
      expect(jsonEncode(body), isNot(contains('payoutAccount')));
      final Response? one =
          await api().respond(_request('GET', '/api/v1/Author/ada'));
      expect(one?.status, 200);
      expect(jsonEncode(await _json(one!)), isNot(contains('NG-')));
      // Filtering by a hidden value would tell the caller what it is.
      final Response? probe = await api().respond(_request(
          'GET', '/api/v1/Author?filter[payoutAccount][startsWith]=NG-a'));
      expect(probe?.status, 400);
      final Response? sorted = await api().respond(
          _request('GET', '/api/v1/Author?sort=payoutAccount'));
      expect(sorted?.status, 400);
    });

    test('filters by a field and sorts both ways', () async {
      final Map<String, Object?> exact = await _json((await api().respond(
          _request('GET', '/api/v1/Author?filter[name]=Bola%20Ige')))!);
      expect((exact['meta']! as Map)['total'], 1);
      final Map<String, Object?> contains = await _json((await api().respond(
          _request('GET',
              '/api/v1/Author?filter[name][contains]=an&sort=-slug')))!);
      expect(
        <Object?>[
          for (final Object? r in contains['records']! as List<Object?>)
            (r! as Map)['key'],
        ],
        <Object?>['dan', 'chi'],
      );
      final Response? unknown = await api().respond(
          _request('GET', '/api/v1/Author?filter[nope]=1'));
      expect(unknown?.status, 400);
      final Response? tooMany = await api().respond(
          _request('GET', '/api/v1/Author?limit=5000'));
      expect(tooMany?.status, 400);
    });

    test('a number field sorts and compares by value, not as text', () async {
      // books is kept as text, as every designed field is: as text, "12"
      // sorts before "3" and nothing is above "9".
      List<Object?> keys(Map<String, Object?> body) => <Object?>[
            for (final Object? r in body['records']! as List<Object?>)
              (r! as Map)['key'],
          ];
      final Response? sorted =
          await api().respond(_request('GET', '/api/v1/Author?sort=-books'));
      expect(sorted?.status, 200);
      expect(keys(await _json(sorted!)),
          <Object?>['dan', 'chi', 'bola', 'ada', 'efe']);
      final Response? above = await api().respond(
          _request('GET', '/api/v1/Author?filter[books][gt]=7&sort=slug'));
      expect(above?.status, 200);
      expect(keys(await _json(above!)), <Object?>['chi', 'dan']);
      final Response? atMost = await api().respond(
          _request('GET', '/api/v1/Author?filter[books][lte]=3&sort=slug'));
      expect(keys(await _json(atMost!)), <Object?>['ada', 'efe']);
      final Response? notANumber = await api().respond(
          _request('GET', '/api/v1/Author?filter[books][gt]=lots'));
      expect(notANumber?.status, 400,
          reason: 'a word is no number to compare with');
    });

    test('pages by cursor: each page follows the last, in the order asked',
        () async {
      List<Object?> keys(Map<String, Object?> body) => <Object?>[
            for (final Object? r in body['records']! as List<Object?>)
              (r! as Map)['key'],
          ];
      final Map<String, Object?> first = await _json((await api().respond(
          _request('GET', '/api/v1/Author?limit=2&sort=-books&cursor=')))!);
      expect(keys(first), <Object?>['dan', 'chi']);
      final String? next = (first['meta']! as Map)['nextCursor'] as String?;
      expect(next, isNotNull);
      expect((first['links']! as Map)['next'], contains('cursor='),
          reason: 'a list read by cursor links on by cursor');
      // A record added before the cursor's place does not shift the next
      // page, as it would an offset.
      await DVRecordTable(
        table: 'authors',
        key: 'slug',
        columns: const <String>['slug', 'name', 'payoutAccount', 'books'],
        database: database,
      ).write(<String, Object?>{'slug': 'zed', 'name': 'Zed', 'books': '40'});
      final Map<String, Object?> second = await _json((await api().respond(
          _request('GET', '/api/v1/Author?limit=2&sort=-books&cursor=${Uri.encodeQueryComponent(next!)}')))!);
      expect(keys(second), <Object?>['bola', 'ada']);
      final Map<String, Object?> third = await _json((await api().respond(
          _request('GET', '/api/v1/Author?limit=2&sort=-books&cursor=${Uri.encodeQueryComponent((second['meta']! as Map)['nextCursor']! as String)}')))!);
      expect(keys(third), <Object?>['efe']);
      expect((third['meta']! as Map)['nextCursor'], isNull);
      final Response? forged = await api().respond(
          _request('GET', '/api/v1/Author?limit=2&cursor=not-a-cursor'));
      expect(forged?.status, 400);
    });

    test('a model not marked public is not there for a caller with no key',
        () async {
      await admin('PUT', 'data-api/models/Author',
          json: <String, Object?>{'enabled': true, 'public': false});
      team = false;
      expect(await api().respond(_request('GET', '/api/v1/Author')), isNull);
      expect(await api().respond(_request('GET', '/api/v1/Author/ada')), isNull);
    });

    test('public still has to agree with the model\'s own access', () async {
      // A Studio model whose own rule says only the team reads it.
      await admin('PUT', 'models/Article',
          json: <String, Object?>{'definition': _article(view: 'team')});
      await admin('PUT', 'data-api/models/Article',
          json: <String, Object?>{'enabled': true, 'public': true});
      team = false;
      expect(await api().respond(_request('GET', '/api/v1/Article')), isNull);
      team = true;
      expect((await api().respond(_request('GET', '/api/v1/Article')))?.status,
          200);
    });

    test('the OpenAPI document describes only what the caller may read',
        () async {
      await admin('PUT', 'models/Article',
          json: <String, Object?>{'definition': _article(view: 'team')});
      await admin('PUT', 'data-api/models/Article',
          json: <String, Object?>{'enabled': true});
      team = false;
      final Response? doc =
          await api().respond(_request('GET', '/api/v1/openapi.json'));
      expect(doc?.status, 200);
      final Map<String, Object?> openapi = await _json(doc!);
      expect(openapi['openapi'], '3.1.0');
      final Map<Object?, Object?> paths = openapi['paths']! as Map;
      expect(paths.keys, containsAll(<String>['/Author', '/Author/{key}']));
      expect(paths.keys.any((Object? p) => '$p'.contains('Article')), isFalse);
      expect(paths.keys.any((Object? p) => '$p'.contains('Invoice')), isFalse);
      final Map<Object?, Object?> author = (((openapi['components']! as Map)
              ['schemas']! as Map)['Author']! as Map)['properties']! as Map;
      expect(author.keys, containsAll(<String>['slug', 'name', 'books']));
      expect(author.containsKey('payoutAccount'), isFalse);
      expect((author['books']! as Map)['type'], <String>['integer', 'null']);
    });
  });

  group('keys', () {
    setUp(() async {
      await seedAuthors();
      await admin('PUT', 'models/Article',
          json: <String, Object?>{'definition': _article(view: 'team')});
      await admin('PUT', 'data-api/models/Author',
          json: <String, Object?>{'enabled': true});
      await admin('PUT', 'data-api/models/Article',
          json: <String, Object?>{'enabled': true, 'writes': true});
      team = false;
    });

    Future<String> issue(String access, {List<String>? models, String? plan}) async {
      final Response made = await admin('POST', 'data-api/keys',
          json: <String, Object?>{
            'name': 'Partner site',
            'access': access,
            'models': ?models,
            'ratePlan': ?plan,
          });
      expect(made.status, 201);
      final Map<String, Object?> body = await _json(made);
      return '${body['secret']}';
    }

    test('are stored hashed, read what they cover and nothing else', () async {
      final String secret = await issue('read', models: <String>['Author']);
      expect(secret, startsWith('dvk_'));
      final List<Map<String, Object?>> stored =
          await database.query('SELECT * FROM dv_api_keys');
      expect(jsonEncode(stored), isNot(contains(secret)));
      expect(
          (await api().respond(_request('GET', '/api/v1/Author', key: secret)))
              ?.status,
          200);
      // Not in the key's models: not there, rather than forbidden.
      expect(await api().respond(_request('GET', '/api/v1/Article', key: secret)),
          isNull);
      // Listed by Studio without the secret.
      team = true;
      final Map<String, Object?> listed =
          await _json(await admin('GET', 'data-api'));
      expect(jsonEncode(listed), isNot(contains(secret)));
      expect((listed['keys']! as List).single, containsPair('name', 'Partner site'));
    });

    test('a key made to expire works until then, and not after', () async {
      final Response made = await admin('POST', 'data-api/keys',
          json: <String, Object?>{
            'name': 'Campaign site',
            'access': 'read',
            'expiresInDays': 30,
          });
      final Map<String, Object?> body = await _json(made);
      final String secret = '${body['secret']}';
      final DateTime? expires =
          DateTime.tryParse('${(body['key']! as Map)['expiresAt']}');
      expect(expires, isNotNull);
      expect(expires!.difference(DateTime.now().toUtc()).inDays, inInclusiveRange(29, 30));
      expect(
          (await api().respond(_request('GET', '/api/v1/Author', key: secret)))
              ?.status,
          200);
      await database.execute('UPDATE dv_api_keys SET expires_at = ?',
          <Object?>[DateTime.now().toUtc().subtract(const Duration(minutes: 1)).toIso8601String()]);
      expect(
          (await api().respond(_request('GET', '/api/v1/Author', key: secret)))
              ?.status,
          401);
      team = true;
      final Map<String, Object?> listed = await _json(await admin('GET', 'data-api'));
      expect((listed['keys']! as List).single, containsPair('expired', true));
      final Response? tooLong = await studio.respond(_request(
          'POST', '/__studio/api/data-api/keys',
          json: <String, Object?>{'name': 'x', 'expiresInDays': 0}, csrf: true));
      expect(tooLong?.status, 400);
    });

    test('write only with a write key, on a model that takes writes', () async {
      final String reader = await issue('read');
      final String writer = await issue('write');
      final Map<String, Object?> article = <String, Object?>{
        'values': <String, Object?>{
          'id': 'hello',
          'title': 'Hello',
          'status': 'draft',
        },
      };
      final Response? refused = await api().respond(
          _request('POST', '/api/v1/Article', json: article, key: reader));
      expect(refused?.status, 403);
      final Response? created = await api().respond(
          _request('POST', '/api/v1/Article', json: article, key: writer));
      expect(created?.status, 201);
      // Author is open for reading only.
      final Response? closed = await api().respond(_request(
          'POST', '/api/v1/Author',
          json: <String, Object?>{
            'values': <String, Object?>{'slug': 'x', 'name': 'X'},
          },
          key: writer));
      expect(closed?.status, 403);
      final Response? changed = await api().respond(_request(
          'PATCH', '/api/v1/Article/hello',
          json: <String, Object?>{
            'values': <String, Object?>{'title': 'Hello again'},
            'version': 1,
          },
          key: writer));
      expect(changed?.status, 200);
      expect(((await _json(changed!))['values']! as Map)['title'], 'Hello again');
      final Response? deleted = await api().respond(_request(
          'DELETE', '/api/v1/Article/hello?version=2',
          key: writer));
      expect(deleted?.status, 200);
    });

    test('a revoked or made-up key is refused, the same way', () async {
      final String secret = await issue('read');
      final String id = secret.substring(4, 20);
      team = true;
      expect((await admin('DELETE', 'data-api/keys/$id')).status, 200);
      team = false;
      final Response? revoked =
          await api().respond(_request('GET', '/api/v1/Author', key: secret));
      final Response? madeUp = await api().respond(_request(
          'GET', '/api/v1/Author',
          key: 'dvk_0123456789abcdef_${'a' * 43}'));
      expect(revoked?.status, 401);
      expect(madeUp?.status, 401);
      expect(await _json(revoked!), await _json(madeUp!));
    });

    test('are limited by their platform API rate plan', () async {
      // The plans every platform API key is issued on.
      DVPlatformApi.install(
        DVPlatformApiConfig.fromConfig(<String, Object?>{
          'scopes': <String, Object?>{'orders:read': <String>['Order.view']},
          'ratePlans': <String, Object?>{
            'partner': <String, Object?>{'maxRequests': 2, 'window': '1m'},
            'wide': <String, Object?>{'maxRequests': 1000, 'window': '1m'},
          },
        }),
        database: () => database,
      );
      addTearDown(DVPlatformApi.uninstall);
      // A plan nobody declared is refused when the key is made.
      team = true;
      final Response? undeclared = await studio.respond(_request(
          'POST', '/__studio/api/data-api/keys',
          json: <String, Object?>{'name': 'X', 'access': 'read', 'ratePlan': 'gold'},
          csrf: true));
      expect(undeclared?.status, 400);
      team = false;
      final String secret = await issue('read', plan: 'partner');
      team = true;
      final Map<String, Object?> listed = await _json(await admin('GET', 'data-api'));
      team = false;
      expect(listed['ratePlans'], <String>['partner', 'wide']);
      expect((listed['keys']! as List).single, containsPair('ratePlan', 'partner'));
      final DVModelDataApi limited = api();
      for (int i = 0; i < 2; i++) {
        expect((await limited.respond(
                _request('GET', '/api/v1/Author', key: secret)))?.status,
            200);
      }
      final Response? third = await limited
          .respond(_request('GET', '/api/v1/Author', key: secret));
      expect(third?.status, 429);
      expect(third?.headers.get('retry-after'), isNotNull);
    });
  });

  test('Studio\'s API screen has its own address, served as a document',
      () async {
    // Studio's pages are the application's shell, rendered for its routes.
    final Directory web = Directory('${root.path}/web')..createSync();
    File('${web.path}/index.html').writeAsStringSync(
        '<!DOCTYPE html>\n<html>\n<head>\n<meta charset="UTF-8">\n'
        '<title>Shop</title>\n</head>\n<body>\n'
        '<script src="flutter_bootstrap.js" async></script>\n</body>\n</html>\n');
    studio = DVAdminServer(
      mount: _guarded,
      root: root.path,
      webRoot: web.path,
      authenticated: (Request _) async => team,
      models: const <DVStudioModelSpec>[_author, _invoice],
      database: database,
    );
    final Response? page =
        await studio.respond(_request('GET', '/__studio/api-keys'));
    expect(page?.status, 200);
    final String html = utf8.decode(await page!.body!.bytes());
    expect(html, contains('<h1>API</h1>'));
    expect(html, contains(dvStudioScreenFor('api-keys')!.summary));
    // In the rail, with every other screen, at its own URL.
    expect(html, contains('href="/__studio/api-keys" aria-current="page"'));
    // A stranger gets what any unknown path gets.
    team = false;
    final Response? refused =
        await studio.respond(_request('GET', '/__studio/api-keys'));
    expect(refused?.status, isNot(200));
  });

  test('a Studio model that takes records from people who may not read them '
      'still does', () async {
    // A suggestion box: anybody may post, only the team reads.
    await admin('PUT', 'models/Article', json: <String, Object?>{
      'definition': _article(view: 'team', create: 'anyone'),
    });
    team = false;
    for (final DVDataApiConfig config in <DVDataApiConfig>[
      DVDataApiConfig.off,
      const DVDataApiConfig(enabled: true),
    ]) {
      final Response? posted = await api(config: config).respond(_request(
          'POST', '/_dartvel/data/Article',
          json: <String, Object?>{
            'values': <String, Object?>{
              'id': 'idea-${config.enabled}',
              'title': 'An idea',
              'status': 'draft',
            },
          },
          csrf: true));
      expect(posted?.status, 201, reason: 'outside access ${config.enabled}');
      expect(await api(config: config)
          .respond(_request('GET', '/_dartvel/data/Article')), isNull);
    }
  });

  test('the data API at /_dartvel/data is unchanged', () async {
    await admin('PUT', 'models/Article',
        json: <String, Object?>{'definition': _article()});
    // Opening the same model to other sites changes nothing for a caller
    // who never asked for a page.
    await admin('PUT', 'data-api/models/Article',
        json: <String, Object?>{'enabled': true, 'public': true});
    final DVModelDataApi data = DVModelDataApi(
      database: () => database,
      team: (Request _) async => false,
    );
    final Response? listed =
        await data.respond(_request('GET', '/_dartvel/data/Article'));
    expect(listed?.status, 200);
    expect((await _json(listed!))['records'], isEmpty);
    final Response? schema =
        await data.respond(_request('GET', '/_dartvel/data/Article/schema'));
    expect(schema?.status, 200);
    // A write by somebody the model does not allow is still 401, as before.
    final Response? write = await data.respond(_request(
        'POST', '/_dartvel/data/Article',
        json: <String, Object?>{'values': <String, Object?>{'title': 'x'}},
        csrf: true));
    expect(write?.status, 401);
    // And the code model it never served is still not there.
    expect(await data.respond(_request('GET', '/_dartvel/data/Author')), isNull);
  });
}
