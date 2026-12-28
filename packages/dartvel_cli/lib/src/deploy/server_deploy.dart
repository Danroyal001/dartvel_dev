/// `dartvel deploy` to a server: the web-server binary installed as a
/// release beside the earlier ones, switched in, restarted and checked.
///
/// The layout is the one every Dartvel server deploy already used by hand
/// (tool/deploy_site_server.sh, each application's tool/deploy.dart):
///
///     <root>/releases/<stamp>/server         every release, newest [keep] kept
///     <root>/releases/<stamp>/server.sha256  what it is, to skip a redeploy
///     <root>/current -> releases/<stamp>     what runs; swapped by rename
///     <root>/data/                           DARTVEL_DATA_DIR, never touched
///     <root>/releases/<stamp>/release.json   its provenance record
///     <root>/history.json                    every deploy and rollback, in order
///
/// The binary stays one file: a deploy copies it (over ssh, only the bytes
/// that differ from the live one when rsync is installed) and restarts. It
/// is the same for a development deploy and a production one; what differs
/// is the configuration (`dartvel.deploy.dev`, `dartvel.deploy.server`) and
/// the build that made the binary.
///
/// A production deploy (`dartvel.deploy.server`) is gated and rolled back
/// automatically: the candidate is tried on a port of its own before it
/// takes traffic, then switched in, watched, and switched back to the
/// release it replaced when a route regresses or its error rate or latency
/// does ([DVServerRollout]). `history.json` beside the releases records what
/// served when, and `--rollback` goes back by it. With `rollback: false`,
/// and for a development deploy, a release that fails its checks stays live
/// and the deploy fails: the fix is the next deploy.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'package:dartvel_core/dartvel.dart'
    show
        DVCanaryConfig,
        DVDeployConfig,
        DVDeployStrategy,
        DVGateOutcome,
        DVHealthComparisonGate,
        DVReleaseAdapter,
        DVReleaseGate,
        DVReleaseGateContext,
        DVReleaseGates,
        DVReleaseHistory,
        DVReleasePhase,
        DVReleasePlan,
        DVReleasePlanner,
        DVReleaseRecord,
        DVReleaseRollback,
        DVReleaseRollout,
        DVReleaseThresholds,
        DVReleaseTraffic,
        DVRequestStage,
        DVRollbackPlan,
        DVRollbackPlanner,
        DVRollbackTarget,
        DVRolloutEventKind,
        DVRolloutState,
        DVRouteStatusGate;

import '../build/build_changes.dart';

part 'server_rollout.dart';

/// Where a server deploy goes, read from `dartvel.deploy.dev` or
/// `dartvel.deploy.server` by [dvServerDeployTarget].
final class DVServerDeployTarget {
  const DVServerDeployTarget({
    required this.name,
    required this.root,
    this.host,
    this.sshPort,
    required this.port,
    required this.url,
    this.health = '/',
    this.restart,
    this.keep = 5,
    required this.environment,
    this.rollback = false,
    this.trialPort,
    this.watch = const Duration(seconds: 10),
    this.routes = const <String>[],
  });

  /// `dev` or `server`: the key under `dartvel.deploy`.
  final String name;

  /// The directory that holds `releases/`, `current` and `data/`.
  final String root;

  /// The ssh destination (`user@host`), or null for this machine.
  final String? host;
  final int? sshPort;

  /// The port the binary listens on when Dartvel runs it ([restart] null):
  /// passed as DARTVEL_PORT.
  final int port;

  /// Where the deployed application answers, as seen from here.
  final Uri url;

  /// The path that answers once the release is up.
  final String health;

  /// The command that restarts the service (a systemd unit, a container),
  /// run where the releases are. Null: Dartvel runs the binary itself and
  /// keeps its pid in `<root>/server.pid`.
  final String? restart;

  /// How many releases stay on disk, the live one among them.
  final int keep;

  /// DARTVEL_ENVIRONMENT for a binary Dartvel runs: `development` or
  /// `production`.
  final String environment;

