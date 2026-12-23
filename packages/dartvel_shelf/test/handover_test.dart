// Zero-downtime handover, piece by piece: a server that serves from a socket
// somebody else opened (systemd socket activation), stops by draining rather
// than by cutting requests off, proves it can answer before it accepts, and
// tells its supervisor when it is ready and when it is stopping.
//
// The end-to-end proof, a release switch under load through real systemd
// units, is test/e2e/zero_downtime_switch_test.dart.
@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';

import 'package:dartvel_shelf/dartvel_shelf.dart';
import 'package:test/test.dart';

import 'support/linux_sockets.dart';

Future<({int status, String body})> _get(int port, String path) async {
  final HttpClient client = HttpClient();
  try {
    final HttpClientRequest request =
        await client.getUrl(Uri.parse('http://127.0.0.1:$port$path'));
    request.persistentConnection = false;
    final HttpClientResponse response = await request.close();
    final String body = await response.transform(const SystemEncoding().decoder).join();
    return (status: response.statusCode, body: body);
  } finally {
    client.close(force: true);
  }
}

Future<Response> Function(Request) _named(String name, {Duration delay = Duration.zero}) =>
    (Request request) async {
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      return Response.text(name);
    };

void main() {
  group('the inherited socket', () {
    test('LISTEN_FDS for this process names descriptor 3', () {
      expect(
        dvInheritedListenFd(environment: <String, String>{'LISTEN_FDS': '1', 'LISTEN_PID': '4242'}, processId: 4242),
        3,
      );
      // Two sockets passed: the first is the one served.
      expect(
        dvInheritedListenFd(environment: <String, String>{'LISTEN_FDS': '2', 'LISTEN_PID': '7'}, processId: 7),
        3,
      );
    });

    test('LISTEN_FDS meant for another process, or for none, is ignored', () {
      // A child of the server inherits the environment, not the socket: the
      // PID is how sd_listen_fds tells the two apart, and so must this.
      expect(dvInheritedListenFd(environment: <String, String>{'LISTEN_FDS': '1', 'LISTEN_PID': '1'}, processId: 4242), isNull);
      expect(dvInheritedListenFd(environment: <String, String>{'LISTEN_FDS': '1'}, processId: 4242), isNull);
      expect(dvInheritedListenFd(environment: <String, String>{'LISTEN_FDS': '0', 'LISTEN_PID': '4242'}, processId: 4242), isNull);
      expect(dvInheritedListenFd(environment: <String, String>{'LISTEN_FDS': 'x', 'LISTEN_PID': '4242'}, processId: 4242), isNull);
      expect(dvInheritedListenFd(environment: const <String, String>{}, processId: 4242), isNull);
    });

    test('a server serves from a listening socket it was handed', () async {
      final ({int fd, int port}) socket = listenTcpLoopback();
      // host and port name something else entirely: the inherited socket
      // wins, as it must under systemd, where the unit owns the address.
      final ServerHandle server = await serve(_named('inherited'), host: '127.0.0.1', port: 1, listenFd: socket.fd);
      addTearDown(() => server.stop());

      expect(server.port, socket.port, reason: 'the handle reports the socket it serves from');
      final ({int status, String body}) answer = await _get(socket.port, '/');
      expect(answer.status, 200);
      expect(answer.body, 'inherited');
    });

    test('a descriptor that is not a listening socket is refused by name', () async {
      final int devNull = openDevNull();
      addTearDown(() => closeDescriptor(devNull));
      await expectLater(
        serve(_named('never'), port: 0, listenFd: devNull),
        throwsA(isA<StateError>().having((StateError e) => e.message, 'message',
            allOf(contains('$devNull'), contains('not a listening')))),
      );
    });
  });

  group('drain', () {
    test('a request in flight when the server stops is still answered', () async {
      final ServerHandle server =
          await serve(_named('slow', delay: const Duration(milliseconds: 1500)), host: '127.0.0.1', port: 0);
      final Future<({int status, String body})> inFlight = _get(server.port, '/');
      // Let the request reach the handler before stopping.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await server.stop(drain: const Duration(seconds: 10));

      final ({int status, String body}) answer = await inFlight;
      expect(answer.status, 200, reason: 'stopping must finish what was accepted, not cut it off');
      expect(answer.body, 'slow');
    });

    test('stop() waits for the drain and no longer', () async {
      final ServerHandle server =
          await serve(_named('stuck', delay: const Duration(seconds: 60)), host: '127.0.0.1', port: 0);
      final Future<Object?> inFlight = _get(server.port, '/').then<Object?>((r) => r, onError: (Object e) => e);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final Stopwatch watch = Stopwatch()..start();
      await server.stop(drain: const Duration(milliseconds: 500));
      watch.stop();
      expect(watch.elapsed, lessThan(const Duration(seconds: 4)),
          reason: 'the drain limit bounds how long a stuck request holds the process');
      // The stuck one was closed rather than answered.
      expect(await inFlight.timeout(const Duration(seconds: 5)), isNot(isA<({int status, String body})>()));
    });

    test('two servers on one socket hand over with no request lost', () async {
      // What a release switch is, inside one process: the old and the new
      // server share the socket the supervisor holds, the old one stops, and
      // the kernel's single accept queue sends everything to the new one.
      final ({int fd, int port}) socket = listenTcpLoopback();
      final int secondFd = duplicateDescriptor(socket.fd);
      final ServerHandle old = await serve(_named('old', delay: const Duration(milliseconds: 20)), port: 0, listenFd: socket.fd);
      final ServerHandle next = await serve(_named('new'), port: 0, listenFd: secondFd);
      addTearDown(() => next.stop());

      int failures = 0;
      final Map<String, int> answeredBy = <String, int>{};
      bool hammering = true;
      Future<void> worker() async {
        while (hammering) {
          try {
            final ({int status, String body}) answer = await _get(socket.port, '/');
            if (answer.status != 200) failures++;
            answeredBy[answer.body] = (answeredBy[answer.body] ?? 0) + 1;
          } on Object {
            failures++;
          }
        }
      }

      final List<Future<void>> workers = <Future<void>>[for (int i = 0; i < 8; i++) worker()];
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await old.stop(drain: const Duration(seconds: 10));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      hammering = false;
      await Future.wait(workers);

      expect(failures, 0, reason: 'answered: $answeredBy');
      expect(answeredBy['old'] ?? 0, greaterThan(0));
      expect(answeredBy['new'] ?? 0, greaterThan(0));
    });
  });

  group('readiness', () {
    test('a server whose readiness path fails does not start', () async {
      final ({int fd, int port}) socket = listenTcpLoopback();
      addTearDown(() => closeDescriptor(socket.fd));
      int seen = 0;
      await expectLater(
        serve((Request request) async {
          seen++;
          return Response.text('broken', status: 503);
        }, port: 0, listenFd: duplicateDescriptor(socket.fd), readinessPath: '/'),
        throwsA(isA<StateError>().having((StateError e) => e.message, 'message',
            allOf(contains('not ready'), contains('503')))),
      );
      expect(seen, 1, reason: 'the probe went through the application handler');
    });

    test('a ready server tells the supervisor, and says when it stops', () async {
      final Directory dir = await Directory.systemTemp.createTemp('dv-notify-');
      addTearDown(() => dir.delete(recursive: true));
      final NotifySocketReceiver receiver = NotifySocketReceiver.bind('${dir.path}/notify');
      addTearDown(receiver.close);

      final ServerHandle server = await serve(_named('ok'), host: '127.0.0.1', port: 0,
          readinessPath: '/', notifySocket: receiver.path);
      expect(receiver.drain(), contains(startsWith('READY=1')));
      await server.stop(drain: const Duration(seconds: 1));
      expect(receiver.drain(), contains(startsWith('STOPPING=1')));
    });
  });
}
