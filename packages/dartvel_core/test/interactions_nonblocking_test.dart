// Counting is never in the way (owner, 5 Dec 2026): a tap returns before
// anything is sent, the network is never awaited by the control, and an
// endpoint that is dead or slow holds up nothing -- not the tap, not the next
// one, not the page that is shown.
import 'dart:async';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

/// A collector whose endpoint never answers, and what it was asked to send.
class DeadEndpoint {
  DeadEndpoint({bool autoFlush = true}) {
    collector = DVInteractions(
      settings: const DVInteractionSettings(),
      consented: () => true,
      session: DVMemoryInteractionSession(),
      send: (String body, {required bool beacon}) {
        calls.add(beacon);
        return never.future;
      },
      landing: Uri.parse('https://dorxtra.com/'),
      autoFlush: autoFlush,
    );
    collector.pageShown(DVPageView(location: Uri.parse('/services')));
  }

  final Completer<bool> never = Completer<bool>();
  late final DVInteractions collector;
  final List<bool> calls = <bool>[];
}

void main() {
  test('a tap returns before anything is sent, with the endpoint dead', () {
    final DeadEndpoint dead = DeadEndpoint();
    final Stopwatch watch = Stopwatch()..start();
    dead.collector.tapped(
        name: 'Book nails (opens WhatsApp)',
        destination: 'https://wa.me/2348086108910?text=Hello',
        track: 'book_whatsapp');
    watch.stop();
    // Synchronous: nothing was sent inside the tap, so nothing could wait.
    expect(dead.calls, isEmpty);
    expect(watch.elapsedMilliseconds, lessThan(50));
    expect(dead.collector.pending.last.name, 'book_whatsapp');
  });

  test('a booking tap leaves by beacon on the next turn, never awaited',
      () async {
    final DeadEndpoint dead = DeadEndpoint();
    dead.collector.tapped(
        name: 'Book on WhatsApp (opens WhatsApp)',
        destination: 'https://wa.me/2348086108910?text=Hello',
        track: 'book_whatsapp');
    expect(dead.calls, isEmpty, reason: 'not inside the tap');
    await Future<void>.delayed(Duration.zero);
    // Fire-and-forget: sendBeacon queues it in the browser, so it outlives
    // the page the visitor is leaving for WhatsApp.
    expect(dead.calls, <bool>[true]);
  });

  test('an outbound click leaves by beacon too; an inside click waits for the batch',
      () async {
    final DeadEndpoint dead = DeadEndpoint();
    dead.collector.tapped(name: 'Services', destination: '/services');
    await Future<void>.delayed(Duration.zero);
    expect(dead.calls, isEmpty);
    dead.collector.tapped(
        name: 'Instagram', destination: 'https://instagram.com/dor_xtra');
    await Future<void>.delayed(Duration.zero);
    expect(dead.calls, <bool>[true]);
  });

  test('a send that never answers holds up neither the next tap nor the next page',
      () async {
    final DeadEndpoint dead = DeadEndpoint();
    dead.collector.tapped(
        name: 'Book', destination: 'https://wa.me/1', track: 'book_whatsapp');
    await Future<void>.delayed(Duration.zero);
    final Stopwatch watch = Stopwatch()..start();
    dead.collector.pageShown(DVPageView(location: Uri.parse('/book')));
    dead.collector.tapped(
        name: 'Book again', destination: 'https://wa.me/1', track: 'book_whatsapp');
    watch.stop();
    expect(watch.elapsedMilliseconds, lessThan(50));
    expect(dead.collector.pending.map((DVInteraction i) => i.route),
        contains('/book'));
  });

  test('nothing is sent at start: a collector that is started reaches no network',
      () async {
    final DeadEndpoint dead = DeadEndpoint();
    await Future<void>.delayed(Duration.zero);
    expect(dead.calls, isEmpty);
    expect(dead.collector.pending.single.kind, DVInteractionKind.pageView);
  });
}
