// `dartvel deploy --provider server` with automatic rollback, end to end.
//
// Real processes on this machine: a small HTTP server compiled once and
// shipped as each release, deployed into a temporary root, probed over
// loopback. The failures that matter are the quiet ones: a release that
// answers its health path and fails a page; a release that exits at once
// while something else still answers; a broken release that took live
// traffic when a trial run would have caught it; and a rollback that says
// it happened while the broken release is still serving.
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dartvel_cli/src/build/build_changes.dart';
import 'package:dartvel_cli/src/deploy/server_deploy.dart';
import 'package:dartvel_core/dartvel.dart' show DVReleaseHistory;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _server = r'''
import 'dart:io';

Future<void> main() async {
  const String mode = String.fromEnvironment('MODE', defaultValue: 'good');
  const String tag = String.fromEnvironment('TAG', defaultValue: mode);
  if (mode == 'crash') {
    stderr.writeln('refusing to start');
    exit(1);
  }
  final HttpServer server = await HttpServer.bind(
    InternetAddress.loopbackIPv4,
    int.parse(Platform.environment['DARTVEL_PORT']!),
  );
  ProcessSignal.sigterm.watch().listen((_) async {
    await server.close(force: true);
    exit(0);
  });
  await for (final HttpRequest request in server) {
    final bool broken = mode == 'broken' && request.uri.path == '/about';
    request.response
      ..statusCode = broken ? 500 : 200
      ..headers.set('x-release', tag)
      ..write(broken ? 'boom' : 'ok $tag');
    await request.response.close();
  }
}
''';

Future<int> _freePort() async {
  final ServerSocket socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final int port = socket.port;
  await socket.close();
  return port;
}

/// The status and the release that answered [path] on [port], or null.
Future<({int status, String release})?> _ask(int port, String path) async {
  final HttpClient client = HttpClient()..connectionTimeout = const Duration(seconds: 1);
  try {
    final HttpClientRequest request = await client.getUrl(Uri.parse('http://127.0.0.1:$port$path'));
    final HttpClientResponse response = await request.close();
    await response.drain<void>();
    return (status: response.statusCode, release: response.headers.value('x-release') ?? '');
  } on Object {
    return null;
  } finally {
    client.close(force: true);
  }
}

