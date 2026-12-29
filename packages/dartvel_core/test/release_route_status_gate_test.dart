// The route-status gate: the same pages asked of the candidate and of the
// release it replaces, compared route by route.
//
// The quiet failures: a page that used to render and now answers 500 while
// the health path still says 200; a page that used to exist and now answers
// 404; a candidate that answers nothing at all, read as "no regressions"
// because there was nothing to compare; and a page that was already broken
// on the previous release blamed on the candidate.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

final DateTime t0 = DateTime.utc(2026, 12, 28, 12);

DVReleaseRecord record(String id) => DVReleaseRecord(
  id: id,
  commit: 'commit-$id',
  artifact: 'sha256:$id',
  protocolVersion: 0,
  migrationPlan: null,
  releasedBy: 'deployer',
  releasedAt: t0,
);

DVReleaseGateContext context({
  DVReleasePhase phase = DVReleasePhase.beforePromotion,
  bool previous = true,
}) => DVReleaseGateContext(
  candidate: record('new'),
  previous: previous ? record('old') : null,
  phase: phase,
  percent: phase == DVReleasePhase.beforeDeploy ? 0 : 100,
  stepStartedAt: t0,
  now: t0.add(const Duration(seconds: 10)),
);

DVRouteStatusGate gate(Map<String, Map<String, int?>?> statuses) =>
    DVRouteStatusGate(
      source: (String release, DVReleasePhase phase) => statuses[release],
    );

void main() {
  test('read before any traffic and before promotion', () {
    expect(gate(const <String, Map<String, int?>>{}).phases, <DVReleasePhase>{
      DVReleasePhase.beforeDeploy,
      DVReleasePhase.beforePromotion,
    });
  });

  test('passes when every route answers as it did on the previous release', () async {
    final DVGateOutcome outcome = await gate(<String, Map<String, int?>>{
      'old': <String, int?>{'/': 200, '/about': 200, '/account': 302},
      'new': <String, int?>{'/': 200, '/about': 200, '/account': 302},
    }).evaluate(context());
    expect(outcome.verdict, DVGateVerdict.pass);
  });

  test('a route that rendered and now fails rolls back, naming it', () async {
    final DVGateOutcome outcome = await gate(<String, Map<String, int?>>{
      'old': <String, int?>{'/': 200, '/about': 200},
      'new': <String, int?>{'/': 200, '/about': 500},
    }).evaluate(context());
    expect(outcome.verdict, DVGateVerdict.rollBack);
    expect(outcome.reason, contains('/about'));
    expect(outcome.reason, contains('500'));
    expect(outcome.reason, contains('200'));
  });

  test('a page that existed and is now missing rolls back', () async {
    final DVGateOutcome outcome = await gate(<String, Map<String, int?>>{
      'old': <String, int?>{'/pricing': 200},
      'new': <String, int?>{'/pricing': 404},
    }).evaluate(context());
    expect(outcome.verdict, DVGateVerdict.rollBack);
    expect(outcome.reason, contains('/pricing'));
  });

  test('a route that does not answer at all rolls back', () async {
    final DVGateOutcome outcome = await gate(<String, Map<String, int?>>{
      'old': <String, int?>{'/': 200},
      'new': <String, int?>{'/': null},
    }).evaluate(context());
    expect(outcome.verdict, DVGateVerdict.rollBack);
    expect(outcome.reason, contains('no answer'));
  });

  test('a route already failing on the previous release is not blamed on the candidate', () async {
    final DVGateOutcome outcome = await gate(<String, Map<String, int?>>{
      'old': <String, int?>{'/': 200, '/legacy': 500},
      'new': <String, int?>{'/': 200, '/legacy': 500},
    }).evaluate(context());
    expect(outcome.verdict, DVGateVerdict.pass);
  });

  test('with no previous release a failing route still rolls back: there is no baseline to excuse it', () async {
    final DVGateOutcome outcome = await gate(<String, Map<String, int?>>{
      'new': <String, int?>{'/': 200, '/about': 503},
    }).evaluate(context(previous: false));
    expect(outcome.verdict, DVGateVerdict.rollBack);
    expect(outcome.reason, contains('/about'));
  });

  test('with no previous release, routes that answer pass', () async {
    final DVGateOutcome outcome = await gate(<String, Map<String, int?>>{
      'new': <String, int?>{'/': 200, '/sign-in': 302},
    }).evaluate(context(previous: false));
    expect(outcome.verdict, DVGateVerdict.pass);
  });

  test('nothing asked of the candidate holds: an empty check is not a clean one', () async {
    final DVGateOutcome none = await gate(<String, Map<String, int?>>{
      'old': <String, int?>{'/': 200},
    }).evaluate(context());
    expect(none.verdict, DVGateVerdict.hold);
    final DVGateOutcome empty = await gate(<String, Map<String, int?>>{
      'old': <String, int?>{'/': 200},
      'new': <String, int?>{},
    }).evaluate(context());
    expect(empty.verdict, DVGateVerdict.hold);
  });

  test('the source is asked with the phase, so a trial run and live traffic are told apart', () async {
    final List<DVReleasePhase> asked = <DVReleasePhase>[];
    final DVRouteStatusGate g = DVRouteStatusGate(
      source: (String release, DVReleasePhase phase) {
        asked.add(phase);
        return <String, int?>{'/': 200};
      },
    );
    await g.evaluate(context(phase: DVReleasePhase.beforeDeploy));
    expect(asked, everyElement(DVReleasePhase.beforeDeploy));
  });

  test('a gate told to read only before promotion is not read before any traffic', () {
    final DVRouteStatusGate g = DVRouteStatusGate(
      source: (String release, DVReleasePhase phase) => null,
      phases: const <DVReleasePhase>{DVReleasePhase.beforePromotion},
    );
    expect(g.phases, <DVReleasePhase>{DVReleasePhase.beforePromotion});
  });

  test('a source that throws holds rather than passing', () async {
    final DVRouteStatusGate g = DVRouteStatusGate(
      source: (String release, DVReleasePhase phase) => throw StateError('ssh lost'),
    );
    final DVGateOutcome outcome = await g.evaluate(context());
    expect(outcome.verdict, DVGateVerdict.hold);
    expect(outcome.reason, contains('ssh lost'));
  });
}
