// `dartvel deploy --watch`: an edit to the project sets off one build and
// deploy; what the build itself writes, and a save that changes nothing, set
// off none; edits made while a deploy runs are deployed once, right after.
import 'dart:async';
import 'dart:io';

import 'package:dartvel_cli/src/deploy/deploy_watch.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_deploy_watch_');
    File(p.join(root.path, 'lib', 'pages', 'index.dart'))
      ..createSync(recursive: true)
      ..writeAsStringSync('// page');
    File(p.join(root.path, 'lib', 'dartvel_client', 'routes.g.dart'))
      ..createSync(recursive: true)
      ..writeAsStringSync('// generated');
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('name: app\n');
    addTearDown(() => root.deleteSync(recursive: true));
  });

  group('what counts as an edit', () {
    test('the build\'s own output and the generated client do not', () {
      final DVDeployWatchFilter filter = DVDeployWatchFilter(root.path, useGit: false);
      expect(filter.ignores('lib/pages/index.dart'), isFalse);
      expect(filter.ignores('pubspec.yaml'), isFalse);
      expect(filter.ignores('assets/logo.png'), isFalse);
      for (final String written in <String>[
        'build/server',
        '.dart_tool/dartvel/inputs/flutter-web.json',
        '.dartvel/dev-deploy/server.log',
        '.git/index',
        'lib/dartvel_client/routes.g.dart',
        'lib/models/note.g.dart',
        'android/app/build.gradle',
        // The static-path resolver's entry, written and deleted by every build
        // of an app with model pages.
        'test/dartvel_generated/resolve_static_paths_test.dart',
      ]) {
        expect(filter.ignores(written), isTrue, reason: written);
      }
    });

    test('in a git checkout, what the project ignores is ignored too', () {
      if (Process.runSync('git', <String>['--version']).exitCode != 0) return;
      Process.runSync('git', <String>['init', '-q'], workingDirectory: root.path);
      File(p.join(root.path, '.gitignore')).writeAsStringSync('web/\n*.log\n');
      final DVDeployWatchFilter filter = DVDeployWatchFilter(root.path);
      expect(filter.ignores('web/index.html'), isTrue);
      expect(filter.ignores('notes.log'), isTrue);
      expect(filter.ignores('lib/pages/index.dart'), isFalse);
    });
  });

  group('the loop', () {
    late List<List<String>> cycles;
    late Completer<void> stop;
    late Future<void> running;
    Completer<void>? holdCycle;

    Future<void> start() async {
      cycles = <List<String>>[];
      stop = Completer<void>();
      final DVDeployWatch watch = DVDeployWatch(
        root: root.path,
        filter: DVDeployWatchFilter(root.path, useGit: false),
        debounce: const Duration(milliseconds: 150),
        cycle: (List<String> changed) async {
          cycles.add(changed);
          await holdCycle?.future;
        },
      );
      running = watch.run(until: stop.future);
      await watch.ready;
    }

    tearDown(() async {
      holdCycle?.complete();
      holdCycle = null;
      if (!stop.isCompleted) stop.complete();
      await running;
    });

    Future<void> settle([int ms = 1200]) => Future<void>.delayed(Duration(milliseconds: ms));

    test('the first deploy runs once the watcher listens, so an edit during it is deployed after it', () async {
      cycles = <List<String>>[];
      stop = Completer<void>();
      final Completer<void> firstStarted = Completer<void>();
      final Completer<void> releaseFirst = Completer<void>();
      final DVDeployWatch watch = DVDeployWatch(
        root: root.path,
        filter: DVDeployWatchFilter(root.path, useGit: false),
        debounce: const Duration(milliseconds: 150),
        deployFirst: true,
        cycle: (List<String> changed) async {
          cycles.add(changed);
          if (!firstStarted.isCompleted) {
            firstStarted.complete();
            await releaseFirst.future;
          }
        },
      );
      running = watch.run(until: stop.future);
      await firstStarted.future;
      // Saved while the first build runs: the 25 December bench edited the
      // backend in that window and the watcher, started after the first
      // deploy, never saw it.
      File(p.join(root.path, 'lib', 'pages', 'index.dart')).writeAsStringSync('// page, edited during the first deploy');
      await settle();
      releaseFirst.complete();
      await settle();
      expect(cycles, <List<String>>[
        <String>[],
        <String>['lib/pages/index.dart'],
      ]);
    });

    test('an edit sets off one cycle naming the file', () async {
      await start();
      File(p.join(root.path, 'lib', 'pages', 'index.dart')).writeAsStringSync('// page, edited');
      await settle();
      expect(cycles, <List<String>>[
        <String>['lib/pages/index.dart'],
      ]);
    });

    test('a save with the same bytes, and the build writing its output, set off nothing', () async {
      await start();
      File(p.join(root.path, 'lib', 'pages', 'index.dart')).writeAsStringSync('// page');
      File(p.join(root.path, 'build', 'server'))
        ..createSync(recursive: true)
        ..writeAsStringSync('binary');
      File(p.join(root.path, 'lib', 'dartvel_client', 'routes.g.dart')).writeAsStringSync('// generated again');
      await settle();
      expect(cycles, isEmpty);
    });

    test('edits during a cycle are deployed once, after it', () async {
      holdCycle = Completer<void>();
      await start();
      File(p.join(root.path, 'lib', 'pages', 'index.dart')).writeAsStringSync('// one');
      await settle();
      expect(cycles, hasLength(1));
      File(p.join(root.path, 'lib', 'pages', 'index.dart')).writeAsStringSync('// two');
      File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('name: app\nversion: 2.0.0\n');
      await settle();
      expect(cycles, hasLength(1), reason: 'never two deploys at once');
      holdCycle!.complete();
      holdCycle = null;
      await settle();
      expect(cycles, hasLength(2));
      expect(cycles[1], <String>['lib/pages/index.dart', 'pubspec.yaml']);
    });
  });
}
