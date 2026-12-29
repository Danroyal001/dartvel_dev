/// The route-status gate: the same pages asked of the candidate and of the
/// release it replaces, compared route by route.
///
/// A health path that answers 200 says the process is up, not that the pages
/// still render. This gate asks the routes themselves -- the health path, the
/// routes a build says changed, the routes a project names -- and rolls back
/// on a route that answered on the previous release and fails on the
/// candidate. A route already failing before is not the candidate's doing and
/// is not held against it; with no previous release there is no baseline, so
/// any failing route rolls back.
library;

import 'dart:async';

import 'release_gates.dart';

/// The status each route answered with on [release], null for a route that
/// did not answer, or null for the whole map when the release was not asked.
///
/// [phase] says which run is meant: before any traffic it is a trial of the
/// candidate on a port of its own, before promotion it is the live address.
typedef DVRouteStatusSource =
    FutureOr<Map<String, int?>?> Function(String release, DVReleasePhase phase);

/// Rolls back on a route that regressed against the previous release.
final class DVRouteStatusGate implements DVReleaseGate {
  DVRouteStatusGate({
    required this.source,
    this.name = 'routes',
    this.phases = const <DVReleasePhase>{
      DVReleasePhase.beforeDeploy,
      DVReleasePhase.beforePromotion,
    },
  });

  final DVRouteStatusSource source;

  @override
  final String name;

  /// Both by default. Leave [DVReleasePhase.beforeDeploy] out when nothing
  /// can ask the candidate before it takes traffic: no trial run, no
  /// routes, and a gate with nothing to read holds.
  @override
  final Set<DVReleasePhase> phases;

  /// A route that answered: anything but a server error, a missing page or
  /// no answer. A redirect is an answer: a guarded page sends a stranger to
  /// sign in.
  static bool answered(int? status) =>
      status != null && status < 500 && status != 404;

  static String _describe(int? status) => status == null ? 'no answer' : '$status';

  @override
  Future<DVGateOutcome> evaluate(DVReleaseGateContext context) async {
    final String candidate = context.candidate.id;
    final String? previous = context.previous?.id;
    final Map<String, int?>? now;
    final Map<String, int?>? before;
    try {
      now = await source(candidate, context.phase);
      before = previous == null ? null : await source(previous, context.phase);
    } catch (error) {
      return DVGateOutcome.hold(name, 'the routes could not be asked: $error');
    }
    if (now == null || now.isEmpty) {
      return DVGateOutcome.hold(
        name,
        'no route was asked of $candidate, and an empty check is not a clean one',
      );
    }

    final List<String> regressions = <String>[];
    final List<String> routes = now.keys.toList()..sort();
    for (final String route in routes) {
      final int? status = now[route];
      if (answered(status)) continue;
      if (before == null) {
        regressions.add('$route answers ${_describe(status)}');
        continue;
      }
      // A route the previous release was not asked, or already failed, is
      // not a regression the candidate made.
      if (!before.containsKey(route) || !answered(before[route])) continue;
      regressions.add(
        '$route answers ${_describe(status)} where $previous answered '
        '${_describe(before[route])}',
      );
    }
    final Map<String, Object?> evidence = <String, Object?>{
      'candidate': <String, int?>{for (final String r in routes) r: now[r]},
      if (before != null) 'previous': before,
    };
    if (regressions.isNotEmpty) {
      return DVGateOutcome.rollBack(
        name,
        '$candidate ${previous == null ? 'fails' : 'regressed against $previous'}: '
        '${regressions.join('; ')}',
        evidence: evidence,
      );
    }
    return DVGateOutcome.pass(name, evidence: evidence);
  }
}
