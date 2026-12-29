// The rail's scroll bar painted over the section names.
//
// With the Media, Redirects, Translations, Activity, Backups and API keys
// screens the rail has more sections than a 900-point laptop window holds, so
// it scrolls. On a desktop Flutter adds a scroll bar to every scroll view, and
// on a 76-point rail it was drawn over the right edge of every name:
// "Componen", "Site ma", "Translatio" (seen in a headless Chrome on a
// web-server build, 29 Dec 2026). The rail still scrolls, by wheel, drag and
// Tab; it just draws no bar over its own labels.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget host() => MaterialApp(
  home: Material(
    child: DVStudioScreen(
      sections: <DVStudioSection>[
        for (int index = 0; index < 24; index++)
          DVStudioSection(
            id: 'section$index',
            label: 'Section $index',
            icon: DVStudioIcons.page,
            build: (BuildContext context) => Text('screen $index'),
          ),
      ],
    ),
  ),
);

void main() {
  testWidgets(
    'a rail taller than the window scrolls without a bar over its names',
    (WidgetTester tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(1366, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();

      final Finder rail = find.byKey(const ValueKey<String>('dv-studio-rail'));
      expect(rail, findsOneWidget);
      expect(
        find.descendant(
          of: rail,
          matching: find.byWidgetPredicate(
            (Widget widget) => widget is RawScrollbar,
          ),
        ),
        findsNothing,
      );

      // Still reachable: the last section scrolls into view.
      final Finder last = find.byKey(
        const ValueKey<String>('dv-studio-section-section23'),
      );
      await tester.scrollUntilVisible(
        last,
        200,
        scrollable: find.descendant(
          of: rail,
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(find.text('screen 23'), findsOneWidget);
    },
  );
}
