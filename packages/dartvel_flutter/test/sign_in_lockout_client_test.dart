// A locked sign-in on the device: the backend answers 429 too_many_attempts
// with how long the lock lasts, and DV.Auth hands the sign-in screen a
// refusal that says so -- "Too many tries. Wait 15 minutes." -- instead of a
// refusal with no wait, which every screen could only show as "try again
// later" or, as the hotel and CRM twins did, "wrong password".
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

DVSessionClient clientAnswering(int status, Object body) => DVSessionClient(
      api: (String path) => Uri.parse('https://app.example.test/api$path'),
      tokens: DVMemorySessionTokenStore(),
      web: false,
      send: (DVHttpRequest request) async =>
          DVHttpResponse(statusCode: status, body: jsonEncode(body)),
    );

void main() {
  test('a lock with a wait is a velocity refusal that names the wait', () async {
    final DVSessionClient client = clientAnswering(429, <String, Object?>{
      'error': 'too_many_attempts',
      'message': 'anything the server said',
      'retryAfter': 900,
    });

    await expectLater(
      client.signIn(email: 'ada@example.com', password: 'right password'),
      throwsA(isA<DVVelocityRefusal>()
          .having((DVVelocityRefusal r) => r.retryAfter, 'retryAfter',
              const Duration(minutes: 15))
          .having((DVVelocityRefusal r) => r.message, 'message',
              'Too many tries. Wait 15 minutes.')),
    );
  });

  test('a lock from an older server, with no wait, still reads as a lock', () async {
    final DVSessionClient client = clientAnswering(429, <String, Object?>{
      'error': 'too_many_attempts',
      'message': 'Too many failed attempts. Try again later.',
    });

    await expectLater(
      client.signIn(email: 'ada@example.com', password: 'right password'),
      throwsA(isA<DVVelocityRefusal>()
          .having((DVVelocityRefusal r) => r.message, 'message',
              'Too many tries. Try again later.')),
    );
  });

  test('a wait that is not a number is ignored, not trusted', () async {
    final DVSessionClient client = clientAnswering(429, <String, Object?>{
      'error': 'too_many_attempts',
      'retryAfter': '<script>',
    });

    await expectLater(
      client.signIn(email: 'ada@example.com', password: 'right password'),
      throwsA(isA<DVVelocityRefusal>()
          .having((DVVelocityRefusal r) => r.retryAfter, 'retryAfter', Duration.zero)),
    );
  });
}
