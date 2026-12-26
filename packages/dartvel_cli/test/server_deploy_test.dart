// `dartvel deploy` to a server: a web-server binary installed as a release
// beside the earlier ones, switched in, restarted and checked, on this
// machine or on a host reached over ssh. The same steps for a development
// deploy and a production one; only the configuration differs.
import 'dart:io';

import 'package:dartvel_cli/src/build/build_changes.dart';
import 'package:dartvel_cli/src/deploy/server_deploy.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('configuration', () {
    test('a development deploy needs no configuration: this machine, in the project', () {
      final DVServerDeployTarget target =
          dvServerDeployTarget(const <Object?, Object?>{}, dev: true, projectRoot: '/work/shop');
      expect(target.root, '/work/shop/.dartvel/dev-deploy');
      expect(target.host, isNull);
      expect(target.port, 8088);
      expect(target.url, Uri.parse('http://127.0.0.1:8088'));
      expect(target.environment, 'development');
      expect(target.restart, isNull, reason: 'Dartvel runs the binary itself');
      expect(target.keep, 2);
    });

    test('a production deploy names where its releases go', () {
      expect(
        () => dvServerDeployTarget(const <Object?, Object?>{}, dev: false, projectRoot: '/work/shop'),
        throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message',
            contains('dartvel.deploy.server.root'))),
      );
      final DVServerDeployTarget target = dvServerDeployTarget(<Object?, Object?>{
        'deploy': <Object?, Object?>{
          'server': <Object?, Object?>{
            'root': '/srv/shop',
            'host': 'deploy@shop.example',
            'sshPort': 47801,
            'url': 'https://shop.example',
            'health': '/api/health',
            'restart': 'sudo systemctl restart shop',
            'keep': 3,
          },
        },
      }, dev: false, projectRoot: '/work/shop');
      expect(target.root, '/srv/shop');
      expect(target.host, 'deploy@shop.example');
      expect(target.sshPort, 47801);
      expect(target.url, Uri.parse('https://shop.example'));
      expect(target.health, '/api/health');
      expect(target.restart, 'sudo systemctl restart shop');
      expect(target.keep, 3);
      expect(target.environment, 'production');
    });

    test('a host without a url is refused: 127.0.0.1 there is not 127.0.0.1 here', () {
      expect(
        () => dvServerDeployTarget(<Object?, Object?>{
          'deploy': <Object?, Object?>{
            'dev': <Object?, Object?>{'host': 'me@dev.example'},
          },
        }, dev: true, projectRoot: '/work/shop'),
        throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message',
            contains('dartvel.deploy.dev.url'))),
      );
    });

    test('a relative root is the project\'s; values of the wrong kind are refused', () {
      expect(
        dvServerDeployTarget(<Object?, Object?>{
          'deploy': <Object?, Object?>{
            'dev': <Object?, Object?>{'root': 'out/dev', 'port': 9001},
          },
        }, dev: true, projectRoot: '/work/shop').root,
        '/work/shop/out/dev',
      );
      expect(
        () => dvServerDeployTarget(<Object?, Object?>{
          'deploy': <Object?, Object?>{
            'dev': <Object?, Object?>{'port': 'eighty'},
          },
        }, dev: true, projectRoot: '/work/shop'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => dvServerDeployTarget(<Object?, Object?>{
          'deploy': <Object?, Object?>{
            'dev': <Object?, Object?>{'keep': 0},
          },
        }, dev: true, projectRoot: '/work/shop'),
        throwsA(isA<FormatException>()),
        reason: 'the live release is always kept',
      );
    });
  });

  group('the build report', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('dv_report_');
      addTearDown(() => dir.deleteSync(recursive: true));
    });

    test('carries the profile, so a development binary is never shipped as production', () {
      final File file = File(p.join(dir.path, dvBuildChangesFile));
      dvWriteBuildChanges(file,
          stages: const <String, DVStageReport>{},
          routes: const DVRouteChanges(changed: <String>['/', '/about'], unchanged: 3, all: false),
          profile: 'development');
      final DVBuildChangesReport report = DVBuildChangesReport.read(file)!;
      expect(report.profile, 'development');
      expect(report.routes!.changed, <String>['/', '/about']);
      expect(report.routes!.all, isFalse);
      expect(DVBuildChangesReport.read(File(p.join(dir.path, 'none.json'))), isNull);
    });

    test('a report written before profiles were recorded reads as release', () {
      final File file = File(p.join(dir.path, dvBuildChangesFile))
        ..writeAsStringSync('{"stages": {}, "routes": {"all": true, "changed": ["/"], "unchanged": 0}}');
      expect(DVBuildChangesReport.read(file)!.profile, 'release');
    });
  });

  group('deploying on this machine', () {
    late Directory dir;
    late HttpServer app;
    late List<Uri> probed;
    late int status;
    final List<int> started = <int>[];

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('dv_server_deploy_');
      probed = <Uri>[];
      status = 200;
      app = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      app.listen((HttpRequest request) {
        request.response
          ..statusCode = status
          ..close();
      });
      addTearDown(() async {
        await app.close(force: true);
        for (final File pid in dir
            .listSync(recursive: true)
            .whereType<File>()
            .where((File f) => p.basename(f.path) == 'server.pid')) {
          final int? id = int.tryParse(pid.readAsStringSync().trim());
          if (id != null) started.add(id);
        }
        for (final int id in started) {
          Process.killPid(id);
        }
        started.clear();
        dir.deleteSync(recursive: true);
      });
    });

    /// A stand-in for a server binary: records how it was started and runs
    /// until it is stopped.
    File binary(String marker) => File(p.join(dir.path, 'build', 'server'))
      ..createSync(recursive: true)
      ..writeAsStringSync('#!/bin/sh\n'
          '# $marker\n'
          'echo "\$DARTVEL_PORT \$DARTVEL_ENVIRONMENT \$DARTVEL_DATA_DIR" > "\$DARTVEL_DATA_DIR/started-\$\$"\n'
          'trap "exit 0" TERM\n'
          'while true; do sleep 0.1; done\n');

    DVServerDeployTarget target({String? restart, int keep = 2, String environment = 'development'}) =>
        DVServerDeployTarget(
          name: 'dev',
          root: p.join(dir.path, 'deploy'),
          port: 8123,
          url: Uri.parse('http://127.0.0.1:${app.port}'),
          health: '/api/health',
          restart: restart,
          keep: keep,
          environment: environment,
        );

    DVServerDeployer deployer(DVServerDeployTarget target, {int counter = 0}) {
      int tick = counter;
      return DVServerDeployer(
        target,
        out: (_) {},
        probe: (Uri uri) async {
          probed.add(uri);
          final HttpClient client = HttpClient();
          try {
            final HttpClientRequest request = await client.getUrl(uri);
            final HttpClientResponse response = await request.close();
            await response.drain<void>();
            return response.statusCode;
          } on SocketException {
            return null;
          } finally {
            client.close(force: true);
          }
        },
        healthTimeout: const Duration(seconds: 5),
        clock: () => DateTime.utc(2026, 12, 25, 9, 0, tick++),
      );
    }

    List<String> releases() =>
        Directory(p.join(dir.path, 'deploy', 'releases')).listSync().map((FileSystemEntity e) => p.basename(e.path)).toList()
          ..sort();

    String live() => p.basename(Link(p.join(dir.path, 'deploy', 'current')).targetSync());

    Future<List<String>> startedLines() async {
      // The process writes its line as it starts, a moment after it is
      // spawned.
      final Directory data = Directory(p.join(dir.path, 'deploy', 'data'));
      for (int i = 0; i < 50; i++) {
        final List<File> files = data.existsSync()
            ? data.listSync().whereType<File>().where((File f) => p.basename(f.path).startsWith('started-')).toList()
            : <File>[];
        if (files.isNotEmpty && files.every((File f) => f.lengthSync() > 0)) {
          return <String>[for (final File f in files) f.readAsStringSync().trim()];
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      return const <String>[];
    }

    test('installs a release, points current at it, starts it and checks it answers', () async {
      final DVServerDeployResult result = await deployer(target()).deploy(binary('v1'));
      expect(result.ok, isTrue, reason: result.problem);
      expect(result.unchanged, isFalse);
      expect(releases(), <String>['20261225090000000']);
      expect(live(), '20261225090000000');
      final File installed = File(p.join(dir.path, 'deploy', 'current', 'server'));
      expect(installed.readAsStringSync(), contains('# v1'));
      expect(File(p.join(dir.path, 'deploy', 'current', 'server.sha256')).readAsStringSync().trim(), hasLength(64));
      expect(await startedLines(), <String>['8123 development ${p.join(dir.path, 'deploy', 'data')}']);
      expect(probed.map((Uri u) => u.path), contains('/api/health'));
    });

    test('the same binary again is not installed or restarted', () async {
      await deployer(target()).deploy(binary('v1'));
      final String pid = File(p.join(dir.path, 'deploy', 'server.pid')).readAsStringSync();
      final DVServerDeployResult again = await deployer(target(), counter: 10).deploy(binary('v1'));
      expect(again.ok, isTrue);
      expect(again.unchanged, isTrue);
      expect(releases(), hasLength(1));
      expect(File(p.join(dir.path, 'deploy', 'server.pid')).readAsStringSync(), pid);
    });

    test('a new binary stops the running one by its pid and starts the new release', () async {
      await deployer(target()).deploy(binary('v1'));
      final int first = int.parse(File(p.join(dir.path, 'deploy', 'server.pid')).readAsStringSync().trim());
      final DVServerDeployResult second = await deployer(target(), counter: 10).deploy(binary('v2'));
      expect(second.ok, isTrue, reason: second.problem);
      expect(live(), '20261225090010000');
      final int now = int.parse(File(p.join(dir.path, 'deploy', 'server.pid')).readAsStringSync().trim());
      expect(now, isNot(first));
      expect(Process.runSync('kill', <String>['-0', '$first']).exitCode, isNot(0), reason: 'the old process is gone');
      expect(Process.runSync('kill', <String>['-0', '$now']).exitCode, 0, reason: 'the new one runs');
    });

    test('a pid file naming somebody else\'s process is left alone', () async {
      final Process stranger = await Process.start('sleep', <String>['30']);
      started.add(stranger.pid);
      Directory(p.join(dir.path, 'deploy')).createSync(recursive: true);
      File(p.join(dir.path, 'deploy', 'server.pid')).writeAsStringSync('${stranger.pid}\n');
      final DVServerDeployResult result = await deployer(target()).deploy(binary('v1'));
      expect(result.ok, isTrue, reason: result.problem);
      expect(Process.runSync('kill', <String>['-0', '${stranger.pid}']).exitCode, 0,
          reason: 'a pid reused after a reboot is not ours to stop');
    });

    test('keeps the newest releases and never the live one\'s neighbours beyond keep', () async {
      for (int i = 0; i < 4; i++) {
        final DVServerDeployResult result = await deployer(target(), counter: i * 10).deploy(binary('v$i'));
        expect(result.ok, isTrue, reason: result.problem);
      }
      expect(releases(), <String>['20261225090020000', '20261225090030000']);
      expect(live(), '20261225090030000');
    });

    test('a restart command replaces running the binary', () async {
      final File ran = File(p.join(dir.path, 'restarted'));
      final DVServerDeployResult result =
          await deployer(target(restart: 'echo restarted > ${ran.path}')).deploy(binary('v1'));
      expect(result.ok, isTrue, reason: result.problem);
      expect(ran.readAsStringSync().trim(), 'restarted');
      expect(File(p.join(dir.path, 'deploy', 'server.pid')).existsSync(), isFalse);
    });

    test('a release that does not answer fails the deploy and stays live (fix forward)', () async {
      status = 503;
      final DVServerDeployResult result = await DVServerDeployer(
        target(),
        out: (_) {},
        healthTimeout: const Duration(milliseconds: 600),
        clock: () => DateTime.utc(2026, 12, 25, 9),
        probe: (Uri uri) async => 503,
      ).deploy(binary('v1'));
      expect(result.ok, isFalse);
      expect(result.problem, contains('/api/health'));
      expect(live(), '20261225090000000');
    });

    test('a binary that exits at once fails the deploy even when something else answers on its port', () async {
      // The health check alone would pass: an old process (here the test's
      // own server) still answers, while the release just started is gone.
      final File crashing = File(p.join(dir.path, 'build', 'server'))
        ..createSync(recursive: true)
        ..writeAsStringSync('#!/bin/sh\necho "address in use" >&2\nexit 1\n');
      final DVServerDeployResult result = await deployer(target()).deploy(crashing);
      expect(result.ok, isFalse);
      expect(result.problem, contains('server.log'));
    });

    test('checks the routes the build report says changed, and only those', () async {
      final DVServerDeployResult result = await deployer(target()).deploy(
        binary('v1'),
        changes: const DVBuildChangesReport(
          profile: 'development',
          routes: DVRouteChanges(changed: <String>['/', '/blog/:slug', '/about'], unchanged: 5, all: false),
        ),
      );
      expect(result.ok, isTrue, reason: result.problem);
      expect(result.checkedRoutes, <String>['/', '/about'], reason: 'a route with a parameter has no one address');
      expect(probed.map((Uri u) => u.path), containsAll(<String>['/', '/about']));
    });

    test('a changed route that fails on the server fails the deploy', () async {
      final DVServerDeployResult result = await DVServerDeployer(
        target(),
        out: (_) {},
        healthTimeout: const Duration(seconds: 2),
        clock: () => DateTime.utc(2026, 12, 25, 9),
        probe: (Uri uri) async => uri.path == '/broken' ? 500 : 200,
      ).deploy(
        binary('v1'),
        changes: const DVBuildChangesReport(
          profile: 'release',
          routes: DVRouteChanges(changed: <String>['/broken'], unchanged: 0, all: false),
        ),
      );
      expect(result.ok, isFalse);
      expect(result.problem, contains('/broken'));
    });

    test('production refuses a development build', () async {
      final DVServerDeployResult result = await deployer(target(environment: 'production')).deploy(
        binary('v1'),
        changes: const DVBuildChangesReport(profile: 'development'),
      );
      expect(result.ok, isFalse);
      expect(result.problem, contains('development build'));
      expect(Directory(p.join(dir.path, 'deploy', 'releases')).existsSync(), isFalse);
    });
  });

  group('deploying to a host over ssh', () {
    test('runs each step there, and sends only the bytes that changed when rsync is here', () async {
      final Directory dir = Directory.systemTemp.createTempSync('dv_ssh_deploy_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File binary = File(p.join(dir.path, 'server'))..writeAsStringSync('binary');
      final List<List<String>> calls = <List<String>>[];
      final DVDeployHost host = DVSshHost(
        'deploy@shop.example',
        port: 47801,
        hasRsync: true,
        run: (String executable, List<String> arguments) async {
          calls.add(<String>[executable, ...arguments]);
          final String script = arguments.isEmpty ? '' : arguments.last;
          if (script.contains('server.sha256') && script.startsWith('cat')) return ProcessResult(0, 1, '', 'none');
          if (script.startsWith('ls')) return ProcessResult(0, 0, '20261225090000000\n', '');
          return ProcessResult(0, 0, '', '');
        },
      );
      final DVServerDeployResult result = await DVServerDeployer(
        DVServerDeployTarget(
          name: 'server',
          root: '/srv/shop',
          host: 'deploy@shop.example',
          sshPort: 47801,
          port: 8080,
          url: Uri.parse('https://shop.example'),
          health: '/',
          restart: 'sudo systemctl restart shop',
          keep: 5,
          environment: 'production',
        ),
        host: host,
        out: (_) {},
        probe: (Uri uri) async => 200,
        clock: () => DateTime.utc(2026, 12, 25, 9),
      ).deploy(binary);
      expect(result.ok, isTrue, reason: result.problem);
      final List<String> ssh = <String>[
        for (final List<String> call in calls)
          if (call.first == 'ssh') call.last,
      ];
      expect(calls.where((List<String> c) => c.first == 'ssh').every((List<String> c) =>
          c.sublist(1, 6).join(' ') == '-p 47801 -o BatchMode=yes deploy@shop.example'), isTrue);
      expect(ssh.any((String s) => s.contains("cp '/srv/shop/current/server' '/srv/shop/releases/20261225090000000/server.part'")), isTrue,
          reason: 'the new release starts as a copy of the live binary, so rsync sends the difference');
      final List<String> rsync = calls.firstWhere((List<String> c) => c.first == 'rsync');
      expect(rsync, containsAllInOrder(<String>['--inplace', '--no-whole-file']));
      expect(rsync.last, 'deploy@shop.example:/srv/shop/releases/20261225090000000/server.part');
      expect(ssh.any((String s) => s.contains("mv -Tf '/srv/shop/current.next' '/srv/shop/current'")), isTrue);
      expect(ssh, contains('sudo systemctl restart shop'));
    });

    test('quotes every path it puts on a command line', () {
      expect(dvShellQuote("/srv/it's here"), "'/srv/it'\\''s here'");
    });
  });
}