void main() {
  group('configuration', () {
    test('a production deploy rolls back automatically, tries the release first and watches it', () {
      final DVServerDeployTarget target = dvServerDeployTarget(<Object?, Object?>{
        'deploy': <Object?, Object?>{
          'server': <Object?, Object?>{'root': '/srv/shop', 'port': 8080},
        },
      }, dev: false, projectRoot: '/work/shop');
      expect(target.rollback, isTrue);
      expect(target.trialPort, 8081);
      expect(target.watch, const Duration(seconds: 10));
      expect(target.routes, isEmpty);
    });

    test('a development deploy fixes forward unless told otherwise', () {
      final DVServerDeployTarget target =
          dvServerDeployTarget(const <Object?, Object?>{}, dev: true, projectRoot: '/work/shop');
      expect(target.rollback, isFalse);
      expect(target.trialPort, isNull);
    });

    test('rollback, the trial, the watch and the routes are read, and nonsense is refused', () {
      final DVServerDeployTarget target = dvServerDeployTarget(<Object?, Object?>{
        'deploy': <Object?, Object?>{
          'server': <Object?, Object?>{
            'root': '/srv/shop',
            'rollback': true,
            'trialPort': 9301,
            'watch': '2m',
            'routes': <Object?>['/', 'pricing'],
          },
        },
      }, dev: false, projectRoot: '/work/shop');
      expect(target.rollback, isTrue);
      expect(target.trialPort, 9301);
      expect(target.watch, const Duration(minutes: 2));
      expect(target.routes, <String>['/', '/pricing']);

      DVServerDeployTarget read(Map<Object?, Object?> server) => dvServerDeployTarget(<Object?, Object?>{
            'deploy': <Object?, Object?>{
              'server': <Object?, Object?>{'root': '/srv/shop', ...server},
            },
          }, dev: false, projectRoot: '/work/shop');
      expect(() => read(<Object?, Object?>{'rollback': 'yes'}), throwsFormatException);
      // With rollback off nothing is gated, so nothing is tried first.
      expect(read(<Object?, Object?>{'rollback': false}).rollback, isFalse);
      expect(read(<Object?, Object?>{'rollback': false, 'trialPort': 9301}).trialPort, isNull);
      expect(() => read(<Object?, Object?>{'watch': 'soon'}), throwsFormatException);
      expect(() => read(<Object?, Object?>{'routes': '/'}), throwsFormatException);
      expect(() => read(<Object?, Object?>{'trial': false}).trialPort, returnsNormally);
      expect(read(<Object?, Object?>{'trial': false}).trialPort, isNull);
      // A restart command runs the service its own way, with its own
      // environment and credentials: Dartvel cannot start a faithful trial
      // of it, so none is planned.
      expect(read(<Object?, Object?>{'restart': 'systemctl restart shop'}).trialPort, isNull);
      expect(() => read(<Object?, Object?>{'restart': 'systemctl restart shop', 'trialPort': 9301}), throwsFormatException,
          reason: 'a trial port that would never be used is refused rather than ignored');
    });
  });

  group('deploying with automatic rollback, real processes', () {
    late Directory dir;
    late Directory build;
    late int port;
    late int trialPort;
    final Map<String, String> compiled = <String, String>{};

    setUpAll(() async {
      build = Directory.systemTemp.createTempSync('dv_rollback_bin_');
      File(p.join(build.path, 'server.dart')).writeAsStringSync(_server);
    });
    tearDownAll(() => build.deleteSync(recursive: true));

    /// The server compiled to one native executable per [mode] and [tag],
    /// as a web-server build is: the release is that one file.
    Future<String> executable(String mode, String tag) async {
      final String key = '$mode-$tag';
      final String? done = compiled[key];
      if (done != null) return done;
      final String out = p.join(build.path, '$key.exe');
      final ProcessResult result = await Process.run(Platform.resolvedExecutable, <String>[
        'compile',
        'exe',
        '-DMODE=$mode',
        '-DTAG=$tag',
        p.join(build.path, 'server.dart'),
        '-o',
        out,
      ]);
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      return compiled[key] = out;
    }

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('dv_rollback_');
      port = await _freePort();
      trialPort = await _freePort();
      addTearDown(() async {
        for (final File pid in dir.listSync(recursive: true).whereType<File>().where(
            (File f) => p.basename(f.path).endsWith('.pid'))) {
          final int? id = int.tryParse(pid.readAsStringSync().trim());
          if (id != null) Process.killPid(id);
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
        dir.deleteSync(recursive: true);
      });
    });

    /// A release: the compiled server started in [mode], tagged [tag] so a
    /// response says which release answered.
    Future<File> release(String mode, String tag) async {
      final File file = File(p.join(dir.path, 'build', 'server'));
      file.parent.createSync(recursive: true);
      return File(await executable(mode, tag)).copySync(file.path);
    }

    DVServerDeployTarget target({bool trial = true, List<String> routes = const <String>['/about']}) =>
        DVServerDeployTarget(
          name: 'server',
          root: p.join(dir.path, 'srv'),
          port: port,
          url: Uri.parse('http://127.0.0.1:$port'),
          health: '/api/health',
          keep: 10,
          environment: 'production',
          rollback: true,
          trialPort: trial ? trialPort : null,
          watch: const Duration(seconds: 2),
          routes: routes,
        );

    int tick = 0;
    DVServerDeployer deployer(DVServerDeployTarget target, {List<String>? lines}) => DVServerDeployer(
          target,
          out: (String line) => lines?.add(line),
          healthTimeout: const Duration(seconds: 15),
          clock: () => DateTime.utc(2026, 12, 28, 9, 0, 0).add(Duration(minutes: tick++)),
        );

    String live() => p.basename(Link(p.join(dir.path, 'srv', 'current')).targetSync());

    DVReleaseHistory history() => DVReleaseHistory.fromJson(
        (jsonDecode(File(p.join(dir.path, 'srv', 'history.json')).readAsStringSync()) as Map)
            .cast<String, Object?>());

    /// Asks [path] every 20 ms until stopped; the answers it got.
    ({Future<List<({int status, String release})?>> Function() stop}) poll(String path) {
      final List<({int status, String release})?> answers = <({int status, String release})?>[];
      bool running = true;
      final Future<void> loop = () async {
        while (running) {
          answers.add(await _ask(port, path));
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      }();
      return (stop: () async {
        running = false;
        await loop;
        return answers;
      });
    }

    test('a good first release switches in and is recorded with its provenance', () async {
      final DVServerDeployResult result = await deployer(target()).deploy(await release('good', 'v1'));
      expect(result.ok, isTrue, reason: result.problem);
      expect(result.rolledBack, isFalse);
      expect((await _ask(port, '/about'))?.release, 'v1');
      expect(history().current?.id, live());
      expect(history().current?.provenance?.artifact, startsWith('sha256:'));
    });

    test('a release that fails a page in its trial never takes traffic; the live one keeps serving', () async {
      expect((await deployer(target()).deploy(await release('good', 'v1'))).ok, isTrue);
      final String before = live();
      final String pid = File(p.join(dir.path, 'srv', 'server.pid')).readAsStringSync();

      final ({Future<List<({int status, String release})?>> Function() stop}) poller = poll('/about');
      final DVServerDeployResult result = await deployer(target()).deploy(await release('broken', 'v2'));
      final List<({int status, String release})?> answers = await poller.stop();

      expect(result.ok, isFalse);
      expect(result.rolledBack, isTrue);
      expect(result.problem, contains('/about'));
      expect(result.problem, contains('500'));
      expect(live(), before, reason: 'current never moved');
      expect(File(p.join(dir.path, 'srv', 'server.pid')).readAsStringSync(), pid,
          reason: 'the live process was never restarted');
      expect(answers, isNotEmpty);
      expect(answers.every((({int status, String release})? a) => a?.status == 200 && a?.release == 'v1'), isTrue,
          reason: 'every live request during the refused deploy was served by v1: $answers');
      expect(Directory(p.join(dir.path, 'srv', 'releases')).listSync(), hasLength(1),
          reason: 'the refused release is not left behind to be mistaken for one');
      expect(await _ask(trialPort, '/api/health'), isNull, reason: 'the trial process is stopped');
    });

    test('with no trial, a release that fails a page after the switch is rolled back automatically', () async {
      expect((await deployer(target(trial: false)).deploy(await release('good', 'v1'))).ok, isTrue);
      final String before = live();
      final List<String> lines = <String>[];
      final DVServerDeployResult result =
          await deployer(target(trial: false), lines: lines).deploy(await release('broken', 'v2'));
      expect(result.ok, isFalse);
      expect(result.rolledBack, isTrue);
      expect(result.problem, contains('/about'));
      expect(live(), before, reason: 'current points at v1 again');
      final ({int status, String release})? now = await _ask(port, '/about');
      expect(now?.status, 200);
      expect(now?.release, 'v1', reason: 'v1 is the process answering, not just the link');
      expect(history().current?.id, before, reason: 'the history still names v1 as serving');
      expect(lines.join('\n'), contains('rolled back'));
    });

    test('with no trial, a release that exits at once is rolled back and the previous one answers', () async {
      expect((await deployer(target(trial: false)).deploy(await release('good', 'v1'))).ok, isTrue);
      final DVServerDeployResult result = await deployer(target(trial: false)).deploy(await release('crash', 'v2'));
      expect(result.ok, isFalse);
      expect(result.rolledBack, isTrue);
      expect((await _ask(port, '/api/health'))?.release, 'v1');
    });

    test('a release that exits at once fails its trial and never takes traffic', () async {
      expect((await deployer(target()).deploy(await release('good', 'v1'))).ok, isTrue);
      final String pid = File(p.join(dir.path, 'srv', 'server.pid')).readAsStringSync();
      final DVServerDeployResult result = await deployer(target()).deploy(await release('crash', 'v2'));
      expect(result.ok, isFalse);
      expect(result.rolledBack, isTrue);
      expect(File(p.join(dir.path, 'srv', 'server.pid')).readAsStringSync(), pid);
      expect((await _ask(port, '/about'))?.release, 'v1');
    });

    test('a good release after a rolled-back one switches in, and the changed routes are checked', () async {
      expect((await deployer(target()).deploy(await release('good', 'v1'))).ok, isTrue);
      expect((await deployer(target(trial: false)).deploy(await release('broken', 'v2'))).rolledBack, isTrue);
      final DVServerDeployResult result = await deployer(target()).deploy(
        await release('good', 'v3'),
        changes: const DVBuildChangesReport(
          profile: 'release',
          routes: DVRouteChanges(changed: <String>['/contact'], unchanged: 0, all: false),
        ),
      );
      expect(result.ok, isTrue, reason: result.problem);
      expect((await _ask(port, '/about'))?.release, 'v3');
      expect(result.checkedRoutes, containsAll(<String>['/api/health', '/about', '/contact']));
      expect(history().releases.map((r) => r.id), hasLength(2), reason: 'v1 and v3; v2 never served');
    });

    test('a manual rollback returns to the previous release and records it', () async {
      expect((await deployer(target()).deploy(await release('good', 'v1'))).ok, isTrue);
      final String first = live();
      expect((await deployer(target()).deploy(await release('good', 'v2'))).ok, isTrue);
      expect((await _ask(port, '/about'))?.release, 'v2');

      final DVServerDeployResult result = await deployer(target()).rollBack();
      expect(result.ok, isTrue, reason: result.problem);
      expect(live(), first);
      expect((await _ask(port, '/about'))?.release, 'v1');
      expect(history().current?.isRollback, isTrue);
      expect(history().current?.id, first);

      // The release rolled back from is never "previous" again.
      final DVServerDeployResult again = await deployer(target()).rollBack();
      expect(again.ok, isFalse);
      expect(again.problem, contains('no release to roll back to'));
    });

    test('rollback: false keeps a failing release live and fails the deploy (fix forward)', () async {
      final DVServerDeployTarget forward = DVServerDeployTarget(
        name: 'server',
        root: p.join(dir.path, 'srv'),
        port: port,
        url: Uri.parse('http://127.0.0.1:$port'),
        health: '/api/health',
        environment: 'production',
        routes: const <String>['/about'],
      );
      expect((await deployer(forward).deploy(await release('good', 'v1'))).ok, isTrue);
      final DVServerDeployResult result = await deployer(forward).deploy(await release('broken', 'v2'));
      expect(result.ok, isFalse);
      expect(result.rolledBack, isFalse);
      expect((await _ask(port, '/about'))?.release, 'v2');
    });
  });

  group('under a restart command, on a host reached over ssh', () {
    test('no trial runs; the release is switched in, watched, and switched back with the same restart', () async {
      final Directory dir = Directory.systemTemp.createTempSync('dv_rollback_ssh_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final _FakeHost host = _FakeHost();
      DVServerDeployer deployer(int minute) => DVServerDeployer(
            DVServerDeployTarget(
              name: 'server',
              root: '/srv/shop',
              host: 'deploy@shop.example',
              port: 8080,
              url: Uri(scheme: 'https', host: 'shop.example'),
              health: '/',
              restart: 'sudo systemctl restart shop',
              environment: 'production',
              rollback: true,
              watch: const Duration(seconds: 1),
              routes: const <String>['/about'],
            ),
            host: host,
            out: (_) {},
            // The second release fails /about; the first never does.
            probe: (Uri uri) async => uri.path == '/about' && host.current == '20261228091000000' ? 500 : 200,
            healthTimeout: const Duration(seconds: 2),
            clock: () => DateTime.utc(2026, 12, 28, 9, minute),
          );
      File binary(String text) => File(p.join(dir.path, 'server'))..writeAsStringSync(text);

      final DVServerDeployResult first = await deployer(0).deploy(binary('v1'));
      expect(first.ok, isTrue, reason: first.problem);
      expect(host.current, '20261228090000000');
      host.scripts.clear();

      final DVServerDeployResult second = await deployer(10).deploy(binary('v2'));
      expect(second.ok, isFalse);
      expect(second.rolledBack, isTrue);
      expect(second.problem, contains('/about'));
      expect(host.current, '20261228090000000', reason: 'current points at the first release again');
      expect(host.scripts.where((String s) => s == 'sudo systemctl restart shop'), hasLength(2),
          reason: 'restarted onto the new release, then back onto the old one');
      expect(host.scripts.any((String s) => s.contains('trial.pid')), isFalse,
          reason: 'a service started its own way gets no trial');
      final DVReleaseHistory history = DVReleaseHistory.fromJson(
          (jsonDecode(host.files['/srv/shop/history.json']!) as Map).cast<String, Object?>());
      expect(history.current?.id, '20261228090000000');
      expect(history.releases, hasLength(1));
    });
  });
}

/// A host that keeps `current`, the files a deploy writes with printf and
/// the uploaded binaries, and answers the reads a gated deploy makes.
final class _FakeHost implements DVDeployHost {
  final List<String> scripts = <String>[];
  final Map<String, String> files = <String, String>{};
  final Map<String, List<int>> uploads = <String, List<int>>{};
  String? current;

  static String _unquote(String word) => word.startsWith("'") ? word.substring(1, word.length - 1).replaceAll(r"'\''", "'") : word;

  @override
  Future<DVHostResult> run(String script) async {
    scripts.add(script);
    final Match? link = RegExp(r"^ln -sfn '([^']+)'").firstMatch(script);
    if (link != null) current = p.basename(link.group(1)!);
    if (script.startsWith('readlink')) {
      return current == null
          ? (exitCode: 1, stdout: '', stderr: '')
          : (exitCode: 0, stdout: '/srv/shop/releases/$current\n', stderr: '');
    }
    final Match? write = RegExp(r"^printf %s ('(?:[^']|'\\'')*') > '([^']+)'").firstMatch(script);
    if (write != null) {
      String path = write.group(2)!;
      if (path.endsWith('.part')) path = path.substring(0, path.length - 5);
      files[path] = _unquote(write.group(1)!);
      return (exitCode: 0, stdout: '', stderr: '');
    }
    if (script.startsWith('cat ')) {
      final String path = _unquote(script.substring(4).trim());
      final String? text = files[path];
      return text == null ? (exitCode: 1, stdout: '', stderr: 'missing') : (exitCode: 0, stdout: text, stderr: '');
    }
    if (script.startsWith('sha256sum')) {
      final String path = _unquote(RegExp(r"^sha256sum ('[^']+')").firstMatch(script)!.group(1)!);
      final List<int>? bytes = uploads['${p.dirname(path)}/server.part'];
      final String digest = bytes == null ? '' : '${sha256.convert(bytes)}';
      return (exitCode: bytes == null ? 1 : 0, stdout: '$digest  $path\n', stderr: '');
    }
    return (exitCode: 0, stdout: '', stderr: '');
  }

  @override
  Future<DVHostResult> upload(String from, String to) async {
    uploads[to] = File(from).readAsBytesSync();
    return (exitCode: 0, stdout: '', stderr: '');
  }
}
