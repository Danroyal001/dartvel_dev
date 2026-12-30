// The record editor's half of `@DVModel(workflow: true)`: what a reviewer
// needs to judge a version and what an author needs to answer them.
//
// - The changes a draft makes to the published record, field by field.
// - Request changes with a note, which the author reads, and the version is
//   a draft again.
// - A reviewer picked from the Studio team, who is notified the way the
//   workflow notifies.
// - Cancel a schedule.
// - A preview: the record's own public page, rendered with the draft, at its
//   own address, never cached and never indexed.
// - A generated model's own save() and destroy() refused for a workflow
//   model, with the same words Studio's refusal uses.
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

const DVStudioModelSpec _article = DVStudioModelSpec(
  model: 'Article',
  table: 'articles',
  key: 'id',
  workflow: true,
  page: '/articles/:id',
  fields: <DVStudioFieldSpec>[
    DVStudioFieldSpec(name: 'id', type: 'String'),
    DVStudioFieldSpec(name: 'title', type: 'String'),
    DVStudioFieldSpec(name: 'body', type: 'String?'),
    DVStudioFieldSpec(name: 'secret', type: 'String?', sensitive: true),
  ],
);

/// A workflow model with no page of its own: nothing to preview it on.
const DVStudioModelSpec _memo = DVStudioModelSpec(
  model: 'Memo',
  table: 'memos',
  key: 'id',
  workflow: true,
  fields: <DVStudioFieldSpec>[
    DVStudioFieldSpec(name: 'id', type: 'String'),
    DVStudioFieldSpec(name: 'text', type: 'String'),
  ],
);


/// A compiled workflow model with fields it cannot do without: every field
/// that is not nullable and that the generated spec does not mark
/// `hasDefault`.
const DVStudioModelSpec _event = DVStudioModelSpec(
  model: 'Event',
  table: 'events',
  key: 'id',
  workflow: true,
  fields: <DVStudioFieldSpec>[
    DVStudioFieldSpec(name: 'id', type: 'String'),
    DVStudioFieldSpec(name: 'title', type: 'String'),
    DVStudioFieldSpec(name: 'startsAt', type: 'DateTime'),
    DVStudioFieldSpec(name: 'seats', type: 'int', hasDefault: true),
    DVStudioFieldSpec(name: 'note', type: 'String?'),
  ],
);

/// [_event] as an older build described it, when `startsAt` still had a
/// default: how versions without one came to be stored.
const DVStudioModelSpec _eventBefore = DVStudioModelSpec(
  model: 'Event',
  table: 'events',
  key: 'id',
  workflow: true,
  fields: <DVStudioFieldSpec>[
    DVStudioFieldSpec(name: 'id', type: 'String'),
    DVStudioFieldSpec(name: 'title', type: 'String'),
    DVStudioFieldSpec(name: 'startsAt', type: 'DateTime', hasDefault: true),
    DVStudioFieldSpec(name: 'seats', type: 'int', hasDefault: true),
    DVStudioFieldSpec(name: 'note', type: 'String?'),
  ],
);
const List<String> _columns = <String>['id', 'title', 'body', 'secret'];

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

Future<Map<String, Object?>> _json(Response? response) async =>
    (jsonDecode(utf8.decode(await response!.body!.bytes())) as Map)
        .cast<String, Object?>();

Map<String, Object?> _action(Map<String, Object?> detail, String name) =>
    ((detail['actions']! as Map)[name]! as Map).cast<String, Object?>();

