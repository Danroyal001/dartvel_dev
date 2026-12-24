// context.request on a generated backend, served and sent to.
//
// A payment provider signs the raw body: Paystack puts the HMAC-SHA512 of the
// bytes it sent in x-paystack-signature. A backend function had its decoded
// parameters and nothing else, so no webhook could be verified. This
// generates a real backend, starts it, sends real HTTP requests -- including
// a body that is not UTF-8 -- and asserts on what the functions saw, never on
// the generated text. The silent failures:
//
//  * a body handed over after a decode and re-encode, which still looks like
//    the body and no longer matches any signature;
//  * the body read twice, so the function or the parameter decoder gets an
//    empty one;
//  * the parameters of a function that also reads the request no longer
//    decoded;
//  * a route's body limit skipped on the path that keeps the bytes.
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String secret = 'sk_test_probe_0123';

const String _probe = r'''
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' hide Platform;

import '../.dart_tool/dartvel_backend_routes.g.dart' as gen;

const String csrf = 'probe0csrf0token0that0is0long0enough';

Future<Map<String, Object?>> send(int port, String method, String path,
    {List<int>? body, Map<String, String> headers = const {}}) async {
  final HttpClient client = HttpClient();
  try {
    final HttpClientRequest request =
        await client.openUrl(method, Uri.parse('http://127.0.0.1:$port$path'));
    headers.forEach(request.headers.set);
    if (body != null) {
      request.contentLength = body.length;
      request.add(body);
    }
    final HttpClientResponse response = await request.close();
    return <String, Object?>{
      'status': response.statusCode,
      'text': await response.transform(utf8.decoder).join(),
    };
  } finally {
    client.close(force: true);
  }
}

/// Sends only a head declaring [length] bytes and reads the answer. The
/// server refuses an oversized body from the header and closes the
/// connection, so writing the body itself would race that close.
Future<Map<String, Object?>> declared(int port, String path, int length) async {
  final Socket socket = await Socket.connect('127.0.0.1', port);
  final List<int> received = <int>[];
  final Completer<void> closed = Completer<void>();
  socket.listen(received.addAll,
      onDone: () { if (!closed.isCompleted) closed.complete(); },
      onError: (Object _) { if (!closed.isCompleted) closed.complete(); });
  socket.add(ascii.encode('POST $path HTTP/1.1\r\nHost: localhost\r\n'
      'Content-Type: application/json\r\nX-Dartvel-Csrf-Token: $csrf\r\n'
      'Content-Length: $length\r\n\r\n'));
  await closed.future.timeout(const Duration(seconds: 10), onTimeout: () {});
  socket.destroy();
  final RegExpMatch? match =
      RegExp(r'^HTTP/1\.1 (\d{3})').firstMatch(latin1.decode(received));
  return <String, Object?>{
    'status': match == null ? null : int.parse(match.group(1)!),
  };
}

Future<void> main(List<String> args) async {
  const DVDatabase().configure(MemoryDVDatabaseAdapter());
  DVBodyLimits.body = 64;
  final Map<String, Object?> plan =
      jsonDecode(utf8.decode(base64.decode(args.single))) as Map<String, Object?>;
  final dynamic handle = await gen.startBackend(host: '127.0.0.1', port: 0);
  final int port = handle.port as int;
  final Map<String, Object?> out = <String, Object?>{};
  try {
    final List<int> webhookBody = (plan['webhookBody']! as List).cast<int>();
    out['signed'] = await send(port, 'POST', '/webhooks/paystack',
        body: webhookBody,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'X-Paystack-Signature': plan['signature']! as String,
        });
    out['forged'] = await send(port, 'POST', '/webhooks/paystack',
        body: webhookBody,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'X-Paystack-Signature': plan['forged']! as String,
        });
    out['params'] = await send(port, 'POST', '/api/sign',
        body: utf8.encode('{"name":"Ada"}'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'X-Dartvel-Csrf-Token': csrf,
          'X-Trace-Note': 'from the client',
          'User-Agent': 'probe/1.0',
          // Not believed: no proxy is trusted, so the address is the peer's.
          'X-Forwarded-For': '198.51.100.1',
        });
    out['get'] = await send(port, 'GET', '/api/peek');
    out['limitedSmall'] = await send(port, 'POST', '/api/limited',
        body: utf8.encode('{"name":"Bo"}'),
        headers: <String, String>{
          'Content-Type': 'application/json',
          'X-Dartvel-Csrf-Token': csrf,
        });
    out['limitedOver'] = await declared(port, '/api/limited', 4096);
  } finally {
    await handle.stop();
  }
  stdout.writeln('PROBE ${jsonEncode(out)}');
  exit(0);
}
''';

Future<String> packagesDirectory() async {
  final Uri cli = (await Isolate.resolvePackageUri(
    Uri.parse('package:dartvel_cli/src/generators/routes_generator.dart'),
  ))!;
  return p.dirname(
      p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))));
}

