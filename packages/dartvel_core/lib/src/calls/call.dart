/// `DV.Calls`: one-to-one audio calls over WebRTC, where the application
/// carries the two descriptions between the sides itself.
///
/// There is no signalling server in the framework. The caller makes an offer
/// (one string), the application hands it to the other side however it
/// already talks to it -- a backend function, a data model the other side
/// watches -- and the other side answers with one string that comes back the
/// same way. Each description is complete: the device gathers every network
/// route it can find before it hands the description over (for at most three
/// seconds), so there is no trickle of candidates for the application to
/// carry as well.
///
/// The device half -- the microphone, the peer connection, the speaker -- is
/// a [DVCallBackend] the platform supplies through [DVCall.backendResolver].
/// This file is the state a page reads, and it is pure Dart so it is tested
/// once, off any device, for every platform.
library dartvel.calls.call;

import 'dart:async';

/// A STUN or TURN server the device may use to find a route to the other
/// side.
final class const DVIceServer({required final List<String> urls, final String username = '', final String credential = ''}) {
  /// Reads the shape [toJson] writes, and the browser's own
  /// `RTCIceServer`, where `urls` may be a single string.
  factory DVIceServer.fromJson(Object? json) {
    if (json is! Map) {
      throw ArgumentError.value(json, 'json', 'An ICE server is a map with urls.');
    }
    final Object? urls = json['urls'] ?? json['url'];
    final List<String> list = switch (urls) {
      String() => <String>[urls],
      List<Object?>() => <String>[for (final Object? url in urls) if (url is String && url.isNotEmpty) url],
      _ => const <String>[],
    };
    if (list.isEmpty) {
      throw ArgumentError.value(json, 'json', 'An ICE server needs at least one url, such as stun:stun.example.com:3478.');
    }
    final Object? username = json['username'];
    final Object? credential = json['credential'];
    return DVIceServer(
      urls: list,
      username: username is String ? username : '',
      credential: credential is String ? credential : '',
    );
  }

  /// The browser's `RTCIceServer` shape. Empty credentials are left out,
  /// because a browser refuses a STUN server that carries them.
  Map<String, Object?> toJson() => <String, Object?>{
        'urls': urls,
        if (username.isNotEmpty) 'username': username,
        if (credential.isNotEmpty) 'credential': credential,
      };

  @override
  bool operator ==(Object other) =>
      other is DVIceServer &&
      other.username == username &&
      other.credential == credential &&
      other.urls.length == urls.length &&
      Iterable<int>.generate(urls.length).every((int index) => other.urls[index] == urls[index]);

  @override
  int get hashCode => Object.hash(Object.hashAll(urls), username, credential);

  @override
  String toString() => 'DVIceServer(${urls.join(', ')})';
}

/// Where a call is, as a page shows it.
enum DVCallState {
  /// Nothing has started.
  idle,

  /// Opening the microphone and gathering network routes.
  preparing,

  /// The offer is made; waiting for the application to bring the other
  /// side's answer.
  waiting,

  /// Both descriptions are applied and the two devices are connecting.
  connecting,

  /// Audio is flowing both ways.
  live,

  /// Hung up, by either side.
  ended,

  /// The network path failed or dropped for good.
  failed,

  /// This device cannot call: no microphone, the permission was refused, or
  /// calls are not built for this target. [DVCall.problem] says which.
  unavailable,
}

/// What the device reports about the connection to the other side. The
/// backend's vocabulary; a page reads [DVCallState].
enum DVCallConnection { connecting, connected, disconnected, failed, closed }

/// Thrown, and reported as [DVCallState.unavailable], when this device
/// cannot make or take a call. [reason] is in plain words for a person.
final class const DVCallUnavailable(final String reason) implements Exception {
  @override
  String toString() => 'DVCallUnavailable: $reason';
}

/// The device half of a call, supplied per platform. The framework's seam:
/// an application never names it.
abstract interface class DVCallBackend {
  /// Opens the microphone and a peer connection that uses [iceServers].
  /// Throws [DVCallUnavailable] when the device cannot call.
  Future<void> open(List<DVIceServer> iceServers);

  /// Makes the offer, sets it as the local description, waits for route
  /// gathering to finish (at most three seconds) and answers the complete
  /// SDP.
  Future<String> createOffer();

  /// Applies the other side's [offer], makes the answer, waits for route
  /// gathering as [createOffer] does, and answers the complete SDP.
  Future<String> createAnswer(String offer);

  /// Applies the other side's [answer] to an offer this side made.
  Future<void> acceptAnswer(String answer);

  /// The connection's changes, from the moment [open] succeeds.
  Stream<DVCallConnection> get connection;

  /// Stops the microphone and closes the connection. Called once per open,
  /// and may be called when [open] did not finish.
  Future<void> close();
}

/// One audio call, used once: make or take it, then hang up.
final class DVCall {
  DVCall({this.iceServers = DVCall.publicStun, this.disconnectGrace = const Duration(seconds: 10)});

  /// Two public STUN servers, enough for most home and hotel networks. A
  /// network that blocks direct routes needs a TURN server of the
  /// application's own.
  static const List<DVIceServer> publicStun = <DVIceServer>[
    DVIceServer(urls: <String>['stun:stun.l.google.com:19302', 'stun:stun.cloudflare.com:3478']),
  ];

  /// The platform's backend. Set by the Flutter layer for the running
  /// target; null, or answering null, means calls are not built here.
  static DVCallBackend? Function()? backendResolver;

  /// What [problem] says on a target with no backend.
  static const String notBuiltHere = 'Calls are not built for this device yet.';

  final List<DVIceServer> iceServers;

