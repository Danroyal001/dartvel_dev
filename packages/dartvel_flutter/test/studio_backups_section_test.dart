// The Backups section as Studio builds it: from the rail, against the API.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _id = '20261228T030000000Z';

void main() {
  late List<String> calls;
  late List<Object?> bodies;
  late bool pending;

  DVStudioTransport transport() =>
      (String method, String path, {Object? body}) async {
        calls.add('$method $path');
        bodies.add(body);
        if (path == 'api/backups' && method == 'GET') {
          return DVStudioReply(200, <String, Object?>{
            'available': true,
            'settings': <String, Object?>{
              'schedule': '0 3 * * *',
              'keep': 7,
              'enabled': true,
            },
            'lastVerifiedRestore': '2026-12-28T03:00:05.000Z',
            'pendingRestore': pending ? _id : null,
            'canRestart': true,
            'backups': <Object?>[
              <String, Object?>{
                'id': _id,
                'createdAt': '2026-12-28T03:00:00.000Z',
                'size': 2048,
                'database': 'sqlite',
                'files': 3,
              },
            ],
          });
        }
        if (path == 'api/backups' && method == 'POST') {
          return const DVStudioReply(201, <String, Object?>{'id': _id});
        }
        if (path == 'api/backups/$_id/restore') {
          pending = true;
          return const DVStudioReply(
              200, <String, Object?>{'pendingRestore': _id, 'canRestart': true});
        }
        if (path == 'api/backups/settings') {
          return DVStudioReply(200, <String, Object?>{'settings': body});
        }
        return const DVStudioReply(404, <String, Object?>{});
      };

  setUp(() {
    calls = <String>[];
    bodies = <Object?>[];
    pending = false;
  });

  Future<void> open(WidgetTester tester, {String? backup}) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Material(
        child: DVStudioScreen(
          sections: dvStudioServerSections(DVStudioClient(transport())),
          selected: 'backups',
          object: backup,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('lists the backups and the schedule, and backs up now',
      (WidgetTester tester) async {
    await open(tester);
    expect(find.text('Loading backups…'), findsNothing);
    expect(find.text('Database and 3 files'), findsOneWidget);
    expect(find.text('2.0 KB'), findsOneWidget);
    expect(find.textContaining('Every day at 03:00'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-backups-now')));
    await tester.pumpAndSettle();
    expect(calls, contains('POST api/backups'));
  });

  testWidgets('a backup opened by its address can be put back after a yes',
      (WidgetTester tester) async {
    await open(tester, backup: _id);
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-backup-restore-$_id')));
    await tester.pumpAndSettle();
    // Nothing is sent until the person says yes.
    expect(calls, isNot(contains('POST api/backups/$_id/restore')));
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-backup-restore-confirm')));
    await tester.pumpAndSettle();
    expect(calls, contains('POST api/backups/$_id/restore'));
    expect(find.byKey(const ValueKey<String>('dv-studio-backups-restart')), findsOneWidget);
  });

  testWidgets('the time of day is saved as a daily schedule',
      (WidgetTester tester) async {
    await open(tester);
    await tester.enterText(
        find.descendant(
            of: find.byKey(const ValueKey<String>('dv-studio-backups-time')),
            matching: find.byType(EditableText)),
        '02:30');
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-backups-save')));
    await tester.pumpAndSettle();
    final int at = calls.indexOf('PUT api/backups/settings');
    expect(at, isNot(-1));
    expect((bodies[at]! as Map)['schedule'], '30 2 * * *');
  });
}
