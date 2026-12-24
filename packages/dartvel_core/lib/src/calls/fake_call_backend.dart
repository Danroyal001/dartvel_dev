/// A [DVCallBackend] for tests: no microphone, no network, and every step
/// recorded, so a test can drive a call through each state and see what the
/// call asked of the device.
library dartvel.calls.fake_call_backend;

import 'dart:async';

import 'call.dart';

final class DVFakeCallBackend implements DVCallBackend {
  DVFakeCallBackend({this.offerSdp = 'v=0\r\ns=fake offer\r\n', this.answerSdp = 'v=0\r\ns=fake answer\r\n'});

  /// What [createOffer] and [createAnswer] answer.
  final String offerSdp;
  final String answerSdp;

  /// When set, [open] throws [DVCallUnavailable] with these words.
  String? unavailableReason;

  /// When set, [createOffer] throws it.
  Object? offerError;

  /// When set, [acceptAnswer] throws it.
  Object? acceptError;

  /// When set, [open] waits for it before answering.
  Future<void>? holdOpen;

  /// The servers [open] was given, or null when it was never called.
  List<DVIceServer>? openedWith;

  /// The other side's descriptions, as they were applied.
  String? remoteOffer;
  String? remoteAnswer;

  /// How many times [close] ran.
  int closes = 0;

  final StreamController<DVCallConnection> _connection = StreamController<DVCallConnection>.broadcast(sync: true);

  /// Reports [change] as if the device had seen it.
  void emit(DVCallConnection change) => _connection.add(change);

  @override
  Future<void> open(List<DVIceServer> iceServers) async {
    openedWith = iceServers;
    final Future<void>? hold = holdOpen;
    if (hold != null) await hold;
    final String? reason = unavailableReason;
    if (reason != null) throw DVCallUnavailable(reason);
  }

  @override
  Future<String> createOffer() async {
    final Object? error = offerError;
    if (error != null) throw error;
    return offerSdp;
  }

  @override
  Future<String> createAnswer(String offer) async {
    remoteOffer = offer;
    return answerSdp;
  }

  @override
  Future<void> acceptAnswer(String answer) async {
    final Object? error = acceptError;
    if (error != null) throw error;
    remoteAnswer = answer;
  }

  @override
  Stream<DVCallConnection> get connection => _connection.stream;

  @override
  Future<void> close() async {
    closes++;
  }
}
