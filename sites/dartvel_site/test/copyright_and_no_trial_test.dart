// Owner, 30 Dec 2026.
//
// "No free trial on any of my apps": Dartvel Cloud and Studio Pro are paid
// from the first day, so nothing this site says offers a trial, a free month
// or a "Start free". (The framework's billing docs describe a trial option
// other developers can give their own customers; that is a capability, not
// our offer, and it is allowed only on the docs pages about billing.)
//
// "Copyright should be SigmaDev Digital, not Daniel Effiong": the footer says
// "© <year> SigmaDev Digital Ltd" and links to Dartvel's page on the
// SigmaDev tools site, from dartvel.copyright in pubspec.yaml.
import 'dart:io';

import 'package:dartvel_site/components/site.dart';
import 'package:dartvel_site/dartvel_client/dartvel_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaml/yaml.dart';

final RegExp _trialOffer = RegExp(
  r'free trial|start free|try (it )?free|first month free|month free|days? free|free for \d|trial period|try free',
  caseSensitive: false,
);

/// The site's pages and components, except the docs pages that document the
/// billing capability for other developers' apps.
List<File> shippedSources() => <File>[
      for (final FileSystemEntity file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.replaceAll(r'\', '/').endsWith('pages/docs/billing.dart') &&
            !file.path.replaceAll(r'\', '/').contains('/dartvel_client/'))
          file,
    ];

void main() {
  test('nothing the site says offers a free trial', () {
    final List<String> offers = <String>[
      for (final File file in shippedSources())
        for (final RegExpMatch match in _trialOffer.allMatches(file.readAsStringSync()))
          '${file.path}: ${match.group(0)}',
    ];
    expect(offers, isEmpty);
  });

  test('no page claims the copyright for a person', () {
    final RegExp personal = RegExp(r'(©|&copy;|\(c\)|copyright)[^\n]{0,20}Daniel Effiong|Made by Daniel Effiong',
        caseSensitive: false);
    final List<String> claims = <String>[
      for (final File file in shippedSources())
        if (personal.hasMatch(file.readAsStringSync())) file.path,
    ];
    expect(claims, isEmpty);
  });

  test('dartvel.copyright names SigmaDev Digital Ltd and Dartvel\'s tools page', () {
    final YamlMap pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
    final YamlMap copyright = (pubspec['dartvel'] as YamlMap)['copyright'] as YamlMap;
    expect(copyright['holder'], 'SigmaDev Digital Ltd');
    expect(copyright['url'], 'https://dartvel.tools.sigmadev.digital');
    expect(copyright['label'], 'SigmaDev Digital Ltd: more apps');
    expect(DartvelConfig.copyrightHolder, 'SigmaDev Digital Ltd');
    expect(DartvelConfig.copyrightUrl, 'https://dartvel.tools.sigmadev.digital');
  });

  testWidgets('the footer carries the copyright link from that configuration',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SiteScroll(<Widget>[DVText('Body')]))));
    await tester.pump();
    final Finder footer = find.byType(SiteFooter, skipOffstage: false);
    final Finder link = find.descendant(of: footer, matching: find.byType(DVCopyrightLink, skipOffstage: false));
    expect(link, findsOneWidget);
    final DVCopyrightLink copyright = tester.widget<DVCopyrightLink>(link);
    expect(copyright.holder, 'SigmaDev Digital Ltd');
    expect(copyright.url, 'https://dartvel.tools.sigmadev.digital');
    expect(
      find.descendant(of: footer, matching: find.text('© ${DateTime.now().year} SigmaDev Digital Ltd', skipOffstage: false)),
      findsOneWidget,
    );
  });
}
