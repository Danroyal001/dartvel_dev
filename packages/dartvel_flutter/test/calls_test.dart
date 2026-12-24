// DV.Calls in the Flutter layer: what the Android bridge answers, read off
// a device, and the page-facing pieces (DV.Calls, watch) on a target with
// no call backend. The bridge's answers are where a wrong reading still
// looks like an answer: a refused microphone read as an error, an empty
// description handed to the other side as if it were one.
import 'package:dartvel_core/dartvel.dart' show DVCallConnection;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/calls/calls_bridge_json.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the Android bridge answers', () {
    test('an open that worked is nothing to report', () {
      expect(() => dvCallOpenAnswer('{}'), returnsNormally);
    });

    test('a device that cannot call is unavailable, in its own words', () {
      expect(
        () => dvCallOpenAnswer('{"unavailable":"Microphone permission was refused."}'),
        throwsA(isA<DVCallUnavailable>().having((DVCallUnavailable e) => e.reason, 'reason', 'Microphone permission was refused.')),
      );
    });

    test('an error is an error, not unavailable', () {
      expect(() => dvCallOpenAnswer('{"error":"WebRTC could not create a peer connection."}'), throwsStateError);
      expect(() => dvCallOpenAnswer('not json'), throwsStateError);
    });

    test('a description is the SDP, and an empty one is refused', () {
      expect(dvCallSdpAnswer('{"sdp":"v=0\\r\\no=- 1 2 IN IP4 127.0.0.1\\r\\n"}'), startsWith('v=0'));
      expect(() => dvCallSdpAnswer('{"sdp":""}'), throwsStateError);
      expect(() => dvCallSdpAnswer('{}'), throwsStateError);
      expect(() => dvCallSdpAnswer('{"error":"open the call first"}'),
          throwsA(isA<StateError>().having((StateError e) => e.message, 'message', 'open the call first')));
    });

    test('drained states become connection changes, unknown words skipped', () {
      expect(dvCallConnections('["connecting","connected","bogus","disconnected","failed","closed"]'), <DVCallConnection>[
        DVCallConnection.connecting,
        DVCallConnection.connected,
        DVCallConnection.disconnected,
        DVCallConnection.failed,
        DVCallConnection.closed,
      ]);
      expect(dvCallConnections('[]'), isEmpty);
      expect(dvCallConnections('{}'), isEmpty);
    });

    test('availability carries the reason it is not', () {
      expect(dvCallAvailability('{"available":true}'), (true, ''));
      expect(dvCallAvailability('{"available":false,"problem":"This device has no microphone."}'),
          (false, 'This device has no microphone.'));
      expect(dvCallAvailability('garbage').$1, isFalse);
    });
  });

  group('DV.Calls on a target with no call backend', () {
    // flutter test runs on the host VM, which is neither Android nor a
    // browser: the honest answer there is unavailable.
    test('available() is false', () async {
      expect(await DV.Calls.available(), isFalse);
    });

    test('a call is unavailable and says calls are not built here yet', () async {
      final DVCall call = DV.Calls.audio();
      await expectLater(call.offer(), throwsA(isA<DVCallUnavailable>()));
      expect(call.state, DVCallState.unavailable);
      expect(call.problem, 'Calls are not built for this device yet.');
    });

    test('audio() passes the ICE servers through', () {
      const DVIceServer turn = DVIceServer(urls: <String>['turn:turn.example.com'], username: 'u', credential: 'c');
      expect(DV.Calls.audio(iceServers: const <DVIceServer>[turn]).iceServers, const <DVIceServer>[turn]);
      expect(DV.Calls.audio().iceServers, DVCall.publicStun);
    });
  });

  testWidgets('watch rebuilds the widget on every state change', (WidgetTester tester) async {
    final DVCall call = DV.Calls.audio();
    final List<DVCallState> built = <DVCallState>[];
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Builder(builder: (BuildContext context) {
        final DVCallState state = call.watch(context);
        built.add(state);
        return Text(state.name);
      }),
    ));
    expect(find.text('idle'), findsOneWidget);
    await tester.runAsync(() async {
      await call.offer().catchError((Object _) => '');
    });
    await tester.pump();
    expect(find.text('unavailable'), findsOneWidget);
    expect(built.first, DVCallState.idle);
    expect(built.last, DVCallState.unavailable);
  });
}
