// Studio as a web-server binary serves it: the whole Studio, talking to the
// backend it was served by.
//
// The binary used to serve a static manifest at the admin mount, so the
// Studio an operator opened could name a model and show none of its records,
// and the page builder was not there at all. This is the Flutter half of the
// real one: a client over the admin mount's API, a page store that publishes
// to the server, and the sections that show records, their edit form, the
// project's routes, functions and jobs, and who may open Studio.
import 'dart:convert';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// One request the fake server saw.
typedef _Call = ({String method, String path, Object? body});

/// A backend, in memory, answering the way the admin mount's API does.
class _FakeServer {
  /// What `api/entitlements` answers for recorded events; none by default.
  Map<String, Object?> entitlementEvents = <String, Object?>{
    'kept': false,
    'recorded': <Object?>[],
  };
  final List<_Call> calls = <_Call>[];
  final Map<String, Map<String, Object?>> users = <String, Map<String, Object?>>{
    'ada': <String, Object?>{
      'key': 'ada',
      'version': 1,
      'values': <String, Object?>{
        'slug': 'ada',
        'name': 'Ada',
        'age': 36,
        'published': true,
        'joinedAt': 1789650000000,
        'lastSeen': '2026-09-17T10:05:00.000Z',
      },
    },
    'grace': <String, Object?>{
      'key': 'grace',
      'version': 1,
      'values': <String, Object?>{
        'slug': 'grace',
        'name': 'Grace',
        'published': false,
      },
    },
  };
  final Map<String, Object?> order = <String, Object?>{
    'key': 'o1',
    'version': 4,
    'values': <String, Object?>{
      'id': 'o1',
      'status': 'placed',
      'tags': <String>['gift'],
      'extras': <String, Object?>{'note': 'ring twice'},
      'userSlug': 'ada',
      'note': 'leave at the door',
    },
  };
  final Map<String, Map<String, Object?>> pages =
      <String, Map<String, Object?>>{};
  final List<Map<String, Object?>> routes = <Map<String, Object?>>[
    <String, Object?>{
      'path': '/menu',
      'page': 'MenuPage',
      'source': 'lib/pages/menu.page.dart',
    },
  ];
  final List<String> deadLetters = <String>['job-1'];
  final Map<String, List<String>> tags = <String, List<String>>{
    'products': <String>['product:ethiopia', 'product:colombia'],
  };
  final List<Map<String, Object?>> grants = <Map<String, Object?>>[
    <String, Object?>{
      'userId': 'owner-1',
      'email': 'owner@example.com',
      'tenant': 'default',
      'grantedAt': '2026-09-17T10:00:00.000Z',
      'you': true,
    },
  ];

