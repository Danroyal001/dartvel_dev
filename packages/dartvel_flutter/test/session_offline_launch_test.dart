// A browser opened with no network still knows who was signed in.
//
// At launch the session client asks the server who is signed in. With no
// network that request fails, and the app started signed out -- so a till
// reloaded during an outage sent its cashier to a sign-in page that could not
// work until the line came back. The client now remembers the last session
// the server confirmed and uses it when the server cannot be reached, and
// checks it with the server as soon as it can. What it remembers is the
// description the server sent, never the credential: in a browser the cookie
// is the session, and the server still judges every call.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _session(String id) => <String, Object?>{
      'id': id,
      'userId': 'local_1',
      'tenant': 'default',
      'createdAt': '2026-09-15T12:00:00.000Z',
      'lastSeenAt': '2026-09-15T12:00:00.000Z',
      'claims': <String, Object?>{},
      'mfaSatisfiedAt': null,
      'isCurrent': true,
    };

class _Memory implements DVSessionTokenSink {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String? next) async => value = next;
}

class _Unreachable implements Exception {
  const _Unreachable();
}

void main() {
  late _Memory memory;
  late bool up;
  late int status;

  Future<DVHttpResponse> send(DVHttpRequest request) async {
    if (!up) throw const _Unreachable();
    if (status == 401) return const DVHttpResponse(statusCode: 401, body: '{}');
    return DVHttpResponse(
      statusCode: 200,
      body: jsonEncode(<String, Object?>{
        'session': _session('ses_1'),
        'user': <String, Object?>{'id': 'local_1', 'email': 'ada@example.com'},
      }),
    );
  }

  DVSessionClient launch() => DVSessionClient(
        api: (String path) => Uri.parse('https://app.example.test/api$path'),
        web: true,
        send: send,
        remembered: memory,
      );

  setUp(() {
    memory = _Memory();
    up = true;
    status = 200;
  });

  test('a launch with no network is signed in as the last confirmed session',
      () async {
    await launch().restore();
    up = false;
    final DVSessionClient offline = launch();
    final DVSession? session = await offline.restore();
    expect(session?.id, 'ses_1');
    expect(offline.user?.email, 'ada@example.com');
  });

  test('nothing is remembered but the description: no token, no cookie',
      () async {
    await launch().restore();
    expect(memory.value, isNot(contains('dvs_')));
    expect(jsonDecode(memory.value!), isA<Map<String, Object?>>());
  });

  test('a session the server ended is not remembered', () async {
    await launch().restore();
    status = 401;
    await launch().restore();
    expect(memory.value, isNull);
    up = false;
    final DVSessionClient offline = launch();
    await expectLater(offline.restore(), throwsA(isA<_Unreachable>()));
    expect(offline.current, isNull);
  });

  test('signing out forgets it', () async {
    final DVSessionClient client = launch();
    await client.restore();
    await client.signOut();
    expect(memory.value, isNull);
  });

  test('with nothing remembered, a launch with no network is signed out',
      () async {
    up = false;
    // As before: the failure reaches DV.Auth, which stays signed out.
    final DVSessionClient offline = launch();
    await expectLater(offline.restore(), throwsA(isA<_Unreachable>()));
    expect(offline.current, isNull);
  });
}
