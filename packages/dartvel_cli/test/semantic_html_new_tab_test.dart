// A link that leaves the site opens beside it on the server-rendered page too.
//
// Owner, 1 Dec 2026 (Dor Xtra: "the links should open in a new tab"). The
// running app already opens a link to another site in its own tab
// (link_interception.dart in dartvel_flutter: leaving the site belongs in its
// own tab). The page served before Flutter takes over wrote a plain anchor, so
// a click in that first second replaced the visitor's page instead.
import 'package:dartvel_cli/src/build/semantic_html.dart';
import 'dart:io';

import 'package:dartvel_cli/src/build/route_documents.dart' show dvOwnHostCheck;
import 'package:test/test.dart';

void main() {
  test('a link to another site opens in a new tab, without handing it this page', () {
    final String html = dvSemanticHtml(const <DVSemanticNode>[
      DVSemanticNode(href: 'https://www.tiktok.com/@dor_xtra', label: 'TikTok'),
    ]);
    expect(html, contains('href="https://www.tiktok.com/@dor_xtra" target="_blank" rel="noopener"'));
  });

  test('a page of this site stays in this tab', () {
    final String html = dvSemanticHtml(const <DVSemanticNode>[
      DVSemanticNode(href: '/services', label: 'Services'),
    ]);
    expect(html, isNot(contains('target=')));
  });

  test('mail and phone links are not navigations and get no tab', () {
    final String html = dvSemanticHtml(const <DVSemanticNode>[
      DVSemanticNode(href: 'mailto:hello@example.com', label: 'Email'),
      DVSemanticNode(href: 'tel:+2348000000000', label: 'Call'),
    ]);
    expect(html, isNot(contains('target=')));
  });

  test('a link to another site inside a sentence opens beside too', () {
    final String html = dvSemanticHtml(const <DVSemanticNode>[
      DVSemanticNode(children: <DVSemanticNode>[
        DVSemanticNode(label: 'See her work on', inSentence: true),
        DVSemanticNode(href: 'https://x.com/DorXtra', label: 'X', inSentence: true),
      ]),
    ]);
    expect(html, contains('href="https://x.com/DorXtra" target="_blank" rel="noopener"'));
  });

  test('a link to one of the application\'s own hosts stays in this tab', () {
    // dartvel.hosts and seo.siteUrl are this application, as the running app
    // treats them: following one is moving between pages, not leaving.
    final Directory root = Directory.systemTemp.createTempSync('dv_own_hosts');
    addTearDown(() => root.deleteSync(recursive: true));
    File('${root.path}/pubspec.yaml').writeAsStringSync('''
name: example
dartvel:
  seo:
    siteUrl: https://example.com
''');
    final String html = dvSemanticHtml(const <DVSemanticNode>[
      DVSemanticNode(href: 'https://example.com/pricing', label: 'Pricing'),
      DVSemanticNode(href: 'https://elsewhere.org/', label: 'Elsewhere'),
    ], ownHost: dvOwnHostCheck(root.path));
    expect(html, contains('href="https://example.com/pricing" title="Pricing"'));
    expect(html, contains('href="https://elsewhere.org/" target="_blank" rel="noopener"'));
  });

  test('a link to another site that asked for this tab stays in this tab', () {
    // DVNavLink(target: DVLinkTarget.sameTab) marks its node
    // dartvel:same-tab: the running app follows it in this tab, so the page
    // served before Flutter takes over must not open it beside (owner, 30 Dec
    // 2026: the footer's copyright link replaces the page).
    final String html = dvSemanticHtml(const <DVSemanticNode>[
      DVSemanticNode(href: 'https://dartvel.tools.sigmadev.digital', label: 'SigmaDev Digital Ltd: more apps', sameTab: true),
    ]);
    expect(html, contains('href="https://dartvel.tools.sigmadev.digital" title="SigmaDev Digital Ltd: more apps"'));
    expect(html, isNot(contains('target=')));
  });

  test('the same-tab mark survives the capture JSON', () {
    final List<DVSemanticNode> nodes = DVSemanticNode.listFromJson(
        '[{"href":"https://example.org/","label":"Example","sameTab":true}]');
    expect(nodes.single.sameTab, isTrue);
    expect(nodes.single.withoutModule().sameTab, isTrue);
    expect(nodes.single.withoutRow().sameTab, isTrue);
  });
}
