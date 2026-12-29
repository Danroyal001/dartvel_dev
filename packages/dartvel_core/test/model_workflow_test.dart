// `@DVModel(workflow: true)`: a data model whose records are drafted,
// reviewed, scheduled and published through the content workflow, the one
// pages, scenes and interface text already go through.
//
// The live record is what the workflow published and nothing else: a draft
// is not in the model's table, a publish writes it there, a withdrawal takes
// it out again. A create, change or delete that skips the workflow -- Studio's
// plain record save, the model data API -- is refused, because it would put
// content live that nobody reviewed.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
// The record layer, which an application does not name and a test of it
// does.
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

const DVAdminMount _mount = DVAdminMount(
  path: '/__studio',
  enabled: true,
  requiresAuth: true,
);

const DVStudioModelSpec _article = DVStudioModelSpec(
  model: 'Article',
  table: 'articles',
  key: 'id',
  workflow: true,
  fields: <DVStudioFieldSpec>[
    DVStudioFieldSpec(name: 'id', type: 'String'),
    DVStudioFieldSpec(name: 'title', type: 'String'),
    DVStudioFieldSpec(name: 'body', type: 'String?'),
  ],
);

/// A module's model, addressed as `blog.BlogPost`, deleted softly.
const DVStudioModelSpec _blogPost = DVStudioModelSpec(
  model: 'BlogPost',
  module: 'blog',
  table: 'blog_posts',
  key: 'slug',
  workflow: true,
  softDelete: true,
  fields: <DVStudioFieldSpec>[
    DVStudioFieldSpec(name: 'slug', type: 'String'),
    DVStudioFieldSpec(name: 'title', type: 'String'),
  ],
);

const DVStudioModelSpec _note = DVStudioModelSpec(
  model: 'Note',
  table: 'notes',
  key: 'id',
  fields: <DVStudioFieldSpec>[
    DVStudioFieldSpec(name: 'id', type: 'String'),
    DVStudioFieldSpec(name: 'text', type: 'String'),
  ],
);

Request _request(String method, String path, {Object? json}) => Request(
  method: method,
  url: Uri.parse('http://localhost:8080$path'),
  headers: Headers(<String, String>{
    if (json != null) 'content-type': 'application/json',
    'x-dartvel-csrf-token': 'abcdefghijklmnopqrstuvwxyz012345',
  }),
  bodyStream: json == null
      ? const Stream<List<int>>.empty()
      : Stream<List<int>>.value(utf8.encode(jsonEncode(json))),
);

Future<Map<String, Object?>> _json(Response? response) async =>
    (jsonDecode(utf8.decode(await response!.body!.bytes())) as Map)
        .cast<String, Object?>();

