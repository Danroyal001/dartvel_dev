// Studio's Forms screen: the spam protection every form has, changed
// without a rebuild and kept as one record of Studio's settings.
import 'dart:convert';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

typedef _Call = ({String method, String path, Object? body});

class _FakeServer {
  final List<_Call> calls = <_Call>[];
  Map<String, Object?>? saved;

  Future<DVStudioReply> call(String method, String path, {Object? body}) async {
    calls.add((method: method, path: path, body: body));
    DVStudioReply reply(int status, Object? json) =>
        DVStudioReply(status, jsonDecode(jsonEncode(json)));
    if (path == 'api/access') return reply(200, <String, Object?>{'granted': true});
    if (path == 'api/forms') {
      if (method == 'PUT') {
        final Map<String, Object?> given = (body! as Map).cast<String, Object?>();
        final Object? challenge = given['challenge'];
        if (challenge is Map && challenge['secret'] == r'${MISSING}') {
          return reply(400, <String, Object?>{
            'error': 'forms_secret',
            'message': 'The hcaptcha secret is not set in MISSING.',
          });
        }
        saved = given;
      }
      if (method == 'DELETE') saved = null;
      return reply(200, <String, Object?>{
        'saved': saved,
        'project': <String, Object?>{},
        'effective': saved ?? <String, Object?>{'spamProtection': true, 'minimumSeconds': 2},
        'providers': <String>['turnstile', 'hcaptcha', 'recaptcha'],
      });
    }
    if (method == 'GET') return reply(200, <String, Object?>{});
    return reply(404, <String, Object?>{'error': 'not_found', 'message': 'No such endpoint.'});
  }
}

void main() {
  late _FakeServer server;

  setUp(() {
    server = _FakeServer();
    DVPageStore.resetCache();
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(DVStudioApp(client: DVStudioClient(server.call)));
    await tester.pumpAndSettle();
    final Finder rail = find.byKey(const ValueKey<String>('dv-studio-section-forms'));
    await tester.ensureVisible(rail);
    await tester.pumpAndSettle();
    await tester.tap(rail);
    await tester.pumpAndSettle();
  }

  Finder input(String key) => find.descendant(
      of: find.byKey(ValueKey<String>(key)), matching: find.byType(EditableText));

  testWidgets('saves a captcha by its site key and the variable holding its '
      'secret, never the secret', (WidgetTester tester) async {
    await open(tester);
    expect(find.textContaining('These are the settings in pubspec.yaml'), findsOneWidget);
    await tester.enterText(input('dv-studio-forms-seconds-1'), '4');
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-forms-provider')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cloudflare Turnstile').last);
    await tester.pumpAndSettle();
    await tester.enterText(input('dv-studio-forms-site-key-1'), '0x4AAA');
    await tester.enterText(input('dv-studio-forms-variable-1'), 'TURNSTILE_SECRET');
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-forms-save')));
    await tester.pumpAndSettle();
    final _Call put = server.calls.lastWhere((_Call c) => c.method == 'PUT');
    expect(put.body, <String, Object?>{
      'spamProtection': true,
      'minimumSeconds': 4,
      'challenge': <String, Object?>{
        'provider': 'turnstile',
        'siteKey': '0x4AAA',
        'secret': r'${TURNSTILE_SECRET}',
      },
    });
    expect(find.text('Saved. Every form uses these settings now.'), findsOneWidget);
    expect(find.textContaining('were saved here'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-forms-reset')));
    await tester.pumpAndSettle();
    expect(server.calls.last.method == 'GET' || server.calls.any((_Call c) => c.method == 'DELETE'), isTrue);
    expect(find.textContaining('These are the settings in pubspec.yaml'), findsOneWidget);
  });

  testWidgets('a captcha the server cannot run says why, in plain words',
      (WidgetTester tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-forms-provider')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('hCaptcha').last);
    await tester.pumpAndSettle();
    await tester.enterText(input('dv-studio-forms-site-key-1'), 'site');
    await tester.enterText(input('dv-studio-forms-variable-1'), 'MISSING');
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-forms-save')));
    await tester.pumpAndSettle();
    expect(find.text('The hcaptcha secret is not set in MISSING.'), findsOneWidget);
  });
}
