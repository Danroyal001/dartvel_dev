// The Backups section as Studio builds it: from the rail, against the API.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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

  Future<void> open(WidgetTester tester,
      {String? backup, Size size = const Size(1440, 1200)}) async {
    tester.view.physicalSize = size;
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

  testWidgets('Tab walks the rail, then the workspace, without zigzagging',
      (WidgetTester tester) async {
    await open(tester);
    // Each stop: is it in the workspace or the rail?
    final List<bool> inWorkspace = <bool>[];
    for (int i = 0; i < 40; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final BuildContext? focused = FocusManager.instance.primaryFocus?.context;
      if (focused == null) continue;
      bool inside = false;
      focused.visitAncestorElements((Element element) {
        final Key? key = element.widget.key;
        if (key is ValueKey<String> && key.value == 'dv-studio-body-backups') {
          inside = true;
          return false;
        }
        return true;
      });
      inWorkspace.add(inside);
    }
    expect(inWorkspace, contains(true));
    expect(inWorkspace, contains(false));
    // One run of each before the cycle repeats: rail then workspace (or the
    // reverse), never back and forth by height.
    int switches = 0;
    for (int i = 1; i < inWorkspace.length; i++) {
      if (inWorkspace[i] != inWorkspace[i - 1]) switches++;
    }
    // Forty presses go round the screen at most twice: two switches a
    // round, and one more where the count stops mid-round.
    expect(switches, lessThanOrEqualTo(5), reason: '$inWorkspace');
  });

  testWidgets('on a phone the time a backup was taken is shown whole',
      (WidgetTester tester) async {
    // A time cut to "2026-12-28 0…" says nothing: which backup is which is
    // the column a person reads first. The other columns may scroll.
    await open(tester, size: const Size(390, 844));
    final Finder taken = find.text('2026-12-28 03:00 UTC');
    expect(taken, findsOneWidget);
    expect(tester.renderObject<RenderParagraph>(taken).didExceedMaxLines,
        isFalse);
  });

  testWidgets('on a phone a sideways scroll bar does not cover the last backup',
      (WidgetTester tester) async {
    // Too narrow for every column, the list scrolls sideways; its bar sits
    // under the rows, not over the last one.
    await open(tester, size: const Size(390, 844));
    final Finder sideways = find.ancestor(
      of: find.text('2026-12-28 03:00 UTC'),
      matching: find.byWidgetPredicate(
        (Widget widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal,
      ),
    );
    expect(sideways, findsOneWidget);
    final Rect view = tester.getRect(sideways);
    final Rect table = tester.getRect(
      find.descendant(of: sideways, matching: find.byType(Column)).first,
    );
    expect(view.bottom - table.bottom, greaterThanOrEqualTo(8));
  });
}
