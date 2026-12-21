/// `DV.Calls` in a browser: RTCPeerConnection and getUserMedia.
///
/// The remote side plays through an `<audio>` element this backend creates
/// and removes. Autoplay is allowed because a call is always started from a
/// person's tap (the offer on one side, the answer on the other); a page
/// that starts one without a gesture may stay silent until the next tap.
library dartvel_flutter.calls.platform_web;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:dartvel_core/dartvel.dart';
import 'package:web/web.dart' as web;

/// How long a description waits for route gathering before it is handed
/// over with the routes found so far.
const Duration _gatherLimit = Duration(seconds: 3);

DVCallBackend? dvPlatformCallBackend() => _DVWebCallBackend();

Future<(bool, String)> dvPlatformCallsAvailable() async {
  final String? problem = _missing();
  return (problem == null, problem ?? '');
}

/// Why this browser cannot call, or null when it can.
String? _missing() {
  if (!web.window.isSecureContext) {
    return 'Calls need a secure page (https), and this one is not.';
  }
  final JSObject navigator = web.window.navigator;
  if (!navigator.has('mediaDevices')) return 'This browser has no microphone access.';
  if (!web.window.has('RTCPeerConnection')) return 'This browser cannot make calls.';
  return null;
}

final class _DVWebCallBackend implements DVCallBackend {
  web.RTCPeerConnection? _peer;
  web.MediaStream? _microphone;
  web.HTMLAudioElement? _speaker;
  web.RTCDataChannel? _hangUps;
  bool _channelOpened = false;
  final StreamController<DVCallConnection> _connection = StreamController<DVCallConnection>.broadcast();

