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
        'requestChanges',
        'cancelSchedule',
        'preview',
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
  String? note;

  /// A field the stored version lacks that its model cannot do without:
  /// every step toward live is refused until it is filled in.
  String? lacking;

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
        'people': <String, Object?>{'ada': 'ada@newsroom.test', 'grace': 'grace@newsroom.test'},
        'diff': <Object?>[
          if (title != 'Launch')
            <String, Object?>{'field': 'title', 'before': 'Launch', 'after': title},
        ],
        'diffAgainst': 'published',
        'note': note == null
            ? null
            : <String, Object?>{'text': note, 'by': 'grace', 'byName': 'grace@newsroom.test'},
        'reviewers': <Object?>[
          <String, Object?>{'id': 'grace', 'email': 'grace@newsroom.test'},
          <String, Object?>{'id': 'linus'},
        ],
        'actions': _allowed(switch (state) {
          'draft' => <String>{'draft', 'submit', 'withdraw', 'preview'},
          'review' => <String>{'approve', 'requestChanges', 'withdraw', 'preview'},
          'approved' => <String>{'draft', 'submit', 'schedule', 'publish', 'withdraw', 'preview'},
          'scheduled' => <String>{'draft', 'publish', 'withdraw', 'cancelSchedule', 'preview'},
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
          if ((request['values']! as Map)['title'] == '') {
            return reply(400, <String, Object?>{
              'error': 'bad_values',
              'message': 'Give the article a title.',
              'fields': <String, Object?>{'title': 'Give the article a title.'},
            });
          }
          title = '${(request['values']! as Map)['title'] ?? title}';
        case 'submit':
          if (lacking case final String field) {
            return reply(400, <String, Object?>{
              'error': 'bad_values',
              'message': '${field[0].toUpperCase()}${field.substring(1)} cannot be empty.',
              'fields': <String, Object?>{field: '${field[0].toUpperCase()}${field.substring(1)} cannot be empty.'},
            });
          }
          state = 'review';
          note = null;
        case 'requestChanges':
          state = 'draft';
          note = '${request['note']}';
        case 'cancelSchedule':
          state = 'approved';
        case 'preview':
          return reply(200, <String, Object?>{
            ...detail(),
            'preview': <String, Object?>{
              'url': '/articles/launch?dv_record_preview=signed',
              'expiresAt': '2026-12-29T10:00:00.000Z',
            },
          });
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
  late List<String> opened;

  setUp(() {
    server = _FakeServer();
    opened = <String>[];
    DVPageStore.resetCache();
  });

  Future<void> openRecord(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(DVStudioApp(
      client: DVStudioClient(server.call),
      openInNewTab: opened.add,
    ));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey<String>('dv-studio-section-models')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey<String>('dv-studio-record-launch')));
    await tester.pumpAndSettle();
  }

  /// Picks [date] (as typed into the date picker's own field) at the
  /// picker's suggested 09:00, with the keyboard-friendly text entry.
  Future<void> pickScheduleAt(WidgetTester tester, String date) async {
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-workflow-at')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, date);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    // The time, as suggested.
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  Future<void> moveTo(WidgetTester tester, String state) async {
    server.state = state;
    await openRecord(tester);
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

    await pickScheduleAt(tester, '12/30/2026');
    await tester.tap(action('schedule'));
    await tester.pumpAndSettle();
    final _Call scheduled =
        server.calls.lastWhere((_Call c) => c.method == 'POST');
    expect((scheduled.body! as Map)['action'], 'schedule');
    // Nine in the morning where the person is, sent as the moment it is.
    expect((scheduled.body! as Map)['at'],
        DateTime(2026, 12, 30, 9).toUtc().toIso8601String());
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

  testWidgets('the State column comes first, so a narrow screen shows it',
      (WidgetTester tester) async {
    await openRecord(tester);
    final Finder headers = find.byKey(const ValueKey<String>('dv-studio-table-header-0'));
    expect(
      find.descendant(of: headers, matching: find.text('STATE')),
      findsOneWidget,
    );
  });

  testWidgets('a draft shows what it changes from the published record, '
      'field by field, readable as a sentence', (WidgetTester tester) async {
    server.title = 'Launch day';
    await openRecord(tester);
    final Finder diff = find.byKey(const ValueKey<String>('dv-studio-workflow-diff'));
    expect(diff, findsOneWidget);
    expect(find.descendant(of: diff, matching: find.text('Changes from the published version')),
        findsOneWidget);
    expect(find.descendant(of: diff, matching: find.textContaining('Launch day')), findsWidgets);
    expect(
      find.bySemanticsLabel('Title: was "Launch", now "Launch day"'),
      findsOneWidget,
    );
  });

  testWidgets('the author picks a reviewer from the team', (WidgetTester tester) async {
    await openRecord(tester);
    // A control a keyboard and a screen reader reach: focusable, a button,
    // named with what it picks and what is picked.
    expect(
      tester.getSemantics(find.byKey(const ValueKey<String>('dv-studio-workflow-reviewer'))),
      containsSemantics(
        isFocusable: true,
        isButton: true,
        label: 'Reviewer: Anyone on the team',
        hasTapAction: true,
      ),
    );
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-workflow-reviewer')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('grace@newsroom.test').last);
    await tester.pumpAndSettle();
    await tester.tap(action('submit'));
    await tester.pumpAndSettle();
    final _Call submitted = server.calls.lastWhere((_Call c) => c.method == 'POST');
    expect((submitted.body! as Map)['action'], 'submit');
    expect((submitted.body! as Map)['reviewer'], 'grace');
  });

  testWidgets('a reviewer requests changes with a note, which the author then '
      'reads on the record', (WidgetTester tester) async {
    await moveTo(tester, 'review');
    expect(action('requestChanges'), findsOneWidget);
    expect(tester.widget<DVStudioControl>(action('requestChanges')).label,
        'Request changes');
    // Without a note nothing is sent: the author would not know what to do.
    await tester.tap(action('requestChanges'));
    await tester.pumpAndSettle();
    expect(server.calls.where((_Call c) => c.method == 'POST'), isEmpty);
    expect(find.textContaining('Say what should change'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-workflow-note-input')),
        matching: find.byType(EditableText),
      ),
      'Say when it launches.',
    );
    await tester.tap(action('requestChanges'));
    await tester.pumpAndSettle();
    final _Call sent = server.calls.lastWhere((_Call c) => c.method == 'POST');
    expect((sent.body! as Map)['action'], 'requestChanges');
    expect((sent.body! as Map)['note'], 'Say when it launches.');

    final Finder note = find.byKey(const ValueKey<String>('dv-studio-workflow-note'));
    expect(find.descendant(of: note, matching: find.textContaining('grace@newsroom.test')),
        findsOneWidget);
    expect(find.descendant(of: note, matching: find.text('Say when it launches.')),
        findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-workflow-state')),
        matching: find.text('Draft'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a scheduled record\'s schedule is cancelled', (WidgetTester tester) async {
    await moveTo(tester, 'scheduled');
    expect(tester.widget<DVStudioControl>(action('cancelSchedule')).label,
        'Cancel schedule');
    await tester.tap(action('cancelSchedule'));
    await tester.pumpAndSettle();
    final _Call sent = server.calls.lastWhere((_Call c) => c.method == 'POST');
    expect((sent.body! as Map)['action'], 'cancelSchedule');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-workflow-state')),
        matching: find.text('Approved'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Preview opens the record\'s page with the draft in a new tab',
      (WidgetTester tester) async {
    await openRecord(tester);
    await tester.tap(action('preview'));
    await tester.pumpAndSettle();
    final _Call sent = server.calls.lastWhere((_Call c) => c.method == 'POST');
    expect((sent.body! as Map)['action'], 'preview');
    expect(opened, <String>['/articles/launch?dv_record_preview=signed']);
    expect(find.textContaining('/articles/launch?dv_record_preview=signed'), findsOneWidget);
  });

  testWidgets('the schedule is picked, not typed, and says which time zone '
      'it is in', (WidgetTester tester) async {
    await moveTo(tester, 'approved');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-workflow-at')),
        matching: find.byType(EditableText),
      ),
      findsNothing,
    );
    final Duration offset = DateTime(2026, 12, 30, 9).timeZoneOffset;
    final String sign = offset.isNegative ? '-' : '+';
    final String hours = offset.inHours.abs().toString().padLeft(2, '0');
    final String minutes = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    expect(find.textContaining('UTC$sign$hours:$minutes'), findsWidgets);
    await pickScheduleAt(tester, '12/30/2026');
    expect(find.textContaining('30 Dec 2026'), findsWidgets);
    expect(find.textContaining('09:00'), findsWidgets);
  });

  testWidgets('a draft the model refuses says why where it is seen: beside the '
      'buttons, read out, and under the field', (WidgetTester tester) async {
    await openRecord(tester);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-field-title')),
        matching: find.byType(EditableText),
      ),
      '',
    );
    await tester.tap(action('draft'));
    await tester.pumpAndSettle();
    // Beside the buttons that were pressed, not at the end of a long form.
    final Finder problem = find.byKey(const ValueKey<String>('dv-studio-form-problem'));
    expect(find.descendant(of: problem, matching: find.text('Give the article a title.')),
        findsOneWidget);
    expect(
      tester.getSemantics(find
          .descendant(of: problem, matching: find.byType(Semantics))
          .first),
      matchesSemantics(isLiveRegion: true, label: 'Give the article a title.'),
    );
    // And under the field it is about.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-field-title-problem')),
        matching: find.text('Give the article a title.'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a version lacking a field its model cannot do without is '
      'refused at submit, said beside the buttons and under the field',
      (WidgetTester tester) async {
    server.lacking = 'title';
    await openRecord(tester);
    await tester.tap(action('submit'));
    await tester.pumpAndSettle();
    final Finder problem = find.byKey(const ValueKey<String>('dv-studio-form-problem'));
    expect(find.descendant(of: problem, matching: find.text('Title cannot be empty.')),
        findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('dv-studio-field-title-problem')),
        matching: find.text('Title cannot be empty.'),
      ),
      findsOneWidget,
    );
    expect(server.state, 'draft', reason: 'nothing moved on');
  });
}

