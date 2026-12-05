// Counting never stands between a visitor and what they pressed (owner,
// 5 Dec 2026): with the analytics endpoint dead, the first frame is drawn at
// once and a booking link opens WhatsApp on the same tap; the count goes
// afterwards, by beacon, and nothing waits for it.
import 'dart:async';

import 'package:dartvel_core/dartvel.dart'
    show DVInteractions, DVInteractionSettings, DVMemoryInteractionSession, DVPageView, DVPageViews;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String booking = 'https://wa.me/2348086108910?text=Hello%20(via%20dorxtra.com)';

void main() {
  late List<String> events;
  late Completer<bool> never;

  setUp(() {
    events = <String>[];
    never = Completer<bool>();
    DVPageViews.resetForTesting();
    final DVInteractions collector = DVInteractions(
      settings: const DVInteractionSettings(),
      consented: () => true,
      session: DVMemoryInteractionSession(),
      // The endpoint is dead: every send hangs for ever.
      send: (String body, {required bool beacon}) {
        events.add(beacon ? 'beacon' : 'fetch');
        return never.future;
      },
      landing: Uri.parse('https://dorxtra.com/'),
    );
    DVInteractions.installForTest(collector);
    collector.pageShown(DVPageView(location: Uri.parse('/services')));
    DVLinkOpener.install((String path, {bool newTab = false}) => events.add('open $path'));
  });

  tearDown(() {
    DVInteractions.resetForTest();
    DVLinkOpener.reset();
  });

  Widget app() => MaterialApp(
        home: Scaffold(
          body: Center(
            child: DVNavLink.external(
              booking,
              track: 'book_whatsapp',
              semanticLabel: 'Book nails (opens WhatsApp)',
              child: const Text('Book nails'),
            ),
          ),
        ),
      );

  testWidgets('the first frame is drawn while the endpoint never answers',
      (WidgetTester tester) async {
    await tester.pumpWidget(app());
    expect(find.text('Book nails'), findsOneWidget);
    // Starting and showing a page reached no network at all.
    expect(events.where((String e) => e != 'open $booking'), isEmpty);
  });

  testWidgets('a booking tap opens WhatsApp on the same tap; the count goes after, by beacon',
      (WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('Book nails'));
    // Opened inside the tap, before anything was sent.
    expect(events, <String>['open $booking']);
    // The next turn of the event loop (a zero-length timer; pump() with no
    // duration only drains microtasks).
    await tester.pump(Duration.zero);
    expect(events, <String>['open $booking', 'beacon']);
    // A second tap is not held up by the first send, which never ends.
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('Book nails'));
    expect(events.where((String e) => e.startsWith('open')).length, 2);
  });
}