void main() {
  late Directory root;
  late MemoryDVDatabaseAdapter database;
  late DVAdminServer server;
  late String signedIn;
  DateTime now = DateTime.utc(2026, 12, 29, 9);

  DVRecordTable live(String table, String key, List<String> columns,
          {bool softDelete = false}) =>
      DVRecordTable(
        table: table,
        key: key,
        columns: columns,
        softDelete: softDelete,
        database: database,
      );

  Future<Response?> send(String method, String path, {Object? json}) =>
      server.respond(_request(method, '/__studio/api/$path', json: json));

  Future<Map<String, Object?>> act(
    String model,
    String key,
    String action, {
    Map<String, Object?>? values,
    String? at,
    int status = 200,
  }) async {
    final Response? response = await send(
      'POST',
      'models/$model/workflow/$key',
      json: <String, Object?>{
        'action': action,
        'values': ?values,
        'at': ?at,
      },
    );
    final Map<String, Object?> body = await _json(response);
    expect(response!.status, status, reason: '$action on $key: $body');
    return body;
  }

  setUp(() async {
    root = Directory.systemTemp.createTempSync('dartvel_model_workflow_');
    addTearDown(() => root.deleteSync(recursive: true));
    database = MemoryDVDatabaseAdapter();
    signedIn = 'ada';
    now = DateTime.utc(2026, 12, 29, 9);
    server = DVAdminServer(
      mount: _mount,
      root: root.path,
      authenticated: (Request _) async => true,
      caller: (Request _) async => signedIn,
      models: const <DVStudioModelSpec>[_article, _blogPost, _note],
      database: database,
      clock: () => now,
    );
    await live('articles', 'id', const <String>['id', 'title', 'body'])
        .ensureSchema();
    await live('blog_posts', 'slug', const <String>['slug', 'title'],
            softDelete: true)
        .ensureSchema();
    await live('notes', 'id', const <String>['id', 'text']).ensureSchema();
  });

  group('the spec carries the flag', () {
    test('through the manifest and the JSON Studio reads', () {
      final DVStudioModelSpec read = DVStudioModelSpec.fromManifest(
        jsonDecode(jsonEncode(_article.toManifest())) as Map<String, Object?>,
      );
      expect(read.workflow, isTrue);
      expect(_article.toJson()['workflow'], isTrue);
    });

    test('a model that did not ask for it says nothing and is not one', () {
      expect(_note.workflow, isFalse);
      expect(_note.toManifest().containsKey('workflow'), isFalse);
      expect(_note.toJson().containsKey('workflow'), isFalse);
      expect(
        DVStudioModelSpec.fromManifest(_note.toManifest()).workflow,
        isFalse,
      );
    });
  });

  group('a write that skips the workflow', () {
    test('Studio\'s plain create, save and delete are refused, saying to use '
        'the workflow', () async {
      await live('articles', 'id', const <String>['id', 'title', 'body'])
          .write(<String, Object?>{'id': 'a1', 'title': 'Live'});

      final List<Response?> refused = <Response?>[
        await send('POST', 'models/Article/records', json: <String, Object?>{
          'values': <String, Object?>{'id': 'a2', 'title': 'Sneaked in'},
        }),
        await send('PUT', 'models/Article/records/a1', json: <String, Object?>{
          'version': 1,
          'values': <String, Object?>{'title': 'Changed behind review'},
        }),
        await send('DELETE', 'models/Article/records/a1?version=1'),
      ];
      for (final Response? response in refused) {
        expect(response!.status, 403);
        final Map<String, Object?> body = await _json(response);
        expect(body['error'], 'workflow');
        expect('${body['message']}', contains('workflow'));
        expect('${body['message']}', contains('draft'));
      }
      final DVRecord? kept =
          await live('articles', 'id', const <String>['id', 'title', 'body'])
              .read('a1');
      expect(kept!.values['title'], 'Live');
      expect(
        await live('articles', 'id', const <String>['id', 'title', 'body'])
            .read('a2'),
        isNull,
      );
    });

    test('the model data API, which writes through the same records path, is '
        'refused too', () async {
      final Response response = await server.api.respondRecords(
        _request('POST', '/_dartvel/data/Article', json: <String, Object?>{
          'values': <String, Object?>{'id': 'a3', 'title': 'From an API key'},
        }),
        _article,
        const <String>[],
        method: 'POST',
      );
      expect(response.status, 403);
      expect((await _json(response))['error'], 'workflow');
    });

    test('a model without the workflow saves as it always has', () async {
      final Response? created =
          await send('POST', 'models/Note/records', json: <String, Object?>{
        'values': <String, Object?>{'id': 'n1', 'text': 'Plain'},
      });
      expect(created!.status, 201);
      final Response? listed = await send('GET', 'models/Note/workflow');
      expect(listed!.status, 404,
          reason: 'a model without the workflow has no workflow endpoint');
    });
  });

  group('draft, review, schedule, publish, withdraw', () {
    test('a new record is a draft nobody sees until it is published',
        () async {
      final Response? created =
          await send('POST', 'models/Article/workflow', json: <String, Object?>{
        'action': 'draft',
        'values': <String, Object?>{'title': 'Hello', 'body': 'First'},
      });
      expect(created!.status, 201);
      final Map<String, Object?> draft = await _json(created);
      final String key = '${draft['key']}';
      expect(key, isNotEmpty);
      expect(draft['state'], 'draft');
      expect(draft['live'], isFalse);
      expect((draft['values']! as Map)['title'], 'Hello');

      // Not in the model's table, so not on its pages or its data API.
      final DVRecordTable articles =
          live('articles', 'id', const <String>['id', 'title', 'body']);
      expect(await articles.read(key), isNull);
      final Map<String, Object?> records =
          await _json(await send('GET', 'models/Article/records'));
      expect(records['records'], isEmpty);

      // Listed among the workflow's documents.
      final Map<String, Object?> documents =
          await _json(await send('GET', 'models/Article/workflow'));
      final List<Object?> listed = documents['documents']! as List<Object?>;
      expect(listed, hasLength(1));
      expect((listed.single! as Map)['state'], 'draft');
    });

    test('the whole flow, with each step allowed or refused by the '
        'workflow\'s own rules', () async {
      final DVRecordTable articles =
          live('articles', 'id', const <String>['id', 'title', 'body']);
      final Map<String, Object?> draft = await _json(
          await send('POST', 'models/Article/workflow', json: <String, Object?>{
        'action': 'draft',
        'values': <String, Object?>{'id': 'launch', 'title': 'Launch'},
      }));
      expect(draft['key'], 'launch');
      Map<String, Object?> actions = (draft['actions']! as Map).cast();
      expect((actions['submit']! as Map)['allowed'], isTrue);
      expect((actions['publish']! as Map)['allowed'], isFalse,
          reason: 'a draft nobody approved is not published');

      // Publishing before review is refused by the workflow, not just
      // greyed out.
      final Map<String, Object?> early =
          await act('Article', 'launch', 'publish', status: 409);
      expect('${early['message']}', contains('draft'));

      // A second save edits the open draft rather than opening another.
      final Map<String, Object?> edited = await act('Article', 'launch',
          'draft', values: <String, Object?>{'title': 'Launch day'});
      expect((edited['values']! as Map)['title'], 'Launch day');
      expect(edited['versions'], hasLength(1));

      final Map<String, Object?> submitted =
          await act('Article', 'launch', 'submit');
      expect(submitted['state'], 'review');
      actions = (submitted['actions']! as Map).cast();
      expect((actions['draft']! as Map)['allowed'], isFalse,
          reason: 'a version under review is frozen');
      expect((actions['approve']! as Map)['allowed'], isFalse,
          reason: 'the author does not approve their own work');
      expect('${(actions['approve']! as Map)['reason']}', contains('own'));

      // The author is refused by the workflow when they try anyway.
      final Map<String, Object?> own =
          await act('Article', 'launch', 'approve', status: 403);
      expect(own['error'], 'refused');

      // Somebody else approves.
      signedIn = 'grace';
      final Map<String, Object?> approved =
          await act('Article', 'launch', 'approve');
      expect(approved['state'], 'approved');
      expect(await articles.read('launch'), isNull);

      // Scheduled in the past is refused; in the future it is scheduled.
      await act('Article', 'launch', 'schedule',
          at: '2026-12-28T09:00:00Z', status: 400);
      final Map<String, Object?> scheduled = await act(
          'Article', 'launch', 'schedule',
          at: '2026-12-30T09:00:00Z');
      expect(scheduled['state'], 'scheduled');
      final Map<String, Object?> current =
          (scheduled['versions']! as List<Object?>).first! as Map<String, Object?>;
      expect(current['scheduledAt'], '2026-12-30T09:00:00.000Z');
      expect(await articles.read('launch'), isNull);

      // Published now, ahead of the slot: written to the model's table.
      final Map<String, Object?> published =
          await act('Article', 'launch', 'publish');
      expect(published['state'], 'published');
      expect(published['live'], isTrue);
      final DVRecord? row = await articles.read('launch');
      expect(row!.values['title'], 'Launch day');

      // The next edit is a new draft beside the live record, which stays.
      signedIn = 'ada';
      final Map<String, Object?> next = await act('Article', 'launch', 'draft',
          values: <String, Object?>{'title': 'Launch day, updated'});
      expect(next['state'], 'draft');
      expect(next['versions'], hasLength(2));
      expect((await articles.read('launch'))!.values['title'], 'Launch day');

      // Withdraw abandons the open draft first, then takes the live one down.
      final Map<String, Object?> abandoned =
          await act('Article', 'launch', 'withdraw');
      expect(abandoned['state'], 'published');
      expect((await articles.read('launch'))!.values['title'], 'Launch day');
      final Map<String, Object?> withdrawn =
          await act('Article', 'launch', 'withdraw');
      expect(withdrawn['state'], 'withdrawn');
      expect(withdrawn['live'], isFalse);
      expect(await articles.read('launch'), isNull);

      // The history says who did what, in order.
      final Map<String, Object?> detail =
          await _json(await send('GET', 'models/Article/workflow/launch'));
      final List<String> moves = <String>[
        for (final Object? move in detail['history']! as List<Object?>)
          '${(move! as Map)['to']} by ${(move as Map)['actor']}',
      ];
      expect(moves, containsAllInOrder(<String>[
        'draft by ada',
        'review by ada',
        'approved by grace',
        'scheduled by grace',
        'published by grace',
        'withdrawn by ada',
      ]));
    });

    test('an existing record is edited as a draft of what is live', () async {
      final DVRecordTable articles =
          live('articles', 'id', const <String>['id', 'title', 'body']);
      await articles.write(
          <String, Object?>{'id': 'old', 'title': 'Before', 'body': 'Kept'});
      final Map<String, Object?> documents =
          await _json(await send('GET', 'models/Article/workflow'));
      final Map<Object?, Object?> listed =
          (documents['documents']! as List<Object?>).single! as Map;
      expect(listed['key'], 'old');
      expect(listed['state'], 'live');

      final Map<String, Object?> draft = await act('Article', 'old', 'draft',
          values: <String, Object?>{'title': 'After'});
      expect((draft['values']! as Map)['title'], 'After');
      // Fields the edit did not touch come from the live record.
      expect((draft['values']! as Map)['body'], 'Kept');
      expect((await articles.read('old'))!.values['title'], 'Before');
    });

    test('a scheduled record is published at its slot by the sweep', () async {
      await act('Article', 'soon', 'draft',
          values: <String, Object?>{'title': 'Soon'}, status: 201);
      await act('Article', 'soon', 'submit');
      signedIn = 'grace';
      await act('Article', 'soon', 'approve');
      await act('Article', 'soon', 'schedule', at: '2026-12-29T10:00:00Z');
      await DVStudioGrants(database).grant('grace');

      expect(await server.api.runWorkflowSchedules(), 0,
          reason: 'nothing is due before the slot');
      now = DateTime.utc(2026, 12, 29, 10, 1);
      expect(await server.api.runWorkflowSchedules(), 1);
      final DVRecord? row =
          await live('articles', 'id', const <String>['id', 'title', 'body'])
              .read('soon');
      expect(row!.values['title'], 'Soon');
      final Map<String, Object?> detail =
          await _json(await send('GET', 'models/Article/workflow/soon'));
      expect(detail['state'], 'published');
    });
  });

  group('generic', () {
    test('a module\'s model goes through it under its own kind, and a '
        'withdrawal soft-deletes where the model deletes softly', () async {
      await act('blog.BlogPost', 'hello', 'draft',
          values: <String, Object?>{'title': 'Hello'}, status: 201);
      await act('blog.BlogPost', 'hello', 'submit');
      signedIn = 'grace';
      await act('blog.BlogPost', 'hello', 'approve');
      await act('blog.BlogPost', 'hello', 'publish');
      final DVRecordTable posts = live(
          'blog_posts', 'slug', const <String>['slug', 'title'],
          softDelete: true);
      expect((await posts.read('hello'))!.values['title'], 'Hello');

      final List<Map<String, Object?>> kinds = await database.query(
        'SELECT DISTINCT kind FROM ${DVContentWorkflow.table}',
      );
      expect(kinds.map((Map<String, Object?> r) => r['kind']),
          contains('blog.BlogPost'));

      await act('blog.BlogPost', 'hello', 'withdraw');
      expect(await posts.read('hello'), isNull);
      final DVRecord? kept = await posts.read('hello', withDeleted: true);
      expect(kept, isNotNull, reason: 'soft-deleted, not removed');
      expect(kept!.deletedAt, isNotNull);

      // Published again, it is restored rather than refused as existing.
      signedIn = 'ada';
      await act('blog.BlogPost', 'hello', 'draft',
          values: <String, Object?>{'title': 'Hello again'});
      await act('blog.BlogPost', 'hello', 'submit');
      signedIn = 'grace';
      await act('blog.BlogPost', 'hello', 'approve');
      await act('blog.BlogPost', 'hello', 'publish');
      expect((await posts.read('hello'))!.values['title'], 'Hello again');
    });

    test('a policy the application registered for <Model>.<action> answers '
        'instead of the team default', () async {
      const DVAuthAuthorization authorization = DVAuthAuthorization();
      authorization.registerAction(
          'Article.publish', (Object? user, Object? _) async => false);
      addTearDown(DVAuthAuthorization.reset);

      await act('Article', 'p', 'draft',
          values: <String, Object?>{'title': 'P'}, status: 201);
      await act('Article', 'p', 'submit');
      signedIn = 'grace';
      final Map<String, Object?> approved = await act('Article', 'p', 'approve');
      expect(
          ((approved['actions']! as Map)['publish']! as Map)['allowed'], isFalse);
      final Map<String, Object?> refused =
          await act('Article', 'p', 'publish', status: 403);
      expect(refused['error'], 'refused');
    });
  });

  test('the model\'s server-rendered Studio page says its records go through '
      'the workflow, so a reader without the app learns it too', () {
    DVStudioDocument page(DVStudioModelSpec spec) => dvStudioDocumentFor(
          DVStudioTarget(
              screen: dvStudioScreenFor('models')!, object: <String>[spec.id]),
          mount: '/__studio',
          data: const DVStudioProjectData(),
          models: <DVStudioModelSpec>[spec],
        );
    final DVStudioDocument article = page(_article);
    expect(article.html, contains('published through the workflow'));
    expect(article.text.join(' '), contains('published through the workflow'));
    expect(page(_note).html, isNot(contains('workflow')));
  });

  test('the record\'s history names people by their address, not their '
      'account id, where the accounts say', () async {
    final DVAdminServer named = DVAdminServer(
      mount: _mount,
      root: root.path,
      authenticated: (Request _) async => true,
      caller: (Request _) async => 'acct_ada',
      accounts: _Directory(),
      models: const <DVStudioModelSpec>[_article],
      database: database,
      clock: () => now,
    );
    final Response? created = await named.respond(_request(
      'POST',
      '/__studio/api/models/Article/workflow',
      json: <String, Object?>{
        'action': 'draft',
        'values': <String, Object?>{'id': 'named', 'title': 'Named'},
      },
    ));
    final Map<String, Object?> detail = await _json(created);
    expect((detail['people']! as Map)['acct_ada'], 'ada@newsroom.test');
  });
}

class _Directory implements DVAccountDirectory {
  @override
  Future<AuthUser?> userById(String id) async => id == 'acct_ada'
      ? const AuthUser(id: 'acct_ada', email: 'ada@newsroom.test')
      : null;
}
