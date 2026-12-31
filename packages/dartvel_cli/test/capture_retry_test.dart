// A capture that comes back short under load is read again before the gate
// judges it.
//
// sigmadev.digital's build read 282 routes on a loaded server and one of them,
// /sigmaone/logistics, came back as its header and footer: no h1, nothing of
// the page itself, while its sibling pages were whole. The accessibility gate
// failed the 75-minute build on it. Reading that one route again would have
// drawn it. A route that is still short after the retries still fails: the
// retry is for a slow machine, not a way past the gate.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/accessibility_audit.dart';
import 'package:dartvel_cli/src/build/capture_completeness.dart';
import 'package:dartvel_cli/src/build/semantic_html.dart';
import 'package:dartvel_cli/src/build/semantics_capture.dart' show dvCaptureSettleFor;
import 'package:test/test.dart';

/// The page as it was meant to be read: the shell and the page's own content.
final String _full = jsonEncode(<Object?>[
  <String, Object?>{'role': 'banner', 'label': 'SigmaDev', 'children': <Object?>[]},
  <String, Object?>{
    'role': 'main',
    'children': <Object?>[
      <String, Object?>{'role': 'heading', 'level': 1, 'label': 'Logistics', 'children': <Object?>[]},
      <String, Object?>{'label': 'Track every delivery.', 'children': <Object?>[]},
    ],
  },
  <String, Object?>{'role': 'contentinfo', 'label': '© 2026 SigmaDev Digital Ltd', 'children': <Object?>[]},
]);

/// What the loaded server produced: the header and footer, nothing between.
final String _shellOnly = jsonEncode(<Object?>[
  <String, Object?>{'role': 'banner', 'label': 'SigmaDev', 'children': <Object?>[]},
  <String, Object?>{'role': 'contentinfo', 'label': '© 2026 SigmaDev Digital Ltd', 'children': <Object?>[]},
]);

DVCaptureAttempt _attempt(String tree, {List<int> emptyHeadings = const <int>[]}) =>
    DVCaptureAttempt(tree: tree, emptyHeadingLevels: emptyHeadings);

