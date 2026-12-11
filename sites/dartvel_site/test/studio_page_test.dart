// Studio has its own page, and Studio Pro on it is what dartvel_studio_pro
// ships.
//
// The owner's complaint was that the visual workflow builder, the part of
// Studio Pro a buyer would pay for, was one small card on /cloud under a Figma
// heading. So /studio exists, the header reaches it, the workflow builder has
// its own section inside Studio Pro, and the Pro cards' Built and Planned
// badges are held to the enterprise package when a checkout of it is present.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Source with line comments dropped, so a comment cannot satisfy a check.
String code(String path) =>
    File(path)
        .readAsLinesSync()
        .where((String l) => !l.trimLeft().startsWith('//'))
        .join('\n');

/// The text of [source] from [start] to the next top-level section marker.
String sectionFrom(String source, String start) {
  final int at = source.indexOf(start);
  if (at < 0) return '';
  final int next = source.indexOf(RegExp(r"Eyebrow\('"), at + start.length);
  return source.substring(at, next < 0 ? source.length : next);
}

/// Every `SiteCard('title', ..., built: x)` in [source], title to flag.
Map<String, bool?> cardFlags(String source) => <String, bool?>{
  for (final Match m in RegExp(
    r"SiteCard\(\s*'((?:[^'\\]|\\.)*)'((?:[^()]|\([^()]*\))*)\)",
  ).allMatches(source))
    m[1]!.replaceAll(
      r"\'",
      "'",
    ): RegExp(r'built:\s*(true|false)').firstMatch(m[2]!) == null
        ? null
        : RegExp(r'built:\s*(true|false)').firstMatch(m[2]!)![1] == 'true',
};

/// Where a checkout of the private enterprise repository might be.
Directory? enterpriseStudioPro() {
  for (final String root in <String>[
    if (Platform.environment['DARTVEL_ENTERPRISE'] != null)
      Platform.environment['DARTVEL_ENTERPRISE']!,
    '../../../dartvel_enterprise',
    '/workspaces/dartvel_enterprise',
  ]) {
    final Directory dir = Directory('$root/packages/dartvel_studio_pro');
    if (dir.existsSync()) return dir;
  }
  return null;
}

/// What Studio Pro ships, as the page must badge it.
const Map<String, bool> kProCards = <String, bool>{
  'Figma import': true,
  'Revision history': true,
  'Multi-user editing and approval': true,
  'Enterprise SSO': false,
};

