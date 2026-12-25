/// `DV.Calls` on Android, over JNI.
///
/// The WebRTC work is the generated `DartvelCalls` Java class, which
/// `dartvel build android` writes for a project that declares
/// `dartvel.calls`. This starts an operation there, polls for the answer,
/// and drains the connection's changes on a timer -- no callback crosses
/// JNI, as with the billing and capture bridges.
library dartvel_flutter.calls.android_jni;

import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:jni/jni.dart';

import 'calls_bridge_json.dart';

/// The bridge class, or why it is not in this application.
(JClass?, String) _bridge() {
  try {
    return (JClass.forName(dvAndroidCallsBridgeClass), '');
  } on Object {
    return (
      null,
      'Calls are not in this build. Add `calls: true` under `dartvel:` in pubspec.yaml '
          'and build again with dartvel build.',
    );
  }
}

/// Whether this Android device can call, and why not.
Future<(bool, String)> dvAndroidCallsAvailable() async {
  final (JClass? bridge, String missing) = _bridge();
  if (bridge == null) return (false, missing);
  return dvCallAvailability(await _call(bridge, <String, Object?>{'op': 'available'}));
}

/// Starts [request] in [bridge] and waits for its JSON answer.
Future<String> _call(JClass bridge, Map<String, Object?> request, {Duration patience = const Duration(seconds: 30)}) async {
  final JString argument = jsonEncode(request).toJString();
  final String id;
  try {
    id = bridge
        .staticMethodId('start', '(Ljava/lang/String;)Ljava/lang/String;')
        .call(bridge, JString.type, <dynamic>[argument])
        .toDartString(releaseOriginal: true);
  } finally {
    argument.release();
  }
  final JStaticMethodId poll = bridge.staticMethodId('poll', '(Ljava/lang/String;)Ljava/lang/String;');
  final DateTime deadline = DateTime.now().add(patience);
  Duration gap = const Duration(milliseconds: 20);
  while (DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(gap);
    final JString key = id.toJString();
    final JString? answer;
    try {
      answer = poll.callNullable(bridge, JString.type, <dynamic>[key]);
    } finally {
      key.release();
    }
    if (answer != null) return answer.toDartString(releaseOriginal: true);
    if (gap < const Duration(milliseconds: 100)) gap = gap * 2;
  }
  throw StateError('The call bridge did not answer "${request['op']}" in time.');
}

/// The Android [DVCallBackend].
final class DVAndroidCallBackend implements DVCallBackend {
  DVAndroidCallBackend();

  /// How often the connection's changes are collected during a call.
  static const Duration _drainEvery = Duration(milliseconds: 250);

  JClass? _class;
  Timer? _drain;
  final StreamController<DVCallConnection> _connection = StreamController<DVCallConnection>.broadcast();

  JClass _required() {
    final JClass? known = _class;
    if (known != null) return known;
    final (JClass? bridge, String missing) = _bridge();
    if (bridge == null) throw DVCallUnavailable(missing);
    return _class = bridge;
  }

  @override
  Future<void> open(List<DVIceServer> iceServers) async {
    final JClass bridge = _required();
    // Long enough for a person to answer the microphone dialog.
    dvCallOpenAnswer(await _call(
      bridge,
      <String, Object?>{
        'op': 'open',
        'iceServers': <Object?>[for (final DVIceServer server in iceServers) server.toJson()],
      },
      patience: const Duration(minutes: 3),
    ));
    _drain ??= Timer.periodic(_drainEvery, (_) => _collect(bridge));
  }

  void _collect(JClass bridge) {
    final String drained = bridge
        .staticMethodId('drainStates', '()Ljava/lang/String;')
        .call(bridge, JString.type, const <dynamic>[])
        .toDartString(releaseOriginal: true);
    for (final DVCallConnection change in dvCallConnections(drained)) {
      _connection.add(change);
    }
  }

  @override
  Future<String> createOffer() async => dvCallSdpAnswer(await _call(_required(), <String, Object?>{'op': 'offer'}));

  @override
  Future<String> createAnswer(String offer) async =>
      dvCallSdpAnswer(await _call(_required(), <String, Object?>{'op': 'answer', 'sdp': offer}));

  @override
  Future<void> acceptAnswer(String answer) async =>
      dvCallDoneAnswer(await _call(_required(), <String, Object?>{'op': 'accept', 'sdp': answer}));

  @override
  Stream<DVCallConnection> get connection => _connection.stream;

  @override
  Future<void> close() async {
    _drain?.cancel();
    _drain = null;
    final JClass? bridge = _class;
    if (bridge != null) dvCallDoneAnswer(await _call(bridge, <String, Object?>{'op': 'close'}));
    await _connection.close();
  }
}
