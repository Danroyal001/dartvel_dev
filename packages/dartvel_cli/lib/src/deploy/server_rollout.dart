part of 'server_deploy.dart';

/// One answer to one request.
final class _Sample {
  const _Sample(this.route, this.status, this.latency);

  final String route;
  final int? status;
  final Duration latency;
}

/// The gate holds latency differences under this as noise: a handful of
/// probes over a network is not traffic, and two fast answers a millisecond
/// apart would otherwise read as a 50% regression.
const Duration _latencyFloor = Duration(milliseconds: 250);

/// A deploy to a server under the release gates, rolled back automatically
/// when they trip.
///
/// The core's rollout drives it (`DVReleaseRollout`, blue-green: a server
/// with one address cannot weight traffic), through [DVServerReleaseAdapter],
/// and the same history and rollback plan (`DVRollbackPlanner`) back the
/// manual `--rollback`.
///
///  1. The live release is asked the routes first: the baseline.
///  2. With a trial port, the candidate is started there beside the live
///     one, asked the same routes, and stopped. A route that regressed
///     refuses the deploy before the candidate takes any traffic
///     (`beforeDeploy`).
///  3. `current` is switched and the service restarted.
///  4. The live address is watched for [DVServerDeployTarget.watch]; the
///     route gate and the health gate (error rate and p95 latency against
///     the baseline) are read (`beforePromotion`). A trip switches `current`
///     back and restarts the previous release.
final class DVServerRollout {
  DVServerRollout(
    this._deployer, {
    required this.release,
    required this.digest,
    required this.routes,
    required Stopwatch elapsed,
  }) : _elapsed = elapsed;

  final DVServerDeployer _deployer;

  /// The installed release directory, not yet live.
  final String release;
  final String digest;

  /// The routes asked besides the health path.
  final List<String> routes;
  final Stopwatch _elapsed;

  DVServerDeployTarget get _target => _deployer.target;
  DVDeployHost get _host => _deployer._host;
  String get _root => _target.root;
  String get _id => p.basename(release);
  String _q(String path) => dvShellQuote(path);

  List<String> get _asked => <String>{_target.health, ...routes}.toList();

  final Map<String, List<_Sample>> _baseline = <String, List<_Sample>>{};
  final List<_Sample> _trial = <_Sample>[];
  final List<_Sample> _live = <_Sample>[];

  DVServerDeployResult _result({required bool ok, String? problem, bool rolledBack = false}) =>
      DVServerDeployResult(
        ok: ok,
        release: release,
        problem: problem,
        rolledBack: rolledBack,
        checkedRoutes: _asked,
        elapsed: _elapsed.elapsed,
      );