  bool get production => environment == 'production';

  /// A release that fails its gates is switched back to the one it replaced
  /// (`dartvel.deploy.server.rollback`, on by default for a production
  /// deploy). Off, a failing release stays live and the deploy fails: the
  /// fix is the next deploy.
  final bool rollback;

  /// Where the candidate is tried before it takes any traffic, or null for
  /// no trial. Only when Dartvel runs the binary itself ([restart] null): a
  /// service started its own way has an environment Dartvel cannot copy.
  final int? trialPort;

  /// How long the switched-in release is watched before it is kept.
  final Duration watch;

  /// Routes asked of every release besides [health] and the routes the
  /// build says changed (`dartvel.deploy.server.routes`).
  final List<String> routes;
}

/// The deploy target `dartvel.deploy.dev` ([dev]) or `dartvel.deploy.server`
/// describes in a project's [dartvel] section.
///
/// A development deploy needs nothing configured: this machine, under the
/// project's `.dartvel/dev-deploy`, on port 8088. A production deploy names
/// its root. Throws a [FormatException] naming the key that is wrong.
DVServerDeployTarget dvServerDeployTarget(Map<Object?, Object?> dartvel,
    {required bool dev, required String projectRoot}) {
  final String name = dev ? 'dev' : 'server';
  final String key = 'dartvel.deploy.$name';
  final Object? deploy = dartvel['deploy'];
  final Object? raw = deploy is Map ? deploy[name] : null;
  if (raw != null && raw is! Map) throw FormatException('$key must be a map.');
  final Map<Object?, Object?> section = raw is Map ? raw.cast<Object?, Object?>() : const <Object?, Object?>{};

  String? text(String field) {
    final Object? value = section[field];
    if (value == null) return null;
    if (value is! String || value.trim().isEmpty) throw FormatException('$key.$field must be text.');
    return value.trim();
  }

  int? number(String field, {int min = 1, int max = 65535}) {
    final Object? value = section[field];
    if (value == null) return null;
    if (value is! int || value < min || value > max) {
      throw FormatException('$key.$field must be a whole number from $min to $max.');
    }
    return value;
  }

  final String? rootText = text('root');
  if (rootText == null && !dev) {
    throw FormatException('$key.root is not set: name the directory the releases go in '
        '(for example /srv/<app>), and host: when it is on another machine.');
  }
  final String? host = text('host');
  final int port = number('port') ?? (dev ? 8088 : 8080);
  final String? urlText = text('url');
  if (host != null && urlText == null) {
    throw FormatException('$key.url is not set: with host: the deploy checks the '
        'release where it answers, and 127.0.0.1 there is not 127.0.0.1 here.');
  }
  final Uri url = urlText == null ? Uri.parse('http://127.0.0.1:$port') : Uri.parse(urlText);
  if (!url.hasScheme || url.host.isEmpty) throw FormatException('$key.url must be an address such as https://dev.example.com.');
  final String health = text('health') ?? '/';

  bool? flag(String field) {
    final Object? value = section[field];
    if (value == null) return null;
    if (value is! bool) throw FormatException('$key.$field must be true or false.');
    return value;
  }

  final bool rollback = flag('rollback') ?? !dev;
  final String? restart = text('restart');
  final int? trialPortSet = number('trialPort');
  if (trialPortSet != null && restart != null) {
    throw FormatException('$key.trialPort is set with restart: a service Dartvel does not start '
        'itself has an environment (credentials, limits) it cannot copy into a trial, so no trial runs. '
        'Remove trialPort; the release is still watched after the switch and rolled back if it fails.');
  }
  final int? trialPort = rollback && (flag('trial') ?? true) && restart == null
      ? (trialPortSet ?? (port < 65535 ? port + 1 : port - 1))
      : null;

  final Object? rawWatch = section['watch'];
  Duration watch = const Duration(seconds: 10);
  if (rawWatch != null) {
    final Match? match = rawWatch is int
        ? RegExp(r'^(\d+)$').firstMatch('$rawWatch')
        : rawWatch is String
            ? RegExp(r'^\s*(\d+)\s*(s|m)?\s*$').firstMatch(rawWatch)
            : null;
    if (match == null) throw FormatException('$key.watch must be a duration such as 10s or 2m.');
    final int amount = int.parse(match.group(1)!);
    if (amount < 1) throw FormatException('$key.watch must be at least 1s: a release nobody watched was not checked.');
    watch = match.groupCount > 1 && match.group(2) == 'm' ? Duration(minutes: amount) : Duration(seconds: amount);
  }

  final Object? rawRoutes = section['routes'];
  if (rawRoutes != null && (rawRoutes is! List || rawRoutes.any((Object? r) => r is! String || r.trim().isEmpty))) {
    throw FormatException('$key.routes must be a list of paths such as [/, /pricing].');
  }
  final List<String> routes = <String>[
    for (final Object? route in (rawRoutes as List<Object?>?) ?? const <Object?>[])
      (route as String).trim().startsWith('/') ? route.trim() : '/${route.trim()}',
  ];

  return DVServerDeployTarget(
    name: name,
    root: rootText == null
        ? p.join(projectRoot, '.dartvel', 'dev-deploy')
        : (host == null && p.isRelative(rootText) ? p.join(projectRoot, rootText) : rootText),
    host: host,
    sshPort: number('sshPort'),
    port: port,
    url: url,
    health: health.startsWith('/') ? health : '/$health',
    restart: restart,
    keep: number('keep', max: 1000) ?? (dev ? 2 : 5),
    environment: dev ? 'development' : 'production',
    rollback: rollback,
    trialPort: trialPort,
    watch: watch,
    routes: routes,
  );
}