void main() {
  late Directory root;
  late MemoryDVDatabaseAdapter database;
  late DVAdminServer server;
  late String signedIn;
  late DVMemoryNotificationProvider notifications;
  DateTime now = DateTime.utc(2026, 12, 29, 9);

  DVRecordTable articles() => DVRecordTable(
        table: 'articles',
        key: 'id',
        columns: _columns,
        database: database,
      );

  Future<Response?> send(String method, String path, {Object? json}) =>
      server.respond(_request(method, '/__studio/api/$path', json: json));

  Future<Map<String, Object?>> act(
    String key,
    String action, {
    Map<String, Object?>? values,
    Map<String, Object?> extra = const <String, Object?>{},
    String model = 'Article',
    int status = 200,
  }) async {
    final Response? response = await send(
      'POST',
      'models/$model/workflow/$key',
      json: <String, Object?>{'action': action, 'values': ?values, ...extra},
    );
    final Map<String, Object?> body = await _json(response);
    expect(response!.status, status, reason: '$action on $key: $body');
    return body;
  }

  Future<Map<String, Object?>> detail(String key) async =>
      _json(await send('GET', 'models/Article/workflow/$key'));

  /// "launch" published as "Launch", by ada and approved by grace.
  Future<void> published() async {
    signedIn = 'ada';
    await act('launch', 'draft',
        values: <String, Object?>{'title': 'Launch', 'body': 'First'},
        status: 201);
    await act('launch', 'submit');
    signedIn = 'grace';
    await act('launch', 'approve');
    await act('launch', 'publish');
    signedIn = 'ada';
  }

  setUp(() async {
    root = Directory.systemTemp.createTempSync('dartvel_workflow_editor_');
    addTearDown(() => root.deleteSync(recursive: true));
    database = MemoryDVDatabaseAdapter();
    signedIn = 'ada';
    now = DateTime.utc(2026, 12, 29, 9);
    notifications = const DVTestHarness().fakeNotifications();
    addTearDown(() => const DVTestHarness().clearNotificationProviders());
    server = DVAdminServer(
      mount: _mount,
      root: root.path,
      authenticated: (Request _) async => true,
      caller: (Request _) async => signedIn,
      accounts: _Directory(),
      models: const <DVStudioModelSpec>[_article, _memo],
      database: database,
      clock: () => now,
    );
    addTearDown(DVRecordPreview.uninstall);
    await articles().ensureSchema();
    await DVRecordTable(
      table: 'memos',
      key: 'id',
      columns: const <String>['id', 'text'],
      database: database,
    ).ensureSchema();
    final DVStudioGrants team = DVStudioGrants(database);
    for (final String person in const <String>['ada', 'grace', 'linus']) {
      await team.grant(person);
    }
  });

  group('the spec names the record\'s page', () {
    test('through the manifest and the JSON Studio reads', () {
      expect(_article.toJson()['page'], '/articles/:id');
      expect(
        DVStudioModelSpec.fromManifest(
          jsonDecode(jsonEncode(_article.toManifest())) as Map<String, Object?>,
        ).page,
        '/articles/:id',
      );
      expect(_memo.toManifest().containsKey('page'), isFalse);
    });
  });

  group('the changes a version makes', () {
    test('a draft lists each field it changes from the published record, '
        'before and after, and never a sensitive one', () async {
      await published();
      final Map<String, Object?> draft = await act('launch', 'draft',
          values: <String, Object?>{'title': 'Launch day', 'secret': 'x'});
      final List<Object?> changes = draft['diff']! as List<Object?>;
      expect(changes, hasLength(1));
      expect(changes.single, <String, Object?>{
        'field': 'title',
        'before': 'Launch',
        'after': 'Launch day',
      });
      expect(draft['diffAgainst'], 'published');
    });

    test('a record nobody published yet shows every value it sets as new',
        () async {
      final Map<String, Object?> draft = await act('fresh', 'draft',
          values: <String, Object?>{'title': 'Fresh', 'body': 'Hello'},
          status: 201);
      final List<Object?> changes = draft['diff']! as List<Object?>;
      expect(
        <Object?>[for (final Object? c in changes) (c! as Map)['field']],
        unorderedEquals(<String>['id', 'title', 'body']),
      );
      expect(
        changes.every((Object? c) => (c! as Map)['before'] == null),
        isTrue,
      );
      expect(draft['diffAgainst'], 'nothing');
    });

    test('a published record with nothing open has no changes to show',
        () async {
      await published();
      expect((await detail('launch'))['diff'], isEmpty);
    });
  });

  group('request changes', () {
    test('the reviewer sends it back with a note; the author reads the note '
        'and the version is a draft they can edit and resubmit', () async {
      await act('launch', 'draft',
          values: <String, Object?>{'title': 'Launch'}, status: 201);
      final Map<String, Object?> submitted = await act('launch', 'submit',
          extra: <String, Object?>{'reviewer': 'grace'});
      expect(_action(submitted, 'requestChanges')['allowed'], isFalse,
          reason: 'the author does not review their own version');

      signedIn = 'grace';
      final Map<String, Object?> asReviewer = await detail('launch');
      expect(_action(asReviewer, 'requestChanges')['allowed'], isTrue);
      await act('launch', 'requestChanges',
          extra: <String, Object?>{'note': '   '}, status: 400);
      final Map<String, Object?> sentBack = await act('launch',
          'requestChanges',
          extra: <String, Object?>{'note': 'Say when it launches.'});
      expect(sentBack['state'], 'draft');

      signedIn = 'ada';
      final Map<String, Object?> seen = await detail('launch');
      expect(seen['note'], <String, Object?>{
        'text': 'Say when it launches.',
        'by': 'grace',
        'byName': 'grace@newsroom.test',
      });
      expect(_action(seen, 'draft')['allowed'], isTrue);
      final Map<String, Object?> edited = await act('launch', 'draft',
          values: <String, Object?>{'title': 'Launch on Monday'});
      expect((edited['values']! as Map)['title'], 'Launch on Monday');
      final Map<String, Object?> again = await act('launch', 'submit',
          extra: <String, Object?>{'reviewer': 'grace'});
      expect(again['state'], 'review');
      expect(again['note'], isNull,
          reason: 'a resubmitted version starts without the old request');
    });

    test('only a version under review is sent back', () async {
      await act('launch', 'draft',
          values: <String, Object?>{'title': 'Launch'}, status: 201);
      signedIn = 'grace';
      final Map<String, Object?> refused = await act('launch',
          'requestChanges',
          extra: <String, Object?>{'note': 'No'}, status: 409);
      expect('${refused['message']}', isNotEmpty);
    });
  });

  group('the reviewer', () {
    test('is picked from the Studio team, and is the one notified', () async {
      final Map<String, Object?> draft = await act('launch', 'draft',
          values: <String, Object?>{'title': 'Launch'}, status: 201);
      final List<Object?> reviewers = draft['reviewers']! as List<Object?>;
      expect(
        <Object?>[for (final Object? r in reviewers) (r! as Map)['id']],
        <String>['grace', 'linus'],
        reason: 'the team, less the person asking',
      );
      expect((reviewers.first! as Map)['email'], 'grace@newsroom.test');

      final Map<String, Object?> submitted = await act('launch', 'submit',
          extra: <String, Object?>{'reviewer': 'grace'});
      final Map<Object?, Object?> version =
          (submitted['versions']! as List<Object?>).first! as Map;
      expect(version['reviewer'], 'grace');
      expect(notifications.sent.single.recipient, 'grace');
      expect(notifications.sent.single.message.title, 'Review requested');
    });

    test('somebody who is not on the team is refused', () async {
      await act('launch', 'draft',
          values: <String, Object?>{'title': 'Launch'}, status: 201);
      final Map<String, Object?> refused = await act('launch', 'submit',
          extra: <String, Object?>{'reviewer': 'mallory'}, status: 400);
      expect('${refused['message']}', contains('team'));
      expect((await detail('launch'))['state'], 'draft');
    });

    test('nobody is asked to review their own version', () async {
      await act('launch', 'draft',
          values: <String, Object?>{'title': 'Launch'}, status: 201);
      await act('launch', 'submit',
          extra: <String, Object?>{'reviewer': 'ada'}, status: 400);
    });
  });

  group('cancel schedule', () {
    test('a scheduled version goes back to approved with no slot', () async {
      await act('launch', 'draft',
          values: <String, Object?>{'title': 'Launch'}, status: 201);
      await act('launch', 'submit');
      signedIn = 'grace';
      final Map<String, Object?> approved = await act('launch', 'approve');
      expect(_action(approved, 'cancelSchedule')['allowed'], isFalse);
      final Map<String, Object?> scheduled = await act('launch', 'schedule',
          extra: <String, Object?>{'at': '2026-12-30T09:00:00Z'});
      expect(_action(scheduled, 'cancelSchedule')['allowed'], isTrue);
      final Map<String, Object?> cancelled =
          await act('launch', 'cancelSchedule');
      expect(cancelled['state'], 'approved');
      final Map<Object?, Object?> version =
          (cancelled['versions']! as List<Object?>).first! as Map;
      expect(version.containsKey('scheduledAt'), isFalse);
      // Nothing runs at the old slot.
      now = DateTime.utc(2026, 12, 30, 10);
      expect(await server.api.runWorkflowSchedules(), 0);
      expect(await articles().read('launch'), isNull);
      // And it can still be published by hand.
      final Map<String, Object?> live = await act('launch', 'publish');
      expect(live['state'], 'published');
    });
  });

  group('preview', () {
    test('a model with no page has nothing to preview, and says so', () async {
      final Response? created =
          await send('POST', 'models/Memo/workflow', json: <String, Object?>{
        'action': 'draft',
        'values': <String, Object?>{'id': 'm1', 'text': 'Hi'},
      });
      final Map<String, Object?> memo = await _json(created);
      expect(_action(memo, 'preview')['allowed'], isFalse);
      expect('${_action(memo, 'preview')['reason']}', contains('page'));
    });

    test('opens the record\'s own page with the draft in it, at its own '
        'address, uncached and unindexed; everybody else sees what is '
        'published', () async {
      await published();
      await act('launch', 'draft',
          values: <String, Object?>{'title': 'Launch day'});
      final Map<String, Object?> previewed = await act('launch', 'preview');
      final Map<Object?, Object?> link = previewed['preview']! as Map;
      final Uri url = Uri.parse('${link['url']}');
      expect(url.path, '/articles/launch');
      final String? token = url.queryParameters[DVRecordPreview.parameter];
      expect(token, isNotNull);
      expect(DateTime.parse('${link['expiresAt']}').isAfter(now), isTrue);

      // What the page reads, through the model's table, as a page or a
      // backend function reads it.
      Future<Response> page(Request request) async {
        final DVRecord? read = await articles().read('launch');
        final List<DVRecord> listed = await articles().select(
          where: DVFilter.equals('title', 'Launch day'),
        );
        return Response(200,
            body: Stream<List<int>>.value(utf8.encode(jsonEncode(
                <String, Object?>{
                  'title': read?.values['title'],
                  'listed': listed.length,
                  'count': await articles().countWhere(),
                }))));
      }

      final Future<Response> Function(Request) served =
          DVRecordPreview.wrap(page);
      final Response response =
          await served(_request('GET', '/articles/launch?${url.query}'));
      expect(await _json(response), <String, Object?>{
        'title': 'Launch day',
        'listed': 1,
        'count': 1,
      });
      expect(response.headers.get('cache-control'), 'private, no-store');
      expect(response.headers.get('x-robots-tag'), contains('noindex'));
      final String cookie = response.headers.get('set-cookie') ?? '';
      expect(cookie, contains('${DVRecordPreview.parameter}=$token'));
      expect(cookie, contains('HttpOnly'));
      expect(cookie, contains('Max-Age='));

      // The app's own calls after the page loads carry the cookie.
      final Response followUp = await served(_request(
        'GET',
        '/_dartvel/articles/launch',
        headers: <String, String>{
          'cookie': '${DVRecordPreview.parameter}=$token',
        },
      ));
      expect((await _json(followUp))['title'], 'Launch day');

      // Without the link, the published record; the live table never moved.
      final Response plain =
          await served(_request('GET', '/articles/launch'));
      expect((await _json(plain))['title'], 'Launch');
      expect(plain.headers.get('cache-control'), isNull);
      expect((await articles().read('launch'))!.values['title'], 'Launch');

      // A link somebody altered shows the published record.
      final Response forged = await served(_request(
          'GET', '/articles/launch?${DVRecordPreview.parameter}=${token}x'));
      expect((await _json(forged))['title'], 'Launch');
    });

    test('a draft nobody published yet is on its page in the preview only',
        () async {
      await act('fresh', 'draft',
          values: <String, Object?>{'title': 'Fresh'}, status: 201);
      final Uri url = Uri.parse(
          '${((await act('fresh', 'preview'))['preview']! as Map)['url']}');
      Future<Response> page(Request request) async => Response(200,
          body: Stream<List<int>>.value(utf8.encode(jsonEncode(<String, Object?>{
            'title': (await articles().read('fresh'))?.values['title'],
            'all': (await articles().all()).length,
          }))));
      final Future<Response> Function(Request) served =
          DVRecordPreview.wrap(page);
      expect(
        await _json(await served(_request('GET', '/articles/fresh?${url.query}'))),
        <String, Object?>{'title': 'Fresh', 'all': 1},
      );
      expect(
        await _json(await served(_request('GET', '/articles/fresh'))),
        <String, Object?>{'title': null, 'all': 0},
      );
    });

    test('an expired link shows the published record', () async {
      await published();
      await act('launch', 'draft',
          values: <String, Object?>{'title': 'Launch day'});
      final Uri url = Uri.parse(
          '${((await act('launch', 'preview'))['preview']! as Map)['url']}');
      now = now.add(const Duration(hours: 2));
      final Response response = await DVRecordPreview.wrap((Request _) async =>
          Response(200,
              body: Stream<List<int>>.value(utf8.encode(
                  '${(await articles().read('launch'))!.values['title']}'))))(
          _request('GET', '/articles/launch?${url.query}'));
      expect(utf8.decode(await response.body!.bytes()), 'Launch');
    });
  });

  group('a generated model\'s own writes', () {
    test('are refused for a workflow model with the words Studio uses',
        () async {
      const DVWorkflowWriteRefused refused =
          DVWorkflowWriteRefused('blog.BlogPost');
      expect(refused.status, 403);
      expect(refused, isA<DVRefusal>());
      expect(refused.message, contains('blog.BlogPost'));
      expect(refused.message, contains('workflow'));
      expect(refused.message, contains('draft'));
      // Studio's own refusal reads the same.
      final Response? studio =
          await send('POST', 'models/Article/records', json: <String, Object?>{
        'values': <String, Object?>{'id': 'x', 'title': 'Sneaked'},
      });
      expect((await _json(studio))['message'],
          const DVWorkflowWriteRefused('Article').message);
    });
  });

  group('the model\'s own rules', () {
    // What @DVModel.validate(...) on the model declares, registered by the
    // generated client: Studio holds a draft to it, so a record that could
    // never be published (a post with no slug) is not even saved.
    setUp(() {
      dvRegisterModelRules<_ArticleRules>(const DVModelRules(
        model: 'Article',
        key: 'id',
        fields: <String, DVFieldRules>{
          'title': DVFieldRules(
            <DVRule>[DVRule.required, DVRule.regex(r'^[a-z0-9]+(?:-[a-z0-9]+)*$')],
            messages: <String, String>{
              'required': 'Give the article a title, like my-first-post.',
              'regex': 'Use lowercase letters, digits and hyphens.',
            },
          ),
        },
      ));
      addTearDown(dvForgetModelRules<_ArticleRules>);
    });

    test('an empty value is refused with the model\'s words, and nothing is kept',
        () async {
      final Map<String, Object?> refused = await act('launch', 'draft',
          values: <String, Object?>{'title': ''}, status: 400);
      expect(refused['message'],
          contains('Give the article a title, like my-first-post.'));
      expect(refused['fields'], <String, Object?>{
        'title': 'Give the article a title, like my-first-post.',
      });
      expect(await articles().all(), isEmpty);
      expect((await send('GET', 'models/Article/workflow/launch'))!.status, 404);
    });

    test('a value the rule refuses is refused, on a new draft and on an edit',
        () async {
      final Map<String, Object?> refused = await act('launch', 'draft',
          values: <String, Object?>{'title': 'Hello World'}, status: 400);
      expect(refused['message'],
          contains('Use lowercase letters, digits and hyphens.'));
      await act('launch', 'draft',
          values: <String, Object?>{'title': 'hello-world'}, status: 201);
      await act('launch', 'draft',
          values: <String, Object?>{'title': 'Hello World'}, status: 400);
      final Map<String, Object?> kept = await detail('launch');
      expect(kept['values'], containsPair('title', 'hello-world'));
    });
  });

  group('a field the model cannot do without', () {
    // A compiled field that is neither nullable nor given a default: the
    // generated model throws reading a record without it, so a version
    // lacking it would break the record's public page the moment it went
    // live. Studio holds every step of the workflow to it.
    late DVAdminServer loose;

    Future<Map<String, Object?>> on(
      DVAdminServer through,
      String key,
      String action, {
      Map<String, Object?>? values,
      Map<String, Object?> extra = const <String, Object?>{},
      int status = 200,
    }) async {
      final Response? response = await through.respond(_request(
        'POST',
        '/__studio/api/models/Event/workflow/$key',
        json: <String, Object?>{'action': action, 'values': ?values, ...extra},
      ));
      final Map<String, Object?> body = await _json(response);
      expect(response!.status, status, reason: '$action on $key: $body');
      return body;
    }

    Future<Map<String, Object?>> eventDetail(String key) async => _json(
        await server.respond(
            _request('GET', '/__studio/api/models/Event/workflow/$key')));

    void refusedFor(Map<String, Object?> refused, String field) {
      expect(refused['error'], 'bad_values');
      expect(refused['message'], contains(dvStudioFieldLabel(field)));
      expect((refused['fields']! as Map).keys, contains(field));
    }

    setUp(() async {
      server = DVAdminServer(
        mount: _mount,
        root: root.path,
        authenticated: (Request _) async => true,
        caller: (Request _) async => signedIn,
        accounts: _Directory(),
        models: const <DVStudioModelSpec>[_event],
        database: database,
        clock: () => now,
      );
      // The same model as an older build described it, when startsAt had a
      // default: how a version lacking it came to be stored.
      loose = DVAdminServer(
        mount: _mount,
        root: root.path,
        authenticated: (Request _) async => true,
        caller: (Request _) async => signedIn,
        accounts: _Directory(),
        models: const <DVStudioModelSpec>[_eventBefore],
        database: database,
        clock: () => now,
      );
      await DVRecordTable(
        table: 'events',
        key: 'id',
        columns: const <String>['id', 'title', 'startsAt', 'seats', 'note'],
        database: database,
      ).ensureSchema();
    });

    test('the spec carries it through the manifest and the JSON Studio reads',
        () {
      final DVStudioModelSpec read = DVStudioModelSpec.fromManifest(
          jsonDecode(jsonEncode(_event.toManifest())) as Map<String, Object?>);
      expect(<String>[
        for (final DVStudioFieldSpec field in read.fields)
          if (field.mandatory) field.name,
      ], <String>['id', 'title', 'startsAt']);
    });

    test('a new draft without it is refused, beside the field, and nothing is kept',
        () async {
      refusedFor(
          await on(server, 'launch', 'draft',
              values: <String, Object?>{'title': 'Launch'}, status: 400),
          'startsAt');
      // An empty date is no date.
      refusedFor(
          await on(server, 'launch', 'draft',
              values: <String, Object?>{'title': 'Launch', 'startsAt': ''},
              status: 400),
          'startsAt');
      expect(
          (await server.respond(
                  _request('GET', '/__studio/api/models/Event/workflow/launch')))!
              .status,
          404);
    });

    test('a refusal names a field by its label, as the form shows it, not by its code name',
        () async {
      final Map<String, Object?> refused = await on(server, 'launch', 'draft',
          values: <String, Object?>{'title': 'Launch'}, status: 400);
      expect(refused['message'], 'Starts at cannot be empty.');
      expect(refused['fields'], <String, Object?>{'startsAt': 'Starts at cannot be empty.'});
    });

    test('every field it lacks is named at once', () async {
      final Map<String, Object?> refused =
          await on(server, 'launch', 'draft', values: <String, Object?>{}, status: 400);
      expect((refused['fields']! as Map).keys,
          containsAll(<String>['title', 'startsAt']));
      expect((refused['fields']! as Map).keys, isNot(contains('note')),
          reason: 'a nullable field may be left out');
      expect((refused['fields']! as Map).keys, isNot(contains('seats')),
          reason: 'a field with a default may be left out');
    });

    test('an edit that empties it is refused, and the draft keeps its value',
        () async {
      await on(server, 'launch', 'draft',
          values: <String, Object?>{
            'title': 'Launch',
            'startsAt': '2027-01-04T09:00:00.000Z',
          },
          status: 201);
      refusedFor(
          await on(server, 'launch', 'draft',
              values: <String, Object?>{'startsAt': null}, status: 400),
          'startsAt');
      expect((await eventDetail('launch'))['values'],
          containsPair('startsAt', '2027-01-04T09:00:00.000Z'));
    });

    test('a stored version that lacks it is refused at submit, approve, '
        'schedule and publish', () async {
      await on(loose, 'gap', 'draft',
          values: <String, Object?>{'title': 'Gap'}, status: 201);
      refusedFor(await on(server, 'gap', 'submit', status: 400), 'startsAt');
      await on(loose, 'gap', 'submit');
      signedIn = 'grace';
      refusedFor(await on(server, 'gap', 'approve', status: 400), 'startsAt');
      await on(loose, 'gap', 'approve');
      refusedFor(
          await on(server, 'gap', 'schedule',
              extra: <String, Object?>{'at': '2026-12-30T09:00:00Z'},
              status: 400),
          'startsAt');
      refusedFor(await on(server, 'gap', 'publish', status: 400), 'startsAt');
      expect((await eventDetail('gap'))['state'], 'approved');
      expect(
          await DVRecordTable(
            table: 'events',
            key: 'id',
            columns: const <String>['id', 'title', 'startsAt', 'seats', 'note'],
            database: database,
          ).read('gap'),
          isNull,
          reason: 'nothing went live');
      // Filled in, it goes through.
      signedIn = 'ada';
      await on(server, 'gap', 'draft',
          values: <String, Object?>{'startsAt': '2027-01-04T09:00:00.000Z'});
      await on(server, 'gap', 'submit');
      signedIn = 'grace';
      await on(server, 'gap', 'approve');
      await on(server, 'gap', 'publish');
      expect((await eventDetail('gap'))['state'], 'published');
    });

    test('a version scheduled without it is not put live at its slot: it goes '
        'back to approved, saying why', () async {
      await on(loose, 'soon', 'draft',
          values: <String, Object?>{'title': 'Soon'}, status: 201);
      await on(loose, 'soon', 'submit');
      signedIn = 'grace';
      await on(loose, 'soon', 'approve');
      await on(loose, 'soon', 'schedule',
          extra: <String, Object?>{'at': '2026-12-29T10:00:00Z'});
      now = DateTime.utc(2026, 12, 29, 10, 1);
      await server.api.runWorkflowSchedules();
      expect(
          await DVRecordTable(
            table: 'events',
            key: 'id',
            columns: const <String>['id', 'title', 'startsAt', 'seats', 'note'],
            database: database,
          ).read('soon'),
          isNull);
      final Map<String, Object?> after = await eventDetail('soon');
      expect(after['state'], 'approved');
      expect('${(after['versions']! as List<Object?>).first}',
          contains('startsAt'));
    });
  });
}

/// The type the rules above are registered under, as a generated model's are.
final class _ArticleRules {}


class _Directory implements DVAccountDirectory {
  @override
  Future<AuthUser?> userById(String id) async =>
      AuthUser(id: id, email: '$id@newsroom.test');
}
