// A release switch under load, through real systemd units, must refuse and
// fail nothing.
//
// Two deployments of the same server are hammered with requests while their
// release is switched from A to B:
//
//  * the method Dartvel deploys used before handover: one Restart=always
//    service that binds its own port, a `current` symlink moved to the new
//    release, and SIGTERM to the main process so systemd starts it again;
//  * the units `dartvel build web-server` now writes: a socket systemd holds,
//    a service template whose instances share it, and the switch script.
//
// The first must show failures -- it is the harness proving it can see them
// -- and the second must show none. Runs in the user's own systemd instance
// (`systemctl --user`), with units under $XDG_RUNTIME_DIR that vanish with
// the session, on ports the OS picks; it never touches a system unit.
@Tags(<String>['e2e'])
@TestOn('linux')
@Timeout(Duration(minutes: 8))
library;

import 'dart:async';
import 'dart:io';

import 'package:dartvel_cli/src/build/server_handover.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final String _runtimeUnits = p.join(Platform.environment['XDG_RUNTIME_DIR'] ?? '/nonexistent', 'systemd', 'user');

Future<ProcessResult> _systemctl(List<String> args) => Process.run('systemctl', <String>['--user', ...args]);

Future<bool> _userSystemdAvailable() async {
  if (!Platform.isLinux || Platform.environment['XDG_RUNTIME_DIR'] == null) return false;
  try {
    return (await _systemctl(<String>['show-environment'])).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

Future<int> _freePort() async {
  final ServerSocket socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final int port = socket.port;
  await socket.close();
  return port;
}

/// Requests from [workers] concurrent clients, each on a new connection as
/// nginx's proxy_pass makes them, until [stop] completes.
class _Hammer {
  _Hammer(this.port);

  final int port;
  int ok = 0;
  int failed = 0;
  final Map<String, int> byRelease = <String, int>{};
  final Map<String, int> failures = <String, int>{};
  bool _running = false;
  final List<Future<void>> _workers = <Future<void>>[];

  void start({int workers = 16}) {
    _running = true;
    for (int i = 0; i < workers; i++) {
      _workers.add(_work());
    }
  }

  Future<void> _work() async {
    while (_running) {
      final HttpClient client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
      try {
        final HttpClientRequest request = await client.getUrl(Uri.parse('http://127.0.0.1:$port/'));
        request.persistentConnection = false;
        final HttpClientResponse response = await request.close().timeout(const Duration(seconds: 30));
        final String body = (await response.transform(const SystemEncoding().decoder).join()).trim();
        if (response.statusCode >= 500 || response.statusCode != 200) {
          _fail('HTTP ${response.statusCode}');
        } else {
          ok++;
          byRelease[body] = (byRelease[body] ?? 0) + 1;
        }
      } on Object catch (error) {
        _fail(error.runtimeType.toString());
        // A refused connection returns at once; do not spin on it.
        await Future<void>.delayed(const Duration(milliseconds: 5));
      } finally {
        client.close(force: true);
      }
    }
  }

  void _fail(String why) {
    failed++;
    failures[why] = (failures[why] ?? 0) + 1;
  }

  Future<void> stop() async {
    _running = false;
    await Future.wait(_workers);
  }

  @override
  String toString() => 'ok=$ok failed=$failed answeredBy=$byRelease failures=$failures';
}

/// A deployment directory with two releases, A and B, each a `server`
/// script that execs the release server under this Dart (so the PID systemd
/// started is the server's: LISTEN_PID and NotifyAccess=main both need it).
Directory _deployment(String name, {int? port}) {
  final Directory root = Directory(p.join(Directory.systemTemp.path, 'dv-zdt-$name-$pid'))..createSync(recursive: true);
  final String script = p.join(Directory.current.path, 'test', 'e2e', 'support', 'release_server.dart');
  for (final String release in <String>['a', 'b']) {
    final Directory dir = Directory(p.join(root.path, 'releases', release))..createSync(recursive: true);
    final File server = File(p.join(dir.path, 'server'))
      ..writeAsStringSync('#!/bin/sh\n'
          'export RELEASE=$release STARTUP_DELAY_MS=1500${port == null ? '' : ' PORT=$port'}\n'
          'exec ${Platform.resolvedExecutable} ${Platform.packageConfig == null ? '' : '--packages=${Uri.parse(Platform.packageConfig!).toFilePath()} '}$script\n');
    Process.runSync('chmod', <String>['755', server.path]);
  }
  Directory(p.join(root.path, 'data')).createSync();
  _activate(root, 'a');
  return root;
}

/// Points `current` at [release] by rename, as the deploy scripts do.
void _activate(Directory root, String release) {
  final String next = p.join(root.path, 'current.next');
  if (Link(next).existsSync()) Link(next).deleteSync();
  Link(next).createSync(p.join(root.path, 'releases', release));
  Process.runSync('mv', <String>['-Tf', next, p.join(root.path, 'current')]);
}

Future<void> _waitFor(Future<bool> Function() condition, {Duration within = const Duration(seconds: 90)}) async {
  final Stopwatch watch = Stopwatch()..start();
  while (!await condition()) {
    if (watch.elapsed > within) throw TimeoutException('waited $within');
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

Future<String?> _answer(int port) async {
  final HttpClient client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
  try {
    final HttpClientResponse response =
        await (await client.getUrl(Uri.parse('http://127.0.0.1:$port/'))).close().timeout(const Duration(seconds: 5));
    return (await response.transform(const SystemEncoding().decoder).join()).trim();
  } on Object {
    return null;
  } finally {
    client.close(force: true);
  }
}

void main() {
  late bool available;
  final List<String> unitsToRemove = <String>[];
  final List<String> unitsToStop = <String>[];
  final List<Directory> roots = <Directory>[];

  setUpAll(() async {
    available = await _userSystemdAvailable();
    if (available) Directory(_runtimeUnits).createSync(recursive: true);
  });

  tearDownAll(() async {
    for (final String unit in unitsToStop) {
      await _systemctl(<String>['stop', unit]);
    }
    for (final String path in unitsToRemove) {
      final File file = File(path);
      if (file.existsSync()) file.deleteSync();
    }
    if (unitsToRemove.isNotEmpty) await _systemctl(<String>['daemon-reload']);
    for (final String unit in unitsToStop) {
      await _systemctl(<String>['reset-failed', unit]);
    }
    for (final Directory root in roots) {
      if (root.existsSync()) root.deleteSync(recursive: true);
    }
  });

  Future<_Hammer> switchUnderLoad(int port, Future<void> Function() switchRelease) async {
    final _Hammer hammer = _Hammer(port)..start();
    await Future<void>.delayed(const Duration(seconds: 2));
    await switchRelease();
    await Future<void>.delayed(const Duration(seconds: 2));
    await hammer.stop();
    return hammer;
  }

  test("today's method (symlink + SIGTERM to MainPID) fails requests", () async {
    if (!available) {
      markTestSkipped('needs a systemd user instance (systemctl --user)');
      return;
    }
    final int port = await _freePort();
    final Directory root = _deployment('legacy', port: port);
    roots.add(root);
    final String unit = 'dv-zdt-legacy-$pid.service';
    final File unitFile = File(p.join(_runtimeUnits, unit))
      ..writeAsStringSync('[Service]\n'
          'Type=simple\n'
          'WorkingDirectory=${root.path}\n'
          'ExecStart=${root.path}/current/server\n'
          'Restart=always\n'
          'RestartSec=2\n');
    unitsToRemove.add(unitFile.path);
    unitsToStop.add(unit);
    expect((await _systemctl(<String>['daemon-reload'])).exitCode, 0);
    expect((await _systemctl(<String>['start', unit])).exitCode, 0);
    await _waitFor(() async => await _answer(port) == 'a');

    final _Hammer hammer = await switchUnderLoad(port, () async {
      _activate(root, 'b');
      final String mainPid = ((await _systemctl(<String>['show', '-p', 'MainPID', '--value', unit])).stdout as String).trim();
      Process.killPid(int.parse(mainPid), ProcessSignal.sigterm);
      await _waitFor(() async => await _answer(port) == 'b');
    });
    printOnFailure('legacy: $hammer');
    print('legacy switch: $hammer');
    expect(hammer.byRelease['b'] ?? 0, greaterThan(0), reason: 'the switch happened');
    expect(hammer.failed, greaterThan(0),
        reason: 'the old method refuses connections while the service restarts; '
            'a harness that sees none here could not see them below either');
  });

  test('the generated socket and template switch with zero failed requests', () async {
    if (!available) {
      markTestSkipped('needs a systemd user instance (systemctl --user)');
      return;
    }
    final int port = await _freePort();
    final Directory root = _deployment('handover');
    roots.add(root);
    final DVHandoverUnits units = DVHandoverUnits(
      appName: 'dv-zdt-$pid',
      root: root.path,
      listen: '127.0.0.1:$port',
      drainTimeout: const Duration(seconds: 10),
    );
    final List<String> written = dvWriteHandoverUnits(_runtimeUnits, units);
    unitsToRemove.addAll(written);
    unitsToStop.addAll(<String>['${units.appName}@handover.service', '${units.appName}@main.service', '${units.appName}.socket']);
    expect((await _systemctl(<String>['daemon-reload'])).exitCode, 0);
    expect((await _systemctl(<String>['start', '${units.appName}.socket'])).exitCode, 0);
    final ProcessResult started = await _systemctl(<String>['start', '${units.appName}@main.service']);
    expect(started.exitCode, 0, reason: '${started.stderr}');
    // Type=notify: start returned only once main had answered its readiness
    // path, so it is serving now, not soon.
    expect(await _answer(port), 'a');

    final _Hammer hammer = await switchUnderLoad(port, () async {
      _activate(root, 'b');
      final ProcessResult switched = await Process.run(
        written.firstWhere((String path) => path.endsWith('-switch.sh')),
        const <String>[],
        environment: <String, String>{'SYSTEMCTL': 'systemctl --user'},
      );
      expect(switched.exitCode, 0, reason: '${switched.stdout}${switched.stderr}');
    });
    printOnFailure('handover: $hammer');
    print('handover switch: $hammer');
    expect(hammer.byRelease['a'] ?? 0, greaterThan(0));
    expect(hammer.byRelease['b'] ?? 0, greaterThan(0), reason: 'the switch happened');
    expect(hammer.failed, 0, reason: 'a release switch must refuse and fail nothing');
    // And it is B that is left serving, from main, with the bridge gone.
    expect(await _answer(port), 'b');
    expect(((await _systemctl(<String>['is-active', '${units.appName}@handover.service'])).stdout as String).trim(), isNot('active'));
    expect(((await _systemctl(<String>['is-active', '${units.appName}@main.service'])).stdout as String).trim(), 'active');
  });
}
