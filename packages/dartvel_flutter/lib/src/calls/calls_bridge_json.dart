/// What the generated Android `DartvelCalls` bridge answers, read without
/// JNI so it is tested off a device.
///
/// Every answer is a JSON object: `{}` for done, `{"sdp": ...}` for a
/// description, `{"unavailable": ...}` for a device that cannot call and
/// `{"error": ...}` for anything else.
library dartvel_flutter.calls.bridge_json;

import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';

Map<String, Object?> _object(String json) {
  try {
    final Object? decoded = jsonDecode(json);
    if (decoded is Map) return decoded.cast<String, Object?>();
  } on FormatException {
    // Fall through: the bridge answered something that is not an object.
  }
  throw StateError('The call bridge answered something unreadable: $json');
}

void _refuse(Map<String, Object?> answer) {
  final Object? unavailable = answer['unavailable'];
  if (unavailable is String && unavailable.isNotEmpty) throw DVCallUnavailable(unavailable);
  final Object? error = answer['error'];
  if (error != null) throw StateError('$error');
}

/// The answer to `open`: nothing, or why not.
void dvCallOpenAnswer(String json) => _refuse(_object(json));

/// The answer to `offer` or `answer`: the complete SDP.
String dvCallSdpAnswer(String json) {
  final Map<String, Object?> answer = _object(json);
  _refuse(answer);
  final Object? sdp = answer['sdp'];
  if (sdp is! String || sdp.trim().isEmpty) {
    throw StateError('The call bridge made an empty description.');
  }
  return sdp;
}

/// The answer to `accept` or `close`.
void dvCallDoneAnswer(String json) => _refuse(_object(json));

/// The answer to `available`: whether, and why not.
(bool, String) dvCallAvailability(String json) {
  try {
    final Map<String, Object?> answer = _object(json);
    final Object? problem = answer['problem'];
    return (answer['available'] == true, problem is String ? problem : '');
  } on StateError catch (error) {
    return (false, error.message);
  }
}

/// `drainStates`: the connection's changes, oldest first.
List<DVCallConnection> dvCallConnections(String json) {
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    return const <DVCallConnection>[];
  }
  if (decoded is! List) return const <DVCallConnection>[];
  final Map<String, DVCallConnection> byName = DVCallConnection.values.asNameMap();
  return <DVCallConnection>[
    for (final Object? name in decoded)
      if (byName[name] case final DVCallConnection connection) connection,
  ];
}