  Future<DVStudioReply> call(String method, String path,
      {Object? body}) async {
    // Through JSON both ways, as the network would.
    final Object? sent = body == null ? null : jsonDecode(jsonEncode(body));
    calls.add((method: method, path: path, body: sent));
    DVStudioReply reply(int status, Object? json) =>
        DVStudioReply(status, jsonDecode(jsonEncode(json)));
    if (method == 'GET' && path == 'api/models') {
      return reply(200, <String, Object?>{
        'models': <Object?>[
          <String, Object?>{
            'model': 'User',
            'key': 'slug',
            // What a person calls a User: a picker lists Users by it.
            'titleField': 'name',
            'versioned': true,
            'fields': <Object?>[
              <String, Object?>{'name': 'slug', 'type': 'String'},
              <String, Object?>{'name': 'name', 'type': 'String'},
              <String, Object?>{'name': 'age', 'type': 'int?'},
              <String, Object?>{'name': 'published', 'type': 'bool'},
              <String, Object?>{'name': 'joinedAt', 'type': 'int'},
              <String, Object?>{'name': 'lastSeen', 'type': 'DateTime?'},
              <String, Object?>{
                'name': 'password',
                'type': 'String',
                'sensitive': true,
              },
            ],
          },
          <String, Object?>{
            'model': 'Order',
            'key': 'id',
            'versioned': true,
            'fields': <Object?>[
              <String, Object?>{'name': 'id', 'type': 'String'},
              <String, Object?>{
                'name': 'status',
                'type': 'OrderStatus?',
                'options': <String>['placed', 'roasting', 'shipped'],
              },
              <String, Object?>{'name': 'tags', 'type': 'List<String>'},
              <String, Object?>{
                'name': 'extras',
                'type': 'Map<String, Object?>?',
              },
              <String, Object?>{
                'name': 'userSlug',
                'type': 'String',
                'relation': 'User',
              },
              <String, Object?>{'name': 'note', 'type': 'String?'},
            ],
          },
        ],
      });
    }
    if (method == 'GET' && path.split('?').first == 'api/models/Order/records') {
      return reply(200, <String, Object?>{'records': <Object?>[order]});
    }
    if (method == 'PUT' && path == 'api/models/Order/records/o1') {
      final Map<String, Object?> sentBody = sent! as Map<String, Object?>;
      order['version'] = (order['version']! as int) + 1;
      (order['values']! as Map<String, Object?>)
          .addAll(sentBody['values']! as Map<String, Object?>);
      return reply(200, order);
    }
    if (method == 'GET' && path.split('?').first == 'api/models/User/records') {
      return reply(200, <String, Object?>{'records': users.values.toList()});
    }
    if (method == 'PUT' && path == 'api/models/User/records/ada') {
      final Map<String, Object?> sentBody = sent! as Map<String, Object?>;
      if (sentBody['version'] != users['ada']!['version']) {
        return reply(409, <String, Object?>{
          'error': 'conflict',
          'message': 'The record changed after it was read.',
        });
      }
      final Map<String, Object?> stored = users['ada']!;
      stored['version'] = (stored['version']! as int) + 1;
      (stored['values']! as Map<String, Object?>)
          .addAll(sentBody['values']! as Map<String, Object?>);
      return reply(200, stored);
    }
    if (method == 'GET' && path == 'api/pages') {
      return reply(200, <String, Object?>{'pages': pages.values.toList()});
    }
    if (method == 'PUT' && path == 'api/pages') {
      final Map<String, Object?> document = (sent! as Map)['document'] as Map<String, Object?>;
      pages['${document['route']}'] = <String, Object?>{
        'route': document['route'],
        'title': document['title'],
        'document': document,
      };
      return reply(200, <String, Object?>{'route': document['route']});
    }
    if (method == 'GET' && path == 'api/grants') {
      return reply(200, <String, Object?>{'grants': grants});
    }
    if (method == 'POST' && path == 'api/grants') {
      final String account = '${(sent! as Map)['account']}';
      if (account != 'sam@example.com') {
        return reply(404, <String, Object?>{
          'error': 'no_account',
          'message': 'Nobody has signed up with $account.',
        });
      }
      grants.add(<String, Object?>{
        'userId': 'acct_sam',
        'email': 'sam@example.com',
        'tenant': 'default',
        'grantedAt': '2026-09-17T11:00:00.000Z',
      });
      return reply(201, <String, Object?>{'userId': 'acct_sam'});
    }
    if (method == 'DELETE' && path.startsWith('api/grants?')) {
      final Map<String, String> query = Uri.parse(path).queryParameters;
      if (query['confirm'] != 'true' && query['userId'] == 'owner-1') {
        return reply(409, <String, Object?>{
          'error': 'confirm_self',
          'message': 'This is your own grant.',
        });
      }
      grants.removeWhere(
          (Map<String, Object?> g) => g['userId'] == query['userId']);
      return reply(200, <String, Object?>{'revoked': query['userId']});
    }
    if (method == 'GET' && path == 'api/queues') {
      return reply(200, <String, Object?>{
        'queues': <Object?>[
          <String, Object?>{
            'name': 'default',
            'pending': <Object?>[],
            'deadLetters': <Object?>[],
          },
          <String, Object?>{
            'name': 'mail',
            'pending': <Object?>[
              <String, Object?>{
                'id': 'job-2',
                'type': 'SendReceipt',
                'state': 'pending',
                'attempts': 0,
                'maxAttempts': 3,
                'createdAt': '2026-09-17T12:00:00.000Z',
              },
            ],
            'deadLetters': <Object?>[
              for (final String id in deadLetters)
                <String, Object?>{
                  'id': id,
                  'type': 'SendReceipt',
                  'state': 'failed',
                  'attempts': 3,
                  'maxAttempts': 3,
                  'createdAt': '2026-09-17T11:00:00.000Z',
                  'lastError': 'SMTP 550: mailbox unavailable',
                },
            ],
          },
        ],
      });
    }
    if (method == 'POST' && path.startsWith('api/queues/jobs/')) {
      final List<String> parts = path.split('/');
      deadLetters.remove(parts[3]);
      return reply(200, <String, Object?>{parts[4]: parts[3]});
    }
    if (method == 'GET' && path == 'api/cache/tags') {
      return reply(200, <String, Object?>{
        'tags': <Object?>[
          for (final MapEntry<String, List<String>> tag in tags.entries)
            <String, Object?>{'tag': tag.key, 'keys': tag.value},
        ],
      });
    }
    if (method == 'POST' && path.startsWith('api/cache/tags/')) {
      final String tag = Uri.decodeComponent(path.split('/')[3]);
      final List<String> dropped = tags.remove(tag) ?? <String>[];
      return reply(200, <String, Object?>{'tag': tag, 'dropped': dropped});
    }
    // The site: the compiled routes the build's graph lists, with the pages
    // Studio stored, merged as the admin API merges them.
    if (method == 'GET' && path == 'api/site') {
      return reply(200, <String, Object?>{
        'pages': <Object?>[
          for (final DVStudioSitePage page in dvStudioSitePages(
            compiled: routes,
            stored: <String, String?>{
              for (final Map<String, Object?> page in pages.values)
                '${page['route']}': page['title'] as String?,
            },
          ))
            page.toJson(),
        ],
      });
    }
    if (method == 'GET' && path == 'api/graph') {
      return reply(200, <String, Object?>{
        'models': <Object?>[],
        'routes': routes,
        'functions': <Object?>[
          <String, Object?>{
            'name': 'placeOrder',
            'method': 'POST',
            'path': '/orders',
            'source': 'lib/backend/orders.post.dart:3',
          },
        ],
        'jobs': <Object?>[],
      });
    }
    if (method == 'GET' && path == 'api/outbox') {
      return reply(200, <String, Object?>{
        'mail': <String, Object?>{
          'kept': true,
          'sent': <Object?>[
            <String, Object?>{
              'subject': 'Your sign-in code',
              'to': <String>['ada@example.com'],
            },
          ],
        },
        'notifications': <String, Object?>{'kept': false, 'sent': <Object?>[]},
      });
    }
    if (method == 'GET' && path == 'api/policies') {
      return reply(200, <String, Object?>{
        'policies': <String>['Order.delete', 'Order.view'],
        'synced': <String>[],
        'decodable': <String>['Order'],
      });
    }
    if (method == 'GET' && path == 'api/entitlements') {
      return reply(200, <String, Object?>{
        'billing': <String, Object?>{
          'kept': true,
          'customers': <Object?>[
            <String, Object?>{'customer': 'cus_ada', 'entitlements': <String>['api', 'pro']},
          ],
        },
        'events': entitlementEvents,
      });
    }
    if (method == 'GET' && path == 'api/access') {
      return reply(200, <String, Object?>{'granted': true});
    }
    return reply(404, <String, Object?>{'error': 'not_found'});
  }
}

