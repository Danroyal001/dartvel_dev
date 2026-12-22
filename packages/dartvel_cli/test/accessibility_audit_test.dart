// The accessibility gate: what fails a release.
//
// DV.Accessibility.contrast() and .tapTarget() existed as checks a developer
// calls by hand in a widget test, which means they run when someone remembers.
// Nothing failed a build on an accessibility regression, so a page could lose
// its headings or ship a nameless button and no signal existed anywhere.
//
// The data is already there: `dartvel build web` drives a real browser over
// every route and captures the semantics tree. This audits that tree, which is
// what a screen reader will actually be handed rather than what the source
// suggests.
import 'package:dartvel_cli/src/build/accessibility_audit.dart';
import 'package:dartvel_cli/src/build/semantic_html.dart';
import 'package:test/test.dart';

DVSemanticNode node({
  String? role,
  int? level,
  String? label,
  String? href,
  List<DVSemanticNode> children = const <DVSemanticNode>[],
}) =>
    DVSemanticNode(
      role: role,
      headingLevel: level,
      label: label,
      href: href,
      children: children,
    );

List<DVA11yFinding> audit(List<DVSemanticNode> nodes) =>
    dvAuditSemantics(route: '/page', nodes: nodes);

/// The same, on a page that already has a heading.
///
/// Used where the test is about a control's name: without a heading the page
/// also fails page-heading, which is true but is not what is being isolated.
List<DVA11yFinding> onNamedPage(List<DVSemanticNode> nodes) => audit(
      <DVSemanticNode>[node(level: 1, label: 'Page'), ...nodes],
    );

