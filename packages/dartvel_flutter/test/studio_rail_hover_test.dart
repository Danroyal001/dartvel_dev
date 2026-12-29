// The rail's hover fill was a fixed near-black, drawn under the light
// theme's dark section names: the item under the pointer read as a blank dark
// tile. It now follows the theme.
import 'dart:math' as math;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late SqliteDVDatabaseAdapter database;

  setUp(() {
    database = SqliteDVDatabaseAdapter.memory();
    DV.Database.configure(database);
    DVPageStore.resetCache();
  });

  tearDown(() {
    database.close();
    DVPageStore.resetCache();
  });

  testWidgets('a rail name under the pointer stays readable in a light theme',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ThemeData theme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6C4BF4)),
    );
    DVStudioStyle.bindTheme(theme);
    addTearDown(() => DVStudioStyle.dark = false);
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      home: Material(
        child: DVStudioScreen(sections: <DVStudioSection>[
          DVStudioSection(
            id: 'modules',
            label: 'Modules',
            build: (BuildContext context) => const Text('Modules screen'),
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    final Finder item =
        find.byKey(const ValueKey<String>('dv-studio-section-modules'));
    final TestGesture mouse =
        await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(item));
    await tester.pumpAndSettle();

    final Container tile = tester.widget<Container>(find
        .descendant(of: item, matching: find.byType(Container))
        .first);
    final Color fill = (tile.decoration! as BoxDecoration).color!;
    final Text name = tester.widget<Text>(
        find.descendant(of: item, matching: find.text('Modules')));
    final Color ink = name.style?.color ?? DVStudioStyle.railInk;
    final double lighter =
        math.max(fill.computeLuminance(), ink.computeLuminance());
    final double darker =
        math.min(fill.computeLuminance(), ink.computeLuminance());
    // WCAG's contrast for text: 4.5 to 1.
    expect((lighter + 0.05) / (darker + 0.05), greaterThanOrEqualTo(4.5),
        reason: 'the name is $ink on $fill');
    debugDefaultTargetPlatformOverride = null;
  });
}