  Future<DVServerDeployResult> run() async {
    final DVReleaseHistory history = await _loadHistory(_deployer);
    final String? previous = await _liveRelease(_deployer);
    final DateTime now = _deployer._clock().toUtc();
    final DVReleaseRecord candidate = DVReleaseRecord(
      id: _id,
      commit: _commit(),
      artifact: 'sha256:$digest',
      // The server deploy carries no generated protocol version yet; every
      // release records 0, so a rollback is never held as a crossing.
      protocolVersion: 0,
      migrationPlan: null,
      releasedBy: _releasedBy(),
      releasedAt: now,
    );
    await _host.run('printf %s ${_q(jsonEncode(candidate.toJson()))} > ${_q(p.join(release, 'release.json'))}');

    if (previous != null) {
      _deployer._out('   Asking ${_target.url} ${_asked.length} route(s) on $previous, the release serving now.');
      _baseline[previous] = await _sample(_liveProbe, rounds: 3);
    }
    if (_target.trialPort != null) {
      _deployer._out('   Trying $_id on port ${_target.trialPort} before it takes any traffic.');
      _trial.addAll(await _runTrial());
    }

    final DVServerReleaseAdapter adapter = DVServerReleaseAdapter(_deployer);
    final DVReleasePlan plan = DVReleasePlanner.plan(
      DVDeployConfig(
        strategy: DVDeployStrategy.blueGreen,
        canary: DVCanaryConfig(steps: const <int>[100], hold: _target.watch),
        // Probes cannot see the request lifecycle's stages, so the gate
        // compares what they can: the failure rate and p95 latency.
        gate: const DVReleaseThresholds(stages: <DVRequestStage, double>{}),
      ),
      adapter,
      onDiagnostic: _diagnose,
    );
    final DVReleaseGates gates = DVReleaseGates(<DVReleaseGate>[
      _InstalledGate(_host, release, digest),
      DVRouteStatusGate(
        source: _statuses,
        phases: <DVReleasePhase>{
          if (_target.trialPort != null) DVReleasePhase.beforeDeploy,
          DVReleasePhase.beforePromotion,
        },
      ),
      if (previous != null) DVHealthComparisonGate(thresholds: plan.gate, source: _traffic, onDiagnostic: _diagnose),
    ]);
    final DVReleaseRollout rollout = DVReleaseRollout(
      plan: plan,
      adapter: adapter,
      gates: gates,
      candidate: candidate,
      history: history,
      onDiagnostic: _diagnose,
    );

    DVRolloutState state = await rollout.start(now: now);
    if (state == DVRolloutState.waiting) {
      final bool routeFailed = rollout.events.any((e) => e.kind == DVRolloutEventKind.routeFailed);
      final List<String> reasons = rollout.events.expand((e) => e.reasons).toList();
      if (routeFailed) {
        // The switch or the restart failed part way: put the previous
        // release back rather than leave whatever half happened.
        await _restore(adapter, previous);
        return _result(
          ok: false,
          rolledBack: previous != null,
          problem: '$_id could not be switched in (${reasons.join('; ')}); '
              '${previous == null ? 'there was no earlier release to go back to' : '$previous is serving again'}.',
        );
      }
      final String log = p.join(_root, 'trial.log');
      await _host.run('mv -f ${_q(p.join(release, 'trial.log'))} ${_q(log)} 2>/dev/null; rm -rf ${_q(release)}');
      return _result(
        ok: false,
        rolledBack: true,
        problem: '$_id was refused before it took any traffic: ${reasons.join('; ')}. '
            '${previous == null ? 'Nothing was serving.' : '$previous is still serving.'} '
            'Its output: $log.',
      );
    }

    await _waitForHealth();
    _deployer._out('   $_id is live; watching ${_target.url} for ${_target.watch.inSeconds} s.');
    final Stopwatch watching = Stopwatch()..start();
    do {
      _live.addAll(await _sample(_liveProbe, rounds: 1));
      if (_target.restart == null && !await _selfRunAlive()) {
        // Whatever answers is not the release just started.
        _live.addAll(<_Sample>[for (final String route in _asked) _Sample(route, null, _latencyFloor)]);
        break;
      }
      if (watching.elapsed < _target.watch) await Future<void>.delayed(const Duration(milliseconds: 250));
    } while (watching.elapsed < _target.watch);

    state = await rollout.advance(now: now.add(plan.hold));
    switch (state) {
      case DVRolloutState.completed:
        await _saveHistory(_deployer, history);
        await _deployer._prune(release);
        return _result(ok: true);
      case DVRolloutState.rolledBack:
        await _saveHistory(_deployer, history);
        if (previous != null) await _waitForHealth();
        final List<String> reasons = rollout.events.last.reasons;
        _deployer._out('   $_id was rolled back to ${previous ?? 'nothing'}.');
        return _result(
          ok: false,
          rolledBack: true,
          problem: '$_id was rolled back to ${previous ?? 'no release (none was serving before)'}: '
              '${reasons.join('; ')}.'
              '${_target.restart == null ? ' Its output: ${p.join(_root, 'server.log')}.' : ''}',
        );
      case DVRolloutState.stepping:
        // A gate held: the release could not be shown healthy, which is not
        // a release to keep.
        final List<String> reasons = rollout.events.last.reasons;
        await _restore(adapter, previous);
        await _saveHistory(_deployer, history);
        return _result(
          ok: false,
          rolledBack: previous != null,
          problem: '$_id could not be shown healthy (${reasons.join('; ')}); '
              '${previous == null ? 'there was no earlier release to go back to' : 'rolled back to $previous'}.',
        );
      case DVRolloutState.waiting:
      case DVRolloutState.rollingBack:
        return _result(
          ok: false,
          problem: 'the rollback of $_id to $previous is not confirmed: '
              '${rollout.events.last.reasons.join('; ')}. Check ${p.join(_root, 'current')} by hand.',
        );
    }
  }

