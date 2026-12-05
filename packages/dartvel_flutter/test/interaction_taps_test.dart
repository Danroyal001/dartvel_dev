// Presses of the shell's controls reach interaction analytics, named by
// their accessible name, as the event `.track()` gives them, or not at all
// for `.untracked()` -- and the control still does what it does either way.
import 'package:dartvel_core/dartvel.dart'
    show
        DVInteractions,
        DVInteractionSettings,
        DVMemoryInteractionSession,
        DVPageView,
        DVPageViews;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) =>
    MaterialApp(home: Scaffold(body: Center(child: SizedBox(width: 320, child: child))));

void main() {
  late DVInteractions collector;
  late bool consented;

  setUp(() {
    consented = true;
    DVPageViews.resetForTesting();
    collector = DVInteractions(
      settings: const DVInteractionSettings(),
      consented: () => consented,
      session: DVMemoryInteractionSession(),
      send: (String body, {required bool beacon}) async => true,
      autoFlush: false,
      landing: Uri.parse('https://example.com/'),
    );
    DVInteractions.installForTest(collector);
    collector.pageShown(DVPageView(location: Uri.parse('/services')));
  });

  tearDown(DVInteractions.resetForTest);

  testWidgets('a pressed text control is counted as a click by its words',
      (WidgetTester tester) async {
    int presses = 0;
    await tester.pumpWidget(
        _app(DVText('Book now').modifier(DVModifier().onTap(() => presses++))));
    await tester.tap(find.text('Book now'));
    expect(presses, 1);
    final clicks = collector.pending.where((e) => e.kind.wire == 'click');
    expect(clicks.single.name, 'Book now');
    expect(clicks.single.route, '/services');
  });

  testWidgets('.track() counts the press as the named event',
      (WidgetTester tester) async {
    await tester.pumpWidget(_app(DVText('Book on WhatsApp')
        .modifier(DVModifier().onTap(() {}).track('book_whatsapp'))));
    await tester.tap(find.text('Book on WhatsApp'));
    final events = collector.pending.where((e) => e.kind.wire == 'event');
    expect(events.single.name, 'book_whatsapp');
    expect(events.single.element, 'Book on WhatsApp');
  });

  testWidgets('.untracked() is never counted, and still works',
      (WidgetTester tester) async {
    int presses = 0;
    await tester.pumpWidget(_app(DVText('Private')
        .modifier(DVModifier().onTap(() => presses++).untracked())));
    await tester.tap(find.text('Private'));
    expect(presses, 1);
    expect(collector.pending.where((e) => e.kind.wire != 'page_view'), isEmpty);
  });

  testWidgets('without consent nothing is counted, and the control works',
      (WidgetTester tester) async {
    consented = false;
    collector.consentChanged();
    int presses = 0;
    await tester.pumpWidget(
        _app(DVText('Book now').modifier(DVModifier().onTap(() => presses++))));
    await tester.tap(find.text('Book now'));
    expect(presses, 1);
    expect(collector.pending, isEmpty);
  });

  test('a name that is not an event name is refused where it is written', () {
    expect(() => DVModifier().track('Book WhatsApp'), throwsArgumentError);
  });
}