void main() {
  const String page = 'lib/pages/studio.dart';

  test('/studio is a page, and the header links to it', () {
    expect(File(page).existsSync(), isTrue, reason: 'no lib/pages/studio.dart');
    final String header = code('lib/components/site.dart');
    expect(
      RegExp(r"NavLink\('Studio', '/studio'\)").allMatches(header).length,
      2,
      reason: 'the phone and desktop headers both need the Studio link',
    );
  });

  test('the free Studio and Studio Pro are separate sections', () {
    final String source = code(page);
    expect(source, contains("Eyebrow('FREE STUDIO'"));
    expect(source, contains("Eyebrow('STUDIO PRO'"));
    final String free = sectionFrom(source, "Eyebrow('FREE STUDIO'");
    expect(free, contains('dartvel admin grant'));
    expect(free, contains('web-server'));
    // Nothing Pro is sold as free.
    for (final String title in kProCards.keys) {
      expect(free, isNot(contains(title)), reason: '$title is Pro');
    }
  });

  test('frontend and backend functions are free, above Studio Pro', () {
    final String source = code(page);
    final int pro = source.indexOf("Eyebrow('STUDIO PRO'");
    final int functions = source.indexOf(
      "Eyebrow('FRONTEND AND BACKEND FUNCTIONS'",
    );
    // Free: a page builder whose buttons can do nothing is not a page
    // builder, so the section sits with the free Studio, before Pro.
    expect(functions, greaterThan(0), reason: 'no functions section');
    expect(
      functions,
      lessThan(pro),
      reason: 'the function builders are free, so they come before Pro',
    );
    expect(
      File(
        '../../packages/dartvel_flutter/lib/src/studio/functions/'
        'function_section.dart',
      ).existsSync(),
      isTrue,
      reason: 'the builder ships in the open-source framework',
    );
    final String section = sectionFrom(
      source,
      "Eyebrow('FRONTEND AND BACKEND FUNCTIONS'",
    );
    // What Export writes, as toDartSource() writes it: a typed backend
    // function, and a frontend function calling it through the client.
    expect(section, contains('@DVBackendFunction()'));
    expect(
      section,
      contains('Future<String> _welcomeCustomer(String email, bool wantsNews)'),
    );
    expect(
      section,
      contains("import '../dartvel_client/dartvel_client.dart';"),
    );
    expect(
      section,
      contains('await welcomeCustomer(email: email, wantsNews: wantsNews);'),
    );
    // Inputs are typed: an Object? parameter is validated by nothing.
    expect(section, isNot(contains('Object?')));
    // Nothing parses a SET/CALL/CONDITION listing; the page showed one as if
    // it were a language.
    expect(section, isNot(contains('CONDITION ')));
    expect(section.toLowerCase(), contains('deploy'));
    expect(section.toLowerCase(), contains('drop the builder'));
  });

  test('Studio Pro comes with Dartvel Cloud, on every page that sells it', () {
    for (final String path in <String>[
      page,
      'lib/pages/cloud.dart',
      'lib/pages/index.dart',
    ]) {
      final String source = code(path);
      final String pro = sectionFrom(
        source,
        path == 'lib/pages/index.dart'
            ? "Eyebrow('STUDIO'"
            : "Eyebrow('STUDIO PRO'",
      );
      expect(pro, contains('Dartvel Cloud'), reason: path);
    }
  });

  test("the free Studio cards use the names on Studio's own rail", () {
    // A reader who opens Studio after reading this page should find each
    // section under the name the page gave it.
    final String rail = File(
      '../../packages/dartvel_flutter/lib/src/studio/studio_server.dart',
    ).readAsStringSync();
    final List<String> labels = <String>[
      // The sections' own labels, not every label in the file: the account
      // control's Semantics(label: 'Sign out') is not a section, and matching
      // any label: made the page promise a card for it.
      for (final Match m in RegExp(
        r"DVStudioSection\(\s*id: '[^']+',\s*label: '([^']+)'",
      ).allMatches(rail))
        m[1]!,
    ];
    expect(labels, isNotEmpty);
    final String free = sectionFrom(code(page), "Eyebrow('IN THE FREE STUDIO'");
    final String titles = cardFlags(free).keys.join(' | ');
    for (final String label in labels) {
      expect(titles, contains(label), reason: 'no card names ');
    }
  });

  test('every screen Studio serves has a card, under the name on its rail', () {
    // The rail test above reads DVStudioSection labels and sees only some of
    // the screens. dvStudioScreens is the list the server serves, one address
    // each, so Analytics and Platforms cannot be left off the page again.
    final String document = File(
      '../../packages/dartvel_core/lib/src/admin/studio_document.dart',
    ).readAsStringSync();
    // Only dvStudioScreens: the sign-in and setup pages declared after it are
    // the exceptions to the rail, not screens on it.
    final int listStart = document.indexOf(
      'const List<DVStudioScreenSpec> dvStudioScreens',
    );
    final String list = document.substring(
      listStart,
      document.indexOf('];', listStart),
    );
    final List<String> labels = <String>[
      for (final Match m in RegExp(
        r"DVStudioScreenSpec\(\s*id: '[^']+',\s*label: '([^']+)'",
      ).allMatches(list))
        m[1]!,
    ];
    expect(labels, hasLength(15), reason: 'dvStudioScreens changed size');
    final String free = sectionFrom(code(page), "Eyebrow('IN THE FREE STUDIO'");
    final String titles = cardFlags(free).keys.join(' | ');
    for (final String label in labels) {
      expect(titles, contains(label), reason: 'no card names $label');
    }
  });

  test('Studio Pro is said the same way on every page that mentions it', () {
    const String sentence =
        'Studio Pro is built and is part of Dartvel Cloud '
        'plans, but Cloud does not deliver it yet.';
    // Adjacent literals are one sentence, so join the source's line breaks.
    String flat(String path) =>
        code(path)
            .replaceAll(RegExp(r"'\s*\n\s*'"), '')
            .replaceAll(RegExp(r'\s+'), ' ');
    for (final String path in <String>[
      page,
      'lib/pages/cloud.dart',
      'lib/pages/terms.dart',
    ]) {
      expect(flat(path), contains(sentence), reason: path);
    }
    // And none says Pro is planned for Cloud or open now.
    expect(
      flat('lib/pages/cloud.dart'),
      isNot(contains('Studio Pro is planned')),
    );
    expect(flat(page), isNot(contains('Studio Pro comes with Dartvel Cloud')));
  });

  test('Studio deploys; the page never says publish', () {
    // The button in Studio reads Deploy, as dartvel deploy does.
    expect(code(page), isNot(matches(RegExp('publish', caseSensitive: false))));
  });

  test('the Pro cards are badged as dartvel_studio_pro ships them', () {
    final Map<String, bool?> cards = cardFlags(code(page));
    for (final MapEntry<String, bool> card in kProCards.entries) {
      expect(
        cards[card.key],
        card.value,
        reason: '${card.key} should be built: ${card.value}',
      );
    }
  });

  test(
    'those badges match the enterprise package, when it is checked out',
    () {
      final Directory pro = enterpriseStudioPro()!;
      final String barrel = File('${pro.path}/lib/dartvel_studio_pro.dart')
          .readAsStringSync();
      final String lib = <String>[
        for (final FileSystemEntity e in Directory(
          '${pro.path}/lib',
        ).listSync(recursive: true))
          if (e is File && e.path.endsWith('.dart')) e.readAsStringSync(),
      ].join('\n');
      final Map<String, List<String>> evidence = <String, List<String>>{
        'Figma import': <String>['dvFigmaImportStudioSection'],
        'Revision history': <String>['dvHistoryStudioSection'],
        'Multi-user editing and approval': <String>[
          'class DVStudioCollaboration',
          'dvApprovalsStudioSection',
        ],
      };
      for (final MapEntry<String, List<String>> e in evidence.entries) {
        for (final String name in e.value) {
          expect(
            '$barrel\n$lib',
            contains(name),
            reason: '${e.key} is badged Built and $name is not in the package',
          );
        }
      }
      // SSO for a team is Pro in the business model and is not built there.
      expect(
        lib,
        isNot(matches(RegExp(r'\bSAML\b|\bSCIM\b'))),
        reason: 'Enterprise SSO is badged Planned but the package has it',
      );
    },
    skip: enterpriseStudioPro() == null
        ? 'no dartvel_enterprise checkout; set DARTVEL_ENTERPRISE to check'
        : false,
  );

  test('every screenshot the page shows is a bundled asset', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    final List<String> shots = <String>[
      for (final String path in <String>[page, 'lib/pages/index.dart'])
        for (final Match m in RegExp(
          r"StudioShot\(\s*'([^']+)'",
        ).allMatches(code(path)))
          m[1]!,
    ];
    expect(shots, isNotEmpty, reason: 'Studio is shown with no screenshot');
    for (final String shot in shots) {
      expect(File(shot).existsSync(), isTrue, reason: '$shot is missing');
      expect(
        pubspec,
        contains(shot.substring(0, shot.lastIndexOf('/') + 1)),
        reason: '$shot is not declared under flutter: assets:',
      );
    }
  });

  test('the cloud page points at /studio for Studio Pro', () {
    final String cloud = code('lib/pages/cloud.dart');
    final String pro = sectionFrom(cloud, "Eyebrow('STUDIO PRO'");
    expect(pro, contains("'/studio'"));
    // One place lists what Pro ships, so the two pages cannot disagree.
    expect(cardFlags(pro).keys.where(kProCards.containsKey), isEmpty);
  });

  test('the home page has a Studio section that links to /studio', () {
    final String home = code('lib/pages/index.dart');
    final String studio = sectionFrom(home, "Eyebrow('STUDIO'");
    expect(studio, isNotEmpty);
    expect(studio, contains("'/studio'"));
    expect(studio, contains('Studio Pro'));
  });
}