void main() {
  group('a page with nothing wrong', () {
    test('reports nothing', () {
      expect(
        audit(<DVSemanticNode>[
          node(level: 1, label: 'Orders'),
          node(role: 'link', label: 'Back to home', href: '/'),
          node(role: 'button', label: 'Save'),
        ]),
        isEmpty,
      );
    });
  });

  group('things a screen reader cannot announce', () {
    test('a link with no text', () {
      // "link" is all a screen reader has to offer the user.
      final List<DVA11yFinding> found =
          onNamedPage(<DVSemanticNode>[node(role: 'link', href: '/orders')]);

      expect(found, hasLength(1));
      expect(found.single.rule, 'link-name');
      expect(found.single.route, '/page');
    });

    test('a button with no name', () {
      final List<DVA11yFinding> found =
          onNamedPage(<DVSemanticNode>[node(role: 'button')]);

      expect(found.single.rule, 'control-name');
    });

    test('whitespace is not a name', () {
      expect(onNamedPage(<DVSemanticNode>[node(role: 'button', label: '   ')]),
          hasLength(1));
    });

    test('a nameless node with no role is not a finding', () {
      // Plenty of semantics nodes are structural. Reporting those would bury
      // the ones that matter under noise nobody can act on.
      expect(onNamedPage(<DVSemanticNode>[node()]), isEmpty);
    });

    test('it looks inside children, not just the top level', () {
      final List<DVA11yFinding> found = onNamedPage(<DVSemanticNode>[
        node(children: <DVSemanticNode>[
          node(children: <DVSemanticNode>[node(role: 'button')]),
        ]),
      ]);

      expect(found, hasLength(1));
    });
  });

  group('heading structure', () {
    test('a page with no h1 is reported', () {
      // The heading is how a screen reader user knows what the page is.
      final List<DVA11yFinding> found =
          audit(<DVSemanticNode>[node(level: 2, label: 'Section')]);

      expect(found.map((DVA11yFinding f) => f.rule), contains('page-heading'));
    });

    test('a skipped level is reported', () {
      // h1 then h3 tells a user navigating by heading that they missed one.
      final List<DVA11yFinding> found = audit(<DVSemanticNode>[
        node(level: 1, label: 'Orders'),
        node(level: 3, label: 'Details'),
      ]);

      expect(found.map((DVA11yFinding f) => f.rule), contains('heading-order'));
    });

    test('going back up a level is fine', () {
      // h1, h2, h3, h2 is an ordinary document, not a skip.
      expect(
        audit(<DVSemanticNode>[
          node(level: 1, label: 'A'),
          node(level: 2, label: 'B'),
          node(level: 3, label: 'C'),
          node(level: 2, label: 'D'),
        ]).map((DVA11yFinding f) => f.rule),
        isNot(contains('heading-order')),
      );
    });

    test('an empty heading is reported', () {
      expect(
        audit(<DVSemanticNode>[node(level: 1)])
            .map((DVA11yFinding f) => f.rule),
        contains('heading-name'),
      );
    });

    test('a second h1 is not an error', () {
      // Sectioned documents legitimately have more than one, and flagging it
      // would train people to ignore the channel.
      expect(
        audit(<DVSemanticNode>[
          node(level: 1, label: 'A'),
          node(level: 1, label: 'B'),
        ]),
        isEmpty,
      );
    });

    test('a page with no headings at all is reported once, not twice', () {
      final List<DVA11yFinding> found = audit(<DVSemanticNode>[
        node(role: 'button', label: 'Save'),
      ]);

      expect(found, hasLength(1));
      expect(found.single.rule, 'page-heading');
    });
  });

  group('an empty capture', () {
    test('is not audited, because there is nothing to judge', () {
      // A route that captured nothing is already fatal at the capture step,
      // and reporting "no h1" on top of it would point at the wrong problem.
      expect(audit(const <DVSemanticNode>[]), isEmpty);
    });
  });

  group('the gate', () {
    test('findings across routes are collected together', () {
      final List<DVA11yFinding> all = <DVA11yFinding>[
        ...dvAuditSemantics(route: '/a', nodes: <DVSemanticNode>[
          node(level: 1, label: 'A'),
          node(role: 'button'),
        ]),
        ...dvAuditSemantics(route: '/b', nodes: <DVSemanticNode>[
          node(level: 1, label: 'B'),
          node(role: 'link'),
        ]),
      ];

      expect(all.map((DVA11yFinding f) => f.route), <String>['/a', '/b']);
    });

    test('a finding says what to do, not just what is wrong', () {
      final DVA11yFinding f =
          onNamedPage(<DVSemanticNode>[node(role: 'button')]).single;

      expect(f.message, isNotEmpty);
      expect(f.toString(), contains('/page'));
      expect(f.toString(), contains('control-name'));
    });
  });

  // `dartvel build` draws every page in a browser served by a static file
  // server: nothing answers the application's backend calls. A page whose
  // level 1 heading shows a value from its backend (a hotel's name) is drawn
  // with that heading empty, the walk leaves the empty heading out, and the
  // gate used to say "headings but no level 1" -- about a state no reader
  // ever sees, without saying how the page had been drawn.
  group('a page drawn with no backend answers', () {
    const DVCaptureContext noBackend = DVCaptureContext(
      unansweredRequests: <String>['POST /api/site'],
      emptyHeadingLevels: <int>[1],
      treePath: '.dart_tool/dartvel_semantics/index.json',
    );

    test('an h1 empty only because its data was empty does not fail', () {
      final List<DVA11yFinding> found = dvAuditSemantics(
        route: '/',
        nodes: <DVSemanticNode>[node(level: 2, label: 'Rooms')],
        capture: noBackend,
      );
      expect(found.where((DVA11yFinding f) => f.blocking), isEmpty);
      final DVA11yFinding advisory = found.single;
      expect(advisory.rule, 'page-heading');
      expect(advisory.message, contains('no backend answers'));
      expect(advisory.message, contains('POST /api/site'));
      expect(advisory.message, contains('.dart_tool/dartvel_semantics/index.json'));
    });

    test('an empty h1 on a page that asked its backend nothing fails', () {
      // Nothing was missing, so the heading is empty for every reader.
      final List<DVA11yFinding> found = dvAuditSemantics(
        route: '/',
        nodes: <DVSemanticNode>[node(level: 2, label: 'Rooms')],
        capture: const DVCaptureContext(emptyHeadingLevels: <int>[1]),
      );
      final DVA11yFinding f = found.single;
      expect(f.blocking, isTrue);
      expect(f.rule, 'heading-name');
      expect(f.message, contains('level 1'));
    });

    test('no h1 at all still fails, and says how the page was drawn', () {
      final List<DVA11yFinding> found = dvAuditSemantics(
        route: '/',
        nodes: <DVSemanticNode>[node(level: 2, label: 'Rooms')],
        capture: const DVCaptureContext(
          unansweredRequests: <String>['POST /api/site'],
          treePath: '.dart_tool/dartvel_semantics/index.json',
        ),
      );
      final DVA11yFinding f = found.single;
      expect(f.blocking, isTrue);
      expect(f.rule, 'page-heading');
      expect(f.message, contains('no backend answers'));
      expect(f.message, contains('.dart_tool/dartvel_semantics/index.json'));
    });

    test('a nameless button is still a failure, whatever the data', () {
      final List<DVA11yFinding> found = dvAuditSemantics(
        route: '/',
        nodes: <DVSemanticNode>[
          node(level: 1, label: 'Hotel'),
          node(role: 'button'),
        ],
        capture: noBackend,
      );
      expect(found.single.blocking, isTrue);
      expect(found.single.rule, 'control-name');
    });

    test('an advisory is printed, not failed, and needs no waiver', () {
      final DVA11yVerdict verdict = DVA11yWaivers.parse(null).apply(
        dvAuditSemantics(
          route: '/',
          nodes: <DVSemanticNode>[node(level: 2, label: 'Rooms')],
          capture: noBackend,
        ),
      );
      expect(verdict.ok, isTrue);
      expect(verdict.advisories, hasLength(1));
    });

    test('the capture context round-trips through its file', () {
      final DVCaptureContext read = DVCaptureContext.fromJson(
        noBackend.toJson(),
        treePath: noBackend.treePath,
      );
      expect(read.unansweredRequests, noBackend.unansweredRequests);
      expect(read.emptyHeadingLevels, noBackend.emptyHeadingLevels);
    });
  });
}