void main() {
  test('a retry waits longer than the read before it', () {
    const Duration settle = Duration(seconds: 20);
    expect(dvCaptureSettleFor(settle, 0), settle);
    expect(dvCaptureSettleFor(settle, 1), const Duration(seconds: 40));
    expect(dvCaptureSettleFor(settle, 2), const Duration(seconds: 60));
  });

  group('dvCaptureLooksIncomplete', () {
    test('a page with its h1 is complete', () {
      expect(dvCaptureLooksIncomplete(_attempt(_full)), isFalse);
    });

    test('an empty tree is incomplete', () {
      expect(dvCaptureLooksIncomplete(_attempt('[]')), isTrue);
    });

    test('the shell with no page heading is incomplete', () {
      expect(dvCaptureLooksIncomplete(_attempt(_shellOnly)), isTrue);
    });

    test('an h1 that is there with no text is not a short capture', () {
      // Its text is data the capture had no backend for; reading again draws
      // the same empty heading, and the gate already judges that case.
      expect(dvCaptureLooksIncomplete(_attempt(_shellOnly, emptyHeadings: <int>[1])), isFalse);
    });

    test('an h1 nested anywhere counts', () {
      final String nested = jsonEncode(<Object?>[
        <String, Object?>{
          'children': <Object?>[
            <String, Object?>{
              'children': <Object?>[
                <String, Object?>{'role': 'heading', 'level': 1, 'label': 'Deep', 'children': <Object?>[]},
              ],
            },
          ],
        },
      ]);
      expect(dvCaptureLooksIncomplete(_attempt(nested)), isFalse);
    });
  });

  group('dvCaptureWithRetries', () {
    test('an empty body once, then full, passes after one retry, logged by route', () async {
      final List<String> log = <String>[];
      final List<int> attempts = <int>[];
      final DVCaptureAttempt result = await dvCaptureWithRetries(
        '/sigmaone/logistics',
        (int attempt) async {
          attempts.add(attempt);
          return _attempt(attempt == 0 ? _shellOnly : _full);
        },
        log: log.add,
      );
      expect(result.tree, _full);
      expect(attempts, <int>[0, 1]);
      expect(log, hasLength(1));
      expect(log.single, contains('/sigmaone/logistics'));

      // And the gate passes on what was kept.
      final List<DVA11yFinding> findings = dvAuditSemantics(
        route: '/sigmaone/logistics',
        nodes: DVSemanticNode.listFromJson(result.tree),
      );
      expect(findings.where((DVA11yFinding finding) => finding.blocking), isEmpty);
    });

    test('a complete first read is not read again', () async {
      final List<String> log = <String>[];
      int calls = 0;
      await dvCaptureWithRetries('/', (int attempt) async {
        calls++;
        return _attempt(_full);
      }, log: log.add);
      expect(calls, 1);
      expect(log, isEmpty);
    });

    test('a route that stays empty is read three times in all and still fails the gate', () async {
      final List<String> log = <String>[];
      final List<int> attempts = <int>[];
      final DVCaptureAttempt result = await dvCaptureWithRetries(
        '/sigmaone/logistics',
        (int attempt) async {
          attempts.add(attempt);
          return _attempt('[]');
        },
        log: log.add,
      );
      expect(attempts, <int>[0, 1, 2]);
      expect(log, hasLength(greaterThanOrEqualTo(2)));
      expect(log.every((String line) => line.contains('/sigmaone/logistics')), isTrue);
      // An empty tree is not a drawn route, so the capture count comes up
      // short and the build fails there.
      final bool drew = DVSemanticNode.listFromJson(result.tree).isNotEmpty;
      expect(drew, isFalse);
      expect(dvVerifyCapture(captured: drew ? 1 : 0, expected: 1).ok, isFalse);
    });

    test('a route that stays shell-only still fails the accessibility gate', () async {
      final DVCaptureAttempt result = await dvCaptureWithRetries(
        '/sigmaone/logistics',
        (int attempt) async => _attempt(_shellOnly),
        log: (_) {},
      );
      final List<DVA11yFinding> findings = dvAuditSemantics(
        route: '/sigmaone/logistics',
        nodes: DVSemanticNode.listFromJson(result.tree),
      );
      expect(
        findings.where((DVA11yFinding finding) => finding.blocking && finding.rule == 'page-heading'),
        isNotEmpty,
      );
    });
  });

  // The real cause of the failed build: the bad read was stored in the build
  // cache and replayed on every rebuild as "unchanged, reused".
  group('the build cache', () {
    late Directory outputs;
    setUp(() => outputs = Directory.systemTemp.createTempSync('dv_capture_cache_'));
    tearDown(() => outputs.deleteSync(recursive: true));

    test('a capture with no page body is not stored', () {
      File('${outputs.path}/tree.json').writeAsStringSync(_shellOnly);
      expect(dvCaptureOutputsCacheable(outputs), isFalse);
      File('${outputs.path}/tree.json').writeAsStringSync('[]');
      expect(dvCaptureOutputsCacheable(outputs), isFalse);
    });

    test('a whole capture is stored', () {
      File('${outputs.path}/tree.json').writeAsStringSync(_full);
      expect(dvCaptureOutputsCacheable(outputs), isTrue);
    });

    test('a stored entry with no body reads as a miss', () {
      // What an older build stored for /sigmaone/logistics.
      File('${outputs.path}/tree.json').writeAsStringSync(_shellOnly);
      File('${outputs.path}/context.json').writeAsStringSync(
          jsonEncode(<String, Object?>{'unansweredRequests': <Object?>[], 'emptyHeadingLevels': <Object?>[]}));
      expect(dvCaptureOutputsCacheable(outputs), isFalse);
    });

    test('an entry with no tree at all reads as a miss', () {
      expect(dvCaptureOutputsCacheable(outputs), isFalse);
    });

    test('an h1 drawn empty for want of data is still reusable', () {
      File('${outputs.path}/tree.json').writeAsStringSync(_shellOnly);
      File('${outputs.path}/context.json').writeAsStringSync(
          jsonEncode(<String, Object?>{'unansweredRequests': <Object?>['POST /api/x'], 'emptyHeadingLevels': <Object?>[1]}));
      expect(dvCaptureOutputsCacheable(outputs), isTrue);
    });
  });
}