/// What a command run where the releases are said.
typedef DVHostResult = ({int exitCode, String stdout, String stderr});

/// Where the releases are: this machine, or a host over ssh.
abstract interface class DVDeployHost {
  /// Runs [script] with `sh` there.
  Future<DVHostResult> run(String script);

  /// Copies the local file [from] to [to] there. When the host keeps an
  /// earlier copy at [to] already, only what differs need be sent.
  Future<DVHostResult> upload(String from, String to);
}

/// The releases on this machine.
final class DVLocalHost implements DVDeployHost {
  const DVLocalHost();

  @override
  Future<DVHostResult> run(String script) async {
    final ProcessResult result = await Process.run('sh', <String>['-c', script]);
    return (exitCode: result.exitCode, stdout: '${result.stdout}', stderr: '${result.stderr}');
  }

  @override
  Future<DVHostResult> upload(String from, String to) async {
    try {
      File(from).copySync(to);
      return (exitCode: 0, stdout: '', stderr: '');
    } on FileSystemException catch (error) {
      return (exitCode: 1, stdout: '', stderr: '$error');
    }
  }
}

/// Runs a program: `ssh`, `rsync` or `scp`.
typedef DVHostProcessRun = Future<ProcessResult> Function(String executable, List<String> arguments);

/// The releases on another machine, reached with the ssh configuration of
/// the person deploying (keys, agent, `~/.ssh/config`). BatchMode: a deploy
/// never stops at a password prompt.
final class DVSshHost implements DVDeployHost {
  DVSshHost(this.destination, {this.port, bool? hasRsync, DVHostProcessRun? run})
      : _hasRsync = hasRsync ?? _onPath('rsync'),
        _run = run ?? ((String executable, List<String> arguments) => Process.run(executable, arguments));

  final String destination;
  final int? port;
  final bool _hasRsync;
  final DVHostProcessRun _run;

  List<String> get _sshOptions => <String>[if (port != null) ...<String>['-p', '$port'], '-o', 'BatchMode=yes'];

  @override
  Future<DVHostResult> run(String script) async {
    final ProcessResult result = await _run('ssh', <String>[..._sshOptions, destination, script]);
    return (exitCode: result.exitCode, stdout: '${result.stdout}', stderr: '${result.stderr}');
  }