  void _diagnose(String code, String message) => _deployer._out('   $code $message');

  Future<void> _restore(DVServerReleaseAdapter adapter, String? previous) async {
    try {
      await adapter.route(candidate: _id, previous: previous, percent: 0);
    } catch (error) {
      _deployer._out('   Restoring ${previous ?? 'the earlier state'} failed: $error');
    }
  }

  /// Every route, [rounds] times, through [probe].
  Future<List<_Sample>> _sample(Future<int?> Function(String route) probe, {required int rounds}) async {
    final List<_Sample> samples = <_Sample>[];
    for (int round = 0; round < rounds; round++) {
      for (final String route in _asked) {
        final Stopwatch took = Stopwatch()..start();
        final int? status = await probe(route);
        samples.add(_Sample(route, status, took.elapsed));
      }
    }
    return samples;
  }

  Future<int?> _liveProbe(String route) => _deployer._probe(_deployer._at(route));

  /// The status [route] answers with on [port] of the host: over loopback
  /// here, or with curl there.
  Future<int?> _hostProbe(int port, String route) async {
    if (_target.host == null) return _deployer._probe(Uri.parse('http://127.0.0.1:$port$route'));
    final DVHostResult asked = await _host.run(
        "curl -s -o /dev/null -m 10 -w '%{http_code}' ${_q('http://127.0.0.1:$port$route')}");
    final int? status = int.tryParse(asked.stdout.trim());
    return status == null || status == 0 ? null : status;
  }

  String get _trialPid => p.join(_root, 'trial.pid');

