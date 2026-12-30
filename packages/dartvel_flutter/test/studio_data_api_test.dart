// Studio's side of the data API opened to other sites and apps: the API screen, where keys are made and
// taken back, and the switches on a data model's settings that open it.
import 'dart:convert';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

typedef _Call = ({String method, String path, Object? body});

class _FakeServer {
  final List<_Call> calls = <_Call>[];
  bool enabled = true;
  final Map<String, Map<String, Object?>> settings = <String, Map<String, Object?>>{
    'Article': <String, Object?>{
      'model': 'Article',
      'enabled': true,
      'public': true,
      'writes': false,
      'source': 'pubspec',
      'origin': 'code',
    },
    'Author': <String, Object?>{
      'model': 'Author',
      'enabled': false,
      'public': false,
      'writes': false,
      'source': 'default',
      'origin': 'code',
    },
  };
  final List<Map<String, Object?>> keys = <Map<String, Object?>>[];

  Future<DVStudioReply> call(String method, String path, {Object? body}) async {
    calls.add((method: method, path: path, body: body));
    DVStudioReply reply(int status, Object? json) =>
        DVStudioReply(status, jsonDecode(jsonEncode(json)));
    if (path == 'api/access') return reply(200, <String, Object?>{'granted': true});
    if (method == 'GET' && path == 'api/models') {
      return reply(200, <String, Object?>{
        'models': <Object?>[
          for (final String name in <String>['Article', 'Author'])
            <String, Object?>{
              'model': name,
              'key': 'id',
              'versioned': true,
              'origin': 'code',
              'fields': <Object?>[
                <String, Object?>{'name': 'id', 'type': 'String'},
                <String, Object?>{'name': 'title', 'type': 'String'},
              ],
            },
        ],
        'sourceWritable': false,
      });
    }
    if (method == 'GET' && path.startsWith('api/models/') && path.endsWith('/records')) {
      return reply(200, <String, Object?>{'records': <Object?>[]});
    }
    if (method == 'GET' && path == 'api/data-api') {
      return reply(200, <String, Object?>{
        'enabled': enabled,
        'path': '/api/v1',
        'ratePlans': <String>['partner', 'wide'],
        'publicRateLimit': '60/minute',
        'models': settings.values.toList(),
        'keys': keys,
      });
    }
    if (method == 'PUT' && path.startsWith('api/data-api/models/')) {
      final String model = Uri.decodeComponent(path.split('/').last);
      final Map<String, Object?> given = (body! as Map).cast<String, Object?>();
      settings[model] = <String, Object?>{
        ...settings[model]!,
        ...given,
        'source': 'studio',
      };
      return reply(200, settings[model]);
    }
    if (method == 'POST' && path == 'api/data-api/keys') {
      final Map<String, Object?> given = (body! as Map).cast<String, Object?>();
      final Map<String, Object?> key = <String, Object?>{
        'id': '0123456789abcdef',
        'name': given['name'],
        'access': given['access'],
        'models': given['models'],
        'createdAt': '2026-12-28T10:00:00.000Z',
        if (given['expiresInDays'] != null) 'expiresAt': '2027-03-28T10:00:00.000Z',
        if (given['expiresInDays'] != null) 'expired': false,
      };
      keys.add(key);
      return reply(201, <String, Object?>{
        'key': key,
        'secret': 'dvk_0123456789abcdef_${'s' * 43}',
      });
    }
    if (method == 'DELETE' && path.startsWith('api/data-api/keys/')) {
      keys.first['revokedAt'] = '2026-12-28T11:00:00.000Z';
      return reply(200, <String, Object?>{'revoked': path.split('/').last});
    }
    if (method == 'GET') return reply(200, <String, Object?>{});
    return reply(404, <String, Object?>{'error': 'not_found', 'message': 'No such endpoint.'});
  }
}