  @override
  Future<DVHostResult> upload(String from, String to) async {
    final ProcessResult result = _hasRsync
        // In place over the copy of the live binary the release starts as:
        // rsync's rolling checksum sends the blocks that changed.
        ? await _run('rsync', <String>[
            '--inplace',
            '--no-whole-file',
            '--compress',
            '-e',
            <String>['ssh', ..._sshOptions].join(' '),
            from,
            '$destination:$to',
          ])
        : await _run('scp', <String>[
            '-q',
            if (port != null) ...<String>['-P', '$port'],
            '-o',
            'BatchMode=yes',
            from,
            '$destination:$to',
          ]);
    return (exitCode: result.exitCode, stdout: '${result.stdout}', stderr: '${result.stderr}');
  }

  static bool _onPath(String executable) {
    try {
      return Process.runSync('sh', <String>['-c', 'command -v $executable']).exitCode == 0;
    } on ProcessException {
      return false;
    }
  }
}

/// [value] as one word for `sh`.
String dvShellQuote(String value) => "'${value.replaceAll("'", r"'\''")}'";

/// The HTTP status [uri] answers with, or null when nothing answers.
typedef DVHealthProbe = Future<int?> Function(Uri uri);

/// The status [uri] answers with, redirects not followed; null when nothing
/// answers in time.
Future<int?> dvProbeStatus(Uri uri) async {
  final HttpClient client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
  try {
    final HttpClientRequest request = await client.getUrl(uri).timeout(const Duration(seconds: 5));
    // A redirect is an answer: a guarded route sends a stranger to sign in.
    request.followRedirects = false;
    final HttpClientResponse response = await request.close().timeout(const Duration(seconds: 10));
    await response.drain<void>();
    return response.statusCode;
  } on Object {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// How a deploy went.
final class DVServerDeployResult {
  const DVServerDeployResult({
    required this.ok,
    this.unchanged = false,
    this.release,
    this.problem,
    this.checkedRoutes = const <String>[],
    this.elapsed = Duration.zero,
    this.rolledBack = false,
  });

  /// The release failed its gates and the one it replaced is serving again:
  /// refused in its trial before it took traffic, or switched back after.
  final bool rolledBack;

  final bool ok;

  /// The binary was the live one already: nothing was installed or
  /// restarted.
  final bool unchanged;

  /// The release directory installed.
  final String? release;
  final String? problem;

  /// The changed routes requested after the restart.
  final List<String> checkedRoutes;
  final Duration elapsed;
}

/// Installs, switches, restarts and checks one binary at [target].
final class DVServerDeployer {
  DVServerDeployer(
    this.target, {
    DVDeployHost? host,
    DVHealthProbe? probe,
    void Function(String line)? out,
    this.healthTimeout = const Duration(seconds: 90),
    DateTime Function()? clock,
  })  : _host = host ?? (target.host == null ? const DVLocalHost() : DVSshHost(target.host!, port: target.sshPort)),
        _probe = probe ?? dvProbeStatus,
        _out = out ?? print,
        _clock = clock ?? DateTime.now;


  /// The most changed routes requested after a deploy.
  static const int maxCheckedRoutes = 50;

  final DVServerDeployTarget target;
  final Duration healthTimeout;
  final DVDeployHost _host;
  final DVHealthProbe _probe;
  final void Function(String line) _out;
  final DateTime Function() _clock;

  String get _root => target.root;
  String _q(String path) => dvShellQuote(path);

  Uri _at(String path) => target.url.replace(path: path);

  Future<DVServerDeployResult> deploy(File binary, {DVBuildChangesReport? changes}) async {
    final Stopwatch clock = Stopwatch()..start();
    DVServerDeployResult fail(String problem, {String? release}) =>
        DVServerDeployResult(ok: false, problem: problem, release: release, elapsed: clock.elapsed);

    if (!binary.existsSync()) return fail('There is no binary at ${binary.path}; build it with dartvel build web-server.');
    if (target.production && changes != null && changes.profile == 'development') {
      return fail('${binary.path} is a development build (build/$dvBuildChangesFile says so). '
          'Production gets a release build: dartvel build web-server.');
    }
    final String digest = (await sha256.bind(binary.openRead()).first).toString();

    // The live release is this binary and it answers: nothing to do.
    final DVHostResult live = await _host.run('cat ${_q(p.join(_root, 'current', 'server.sha256'))}');
    if (live.exitCode == 0 && live.stdout.trim() == digest && await _answers(_at(target.health))) {
      _out('   ${target.url} already runs this binary; nothing deployed.');
      return DVServerDeployResult(ok: true, unchanged: true, elapsed: clock.elapsed);
    }

    final DateTime now = _clock().toUtc();
    String two(int value, [int width = 2]) => value.toString().padLeft(width, '0');
    final String stamp = '${now.year}${two(now.month)}${two(now.day)}${two(now.hour)}${two(now.minute)}'
        '${two(now.second)}${two(now.millisecond, 3)}';
    final String release = p.join(_root, 'releases', stamp);
    final String part = p.join(release, 'server.part');
    final String current = p.join(_root, 'current');

    // The release starts as a copy of the live binary, so an upload that can
    // send differences sends only those.
    final DVHostResult prepared = await _host.run('mkdir -p ${_q(release)} ${_q(p.join(_root, 'data'))}'
        '${target.host == null ? '' : ' && { [ ! -f ${_q(p.join(current, 'server'))} ] || cp ${_q(p.join(current, 'server'))} ${_q(part)}; }'}');
    if (prepared.exitCode != 0) return fail('Could not make $release: ${prepared.stderr.trim()}');
    final DVHostResult sent = await _host.upload(binary.path, part);
    if (sent.exitCode != 0) return fail('Could not copy the binary to $part: ${sent.stderr.trim()}', release: release);
    final DVHostResult installed = await _host.run(<String>[
      'chmod 755 ${_q(part)}',
      'mv -f ${_q(part)} ${_q(p.join(release, 'server'))}',
      'echo $digest > ${_q(p.join(release, 'server.sha256'))}',
    ].join(' && '));
    if (installed.exitCode != 0) return fail('Could not install $release: ${installed.stderr.trim()}', release: release);

    // The routes whose server documents changed, as the build reported, and
    // the ones the project names: each must still render. A route with a
    // parameter has no one address.
    final List<String> routes = <String>{
      ...target.routes,
      for (final String route in changes?.routes?.changed ?? const <String>[])
        if (!route.contains(':') && !route.contains('*') && route.startsWith('/')) route,
    }.take(maxCheckedRoutes).toList();

    if (target.rollback) {
      return DVServerRollout(this, release: release, digest: digest, routes: routes, elapsed: clock).run();
    }

    final DVHostResult switched = await _host.run(dvSwitchScript(release, current));
    if (switched.exitCode != 0) return fail('Could not switch to $release: ${switched.stderr.trim()}', release: release);

    final DVHostResult restarted = await _host.run(target.restart ?? _runScript());
    if (restarted.exitCode != 0) {
      return fail('The restart failed (${target.restart ?? 'starting $current/server'}): '
          '${restarted.stderr.trim()}${restarted.stdout.trim()}', release: release);
    }

    final Uri health = _at(target.health);
    final DateTime deadline = DateTime.now().add(healthTimeout);
    bool up = false;
    while (!up && DateTime.now().isBefore(deadline)) {
      up = await _answers(health);
      if (!up) await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!up) {
      return fail('$release is live but $health did not answer within ${healthTimeout.inSeconds} s'
          '${target.restart == null ? ' (its output: ${p.join(_root, 'server.log')})' : ''}.', release: release);
    }
    // What answered must be the process just started, not one an earlier
    // deploy left holding the port: a release that exits at once (the port
    // in use, a missing library) would otherwise pass on the old one's
    // answers. Given a moment to fail as it starts.
    if (target.restart == null) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final DVHostResult alive = await _host.run('kill -0 "\$(cat ${_q(p.join(_root, 'server.pid'))})"');
      if (alive.exitCode != 0) {
        return fail('$release exited after it started; whatever answers ${target.url} is an older process. '
            'Its output: ${p.join(_root, 'server.log')}.', release: release);
      }
    }

    final List<String> failing = <String>[];
    for (final String route in routes) {
      final int? status = await _probe(_at(route));
      if (status == null || status >= 500) failing.add('$route (${status ?? 'no answer'})');
    }
    await _prune(release);
    if (failing.isNotEmpty) {
      return DVServerDeployResult(
        ok: false,
        release: release,
        checkedRoutes: routes,
        elapsed: clock.elapsed,
        problem: '$release is live but ${failing.length} changed route(s) fail: ${failing.join(', ')}.',
      );
    }
    return DVServerDeployResult(ok: true, release: release, checkedRoutes: routes, elapsed: clock.elapsed);
  }

  /// Switches back to the release serving before the current one, or to
  /// [to], by the history kept beside the releases: `dartvel deploy
  /// --provider server --rollback [--to <release>]`.
  Future<DVServerDeployResult> rollBack({String? to}) => DVServerRollout.back(this, to: to);

  Future<bool> _answers(Uri uri) async {
    final int? status = await _probe(uri);
    return status != null && status < 500 && status != 404;
  }

  /// Stops the binary this deploy started last (by its pid, and only when
  /// that pid is still a process of this root: a pid reused after a reboot
  /// is somebody else's) and starts the one `current` points at.
  String _runScript() {
    final String pidFile = p.join(_root, 'server.pid');
    final String data = p.join(_root, 'data');
    final String current = p.join(_root, 'current', 'server');
    return <String>[
      'cd ${_q(_root)}',
      'if [ -f server.pid ]; then '
          'old=\$(cat server.pid); '
          'if [ -n "\$old" ] && kill -0 "\$old" 2>/dev/null && ps -o args= -p "\$old" | grep -qF ${_q(_root)}; then '
          'kill -TERM "\$old"; i=0; '
          'while kill -0 "\$old" 2>/dev/null && [ \$i -lt 100 ]; do sleep 0.1; i=\$((i+1)); done; '
          'if kill -0 "\$old" 2>/dev/null; then kill -KILL "\$old"; fi; '
          'fi; fi',
      'DARTVEL_PORT=${target.port} DARTVEL_DATA_DIR=${_q(data)} DARTVEL_ENVIRONMENT=${target.environment} '
          'nohup ${_q(current)} >> server.log 2>&1 < /dev/null &',
      'echo \$! > ${_q(pidFile)}',
    ].join('\n');
  }

  /// Removes all but the newest [DVServerDeployTarget.keep] releases; never
  /// the live one.
  Future<void> _prune(String live) async {
    final DVHostResult listed = await _host.run('ls -1 ${_q(p.join(_root, 'releases'))}');
    if (listed.exitCode != 0) return;
    final List<String> names = listed.stdout.split('\n').map((String s) => s.trim()).where((String s) => s.isNotEmpty).toList()
      ..sort();
    final List<String> remove = <String>[
      for (final String name in names.take(names.length > target.keep ? names.length - target.keep : 0))
        if (name != p.basename(live)) p.join(_root, 'releases', name),
    ];
    if (remove.isEmpty) return;
    await _host.run('rm -rf ${remove.map(_q).join(' ')}');
  }
}

/// Points `current` at [release]. A symlink replaced by rename is never
/// missing, even for an instant: GNU mv -T, else BSD mv -h (macOS), so the
/// link is replaced rather than moved into the directory it points at.
String dvSwitchScript(String release, String current) => <String>[
      'ln -sfn ${dvShellQuote(release)} ${dvShellQuote('$current.next')}',
      "{ mv -Tf ${dvShellQuote('$current.next')} ${dvShellQuote(current)} 2>/dev/null || "
          "mv -hf ${dvShellQuote('$current.next')} ${dvShellQuote(current)}; }",
    ].join(' && ');