  /// Starts the candidate on the trial port, asks it the routes, stops it.
  Future<List<_Sample>> _runTrial() async {
    final int port = _target.trialPort!;
    await _host.run(<String>[
      'cd ${_q(_root)}',
      'DARTVEL_PORT=$port DARTVEL_DATA_DIR=${_q(p.join(_root, 'data'))} DARTVEL_ENVIRONMENT=${_target.environment} '
          'nohup ${_q(p.join(release, 'server'))} >> ${_q(p.join(release, 'trial.log'))} 2>&1 < /dev/null &',
      'echo \$! > ${_q(_trialPid)}',
    ].join('\n'));
    try {
      final DateTime deadline = DateTime.now().add(_deployer.healthTimeout);
      while (DateTime.now().isBefore(deadline)) {
        if (DVRouteStatusGate.answered(await _hostProbe(port, _target.health))) {
          return await _sample((String route) => _hostProbe(port, route), rounds: 3);
        }
        final DVHostResult alive = await _host.run('kill -0 "\$(cat ${_q(_trialPid)})"');
        if (alive.exitCode != 0) break; // It exited: it will never answer.
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      return <_Sample>[for (final String route in _asked) _Sample(route, null, _latencyFloor)];
    } finally {
      await _host.run(<String>[
        'pid=\$(cat ${_q(_trialPid)} 2>/dev/null)',
        'if [ -n "\$pid" ] && kill -0 "\$pid" 2>/dev/null; then kill -TERM "\$pid"; i=0; '
            'while kill -0 "\$pid" 2>/dev/null && [ \$i -lt 50 ]; do sleep 0.1; i=\$((i+1)); done; '
            'kill -KILL "\$pid" 2>/dev/null; fi',
        'rm -f ${_q(_trialPid)}',
        'true',
      ].join('\n'));
    }
  }

  Future<bool> _selfRunAlive() async =>
      (await _host.run('kill -0 "\$(cat ${_q(p.join(_root, 'server.pid'))})"')).exitCode == 0;

  Future<void> _waitForHealth() async {
    final DateTime deadline = DateTime.now().add(_deployer.healthTimeout);
    while (DateTime.now().isBefore(deadline)) {
      if (await _deployer._answers(_deployer._at(_target.health))) return;
      if (_target.restart == null && !await _selfRunAlive()) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  /// What each route answered on [release]. For the candidate the worst
  /// answer counts; for the previous release the best, so a route that was
  /// flaky before is not held against the candidate.
  Map<String, int?>? _statuses(String release, DVReleasePhase phase) {
    final bool candidate = release == _id;
    final List<_Sample> samples = candidate
        ? (phase == DVReleasePhase.beforeDeploy ? _trial : _live)
        : _baseline[release] ?? const <_Sample>[];
    if (samples.isEmpty) return null;
    final Map<String, int?> statuses = <String, int?>{};
    for (final _Sample sample in samples) {
      if (!statuses.containsKey(sample.route)) {
        statuses[sample.route] = sample.status;
        continue;
      }
      final bool had = DVRouteStatusGate.answered(statuses[sample.route]);
      final bool has = DVRouteStatusGate.answered(sample.status);
      if (candidate ? (had && !has) : (!had && has)) statuses[sample.route] = sample.status;
    }
    return statuses;
  }

  DVReleaseTraffic? _traffic(String release, DateTime since, DateTime until) {
    final List<_Sample> samples = release == _id ? _live : _baseline[release] ?? const <_Sample>[];
    if (samples.isEmpty) return null;
    final List<int> micros = <int>[for (final _Sample s in samples) s.latency.inMicroseconds]..sort();
    final int p95 = micros[((micros.length * 95 + 99) ~/ 100 - 1).clamp(0, micros.length - 1)];
    return DVReleaseTraffic(
      requests: samples.length,
      failed: samples.where((_Sample s) => !DVRouteStatusGate.answered(s.status)).length,
      latencyP95: Duration(microseconds: p95 < _latencyFloor.inMicroseconds ? _latencyFloor.inMicroseconds : p95),
    );
  }

  /// The release serving before the current one, or [to]: planned by the
  /// core's rollback planner against the history, switched, restarted and
  /// recorded.
  static Future<DVServerDeployResult> back(DVServerDeployer deployer, {String? to}) async {
    final Stopwatch clock = Stopwatch()..start();
    DVServerDeployResult fail(String problem) =>
        DVServerDeployResult(ok: false, problem: problem, elapsed: clock.elapsed);
    final DVReleaseHistory history = await _loadHistory(deployer);
    final DVRollbackPlan plan = await DVRollbackPlanner.plan(
      history: history,
      target: to == null ? const DVRollbackTarget.previous() : DVRollbackTarget.release(to),
      // The server deploy records no expand/contract phases, so there is no
      // migration for the planner to ask about.
      schema: (String migration) => null,
      now: deployer._clock().toUtc(),
      onDiagnostic: (String code, String message) => deployer._out('   $code $message'),
    );
    if (!plan.allowed) return fail('Not rolled back: ${plan.refusals.join('; ')}.');
    final String target = plan.to!.id;
    final String directory = p.join(deployer.target.root, 'releases', target);
    final DVHostResult present = await deployer._host.run('test -x ${dvShellQuote(p.join(directory, 'server'))}');
    if (present.exitCode != 0) {
      return fail('Not rolled back: $target is no longer on the host (only the newest '
          '${deployer.target.keep} releases are kept; dartvel.deploy.server.keep).');
    }
    deployer._out('   Rolling back ${plan.from!.id} -> $target.');
    final bool done;
    try {
      done = await DVReleaseRollback.execute(
        plan,
        adapter: DVServerReleaseAdapter(deployer),
        history: history,
        now: deployer._clock().toUtc(),
      );
    } catch (error) {
      return fail('The rollback to $target failed: $error');
    }
    if (!done) return fail('The rollback to $target is not confirmed: current does not point at it.');
    await _saveHistory(deployer, history);
    final Uri health = deployer._at(deployer.target.health);
    final DateTime deadline = DateTime.now().add(deployer.healthTimeout);
    while (DateTime.now().isBefore(deadline)) {
      if (await deployer._answers(health)) {
        return DVServerDeployResult(ok: true, release: directory, rolledBack: true, elapsed: clock.elapsed);
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return DVServerDeployResult(
      ok: false,
      release: directory,
      rolledBack: true,
      elapsed: clock.elapsed,
      problem: '$target is current again but $health did not answer within ${deployer.healthTimeout.inSeconds} s.',
    );
  }
}

/// Rolls back before any traffic when the release on the host is not the
/// binary that was built.
final class _InstalledGate implements DVReleaseGate {
  const _InstalledGate(this._host, this._release, this._digest);

  final DVDeployHost _host;
  final String _release;
  final String _digest;

  @override
  String get name => 'installed';

  @override
  Set<DVReleasePhase> get phases => const <DVReleasePhase>{DVReleasePhase.beforeDeploy};

  @override
  Future<DVGateOutcome> evaluate(DVReleaseGateContext context) async {
    final DVHostResult read = await _host.run(
        'sha256sum ${dvShellQuote(p.join(_release, 'server'))} 2>/dev/null || shasum -a 256 ${dvShellQuote(p.join(_release, 'server'))}');
    final String found = read.stdout.trim().split(RegExp(r'\s+')).first;
    if (read.exitCode != 0 || found != _digest) {
      return DVGateOutcome.rollBack(
        name,
        'the binary on the host is not the one built (${found.isEmpty ? 'unreadable' : found} against $_digest)',
      );
    }
    return DVGateOutcome.pass(name);
  }
}

/// A server's releases as the release pipeline drives them: `current` names
/// the one that takes all traffic. It cannot split traffic, so a canary runs
/// as blue-green.
final class DVServerReleaseAdapter implements DVReleaseAdapter {
  DVServerReleaseAdapter(this._deployer);

  final DVServerDeployer _deployer;

  @override
  String get name => 'server';

  @override
  bool get canWeightTraffic => false;

  String get _root => _deployer.target.root;

  @override
  Future<void> route({required String candidate, required String? previous, required int percent}) async {
    if (percent != 0 && percent != 100) {
      throw ArgumentError.value(percent, 'percent', 'a server takes 0 or 100');
    }
    final String? to = percent == 100 ? candidate : previous;
    final String current = p.join(_root, 'current');
    if (to == null) {
      // Nothing served before: take the failing release out rather than
      // leave it answering.
      final DVHostResult removed = await _deployer._host.run(<String>[
        'rm -f ${dvShellQuote(current)}',
        if (_deployer.target.restart == null)
          'pid=\$(cat ${dvShellQuote(p.join(_root, 'server.pid'))} 2>/dev/null); '
              'if [ -n "\$pid" ]; then kill -TERM "\$pid" 2>/dev/null; fi; true'
        else
          _deployer.target.restart!,
      ].join('\n'));
      if (removed.exitCode != 0) throw StateError(removed.stderr.trim());
      return;
    }
    final DVHostResult switched =
        await _deployer._host.run(dvSwitchScript(p.join(_root, 'releases', to), current));
    if (switched.exitCode != 0) throw StateError('could not switch to $to: ${switched.stderr.trim()}');
    final DVHostResult restarted = await _deployer._host.run(_deployer.target.restart ?? _deployer._runScript());
    if (restarted.exitCode != 0) {
      throw StateError('the restart failed: ${restarted.stderr.trim()}${restarted.stdout.trim()}');
    }
  }

  @override
  Future<int?> weightOf(String release) async {
    final String? live = await _liveRelease(_deployer);
    return live == release ? 100 : 0;
  }
}

/// The release `current` points at, or null.
Future<String?> _liveRelease(DVServerDeployer deployer) async {
  final DVHostResult read = await deployer._host.run('readlink ${dvShellQuote(p.join(deployer.target.root, 'current'))}');
  final String target = read.stdout.trim();
  return read.exitCode != 0 || target.isEmpty ? null : p.basename(target);
}

/// The history beside the releases, with the live release added when it
/// was deployed before the history was kept.
Future<DVReleaseHistory> _loadHistory(DVServerDeployer deployer) async {
  final String root = deployer.target.root;
  final DVHostResult read = await deployer._host.run('cat ${dvShellQuote(p.join(root, 'history.json'))}');
  DVReleaseHistory history = DVReleaseHistory(onDiagnostic: (String code, String message) {});
  if (read.exitCode == 0 && read.stdout.trim().isNotEmpty) {
    try {
      history = DVReleaseHistory.fromJson((jsonDecode(read.stdout) as Map).cast<String, Object?>(),
          onDiagnostic: (String code, String message) {});
    } on Object catch (error) {
      deployer._out('   ${p.join(root, 'history.json')} could not be read ($error); starting a new one.');
    }
  }
  final String? live = await _liveRelease(deployer);
  if (live == null || history.current?.id == live) return history;
  final String directory = p.join(root, 'releases', live);
  final DVHostResult recorded = await deployer._host.run('cat ${dvShellQuote(p.join(directory, 'release.json'))}');
  DVReleaseRecord? record;
  if (recorded.exitCode == 0) {
    try {
      record = DVReleaseRecord.fromJson((jsonDecode(recorded.stdout) as Map).cast<String, Object?>());
    } on Object {
      record = null;
    }
  }
  final DateTime? last = history.current?.at;
  final DateTime stamped = _stampTime(live) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  final DateTime at = last != null && !stamped.isAfter(last) ? last.add(const Duration(milliseconds: 1)) : stamped;
  if (record == null) {
    final DVHostResult sum = await deployer._host.run('cat ${dvShellQuote(p.join(directory, 'server.sha256'))}');
    final String digest = sum.exitCode == 0 ? sum.stdout.trim() : '';
    record = DVReleaseRecord(
      id: live,
      commit: 'unknown',
      artifact: digest.isEmpty ? 'unknown' : 'sha256:$digest',
      protocolVersion: 0,
      migrationPlan: null,
      releasedBy: 'unknown',
      releasedAt: at,
    );
  }
  if (record.id != live) record = null;
  history.deployed(live, provenance: record, at: at);
  return history;
}

/// The time a release directory's name records (yyyyMMddHHmmssSSS, UTC).
DateTime? _stampTime(String name) {
  final Match? m = RegExp(r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})(\d{3})$').firstMatch(name);
  if (m == null) return null;
  final List<int> v = <int>[for (int i = 1; i <= 7; i++) int.parse(m.group(i)!)];
  return DateTime.utc(v[0], v[1], v[2], v[3], v[4], v[5], v[6]);
}

Future<void> _saveHistory(DVServerDeployer deployer, DVReleaseHistory history) async {
  final String path = p.join(deployer.target.root, 'history.json');
  final DVHostResult saved = await deployer._host.run(
      'printf %s ${dvShellQuote(const JsonEncoder.withIndent('  ').convert(history.toJson()))} > ${dvShellQuote('$path.part')} '
      '&& mv -f ${dvShellQuote('$path.part')} ${dvShellQuote(path)}');
  if (saved.exitCode != 0) deployer._out('   Could not write $path: ${saved.stderr.trim()}');
}

String _commit() {
  try {
    final ProcessResult result = Process.runSync('git', <String>['rev-parse', 'HEAD']);
    final String commit = '${result.stdout}'.trim();
    return result.exitCode == 0 && commit.isNotEmpty ? commit : 'unknown';
  } on ProcessException {
    return 'unknown';
  }
}

String _releasedBy() {
  final String user = Platform.environment['USER'] ?? Platform.environment['USERNAME'] ?? 'unknown';
  return '$user@${Platform.localHostname}';
}
