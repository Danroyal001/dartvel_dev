// DV.Calls: a one-to-one audio call, where the application carries the two
// descriptions between the sides itself. The device half is a backend the
// platform supplies; what is pinned here is the state a page reads, because
// a call that says `live` while nothing is connected, or `waiting` after
// the microphone was refused, is a screen that lies to the person holding
// the remote.
import 'dart:async';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

/// Lets queued microtasks and zero-length timers run.
Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  late DVFakeCallBackend backend;

  setUp(() {
    backend = DVFakeCallBackend();
    DVCall.backendResolver = () => backend;
  });

  tearDown(() {
    DVCall.backendResolver = null;
  });

  group('DVIceServer', () {
    test('round-trips through JSON, leaving empty credentials out', () {
      const DVIceServer turn = DVIceServer(
        urls: <String>['turn:turn.example.com:3478'],
        username: 'room-12',
        credential: 'secret',
      );
      expect(turn.toJson(), <String, Object?>{
        'urls': <String>['turn:turn.example.com:3478'],
        'username': 'room-12',
        'credential': 'secret',
      });
      final DVIceServer back = DVIceServer.fromJson(turn.toJson());
      expect(back.urls, turn.urls);
      expect(back.username, 'room-12');
      expect(back.credential, 'secret');
      expect(
        DVIceServer.fromJson(<String, Object?>{'urls': 'stun:stun.example.com'}).toJson(),
        <String, Object?>{
          'urls': <String>['stun:stun.example.com'],
        },
      );
    });

    test('refuses a server with no address instead of calling nowhere', () {
      expect(() => DVIceServer.fromJson(<String, Object?>{'username': 'x'}), throwsArgumentError);
      expect(() => DVIceServer.fromJson('stun:x'), throwsArgumentError);
    });

    test('the default is two public STUN servers', () {
      expect(DVCall.publicStun, hasLength(1));
      expect(DVCall.publicStun.single.urls, <String>['stun:stun.l.google.com:19302', 'stun:stun.cloudflare.com:3478']);
    });
  });

  group('the caller', () {
    test('offer opens the microphone, makes the offer and waits', () async {
      final DVCall call = DVCall(iceServers: const <DVIceServer>[
        DVIceServer(urls: <String>['stun:stun.example.com']),
      ]);
      expect(call.state, DVCallState.idle);
      final List<DVCallState> seen = <DVCallState>[];
      call.changes.listen(seen.add);
      final String sdp = await call.offer();
      expect(sdp, backend.offerSdp);
      expect(call.state, DVCallState.waiting);
      expect(backend.openedWith?.single.urls, <String>['stun:stun.example.com']);
      await settle();
      expect(seen, <DVCallState>[DVCallState.preparing, DVCallState.waiting]);
      expect(call.problem, '');
      expect(call.connectedAt, isNull);
    });

    test('accept applies the answer, then the connection makes it live', () async {
      final DVCall call = DVCall();
      final List<DVCallState> seen = <DVCallState>[];
      call.changes.listen(seen.add);
      await call.offer();
      await call.accept('v=0 answer');
      expect(backend.remoteAnswer, 'v=0 answer');
      expect(call.state, DVCallState.connecting);
      expect(call.connectedAt, isNull);
      backend.emit(DVCallConnection.connected);
      await settle();
      expect(call.state, DVCallState.live);
      expect(call.connectedAt, isNotNull);
      expect(seen, <DVCallState>[
        DVCallState.preparing,
        DVCallState.waiting,
        DVCallState.connecting,
        DVCallState.live,
      ]);
    });

    test('accept before offer is a mistake in the app, said as one', () async {
      final DVCall call = DVCall();
      expect(() => call.accept('v=0'), throwsStateError);
      expect(call.state, DVCallState.idle);
    });

    test('an empty answer is refused rather than applied', () async {
      final DVCall call = DVCall();
      await call.offer();
      expect(() => call.accept('  '), throwsArgumentError);
      expect(call.state, DVCallState.waiting);
    });

    test('a call is used once: a second offer is refused', () async {
      final DVCall call = DVCall();
      await call.offer();
      expect(() => call.offer(), throwsStateError);
    });
  });

  group('the callee', () {
    test('answer applies the offer, returns the answer and connects', () async {
      final DVCall call = DVCall();
      final List<DVCallState> seen = <DVCallState>[];
      call.changes.listen(seen.add);
      final String sdp = await call.answer('v=0 offer');
      expect(sdp, backend.answerSdp);
      expect(backend.remoteOffer, 'v=0 offer');
      expect(call.state, DVCallState.connecting);
      backend.emit(DVCallConnection.connected);
      await settle();
      expect(call.state, DVCallState.live);
      expect(seen, <DVCallState>[DVCallState.preparing, DVCallState.connecting, DVCallState.live]);
    });

    test('an empty offer is refused before the microphone opens', () async {
      final DVCall call = DVCall();
      expect(() => call.answer(''), throwsArgumentError);
      expect(backend.openedWith, isNull);
      expect(call.state, DVCallState.idle);
    });
  });

  group('hanging up', () {
    test('stops the microphone, closes and ends; twice is safe', () async {
      final DVCall call = DVCall();
      await call.offer();
      await call.hangUp();
      expect(call.state, DVCallState.ended);
      expect(backend.closes, 1);
      await call.hangUp();
      expect(call.state, DVCallState.ended);
      expect(backend.closes, 1);
    });

    test('before anything started is safe and ends the call', () async {
      final DVCall call = DVCall();
      await call.hangUp();
      expect(call.state, DVCallState.ended);
      expect(backend.closes, 0);
      expect(() => call.offer(), throwsStateError);
    });

    test('the other side closing ends the call and releases the microphone', () async {
      final DVCall call = DVCall();
      await call.answer('v=0 offer');
      backend.emit(DVCallConnection.connected);
      await settle();
      backend.emit(DVCallConnection.closed);
      await settle();
      expect(call.state, DVCallState.ended);
      expect(backend.closes, 1);
    });

    test('a connection event after hanging up changes nothing', () async {
      final DVCall call = DVCall();
      await call.answer('v=0 offer');
      await call.hangUp();
      backend.emit(DVCallConnection.connected);
      await settle();
      expect(call.state, DVCallState.ended);
    });

    test('a failure while the offer is being made after hangUp does not revive it', () async {
      final Completer<void> gate = Completer<void>();
      backend.holdOpen = gate.future;
      final DVCall call = DVCall();
      final Future<String> offered = call.offer();
      await settle();
      await call.hangUp();
      gate.complete();
      await expectLater(offered, throwsStateError);
      expect(call.state, DVCallState.ended);
      // The microphone the late open took is released too.
      expect(backend.closes, greaterThanOrEqualTo(1));
    });
  });

  group('unavailable', () {
    test('no backend on this target: unavailable, in plain words', () async {
      DVCall.backendResolver = null;
      final DVCall call = DVCall();
      await expectLater(call.offer(), throwsA(isA<DVCallUnavailable>()));
      expect(call.state, DVCallState.unavailable);
      expect(call.problem, 'Calls are not built for this device yet.');
    });

    test('a resolver that answers null is the same', () async {
      DVCall.backendResolver = () => null;
      final DVCall call = DVCall();
      await expectLater(call.answer('v=0'), throwsA(isA<DVCallUnavailable>()));
      expect(call.state, DVCallState.unavailable);
      expect(call.problem, 'Calls are not built for this device yet.');
    });

    test('a refused microphone says so, and hanging up keeps the reason', () async {
      backend.unavailableReason = 'Microphone permission was refused.';
      final DVCall call = DVCall();
      final List<DVCallState> seen = <DVCallState>[];
      call.changes.listen(seen.add);
      await expectLater(
        call.offer(),
        throwsA(isA<DVCallUnavailable>().having((DVCallUnavailable e) => e.reason, 'reason', 'Microphone permission was refused.')),
      );
      expect(call.state, DVCallState.unavailable);
      expect(call.problem, 'Microphone permission was refused.');
      await call.hangUp();
      expect(call.state, DVCallState.unavailable);
      expect(call.problem, 'Microphone permission was refused.');
      await settle();
      expect(seen, <DVCallState>[DVCallState.preparing, DVCallState.unavailable]);
    });
  });

  group('failed', () {
    test('the network path failing fails the call and releases the microphone', () async {
      final DVCall call = DVCall();
      await call.offer();
      await call.accept('v=0 answer');
      backend.emit(DVCallConnection.failed);
      await settle();
      expect(call.state, DVCallState.failed);
      expect(call.problem, isNotEmpty);
      expect(backend.closes, 1);
      await call.hangUp();
      expect(call.state, DVCallState.failed);
      expect(backend.closes, 1);
    });

    test('a short drop that comes back stays live', () async {
      final DVCall call = DVCall(disconnectGrace: const Duration(milliseconds: 50));
      await call.answer('v=0 offer');
      backend.emit(DVCallConnection.connected);
      await settle();
      backend.emit(DVCallConnection.disconnected);
      await settle();
      expect(call.state, DVCallState.live);
      backend.emit(DVCallConnection.connected);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(call.state, DVCallState.live);
    });

    test('a drop that lasts longer than the grace fails the call', () async {
      final DVCall call = DVCall(disconnectGrace: const Duration(milliseconds: 30));
      await call.answer('v=0 offer');
      backend.emit(DVCallConnection.connected);
      await settle();
      backend.emit(DVCallConnection.disconnected);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(call.state, DVCallState.failed);
      expect(call.problem, contains('lost'));
      expect(backend.closes, 1);
    });

    test('a backend error while making the offer fails the call with its words', () async {
      backend.offerError = StateError('createOffer rejected');
      final DVCall call = DVCall();
      await expectLater(call.offer(), throwsStateError);
      expect(call.state, DVCallState.failed);
      expect(call.problem, contains('createOffer rejected'));
      expect(backend.closes, 1);
    });

    test('a bad answer from the other side fails the call', () async {
      backend.acceptError = const FormatException('not an SDP');
      final DVCall call = DVCall();
      await call.offer();
      await expectLater(call.accept('garbage'), throwsFormatException);
      expect(call.state, DVCallState.failed);
      expect(call.problem, contains('not an SDP'));
    });
  });

  test('changes is a broadcast stream: two widgets can watch one call', () async {
    final DVCall call = DVCall();
    final List<DVCallState> first = <DVCallState>[];
    final List<DVCallState> second = <DVCallState>[];
    call.changes.listen(first.add);
    call.changes.listen(second.add);
    await call.offer();
    await settle();
    expect(first, second);
    expect(first, isNotEmpty);
  });
}
