// DVLocalServer: an HTTP server inside the app's own process, for a desktop
// app to be controlled from its own machine or its LAN (a second operator, a
// Stream Deck, Companion). Every case is a real request over a real socket.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Future<(int, Map<String, String>, String)> _get(
  Uri url, {
  Map<String, String> headers = const <String, String>{},
  String method = 'GET',
  String? body,
}) async {
  final HttpClient client = HttpClient();
  try {
    final HttpClientRequest request = await client.openUrl(method, url);
    headers.forEach(request.headers.set);
    if (body != null) request.write(body);
    final HttpClientResponse response = await request.close();
    final String text = await utf8.decodeStream(response);
    final Map<String, String> seen = <String, String>{};
    response.headers.forEach((String name, List<String> values) => seen[name] = values.join(','));
    return (response.statusCode, seen, text);
  } finally {
    client.close(force: true);
  }
}

void main() {
  late Directory directory;
  final List<DVLocalServer> started = <DVLocalServer>[];

  Future<DVLocalServer> start({
    DVLocalHandler? handler,
    bool lan = false,
    String? token,
    String? staticDirectory,
    int maxBodyBytes = 1024 * 1024,
    void Function(Object error, StackTrace stack)? onError,
  }) async {
    final DVLocalServer server = await DVLocalServer.start(
      handler: handler ?? (Request request) async => Response.text('hello ${request.url.path}'),
      lan: lan,
      token: token,
      staticDirectory: staticDirectory,
      maxBodyBytes: maxBodyBytes,
      onError: onError,
    );
    started.add(server);
    return server;
  }

  setUp(() {
    directory = Directory.systemTemp.createTempSync('dv_local_server_');
  });

  tearDown(() async {
    for (final DVLocalServer server in started) {
      await server.close();
    }
    started.clear();
    directory.deleteSync(recursive: true);
  });

  test('answers a request with the handler\'s response, on a port it chose', () async {
    final DVLocalServer server = await start();
    expect(server.port, greaterThan(0));
    final (int status, _, String body) = await _get(server.url.replace(path: '/api/x'));
    expect(status, 200);
    expect(body, 'hello /api/x');
  });

  test('listens on this computer only, unless it is asked for the LAN', () async {
    final DVLocalServer server = await start();
    expect(server.isLan, isFalse);
    expect(server.host, '127.0.0.1');
  });

  test('the LAN needs a token: asking for one without is refused before anything listens', () async {
    await expectLater(
      DVLocalServer.start(handler: (Request _) async => Response.text('x'), lan: true),
      throwsA(isA<ArgumentError>()),
    );
  });

  group('with a token', () {
    test('a request with none, or the wrong one, gets 401 and never reaches the handler', () async {
      int reached = 0;
      final DVLocalServer server = await start(
        token: 'sesame',
        handler: (Request _) async {
          reached++;
          return Response.text('in');
        },
      );
      expect((await _get(server.url)).$1, 401);
      expect((await _get(server.url, headers: <String, String>{'authorization': 'Bearer nope'})).$1, 401);
      expect((await _get(server.url.replace(queryParameters: <String, String>{'token': 'nope'}))).$1, 401);
      expect(reached, 0);
    });

    test('a bearer header or a ?token= both get in, and the handler never sees the token', () async {
      Uri? seen;
      final DVLocalServer server = await start(
        token: 'sesame',
        handler: (Request request) async {
          seen = request.url;
          return Response.text('in');
        },
      );
      expect((await _get(server.url, headers: <String, String>{'authorization': 'Bearer sesame'})).$1, 200);
      final (int status, _, _) = await _get(server.url.replace(
        path: '/api/',
        queryParameters: <String, String>{'Function': 'Cut', 'token': 'sesame'},
      ));
      expect(status, 200);
      expect(seen!.queryParameters, <String, String>{'Function': 'Cut'});
    });

    test('the 401 says nothing about the token and tells a browser nothing it could use', () async {
      final DVLocalServer server = await start(token: 'sesame');
      final (int status, Map<String, String> headers, String body) = await _get(server.url);
      expect(status, 401);
      expect(body, isNot(contains('sesame')));
      expect(headers.keys, isNot(contains('access-control-allow-origin')));
    });
  });

  group('without a token, on this computer', () {
    test('a web page on another site cannot drive it: cross-site requests are refused', () async {
      int reached = 0;
      final DVLocalServer server = await start(handler: (Request _) async {
        reached++;
        return Response.text('in');
      });
      final (int status, _, _) = await _get(server.url, headers: <String, String>{'sec-fetch-site': 'cross-site'});
      expect(status, 403);
      final (int fromOrigin, _, _) = await _get(server.url, headers: <String, String>{'origin': 'https://evil.example'});
      expect(fromOrigin, 403);
      expect(reached, 0);
      // The same site, and a plain client such as curl, are fine.
      expect((await _get(server.url, headers: <String, String>{'sec-fetch-site': 'same-origin'})).$1, 200);
      expect((await _get(server.url)).$1, 200);
    });

    test('a host name that is not this computer is refused, so DNS rebinding cannot reach it', () async {
      final DVLocalServer server = await start();
      final (int status, _, _) = await _get(server.url, headers: <String, String>{'host': 'evil.example:${server.port}'});
      expect(status, 403);
      expect((await _get(server.url, headers: <String, String>{'host': 'localhost:${server.port}'})).$1, 200);
    });
  });

  group('the handler', () {
    test('may decline with null, and the request falls to the files, then to 404', () async {
      File('${directory.path}/index.html').writeAsStringSync('<h1>controller</h1>');
      final DVLocalServer server = await start(
        staticDirectory: directory.path,
        handler: (Request request) async => request.url.path.startsWith('/api') ? Response.text('api') : null,
      );
      expect((await _get(server.url.replace(path: '/api/'))).$3, 'api');
      expect((await _get(server.url.replace(path: '/'))).$3, '<h1>controller</h1>');
    });

    test('that throws gets a 500 that does not leak the error, the server carries on, and onError hears it', () async {
      final List<Object> heard = <Object>[];
      final DVLocalServer server = await start(
        onError: (Object error, StackTrace _) => heard.add(error),
        handler: (Request request) async {
          if (request.url.path == '/boom') throw StateError('disk is full at /home/secret');
          return Response.text('fine');
        },
      );
      final (int status, _, String body) = await _get(server.url.replace(path: '/boom'));
      expect(status, 500);
      expect(body, isNot(contains('secret')));
      expect((await _get(server.url.replace(path: '/ok'))).$3, 'fine');
      expect(heard.single, isA<StateError>());
    });

    test('reads a request body, and refuses one over the limit with 413', () async {
      final DVLocalServer server = await start(
        maxBodyBytes: 16,
        handler: (Request request) async => Response.text('got ${await request.body.text()}'),
      );
      final (int ok, _, String text) = await _get(server.url, method: 'POST', body: 'hello');
      expect((ok, text), (200, 'got hello'));
      final (int tooBig, _, _) = await _get(server.url, method: 'POST', body: 'x' * 100);
      expect(tooBig, 413);
    });

    test('sets nosniff and no-store, and keeps the ones it sets itself', () async {
      final DVLocalServer server = await start(handler: (Request _) async {
        return Response.text('x', headers: Headers(<String, String>{'cache-control': 'max-age=60'}));
      });
      final (_, Map<String, String> headers, _) = await _get(server.url);
      expect(headers['x-content-type-options'], 'nosniff');
      expect(headers['cache-control'], 'max-age=60');
      final DVLocalServer plain = await start();
      expect((await _get(plain.url)).$2['cache-control'], 'no-store');
    });
  });

  group('files', () {
    test('serves a folder with its media types, HEAD included', () async {
      File('${directory.path}/index.html').writeAsStringSync('<h1>hi</h1>');
      File('${directory.path}/main.js').writeAsStringSync('console.log(1)');
      File('${directory.path}/app.wasm').writeAsBytesSync(<int>[0, 0x61, 0x73, 0x6d]);
      final DVLocalServer server = await start(staticDirectory: directory.path, handler: (Request _) async => null);
      final (int a, Map<String, String> html, String body) = await _get(server.url.replace(path: '/index.html'));
      expect(a, 200);
      expect(html['content-type'], startsWith('text/html'));
      expect(body, '<h1>hi</h1>');
      expect((await _get(server.url.replace(path: '/main.js'))).$2['content-type'], startsWith('text/javascript'));
      expect((await _get(server.url.replace(path: '/app.wasm'))).$2['content-type'], 'application/wasm');
      final (int head, _, String headBody) = await _get(server.url.replace(path: '/index.html'), method: 'HEAD');
      expect((head, headBody), (200, ''));
    });

    test('a route with no file name falls back to index.html, as a single-page app needs; a missing file is 404', () async {
      File('${directory.path}/index.html').writeAsStringSync('<h1>app</h1>');
      final DVLocalServer server = await start(staticDirectory: directory.path, handler: (Request _) async => null);
      expect((await _get(server.url.replace(path: '/controller'))).$3, '<h1>app</h1>');
      expect((await _get(server.url.replace(path: '/missing.png'))).$1, 404);
    });

    test('never leaves the folder: .. in any spelling is refused', () async {
      File('${directory.path}/index.html').writeAsStringSync('ok');
      final File secret = File('${directory.parent.path}/dv_local_secret.txt')..writeAsStringSync('secret');
      addTearDown(() {
        if (secret.existsSync()) secret.deleteSync();
      });
      final DVLocalServer server = await start(staticDirectory: directory.path, handler: (Request _) async => null);
      for (final String path in <String>[
        '/../dv_local_secret.txt',
        '/%2e%2e/dv_local_secret.txt',
        '/..%2fdv_local_secret.txt',
        '/%2e%2e%2fdv_local_secret.txt',
      ]) {
        // A raw socket: HttpClient would normalise the dots away before sending.
        final Socket socket = await Socket.connect(server.host, server.port);
        socket.write('GET $path HTTP/1.1\r\nHost: localhost:${server.port}\r\nConnection: close\r\n\r\n');
        final String answer = await utf8.decodeStream(socket);
        expect(answer, isNot(contains('secret')), reason: path);
      }
    });
  });

  test('close stops it listening', () async {
    final DVLocalServer server = await start();
    final Uri url = server.url;
    await server.close();
    await expectLater(_get(url), throwsA(isA<SocketException>()));
  });
}
