// Studio's Data screen for a `@DVModel(workflow: true)` data model.
//
// The record editor of such a model does not save straight to the table: the
// server refuses that. It shows the record's workflow state, the actions the
// workflow allows -- save draft, submit for review, approve, schedule,
// publish, withdraw -- each enabled or refused with the server's reason, and
// the version history. The records listed are the workflow's documents, so a
// draft nobody published yet is there to open.
import 'dart:convert';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

typedef _Call = ({String method, String path, Object? body});

Map<String, Object?> _allowed(Set<String> allowed) => <String, Object?>{
      for (final String action in const <String>[
        'draft',
        'submit',
        'approve',
        'schedule',
        'publish',
        'withdraw',
      ])
        action: <String, Object?>{
          'allowed': allowed.contains(action),
          if (!allowed.contains(action)) 'reason': 'No $action here: rule.',
        },
    };

class _FakeServer {
  final List<_Call> calls = <_Call>[];
  String state = 'draft';
  String title = 'Launch';

  Map<String, Object?> detail() => <String, Object?>{
        'key': 'launch',
        'state': state,
        'live': state == 'published',
        'values': <String, Object?>{'id': 'launch', 'title': title},
        'versions': <Object?>[
          <String, Object?>{
            'id': 'Article:launch:1',
            'number': 1,
            'revision': 1,
            'state': state,
            'author': 'ada',
            'editors': <String>['ada'],
            if (state == 'scheduled') 'scheduledAt': '2026-12-30T09:00:00.000Z',
            'values': <String, Object?>{'id': 'launch', 'title': title},
          },
        ],
        'history': <Object?>[
          <String, Object?>{
            'version': 1,
            'to': 'draft',
            'actor': 'ada',
            'at': '2026-12-29T09:00:00.000Z',
          },
          if (state != 'draft')
            <String, Object?>{
              'version': 1,
              'from': 'draft',
              'to': state,
              'actor': 'grace',
              'at': '2026-12-29T09:05:00.000Z',
            },
        ],
        'people': <String, Object?>{'ada': 'ada@newsroom.test'},
        'actions': _allowed(switch (state) {
          'draft' => <String>{'draft', 'submit', 'withdraw'},
          'review' => <String>{'approve', 'withdraw'},
          'approved' => <String>{'draft', 'submit', 'schedule', 'publish', 'withdraw'},
          'scheduled' => <String>{'draft', 'publish', 'withdraw'},
          _ => <String>{'draft', 'withdraw'},
        }),
      };

  Future<DVStudioReply> call(String method, String path, {Object? body}) async {
    final Object? sent = body == null ? null : jsonDecode(jsonEncode(body));
    calls.add((method: method, path: path, body: sent));
    DVStudioReply reply(int status, Object? json) =>
        DVStudioReply(status, jsonDecode(jsonEncode(json)));
    if (method == 'GET' && path == 'api/models') {
      return reply(200, <String, Object?>{
        'models': <Object?>[
          <String, Object?>{
            'model': 'Article',
            'key': 'id',
            'workflow': true,
            'fields': <Object?>[
              <String, Object?>{'name': 'id', 'type': 'String'},
              <String, Object?>{'name': 'title', 'type': 'String'},
            ],
          },
        ],
      });
    }
    if (method == 'GET' && path == 'api/models/Article/workflow') {
      return reply(200, <String, Object?>{
        'documents': <Object?>[
          <String, Object?>{
            'key': 'launch',
            'state': state,
            'live': state == 'published',
            'values': <String, Object?>{'id': 'launch', 'title': title},
          },
        ],
      });
    }
    if (method == 'GET' && path == 'api/models/Article/workflow/launch') {
      return reply(200, detail());
    }
    if (method == 'POST' && path == 'api/models/Article/workflow/launch') {
      final Map<String, Object?> request = (sent! as Map).cast<String, Object?>();
      switch (request['action']) {
        case 'draft':
          title = '${(request['values']! as Map)['title'] ?? title}';
        case 'submit':
          state = 'review';
        case 'approve':
          state = 'approved';
        case 'schedule':
          state = 'scheduled';
        case 'publish':
          state = 'published';
        case 'withdraw':
          return reply(403, <String, Object?>{
            'error': 'refused',
            'message': 'You may not withdraw this Article.',
          });
      }
      return reply(200, detail());
    }
    if (method == 'POST' && path == 'api/models/Article/workflow') {
      return reply(201, <String, Object?>{
        ...detail(),
        'key': 'fresh',
        'values': <String, Object?>{
          'id': 'fresh',
          ...((sent! as Map)['values']! as Map).cast<String, Object?>(),
        },
      });
    }
    if (method == 'GET' && path == 'api/access') {
      return reply(200, <String, Object?>{'granted': true});
    }
    if (method == 'GET' && path == 'api/pages') {
      return reply(200, <String, Object?>{'pages': <Object?>[]});
    }
    return reply(404, <String, Object?>{'error': 'not_found'});
  }
}

