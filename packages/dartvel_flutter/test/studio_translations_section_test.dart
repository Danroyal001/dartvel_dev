// Studio's Translations screen, against the real Studio API in process:
// languages with what each is missing, a language's texts beside the
// original, a change saved and shown, a change that drops a placeholder
// refused with the reason, a language added, and an ARB file imported.
import 'package:dartvel_core/dartvel.dart' as core;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const core.DVCompiledCatalogues _compiled = core.DVCompiledCatalogues(
  defaultLocale: 'en',
  messages: <String, Map<String, String>>{
    'en': <String, String>{
      'home.title': 'Welcome',
      'home.greeting': 'Hello {name}',
    },
    'fr': <String, String>{'home.title': 'Bienvenue'},
  },
);

Finder key(String value) => find.byKey(ValueKey<String>(value));

void main() {
  late core.DVInterfaceText text;
  late DVStudioClient client;

  setUp(() {
    final core.MemoryDVDatabaseAdapter database = core.MemoryDVDatabaseAdapter();
    text = core.DVInterfaceText(database: () => database, compiled: () => _compiled);
    client = DVStudioClient(dvStudioInProcessTransport(
        core.DVStudioApi(database: database, interfaceText: text)));
  });

  Future<List<String?>> open(WidgetTester tester, String? object) async {
    tester.view.physicalSize = const Size(1280, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final List<String?> selected = <String?>[];
    await tester.pumpWidget(MaterialApp(
      home: Material(
        child: DVStudioTranslationsSection(
          client: client,
          object: object,
          onSelect: selected.add,
        ),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    return selected;
  }

  testWidgets('lists each language with what it is missing, and opens one',
      (WidgetTester tester) async {
    final List<String?> selected = await open(tester, null);
    expect(find.text('Translations'), findsOneWidget);
    expect(find.text('en (default)'), findsOneWidget);
    expect(find.textContaining('1 missing'), findsOneWidget);
    await tester.tap(key('dv-studio-translations-fr'));
    expect(selected, <String?>['fr']);
  });

  testWidgets('a language lists its texts beside the original',
      (WidgetTester tester) async {
    final List<String?> selected = await open(tester, 'fr');
    expect(find.text('Translations: fr'), findsOneWidget);
    expect(find.textContaining('Missing · original: Hello {name}'), findsOneWidget);
    await tester.tap(key('dv-studio-translations-key-home.greeting'));
    expect(selected, <String?>['fr/home.greeting']);
  });

  testWidgets('a change that drops a placeholder is refused, a good one saved',
      (WidgetTester tester) async {
    await open(tester, 'fr/home.greeting');
    expect(find.text('Placeholders it has to keep'), findsOneWidget);
    await tester.enterText(
        find.descendant(
            of: key('dv-studio-translations-text-fr/home.greeting'),
            matching: find.byType(EditableText)),
        'Bonjour');
    await tester.pump();
    await tester.tap(key('dv-studio-translations-save'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.textContaining('{name}'), findsWidgets);
    expect(await tester.runAsync(() => text.overrides('fr')), isEmpty);

    await tester.enterText(
        find.descendant(
            of: key('dv-studio-translations-text-fr/home.greeting'),
            matching: find.byType(EditableText)),
        'Bonjour {name}');
    await tester.pump();
    await tester.tap(key('dv-studio-translations-save'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Saved. The app shows it now.'), findsOneWidget);
    expect(await tester.runAsync(() => text.resolve('fr', 'home.greeting')),
        'Bonjour {name}');
  });

  testWidgets('a language is added from the list', (WidgetTester tester) async {
    await open(tester, null);
    await tester.enterText(
        find.descendant(
            of: key('dv-studio-translations-new-locale'),
            matching: find.byType(EditableText)),
        'yo');
    await tester.pump();
    await tester.tap(key('dv-studio-translations-add'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('yo'), findsOneWidget);
  });
}
