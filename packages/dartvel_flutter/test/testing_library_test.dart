// package:dartvel_flutter/testing.dart: what an application's widget tests
// import to find a Dartvel control by its tooltip.
//
// flutter_test 3.50's find.byTooltip matches only flutter/material's Tooltip
// when the tooltip adds nothing to the semantics tree, and a Dartvel control
// names itself once, by its own label, with a material_ui Tooltip excluded
// from semantics: find.byTooltip finds nothing there. `dartvel upgrade
// --project` rewrites an app's tests to find.dvTooltip, so the library must be
// public, and must find what find.byTooltip used to.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: Center(child: child)));

void main() {
  testWidgets('finds a Dartvel control by its tooltip, which find.byTooltip cannot',
      (WidgetTester tester) async {
    await tester.pumpWidget(_host(
        DVBox(const Icon(Icons.close)).minimumTapTarget().tooltip('Close').onTap(() {})));
    expect(find.dvTooltip('Close'), findsOneWidget);
    expect(find.dvTooltip(RegExp('^Clo')), findsOneWidget);
    expect(find.dvTooltip('Open'), findsNothing);
  });

  testWidgets('finds an ordinary material_ui Tooltip too, as find.byTooltip does',
      (WidgetTester tester) async {
    await tester.pumpWidget(_host(const Tooltip(message: 'Help', child: Text('?'))));
    expect(find.dvTooltip('Help'), findsOneWidget);
    expect(find.byTooltip('Help'), findsOneWidget);
  });
}