Future<Directory> backendProject(String packages) async {
  final Directory project =
      Directory.systemTemp.createTempSync('dv_raw_request_');
  void write(String relative, String content) {
    File(p.join(project.path, relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  write('pubspec.yaml', '''
name: raw_request_probe
publish_to: none
environment:
  sdk: ^3.13.0
dependencies:
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
  dartvel_shelf:
    path: ${p.join(packages, 'dartvel_shelf')}
dartvel:
  backendHost: 127.0.0.1
''');
  write('pubspec_overrides.yaml', '''
dependency_overrides:
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
  dartvel_shelf:
    path: ${p.join(packages, 'dartvel_shelf')}
''');
  // What the function saw, sent back as JSON so the test can compare bytes.
  write('lib/backend/functions/webhooks/paystack.post.dart', '''
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction(rawPath: '/webhooks/paystack')
Future<String> _paystackWebhook(DVContext context) async => jsonEncode({
      'method': context.request.method,
      'path': context.request.url.path,
      'bytes': context.request.rawBody,
      'signature': context.request.headers.get('x-paystack-signature'),
      'verified': context.request.verifyHmac('X-Paystack-Signature',
          secret: '$secret', algorithm: .sha512),
    });
''');
  write('lib/backend/functions/sign.post.dart', '''
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> _sign(DVContext context, String name) async => jsonEncode({
      'name': name,
      'raw': utf8.decode(context.request.rawBody),
      'note': context.request.headers.get('X-TRACE-NOTE'),
      'agent': context.request.userAgent,
      'client': context.request.clientAddress.toString(),
    });
''');
  write('lib/backend/functions/peek.get.dart', '''
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> _peek(DVContext context) async => jsonEncode({
      'method': context.request.method,
      'length': context.request.rawBody.length,
    });
''');
  write('lib/backend/functions/limited.post.dart', '''
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
@DVUseMiddleware([DVMiddlewares.bodyLimit])
Future<String> _limited(DVContext context, String name) async => jsonEncode({
      'name': name,
      'raw': utf8.decode(context.request.rawBody),
    });
''');
  write('bin/probe.dart', _probe);

  final String cliPackage = p.join(packages, 'dartvel_cli');
  final ProcessResult generated = await Process.run(
    Platform.resolvedExecutable,
    <String>[
      '--packages=${p.join(cliPackage, '.dart_tool', 'package_config.json')}',
      p.join(cliPackage, 'bin', 'routes.dart'),
    ],
    workingDirectory: project.path,
  );
  if (generated.exitCode != 0) {
    throw StateError(
        'dartvel routes failed:\n${generated.stdout}\n${generated.stderr}');
  }
  final ProcessResult resolved = await Process.run(
    Platform.resolvedExecutable,
    <String>['pub', 'get'],
    workingDirectory: project.path,
  );
  if (resolved.exitCode != 0) {
    throw StateError('dart pub get failed:\n${resolved.stderr}');
  }
  return project;
}

void main() {
  late Directory project;
  late Map<String, Object?> answers;
  // JSON with bytes in it that are not UTF-8: decoded and encoded again they
  // would each become the three bytes of U+FFFD.
  final List<int> webhookBody = <int>[
    ...utf8.encode('{"event":"charge.success","data":{"reference":"ord_1","note":"'),
    0xff,
    0xfe,
    0x80,
    ...utf8.encode('"}}'),
  ];
  final String signature =
      Hmac(sha512, utf8.encode(secret)).convert(webhookBody).toString();
  final String forged =
      Hmac(sha512, utf8.encode('guessed')).convert(webhookBody).toString();

  Map<String, Object?> at(String key) => answers[key]! as Map<String, Object?>;
  Map<String, Object?> saw(String key) =>
      jsonDecode(at(key)['text']! as String) as Map<String, Object?>;

  setUpAll(() async {
    project = await backendProject(await packagesDirectory());
    final String plan = base64.encode(utf8.encode(jsonEncode(<String, Object?>{
      'webhookBody': webhookBody,
      'signature': signature,
      'forged': forged,
    })));
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart', plan],
      workingDirectory: project.path,
    ).timeout(const Duration(minutes: 5));
    final String? line = const LineSplitter()
        .convert('${result.stdout}')
        .where((String l) => l.startsWith('PROBE '))
        .firstOrNull;
    if (result.exitCode != 0 || line == null) {
      fail('the probe did not run (exit ${result.exitCode}):\n'
          '${result.stdout}\n${result.stderr}');
    }
    answers =
        jsonDecode(line.substring('PROBE '.length)) as Map<String, Object?>;
  });

  tearDownAll(() {
    if (project.existsSync()) project.deleteSync(recursive: true);
  });

  test('a rawPath function reads the exact bytes that arrived', () {
    expect(at('signed')['status'], 200, reason: '${at('signed')}');
    expect(saw('signed')['bytes'], webhookBody);
    expect(saw('signed')['method'], 'POST');
    expect(saw('signed')['path'], '/webhooks/paystack');
  });

  test('a header is read whatever case the sender used', () {
    expect(saw('signed')['signature'], signature);
  });

  test('the sender\'s signature verifies over those bytes, a forged one '
      'does not', () {
    expect(saw('signed')['verified'], isTrue);
    expect(at('forged')['status'], 200, reason: '${at('forged')}');
    expect(saw('forged')['verified'], isFalse);
  });

  test('a function reading the request still gets its decoded parameters',
      () {
    expect(at('params')['status'], 200, reason: '${at('params')}');
    expect(saw('params'), <String, Object?>{
      'name': 'Ada',
      'raw': '{"name":"Ada"}',
      'note': 'from the client',
      'agent': 'probe/1.0',
      'client': '127.0.0.1',
    });
  });

  test('the client address is the connection\'s, not a header\'s, and the '
      'user agent is read', () {
    expect(saw('params')['client'], '127.0.0.1');
    expect(saw('params')['agent'], 'probe/1.0');
  });

  test('a request without a body has an empty one', () {
    expect(at('get')['status'], 200, reason: '${at('get')}');
    expect(saw('get'), <String, Object?>{'method': 'GET', 'length': 0});
  });

  test('the body limit still holds on a function that reads the request', () {
    expect(at('limitedSmall')['status'], 200, reason: '${at('limitedSmall')}');
    expect(saw('limitedSmall'),
        <String, Object?>{'name': 'Bo', 'raw': '{"name":"Bo"}'});
    expect(at('limitedOver')['status'], 413, reason: '${at('limitedOver')}');
  });
}