void main() {
  late _FakeServer server;
  late DVStudioClient client;

  setUp(() {
    server = _FakeServer();
    client = DVStudioClient(server.call);
    DVPageStore.resetCache();
  });

  Future<void> open(WidgetTester tester, String section) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(DVStudioApp(client: client));
    await tester.pumpAndSettle();
    final Finder rail = find.byKey(ValueKey<String>('dv-studio-section-$section'));
    await tester.ensureVisible(rail);
    await tester.pumpAndSettle();
    await tester.tap(rail);
    await tester.pumpAndSettle();
  }

  testWidgets('the API screen lists the opened models, makes a key and shows '
      'it once, and takes it back', (WidgetTester tester) async {
    await open(tester, 'api-keys');

    expect(find.textContaining('On for this project: other sites and apps read the opened data models at /api/v1 and at /_dartvel/data'), findsOneWidget);
    // Article is opened and public; Author is not opened.
    expect(find.text('Anyone may read'), findsOneWidget);
    expect(find.text('No key has been made.'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-data-key-name')),
        matching: find.byType(EditableText),
      ),
      'Partner site',
    );
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-data-key-create')));
    await tester.pumpAndSettle();

    final _Call made = server.calls.lastWhere((_Call c) => c.method == 'POST');
    expect(made.path, 'api/data-api/keys');
    expect(made.body, <String, Object?>{
      'name': 'Partner site',
      'access': 'read',
      'models': <String>[],
      // The first declared plan, unless another is picked.
      'ratePlan': 'partner',
    });
    expect(find.text('dvk_0123456789abcdef_${'s' * 43}'), findsOneWidget);
    expect(find.text('Partner site'), findsOneWidget);
    expect(find.text('Working'), findsOneWidget);

    // Shown once: gone after it is put away.
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-data-key-done')));
    await tester.pumpAndSettle();
    expect(find.textContaining('dvk_0123456789abcdef_'), findsNothing);

    // The take-back control is named, for a reader and on hover alike.
    final Finder revoke = find.byKey(
        const ValueKey<String>('dv-studio-data-key-revoke-0123456789abcdef'));
    expect(find.bySemanticsLabel('Take back Partner site'), findsOneWidget);
    await tester.tap(revoke);
    await tester.pumpAndSettle();
    expect(server.calls.last.method, 'GET');
    expect(server.calls.any((_Call c) =>
        c.method == 'DELETE' && c.path == 'api/data-api/keys/0123456789abcdef'),
        isTrue);
    expect(find.text('Taken back'), findsOneWidget);
  });

  testWidgets('a key can be made to expire, and says when; an expired one '
      'says so', (WidgetTester tester) async {
    await open(tester, 'api-keys');
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-data-key-name')),
        matching: find.byType(EditableText),
      ),
      'Campaign site',
    );
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-data-key-expiry')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expires in 90 days').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-data-key-create')));
    await tester.pumpAndSettle();
    final _Call made = server.calls.lastWhere((_Call c) => c.method == 'POST');
    expect((made.body! as Map)['expiresInDays'], 90);
    expect(find.textContaining('Expires'), findsWidgets);
    expect(find.text('Working'), findsOneWidget);

    // The list read again (here, after another key is made) shows an
    // expired key as expired.
    server.keys.first['expired'] = true;
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-data-key-done')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-data-key-name')),
        matching: find.byType(EditableText),
      ),
      'Second site',
    );
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-data-key-create')));
    await tester.pumpAndSettle();
    expect(find.text('Expired'), findsOneWidget);
  });

  testWidgets('an empty name is refused before anything is sent',
      (WidgetTester tester) async {
    await open(tester, 'api-keys');
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-data-key-create')));
    await tester.pumpAndSettle();
    expect(server.calls.where((_Call c) => c.method == 'POST'), isEmpty);
    expect(find.textContaining('Give the key a name'), findsOneWidget);
  });

  testWidgets('a project with the API off says how to turn it on',
      (WidgetTester tester) async {
    server.enabled = false;
    await open(tester, 'api-keys');
    expect(find.textContaining('Off for this project'), findsOneWidget);
  });

  testWidgets('a model\'s settings open it to other sites and apps, saved at '
      'once', (WidgetTester tester) async {
    await open(tester, 'models');
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-model-Author')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-model-design')));
    await tester.pumpAndSettle();

    final Finder enabled =
        find.byKey(const ValueKey<String>('dv-studio-data-api-enabled'));
    await tester.ensureVisible(enabled);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(enabled).value, isFalse);
    // Public and writes wait until the model is opened.
    expect(
        tester.widget<Switch>(find.byKey(const ValueKey<String>('dv-studio-data-api-public'))).onChanged,
        isNull);
    expect(find.byTooltip('Other sites and apps may read these records with a key'),
        findsOneWidget);

    await tester.tap(enabled);
    await tester.pumpAndSettle();
    final _Call saved = server.calls.lastWhere((_Call c) => c.method == 'PUT');
    expect(saved.path, 'api/data-api/models/Author');
    expect(saved.body, <String, Object?>{'enabled': true, 'public': false, 'writes': false});
    expect(tester.widget<Switch>(enabled).value, isTrue);

    final Finder writes =
        find.byKey(const ValueKey<String>('dv-studio-data-api-writes'));
    await tester.ensureVisible(writes);
    await tester.tap(writes);
    await tester.pumpAndSettle();
    expect(server.calls.lastWhere((_Call c) => c.method == 'PUT').body,
        <String, Object?>{'enabled': true, 'public': false, 'writes': true});
    expect(find.textContaining('At /api/v1/Author'), findsOneWidget);
  });
}