  /// How long the connection may be down before the call counts as failed.
  /// A phone moving between Wi-Fi access points drops for a second or two
  /// and comes back; that is not a failed call.
  final Duration disconnectGrace;

  final StreamController<DVCallState> _changes = StreamController<DVCallState>.broadcast();
  DVCallState _state = .idle;
  String _problem = '';
  DateTime? _connectedAt;
  DVCallBackend? _backend;
  StreamSubscription<DVCallConnection>? _subscription;
  Timer? _dropTimer;
  bool _started = false;
  bool _closed = false;

  DVCallState get state => _state;

  /// Every change of [state], as it happens.
  Stream<DVCallState> get changes => _changes.stream;

  /// Why the call is unavailable or failed, in plain words; empty otherwise.
  String get problem => _problem;

  /// When audio started flowing both ways.
  DateTime? get connectedAt => _connectedAt;

  bool get _over => _state == .ended || _state == .failed || _state == .unavailable;

  /// The caller's side: opens the microphone, makes the offer and answers
  /// its complete SDP for the application to send to the other side. The
  /// state is then [DVCallState.waiting].
  Future<String> offer() async {
    final DVCallBackend backend = await _prepare();
    final String sdp;
    try {
      sdp = await backend.createOffer();
    } on Object catch (error) {
      await _fail(error);
      rethrow;
    }
    _ensureNotHungUp();
    _set(.waiting);
    return sdp;
  }

  /// The caller's side: applies the answer the application brought back.
  Future<void> accept(String answer) async {
    if (_state != .waiting) {
      throw StateError('accept(answer) follows offer(); this call is ${_state.name}.');
    }
    if (answer.trim().isEmpty) {
      throw ArgumentError.value(answer, 'answer', 'The answer is empty; pass the SDP the other side answered.');
    }
    _set(.connecting);
    try {
      await _backend!.acceptAnswer(answer);
    } on Object catch (error) {
      await _fail(error);
      rethrow;
    }
  }

  /// The other side's: opens the microphone, applies the [offer], and
  /// answers the complete SDP for the application to send back. The state
  /// is then [DVCallState.connecting], and [DVCallState.live] once audio
  /// flows.
  Future<String> answer(String offer) async {
    if (offer.trim().isEmpty) {
      throw ArgumentError.value(offer, 'offer', 'The offer is empty; pass the SDP the caller made.');
    }
    final DVCallBackend backend = await _prepare();
    final String sdp;
    try {
      sdp = await backend.createAnswer(offer);
    } on Object catch (error) {
      await _fail(error);
      rethrow;
    }
    _ensureNotHungUp();
    _set(.connecting);
    return sdp;
  }

  /// Stops the microphone and closes the connection. Safe to call twice,
  /// and before anything started. A call that failed or was unavailable
  /// keeps that state and its [problem]; any other call is
  /// [DVCallState.ended].
  Future<void> hangUp() async {
    _started = true;
    if (!_over) _set(.ended);
    await _release();
  }

  Future<DVCallBackend> _prepare() async {
    if (_started) {
      throw StateError('A DVCall is used once; this one is ${_state.name}. Make a new one for the next call.');
    }
    _started = true;
    _set(.preparing);
    final DVCallBackend? backend = backendResolver?.call();
    if (backend == null) {
      _unavailable(notBuiltHere);
      throw const DVCallUnavailable(notBuiltHere);
    }
    _backend = backend;
    try {
      await backend.open(iceServers);
    } on DVCallUnavailable catch (error) {
      _unavailable(error.reason);
      await _release();
      rethrow;
    } on Object catch (error) {
      await _fail(error);
      rethrow;
    }
    _ensureNotHungUp();
    _subscription = backend.connection.listen(_onConnection);
    return backend;
  }

  /// Throws, and releases what a late step took, when hangUp ran while a
  /// step was still running.
  void _ensureNotHungUp() {
    if (!_over) return;
    unawaited(_release());
    throw StateError('The call was hung up while it was being set up.');
  }

  void _onConnection(DVCallConnection connection) {
    if (_over) return;
    switch (connection) {
      case .connecting:
        break;
      case .connected:
        _dropTimer?.cancel();
        _dropTimer = null;
        if (_state != .live) {
          _connectedAt = DateTime.now();
          _set(.live);
        }
      case .disconnected:
        _dropTimer ??= Timer(disconnectGrace, () {
          _dropTimer = null;
          if (_over) return;
          _problem = 'The connection to the other side was lost.';
          _set(.failed);
          unawaited(_release());
        });
      case .failed:
        _problem = 'The connection to the other side failed. A network that blocks direct routes needs a TURN server.';
        _set(.failed);
        unawaited(_release());
      case .closed:
        _set(.ended);
        unawaited(_release());
    }
  }

  void _unavailable(String reason) {
    _problem = reason;
    _set(.unavailable);
  }

  Future<void> _fail(Object error) async {
    if (_over) return;
    _problem = error is DVCallUnavailable ? error.reason : _words(error);
    _set(error is DVCallUnavailable ? .unavailable : .failed);
    await _release();
  }

  static String _words(Object error) => switch (error) {
        StateError(:final String message) => message,
        FormatException(:final String message) => message,
        ArgumentError(:final Object? message) => '$message',
        _ => '$error',
      };

  Future<void> _release() async {
    _dropTimer?.cancel();
    _dropTimer = null;
    final DVCallBackend? backend = _backend;
    if (backend == null || _closed) return;
    _closed = true;
    await _subscription?.cancel();
    _subscription = null;
    try {
      await backend.close();
    } on Object {
      // Closing is best effort: the call is over either way.
    }
  }

  void _set(DVCallState next) {
    if (_state == next) return;
    _state = next;
    _changes.add(next);
  }
}