  @override
  Future<void> open(List<DVIceServer> iceServers) async {
    final String? missing = _missing();
    if (missing != null) throw DVCallUnavailable(missing);
    try {
      final JSAny constraints = <String, Object?>{
        'audio': <String, Object?>{'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
        'video': false,
      }.jsify()!;
      _microphone = await web.window.navigator.mediaDevices
          .getUserMedia(constraints as web.MediaStreamConstraints)
          .toDart;
    } on Object catch (error) {
      throw DVCallUnavailable(_microphoneProblem(error));
    }

    final web.RTCPeerConnection peer = web.RTCPeerConnection(web.RTCConfiguration(
      iceServers: <web.RTCIceServer>[
        for (final DVIceServer server in iceServers) server.toJson().jsify()! as web.RTCIceServer,
      ].toJS,
    ));
    _peer = peer;
    final web.MediaStream microphone = _microphone!;
    for (final web.MediaStreamTrack track in microphone.getAudioTracks().toDart) {
      peer.addTrack(track, microphone);
    }

    final web.HTMLAudioElement speaker = web.document.createElement('audio') as web.HTMLAudioElement;
    speaker.autoplay = true;
    speaker.setAttribute('aria-hidden', 'true');
    speaker.style.display = 'none';
    web.document.body?.append(speaker);
    _speaker = speaker;
    peer.ontrack = (web.RTCTrackEvent event) {
      final List<web.MediaStream> streams = event.streams.toDart;
      speaker.srcObject = streams.isNotEmpty ? streams.first : web.MediaStream(<web.MediaStreamTrack>[event.track].toJS);
      unawaited(speaker.play().toDart.then<void>((_) {}, onError: (Object _) {}));
    }.toJS;

    peer.onconnectionstatechange = (web.Event _) {
      final DVCallConnection? change = switch (peer.connectionState) {
        'connecting' => .connecting,
        'connected' => .connected,
        'disconnected' => .disconnected,
        'failed' => .failed,
        'closed' => .closed,
        _ => null,
      };
      if (change != null && !_connection.isClosed) _connection.add(change);
    }.toJS;

    // Opened with the same id on both sides, so neither offers it. Its
    // closing is how one side learns the other hung up, at once rather than
    // after the network times out. The Android bridge opens the same one.
    final web.RTCDataChannel channel = peer.createDataChannel('dartvel-call', web.RTCDataChannelInit(negotiated: true, id: 0));
    _hangUps = channel;
    channel.onopen = (web.Event _) {
      _channelOpened = true;
    }.toJS;
    channel.onclose = (web.Event _) {
      if (_channelOpened && !_connection.isClosed) _connection.add(.closed);
    }.toJS;
  }

  String _microphoneProblem(Object error) {
    // A rejected getUserMedia surfaces as the DOMException's text, which
    // starts with its name on every engine.
    final String text = '$error';
    bool says(List<String> names) => names.any(text.contains);
    if (says(const <String>['NotAllowedError', 'SecurityError', 'PermissionDeniedError'])) {
      return 'Microphone permission was refused.';
    }
    if (says(const <String>['NotFoundError', 'OverconstrainedError', 'DevicesNotFoundError'])) {
      return 'This device has no microphone.';
    }
    if (says(const <String>['NotReadableError', 'AbortError', 'TrackStartError'])) {
      return 'The microphone could not be opened. Another app may be using it.';
    }
    return 'The microphone could not be opened ($text).';
  }

  web.RTCPeerConnection _open() => _peer ?? (throw StateError('open the call first'));

  /// The local description once gathering is complete, or after
  /// [_gatherLimit] with the routes found so far.
  Future<String> _gathered(web.RTCPeerConnection peer) async {
    if (peer.iceGatheringState != 'complete') {
      final Completer<void> done = Completer<void>();
      peer.onicegatheringstatechange = (web.Event _) {
        if (peer.iceGatheringState == 'complete' && !done.isCompleted) done.complete();
      }.toJS;
      await done.future.timeout(_gatherLimit, onTimeout: () {});
    }
    final String sdp = peer.localDescription?.sdp ?? '';
    if (sdp.trim().isEmpty) throw StateError('The browser made an empty description.');
    return sdp;
  }

  @override
  Future<String> createOffer() async {
    final web.RTCPeerConnection peer = _open();
    final web.RTCSessionDescriptionInit? offer = await peer.createOffer().toDart;
    await peer.setLocalDescription(web.RTCLocalSessionDescriptionInit(type: 'offer', sdp: offer!.sdp)).toDart;
    return _gathered(peer);
  }

  @override
  Future<String> createAnswer(String offer) async {
    final web.RTCPeerConnection peer = _open();
    await peer.setRemoteDescription(web.RTCSessionDescriptionInit(type: 'offer', sdp: offer)).toDart;
    final web.RTCSessionDescriptionInit? answer = await peer.createAnswer().toDart;
    await peer.setLocalDescription(web.RTCLocalSessionDescriptionInit(type: 'answer', sdp: answer!.sdp)).toDart;
    return _gathered(peer);
  }

  @override
  Future<void> acceptAnswer(String answer) async {
    try {
      await _open().setRemoteDescription(web.RTCSessionDescriptionInit(type: 'answer', sdp: answer)).toDart;
    } on Object catch (error) {
      throw FormatException("The other side's description was refused: $error");
    }
  }

  @override
  Stream<DVCallConnection> get connection => _connection.stream;

  @override
  Future<void> close() async {
    final web.RTCDataChannel? channel = _hangUps;
    _hangUps = null;
    if (channel != null) {
      channel.onclose = null;
      channel.close();
    }
    for (final web.MediaStreamTrack track in _microphone?.getTracks().toDart ?? const <web.MediaStreamTrack>[]) {
      track.stop();
    }
    _microphone = null;
    final web.RTCPeerConnection? peer = _peer;
    _peer = null;
    if (peer != null) {
      peer.onconnectionstatechange = null;
      peer.close();
    }
    final web.HTMLAudioElement? speaker = _speaker;
    _speaker = null;
    if (speaker != null) {
      speaker.srcObject = null;
      speaker.remove();
    }
    await _connection.close();
  }
}
