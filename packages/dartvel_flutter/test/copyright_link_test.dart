// The footer's copyright line is a real link (owner, 30 Dec 2026): a
// `DVNavLink`, so the server-rendered page has an <a> a keyboard reaches and a
// screen reader names, with a tooltip, and the line says the current year.
import 'dart:ui' show Tristate;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pump(WidgetTester tester, Widget subject) async {
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: subject))));
  await tester.pump();
}

void main() {
  testWidgets('says © <this year> <holder> and links to another site in this tab',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pump(
      tester,
      const DVCopyrightLink(
        holder: 'SigmaDev Digital Ltd',
        url: 'https://dartvel.tools.sigmadev.digital',
        label: 'SigmaDev Digital Ltd: more apps',
      ),
    );
    final int year = DateTime.now().year;
    expect(find.text('© $year SigmaDev Digital Ltd'), findsOneWidget);

    final DVNavLink link = tester.widget<DVNavLink>(find.byType(DVNavLink));
    expect(link.externalUrl, 'https://dartvel.tools.sigmadev.digital');
    // The owner's footer link replaces the page; it does not open a tab.
    expect(link.target, DVLinkTarget.sameTab);
    expect(link.semanticLabel, 'SigmaDev Digital Ltd: more apps');

    final SemanticsNode node = tester.getSemantics(find.byType(DVNavLink));
    final SemanticsData data = node.getSemanticsData();
    expect(data.flagsCollection.isLink, isTrue);
    expect(data.linkUrl.toString(), 'https://dartvel.tools.sigmadev.digital');
    expect(data.label, 'SigmaDev Digital Ltd: more apps');
    // Keyboard-focusable.
    expect(data.flagsCollection.isFocused, isNot(Tristate.none));
    // The server-rendered page keeps it in this tab too.
    expect(data.identifier, dvSameTabSemanticsIdentifier);
    semantics.dispose();
  });

  testWidgets('a page of the app is a route link, named by its words',
      (WidgetTester tester) async {
    await pump(tester, const DVCopyrightLink(holder: 'My Shop', url: '/'));
    final DVNavLink link = tester.widget<DVNavLink>(find.byType(DVNavLink));
    expect(link.externalUrl, isNull);
    expect(link.to.path, '/');
    expect(link.semanticLabel, isNull);
    expect(find.text('© ${DateTime.now().year} My Shop'), findsOneWidget);
  });
}