Widget _host(DVStudioClient client) => DVStudioApp(client: client);

void main() {
  late _FakeServer server;
  late DVStudioClient client;

  setUp(() {
    server = _FakeServer();
    client = DVStudioClient(server.call);
    DVPageStore.resetCache();
  });

  group('the client', () {
    test('an edit is sent with the version it was read at', () async {
      final DVStudioRecordData ada =
          (await client.records('User'))
              .firstWhere((DVStudioRecordData r) => r.key == 'ada');

      final DVStudioRecordData saved = await client
          .update('User', ada, <String, Object?>{'name': 'Ada Lovelace'});

      expect(server.calls.last.method, 'PUT');
      expect(server.calls.last.body, <String, Object?>{
        'version': 1,
        'values': <String, Object?>{'name': 'Ada Lovelace'},
      });
      expect(saved.version, 2);
      expect(saved.values['name'], 'Ada Lovelace');
    });

    test('a refusal is thrown with what the server said', () async {
      final DVStudioRecordData ada =
          (await client.records('User'))
              .firstWhere((DVStudioRecordData r) => r.key == 'ada');
      await client.update('User', ada, <String, Object?>{'name': 'First'});

      await expectLater(
        client.update('User', ada, <String, Object?>{'name': 'Stale'}),
        throwsA(isA<DVStudioRemoteError>()
            .having((DVStudioRemoteError e) => e.status, 'status', 409)
            .having((DVStudioRemoteError e) => e.message, 'message',
                contains('changed'))),
      );
    });

    test('the page store publishes to the server, not DV.Database', () async {
      final DVStudioRemotePageStore store = DVStudioRemotePageStore(client);
      final DVPageDocument document =
          DVPageDocument(route: '/about', title: 'About');

      await store.save(document);

      expect(server.pages.keys, <String>['/about']);
      expect(await store.routes(), <String>['/about']);
      expect((await store.load('/about'))?.title, 'About');
    });

    test('a server error body containing HTML is sanitized to a short message',
        () async {
      final DVStudioClient htmlClient = DVStudioClient(
        (String method, String path, {Object? body}) async =>
            const DVStudioReply(404, <String, Object?>{
          'error': 'http_404',
          'message':
              '<!DOCTYPE html><html><head><title>404</title></head><body><h1>Not Found</h1></body></html>',
        }),
      );
      expect(
        () => htmlClient.pages(),
        throwsA(isA<DVStudioRemoteError>().having(
          (DVStudioRemoteError e) => e.message,
          'message',
          'The server answered 404.',
        )),
      );
    });
  });

  group('a record\'s title', () {
    DVStudioModel model(Map<String, Object?> extra) =>
        DVStudioModel.fromJson(<String, Object?>{
          'model': 'Album',
          'key': 'id',
          'fields': <Object?>[
            <String, Object?>{'name': 'id', 'type': 'String'},
            <String, Object?>{'name': 'count', 'type': 'int'},
            <String, Object?>{
              'name': 'secret',
              'type': 'String',
              'sensitive': true,
            },
            <String, Object?>{'name': 'caption', 'type': 'String?'},
            <String, Object?>{'name': 'heading', 'type': 'String'},
          ],
          ...extra,
        });

    test('is the field the model names as its title', () {
      final DVStudioModel album =
          model(<String, Object?>{'titleField': 'heading'});
      expect(album.titleField, 'heading');
      expect(
        album.titleOf(const DVStudioRecordData(
          key: 'a1',
          version: 1,
          values: <String, Object?>{'heading': 'Holidays', 'caption': 'x'},
        )),
        'Holidays',
      );
    });

    test('is otherwise the first text field that is not the key or private',
        () {
      final DVStudioModel album = model(const <String, Object?>{});
      expect(album.titleField, 'caption');
    });

    test('is never a field that refers to another record', () {
      // A photo called by its album's id reads the same on every photo of
      // the album.
      final DVStudioModel photo = DVStudioModel.fromJson(<String, Object?>{
        'model': 'Photo',
        'key': 'id',
        'fields': <Object?>[
          <String, Object?>{'name': 'id', 'type': 'String'},
          <String, Object?>{
            'name': 'albumId',
            'type': 'String',
            'relation': 'Album',
          },
          <String, Object?>{'name': 'alt', 'type': 'String'},
        ],
      });
      expect(photo.titleField, 'alt');
    });

    test('falls back to the key when the record has no title', () {
      final DVStudioModel album = model(const <String, Object?>{});
      expect(
        album.titleOf(const DVStudioRecordData(
            key: 'a1', version: 1, values: <String, Object?>{'caption': '  '})),
        'a1',
      );
    });
  });

  group('the app', () {
    testWidgets('opens on the page builder, with the server sections beside it',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_host(client));
      await tester.pumpAndSettle();

      // Named for someone who has never written a line of code, the way
      // Bubble, Webflow and WordPress name theirs.
      for (final String section in <String>[
        'Pages',
        'Data',
        'Site map',
        'Backend',
        'Tasks',
        'Queue',
        'Cache',
        'Team',
      ]) {
        expect(find.text(section), findsWidgets, reason: section);
      }
      for (final String jargon in <String>[
        'Models',
        'Routes',
        'Functions',
        'Jobs',
        'Access',
        'Windows',
      ]) {
        expect(find.text(jargon), findsNothing, reason: jargon);
      }
      expect(server.calls.map((_Call c) => c.path), contains('api/pages'));
    });

    testWidgets('Studio follows the system\'s dark mode, and back',
        (WidgetTester tester) async {
      // Light and dark screenshots of Studio were byte-identical: the palette
      // was fixed, whatever the browser asked for.
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(_host(client));
      await tester.pumpAndSettle();

      // The nearest filled box behind a piece of text: what the text sits on.
      Color behind(String text) {
        for (final Element element in find
            .ancestor(
                of: find.text(text).last,
                matching: find.byWidgetPredicate(
                    (Widget w) => w is DecoratedBox || w is ColoredBox))
            .evaluate()) {
          final Widget widget = element.widget;
          final Color? color = widget is ColoredBox
              ? widget.color
              : switch ((widget as DecoratedBox).decoration) {
                  final BoxDecoration box => box.color,
                  _ => null,
                };
          if (color != null && color.a > 0.5) return color;
        }
        throw StateError('nothing is painted behind $text');
      }

      expect(behind('How Studio works').computeLuminance(), lessThan(0.1),
          reason: 'a dark system got a light Studio');
      expect(DVStudioStyle.ink.computeLuminance(), greaterThan(0.6));

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();

      expect(behind('How Studio works').computeLuminance(), greaterThan(0.8));
      expect(DVStudioStyle.ink.computeLuminance(), lessThan(0.1));
    });

    testWidgets('a model shows its records, with no sensitive column',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(client));
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-section-models')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('dv-studio-model-User')),
          findsOneWidget);
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('36'), findsOneWidget);
      expect(find.text('password'), findsNothing);
    });

    testWidgets('column and field names read as words',
        (WidgetTester tester) async {
      // joinedAt is the code's name. Someone editing a record reads
      // "Joined at", in the table and in the form.
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(client));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-section-models')));
      await tester.pumpAndSettle();

      expect(find.text('JOINED AT'), findsOneWidget);
      expect(find.text('LAST SEEN'), findsOneWidget);
      expect(find.text('JOINEDAT'), findsNothing);

      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-record-ada')));
      await tester.pumpAndSettle();
      expect(find.text('JOINED AT'), findsNWidgets(2));
    });

    testWidgets('a record opens in a form, and saving sends what changed',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(client));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-section-models')));
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-record-ada')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey<String>('dv-studio-field-name')),
          matching: find.byType(EditableText),
        ),
        'Ada Lovelace',
      );
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-record-save')));
      await tester.pumpAndSettle();

      final _Call put =
          server.calls.lastWhere((_Call c) => c.method == 'PUT');
      expect(put.path, 'api/models/User/records/ada');
      expect(put.body, <String, Object?>{
        'version': 1,
        'values': <String, Object?>{'name': 'Ada Lovelace'},
      });
      expect(find.text('Ada Lovelace'), findsWidgets);
    });

    testWidgets('a sensitive field is a write-only input on the record form',
        (WidgetTester tester) async {
      // Like a password field: it can set a value, it never shows one.
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(client));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-section-models')));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-record-ada')));
      await tester.pumpAndSettle();

      final Finder password = find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-field-password')),
        matching: find.byType(EditableText),
      );
      expect(password, findsOneWidget);
      final EditableText input = tester.widget<EditableText>(password);
      expect(input.obscureText, isTrue);
      expect(input.controller.text, isEmpty);
      expect(find.text('Leave empty to keep the current value'),
          findsOneWidget);
      expect(find.text('Some sensitive fields are not shown or written here.'),
          findsNothing);

      await tester.enterText(password, 'a-new-secret');
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-record-save')));
      await tester.pumpAndSettle();

      final _Call put =
          server.calls.lastWhere((_Call c) => c.method == 'PUT');
      expect(put.body, <String, Object?>{
        'version': 1,
        'values': <String, Object?>{'password': 'a-new-secret'},
      });
    });

    testWidgets('a date is shown as a date, not as epoch milliseconds',
        (WidgetTester tester) async {
      // Order.placedAt came out as 1789650000000: an int holding a moment is
      // the usual way a model stores one, and nobody reads that number.
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(client));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-section-models')));
      await tester.pumpAndSettle();

      expect(find.text('1789650000000'), findsNothing);
      expect(find.text('2026-09-17 13:00 UTC'), findsOneWidget);
      expect(find.text('2026-09-17T10:05:00.000Z'), findsNothing);
      expect(find.text('2026-09-17 10:05 UTC'), findsOneWidget);
      // A number that is not a moment is left alone.
      expect(find.text('36'), findsOneWidget);
    });

    testWidgets(
        'a column heading stays on one line when the form narrows the table',
        (WidgetTester tester) async {
      // A heading broken mid-word ("DESCRIPTI / ON") is unreadable, and a
      // table squeezed by the edit form did exactly that.
      tester.view.physicalSize = const Size(1000, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(client));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-section-models')));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-record-ada')));
      await tester.pumpAndSettle();

      for (final String heading in <String>['PUBLISHED', 'SLUG', 'NAME']) {
        final Finder text = find.text(heading);
        expect(text, findsWidgets, reason: heading);
        for (final Element at in text.evaluate()) {
          final RenderParagraph paragraph = at.renderObject! as RenderParagraph;
          final double oneLine = paragraph
              .getFullHeightForCaret(const TextPosition(offset: 0));
          expect(paragraph.size.height, lessThanOrEqualTo(oneLine + 0.5),
              reason: '$heading wrapped onto a second line');
        }
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('routes and functions come from the build\'s manifest',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(client));
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-section-routes')));
      await tester.pumpAndSettle();
      expect(find.text('/menu'), findsOneWidget);
      expect(find.text('lib/pages/menu.page.dart'), findsOneWidget);

      await tester.tap(
          find.byKey(const ValueKey<String>('dv-studio-section-functions')));
      await tester.pumpAndSettle();
      expect(find.text('POST /orders'), findsOneWidget);
      await tester.tap(find.text('POST /orders'));
      await tester.pumpAndSettle();
      expect(find.text('placeOrder'), findsOneWidget);
    });

    testWidgets('access lists who may open Studio',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(client));
      await tester.pumpAndSettle();

      // The rail scrolls once it holds more screens than the window is tall.
      await tester.ensureVisible(
          find.byKey(const ValueKey<String>('dv-studio-section-access')));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-section-access')));
      await tester.pumpAndSettle();

      expect(find.text('owner-1'), findsOneWidget);
      expect(find.text('owner@example.com'), findsOneWidget);
    });

    Future<void> openSection(WidgetTester tester, String id) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(client));
      await tester.pumpAndSettle();
      // The rail scrolls once it holds more screens than the window is tall.
      await tester
          .ensureVisible(find.byKey(ValueKey<String>('dv-studio-section-$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey<String>('dv-studio-section-$id')));
      await tester.pumpAndSettle();
    }

    Future<void> openOrder(WidgetTester tester) async {
      await openSection(tester, 'models');
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-model-Order')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('dv-studio-record-o1')));
      await tester.pumpAndSettle();
    }

    Future<Map<String, Object?>> save(WidgetTester tester) async {
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-record-save')));
      await tester.pumpAndSettle();
      final _Call put = server.calls.lastWhere((_Call c) => c.method == 'PUT');
      return ((put.body! as Map)['values']! as Map).cast<String, Object?>();
    }

    testWidgets('an enum field is chosen from its values',
        (WidgetTester tester) async {
      await openOrder(tester);

      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-field-status')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('shipped').last);
      await tester.pumpAndSettle();

      expect(await save(tester), <String, Object?>{'status': 'shipped'});
    });

    testWidgets('a list or map field is edited as JSON, and bad JSON is not '
        'sent', (WidgetTester tester) async {
      await openOrder(tester);
      final Finder tags = find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-field-tags')),
        matching: find.byType(EditableText),
      );

      await tester.enterText(tags, '["gift", "express"');
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-record-save')));
      await tester.pumpAndSettle();
      expect(server.calls.where((_Call c) => c.method == 'PUT'), isEmpty);
      expect(find.textContaining('Tags is not valid JSON'), findsOneWidget);

      await tester.enterText(tags, '["gift", "express"]');
      expect(await save(tester), <String, Object?>{
        'tags': <Object?>['gift', 'express'],
      });
    });

    testWidgets('a reference is chosen from the related model\'s records',
        (WidgetTester tester) async {
      await openOrder(tester);

      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-field-userSlug')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('grace').last);
      await tester.pumpAndSettle();

      expect(await save(tester), <String, Object?>{'userSlug': 'grace'});
    });

    testWidgets('a reference shows each record by its title, searchable, '
        'with the key beside it', (WidgetTester tester) async {
      await openOrder(tester);
      final Finder field =
          find.byKey(const ValueKey<String>('dv-studio-field-userSlug'));
      // The order refers to ada: the control says who, not the key.
      expect(find.descendant(of: field, matching: find.text('Ada')),
          findsOneWidget);

      await tester.tap(field);
      await tester.pumpAndSettle();
      final Finder picker =
          find.byKey(const ValueKey<String>('dv-studio-relation-picker'));
      expect(picker, findsOneWidget);
      expect(find.descendant(of: picker, matching: find.text('Ada')),
          findsOneWidget);
      expect(find.descendant(of: picker, matching: find.text('Grace')),
          findsOneWidget);
      // The key is there, as the secondary line.
      expect(find.descendant(of: picker, matching: find.text('grace')),
          findsOneWidget);

      await tester.enterText(
          find.descendant(
            of: find.byKey(
                const ValueKey<String>('dv-studio-relation-search')),
            matching: find.byType(EditableText),
          ),
          'gra');
      await tester.pumpAndSettle();
      expect(find.descendant(of: picker, matching: find.text('Ada')),
          findsNothing);

      await tester.tap(find.byKey(
          const ValueKey<String>('dv-studio-relation-option-grace')));
      await tester.pumpAndSettle();
      expect(picker, findsNothing);
      expect(find.descendant(of: field, matching: find.text('Grace')),
          findsOneWidget);
      expect(await save(tester), <String, Object?>{'userSlug': 'grace'});
    });

    testWidgets('the records table shows a reference by the title of the '
        'record it refers to, not its id', (WidgetTester tester) async {
      await openSection(tester, 'models');
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-model-Order')));
      await tester.pumpAndSettle();
      final Finder row =
          find.byKey(const ValueKey<String>('dv-studio-record-o1'));
      expect(row, findsOneWidget);
      // The order refers to ada, whose title is her name.
      expect(find.descendant(of: row, matching: find.text('Ada')),
          findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('ada')),
          findsNothing);
    });

    testWidgets('a reference to a record that is not there shows its id',
        (WidgetTester tester) async {
      (server.order['values']! as Map<String, Object?>)['userSlug'] = 'gone';
      await openSection(tester, 'models');
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-model-Order')));
      await tester.pumpAndSettle();
      final Finder row =
          find.byKey(const ValueKey<String>('dv-studio-record-o1'));
      expect(find.descendant(of: row, matching: find.text('gone')),
          findsOneWidget);
    });

    testWidgets('a nullable field can be emptied', (WidgetTester tester) async {
      await openOrder(tester);

      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-field-note-empty')));
      await tester.pumpAndSettle();

      expect(await save(tester), <String, Object?>{'note': null});
    });

    testWidgets('queues show what waits and what died, and why',
        (WidgetTester tester) async {
      await openSection(tester, 'queues');
      await tester.tap(find.byKey(const ValueKey<String>('dv-studio-queue-mail')));
      await tester.pumpAndSettle();

      expect(find.text('job-2'), findsOneWidget);
      expect(find.text('job-1'), findsOneWidget);
      expect(find.textContaining('SMTP 550'), findsOneWidget);
    });

    testWidgets('a dead letter is retried from Studio',
        (WidgetTester tester) async {
      await openSection(tester, 'queues');
      await tester.tap(find.byKey(const ValueKey<String>('dv-studio-queue-mail')));
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-job-retry-job-1')));
      await tester.pumpAndSettle();

      expect(server.calls.map((_Call c) => '${c.method} ${c.path}'),
          contains('POST api/queues/jobs/job-1/retry'));
      expect(find.text('job-1'), findsNothing,
          reason: 'the queue is read again after the retry');
    });

    testWidgets('cache tags list their keys and revalidate',
        (WidgetTester tester) async {
      await openSection(tester, 'cache');

      expect(find.text('products'), findsOneWidget);
      expect(find.textContaining('product:ethiopia'), findsOneWidget);

      await tester.tap(
          find.byKey(const ValueKey<String>('dv-studio-cache-revalidate-products')));
      await tester.pumpAndSettle();

      expect(server.calls.map((_Call c) => '${c.method} ${c.path}'),
          contains('POST api/cache/tags/products/revalidate'));
      expect(find.textContaining('2 keys dropped'), findsOneWidget);
      expect(find.text('products'), findsNothing);
    });

    // Views `dartvel admin generate` used to write into the application.
    testWidgets('the outbox lists what was sent, and says what keeps no record',
        (WidgetTester tester) async {
      await openSection(tester, 'outbox');
      expect(find.text('Your sign-in code'), findsOneWidget);
      expect(find.textContaining('ada@example.com'), findsOneWidget);
      expect(find.textContaining('keeps no record here'), findsOneWidget,
          reason: 'notifications go through a provider with no outbox');
    });

    testWidgets('entitlements list who holds what, and say what keeps no record',
        (WidgetTester tester) async {
      await openSection(tester, 'entitlements');
      expect(find.text('cus_ada'), findsOneWidget);
      expect(find.text('api, pro'), findsOneWidget);
      expect(find.textContaining('No local analytics provider'), findsOneWidget);
    });

    testWidgets('recorded events show their time as Studio writes one',
        (WidgetTester tester) async {
      server.entitlementEvents = <String, Object?>{
        'kept': true,
        'total': 1,
        'recorded': <Object?>[
          <String, Object?>{
            'name': 'checkout_started',
            'at': '2026-12-29T09:42:10.181443Z',
            'parameters': <String, Object?>{'plan': 'pro'},
          },
        ],
      };
      await openSection(tester, 'entitlements');
      expect(find.text('checkout_started'), findsOneWidget);
      expect(find.text('2026-12-29 09:42 UTC'), findsOneWidget);
      expect(find.text('plan=pro'), findsOneWidget);
    });

    testWidgets('policies list what is registered, and the sync codecs',
        (WidgetTester tester) async {
      await openSection(tester, 'policies');
      expect(find.text('Order.delete'), findsOneWidget);
      expect(find.text('Order.view'), findsOneWidget);
      expect(find.textContaining('No data model syncs'), findsOneWidget);
    });

    Future<void> openAccess(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(client));
      await tester.pumpAndSettle();
      // The rail scrolls once it holds more screens than the window is tall.
      await tester.ensureVisible(
          find.byKey(const ValueKey<String>('dv-studio-section-access')));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-section-access')));
      await tester.pumpAndSettle();
    }

    testWidgets('an account is granted from Studio by its address',
        (WidgetTester tester) async {
      await openAccess(tester);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey<String>('dv-studio-grant-account')),
          matching: find.byType(EditableText),
        ),
        'sam@example.com',
      );
      await tester.tap(find.byKey(const ValueKey<String>('dv-studio-grant')));
      await tester.pumpAndSettle();

      final _Call post =
          server.calls.lastWhere((_Call c) => c.method == 'POST');
      expect(post.path, 'api/grants');
      expect(post.body, <String, Object?>{'account': 'sam@example.com'});
      // The list is read again, so the new grant is on it.
      expect(find.text('sam@example.com'), findsOneWidget);
    });

    testWidgets('a refused grant says why', (WidgetTester tester) async {
      await openAccess(tester);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey<String>('dv-studio-grant-account')),
          matching: find.byType(EditableText),
        ),
        'nobody@example.com',
      );
      await tester.tap(find.byKey(const ValueKey<String>('dv-studio-grant')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Nobody has signed up'), findsOneWidget);
    });

    testWidgets('revoking your own grant asks first, and revokes on yes',
        (WidgetTester tester) async {
      await openAccess(tester);

      await tester
          .tap(find.byKey(const ValueKey<String>('dv-studio-revoke-owner-1')));
      await tester.pumpAndSettle();

      expect(server.grants, hasLength(1), reason: 'revoked without asking');
      expect(find.text('This is your own grant.'), findsOneWidget);
      await tester.tap(
          find.byKey(const ValueKey<String>('dv-studio-revoke-confirm')));
      await tester.pumpAndSettle();

      expect(server.calls.last.path, isNot(contains('confirm=true')),
          reason: 'the list is read again after revoking');
      expect(
        server.calls.map((_Call c) => c.path),
        contains('api/grants?userId=owner-1&tenant=default&confirm=true'),
      );
      expect(server.grants, isEmpty);
      expect(find.text('owner-1'), findsNothing);
    });

    testWidgets('never renders server error HTML as text',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final DVStudioClient errorClient = DVStudioClient(
        (String method, String path, {Object? body}) async {
          if (method == 'GET' && path == 'api/access') {
            return const DVStudioReply(200, <String, Object?>{'granted': true});
          }
          if (method == 'GET' && path == 'api/pages') {
            return const DVStudioReply(500, <String, Object?>{
              'message':
                  '<!DOCTYPE html><html><body><h1>Error</h1></body></html>',
            });
          }
          return const DVStudioReply(404, <String, Object?>{});
        },
      );
      await tester.pumpWidget(_host(errorClient));
      await tester.pumpAndSettle();
      expect(find.textContaining('<!DOCTYPE'), findsNothing);
      expect(find.textContaining('<html'), findsNothing);
      expect(
        find.textContaining('Could not read pages: The server answered 500.'),
        findsOneWidget,
      );
    });
  });
}
