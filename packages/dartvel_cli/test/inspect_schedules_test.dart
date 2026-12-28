// `dartvel inspect schedules`: every @DVBackendCron and @DVClientCron the
// application runs, where it runs, and when it runs next (Laravel's
// `schedule:list`).
//
// The list is read through BackendGenerator.cronSchedules, the reading the
// generated server registers from, so a schedule this shows is one that runs
// and a schedule it leaves out is one that does not. The quiet failure worth
// a test is a next run computed in the wrong zone: the server ticks on its
// own clock, so an hour off reads as plausible and is wrong all day.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_cli/src/commands/inspect_command.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<String> inspect(List<String> args, Directory root, DateTime now) async {
  final StringBuffer out = StringBuffer();
  await runZoned(
    () async {
      final CommandRunner<void> runner = CommandRunner<void>('dartvel', 'test')
        ..addCommand(InspectCommand(root: root.path, clock: () => now));
      await runner.run(<String>['inspect', ...args]);
    },
    zoneSpecification: ZoneSpecification(
      print: (Zone _, ZoneDelegate __, Zone ___, String line) => out.writeln(line),
    ),
  );
  return out.toString();
}

Directory project(Map<String, String> files) {
  final Directory root = Directory.systemTemp.createTempSync('dartvel_schedules_');
  addTearDown(() => root.deleteSync(recursive: true));
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('name: cron_app\n');
  for (final MapEntry<String, String> entry in files.entries) {
    final File file = File(p.join(root.path, entry.key));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(entry.value);
  }
  return root;
}

const String _digest = '''
import 'package:dartvel_core/dartvel.dart';

@DVBackendCron('0 3 * * *', catchUp: false)
Future<void> sendNightlyDigest() async {}
''';

const String _refresh = '''
import 'package:dartvel_core/dartvel.dart';

@DVClientCron('*/5 * * * *')
void refreshDashboard() {}
''';

void main() {
  final DateTime now = DateTime.utc(2026, 12, 24, 16, 2, 30);

  test('lists each schedule with where it runs and its next run', () async {
    final Directory root = project(<String, String>{
      'lib/backend/functions/digest.dart': _digest,
      'lib/pages/refresh.dart': _refresh,
    });

    final String out = await inspect(<String>['schedules'], root, now);
    final List<String> lines = out.trim().split('\n');

    final String digest = lines.singleWhere((String l) => l.contains('sendNightlyDigest'));
    expect(digest, contains('0 3 * * *'));
    expect(digest, contains('server'));
    expect(digest, contains('next 2026-12-25 03:00 UTC'));
    expect(digest, contains('catch-up off'));
    expect(digest, contains('lib/backend/functions/digest.dart'));

    final String refresh = lines.singleWhere((String l) => l.contains('refreshDashboard'));
    expect(refresh, contains('app'));
    expect(refresh, contains('next 2026-12-24 16:05 UTC'));
    expect(refresh, contains('catch-up default'));
  });

  test('--json carries the same, with the next run as ISO 8601', () async {
    final Directory root = project(<String, String>{
      'lib/backend/functions/digest.dart': _digest,
    });

    final List<Object?> json =
        jsonDecode(await inspect(<String>['schedules', '--json'], root, now)) as List<Object?>;

    expect(json, <Object?>[
      <String, Object?>{
        'name': 'sendNightlyDigest',
        'cron': '0 3 * * *',
        'runsOn': 'server',
        'catchUp': false,
        'nextRun': '2026-12-25T03:00:00.000Z',
        'file': 'lib/backend/functions/digest.dart',
      },
    ]);
  });

  test('a schedule that can never occur says so instead of a date', () async {
    final Directory root = project(<String, String>{
      'lib/backend/functions/never.dart': '''
import 'package:dartvel_core/dartvel.dart';

@DVBackendCron('0 0 31 2 *')
Future<void> onTheThirtyFirstOfFebruary() async {}
''',
    });

    final String out = await inspect(<String>['schedules'], root, now);
    expect(out, contains('never'));
    expect(out, isNot(contains('next 2')));
  });

  test('no schedules is said, not printed as an empty list', () async {
    final Directory root = project(<String, String>{});
    final String out = await inspect(<String>['schedules'], root, now);
    expect(out.trim(), 'No @DVBackendCron or @DVClientCron schedules found.');
  });
}
