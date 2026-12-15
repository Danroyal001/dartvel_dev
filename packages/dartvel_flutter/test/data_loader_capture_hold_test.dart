// A page that is still loading is not a page at rest.
//
// A route's page is a deferred library, and the route shows its loading state
// until the library has arrived and the page has drawn once. Moved to inside a
// running app, the build's semantics read looked at that state every 400 ms
// and judged the page finished when three looks agreed: no request was out
// (the code was fetched and was being compiled), no new resource had been
// fetched, and the text had not changed, because the loading state is only
// the shell. /product-category/plans-online of sigmadev.digital was written as
// its navigation and footer, no level-1 heading, and the build failed its own
// accessibility audit (15 Dec 2026). The page says so itself: while its data
// or code is on the way it holds the capture (DVCaptureHold), as the consent
// banner does while it waits for the stored answer.
import 'dart:async';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(DVCaptureHold.resetForTest);
  tearDown(DVCaptureHold.resetForTest);

  testWidgets('holds the capture while the page is loading and lets go once '
      'the page has drawn', (WidgetTester tester) async {
    final Completer<Object?> ready = Completer<Object?>();
    await tester.pumpWidget(
      MaterialApp(
        home: DvDataLoader(
          load: () => ready.future,
          child: const Text('The page'),
        ),
      ),
    );
    expect(
      DVCaptureHold.active,
      1,
      reason: 'the loading state looks exactly like a page at rest',
    );
    expect(find.text('The page'), findsNothing);

    ready.complete(null);
    await tester.pump();
    // The page is built in the frame after the future completes; the capture
    // may read once that frame has drawn it, and not before.
    await tester.pump();
    expect(find.text('The page'), findsOneWidget);
    expect(DVCaptureHold.active, 0);
  });

  testWidgets(
    'does not hold the capture on a page whose load is already done',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DvDataLoader(
            load: () => SynchronousFuture<Object?>(null),
            child: const Text('The page'),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('The page'), findsOneWidget);
      expect(DVCaptureHold.active, 0);
    },
  );

  testWidgets('lets go when the load fails, so a capture never waits on a '
      'broken page', (WidgetTester tester) async {
    final Completer<Object?> ready = Completer<Object?>();
    await tester.pumpWidget(
      MaterialApp(
        home: DvDataLoader(load: () => ready.future, child: const Text('Page')),
      ),
    );
    expect(DVCaptureHold.active, 1);
    ready.completeError(StateError('no data'));
    await tester.pump();
    await tester.pump();
    expect(DVCaptureHold.active, 0);
  });

  testWidgets('lets go when the page is left while it loads', (
    WidgetTester tester,
  ) async {
    final Completer<Object?> ready = Completer<Object?>();
    await tester.pumpWidget(
      MaterialApp(
        home: DvDataLoader(load: () => ready.future, child: const Text('Page')),
      ),
    );
    expect(DVCaptureHold.active, 1);
    await tester.pumpWidget(const SizedBox());
    expect(DVCaptureHold.active, 0);
  });

  testWidgets('holds again when the route\'s params change and the page '
      'loads again', (WidgetTester tester) async {
    Completer<Object?> ready = Completer<Object?>();
    Widget app(String depends) => MaterialApp(
      home: DvDataLoader(
        load: () => ready.future,
        dependsOn: depends,
        child: Text('Page $depends'),
      ),
    );
    await tester.pumpWidget(app('a'));
    ready.complete(null);
    await tester.pump();
    await tester.pump();
    expect(DVCaptureHold.active, 0);

    ready = Completer<Object?>();
    await tester.pumpWidget(app('b'));
    expect(DVCaptureHold.active, 1);
    ready.complete(null);
    await tester.pump();
    await tester.pump();
    expect(find.text('Page b'), findsOneWidget);
    expect(DVCaptureHold.active, 0);
  });
}