void main() {
  late _FakeServer server;

  setUp(() {
    server = _FakeServer();
    DVPageStore.resetCache();
  });

  Future<void> openRecord(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(DVStudioApp(client: DVStudioClient(server.call)));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey<String>('dv-studio-section-models')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey<String>('dv-studio-record-launch')));
    await tester.pumpAndSettle();
  }

  Finder action(String name) =>
      find.byKey(ValueKey<String>('dv-studio-workflow-$name'));

  bool enabled(WidgetTester tester, String name) =>
      tester.widget<DVStudioControl>(action(name)).enabled;

  testWidgets('the records are the workflow\'s, with each one\'s state',
      (WidgetTester tester) async {
    await openRecord(tester);
    expect(
        server.calls.any((_Call c) =>
            c.method == 'GET' && c.path == 'api/models/Article/workflow'),
        isTrue);
    expect(
        server.calls.any((_Call c) => c.path == 'api/models/Article/records'),
        isFalse,
        reason: 'the table holds only what was published');
    expect(find.text('STATE'), findsWidgets);
  });

  testWidgets('a record shows its state, the workflow\'s actions and its '
      'history, and no plain save or delete', (WidgetTester tester) async {
    await openRecord(tester);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-workflow-state')),
        matching: find.text('Draft'),
      ),
      findsOneWidget,
    );
    for (final String name in const <String>[
      'draft',
      'submit',
      'approve',
      'schedule',
      'publish',
      'withdraw',
    ]) {
      expect(action(name), findsOneWidget, reason: name);
    }
    expect(tester.widget<DVStudioControl>(action('draft')).label, 'Save draft');
    expect(tester.widget<DVStudioControl>(action('submit')).label,
        'Submit for review');
    expect(enabled(tester, 'submit'), isTrue);
    expect(enabled(tester, 'publish'), isFalse);
    // The workflow's reason is on the screen, where a reader finds it.
    expect(find.textContaining('No publish here: rule.'), findsOneWidget);

    expect(find.byKey(const ValueKey<String>('dv-studio-record-save')),
        findsNothing);
    expect(find.byKey(const ValueKey<String>('dv-studio-record-delete')),
        findsNothing);

    expect(find.byKey(const ValueKey<String>('dv-studio-workflow-history')),
        findsOneWidget);
    expect(find.textContaining('Version 1'), findsWidgets);
    // People by their address, where the server knows it.
    expect(find.textContaining('by ada@newsroom.test'), findsWidgets);
  });

  testWidgets('each action is sent to the workflow, and the record follows',
      (WidgetTester tester) async {
    await openRecord(tester);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-field-title')),
        matching: find.byType(EditableText),
      ),
      'Launch day',
    );
    await tester.tap(action('draft'));
    await tester.pumpAndSettle();
    final _Call saved = server.calls.lastWhere((_Call c) => c.method == 'POST');
    expect(saved.path, 'api/models/Article/workflow/launch');
    expect((saved.body! as Map)['action'], 'draft');
    expect(((saved.body! as Map)['values']! as Map)['title'], 'Launch day');

    await tester.tap(action('submit'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-workflow-state')),
        matching: find.text('In review'),
      ),
      findsOneWidget,
    );
    await tester.tap(action('approve'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-workflow-at')),
        matching: find.byType(EditableText),
      ),
      '2026-12-30T09:00:00Z',
    );
    await tester.tap(action('schedule'));
    await tester.pumpAndSettle();
    final _Call scheduled =
        server.calls.lastWhere((_Call c) => c.method == 'POST');
    expect((scheduled.body! as Map)['action'], 'schedule');
    expect((scheduled.body! as Map)['at'], '2026-12-30T09:00:00.000Z');
    expect(find.textContaining('Scheduled'), findsWidgets);

    await tester.tap(action('publish'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-workflow-state')),
        matching: find.text('Published'),
      ),
      findsOneWidget,
    );

    // A refusal from the server is shown, not swallowed.
    await tester.tap(action('withdraw'));
    await tester.pumpAndSettle();
    expect(find.text('You may not withdraw this Article.'), findsOneWidget);
  });

  testWidgets('a new record of a workflow model starts as a draft',
      (WidgetTester tester) async {
    await openRecord(tester);
    await tester
        .tap(find.byKey(const ValueKey<String>('dv-studio-record-new')));
    await tester.pumpAndSettle();
    expect(action('submit'), findsNothing,
        reason: 'nothing to submit before the first draft');
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-field-title')),
        matching: find.byType(EditableText),
      ),
      'Fresh',
    );
    await tester.tap(action('draft'));
    await tester.pumpAndSettle();
    final _Call created = server.calls.lastWhere((_Call c) => c.method == 'POST');
    expect(created.path, 'api/models/Article/workflow');
    expect((created.body! as Map)['action'], 'draft');
    expect(((created.body! as Map)['values']! as Map)['title'], 'Fresh');
  });
}
