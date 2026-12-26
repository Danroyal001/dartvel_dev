// What a page imports reaches everything DV.Http asks a caller to name.
//
// DV.Http is on the DV class a page already has, but a page can only use it if
// it can also name the types it takes and returns: DVHttpHostConfig to declare
// a host, DVHttpStub and DVHttpFake to answer in a test, and the DV-HTTP-00x
// exceptions to catch. A page that followed the docs and imported only
// package:dartvel_flutter used to be refused with "The name 'DVHttpHostConfig'
// isn't a class" until it also imported package:dartvel_core.
//
// The response is read through inference, never by naming Response or
// Headers: the barrel leaves those two out because package:http has classes
// with the same names, and a page importing both would get an ambiguous name.
//
// Both tests import package:dartvel_flutter and nothing else: one analyzes a
// file, so it fails when a name goes missing by any route, and one runs the
// calls, so the names are the real ones.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

Future<String> analyzed(String source) async {
  final Directory scratch = Directory(
    p.join(
      Directory.current.path,
      '.dart_tool',
      'dv_http_surface_check',
      'probe_${DateTime.now().microsecondsSinceEpoch}',
    ),
  )..createSync(recursive: true);
  addTearDown(() {
    if (scratch.parent.existsSync()) scratch.parent.deleteSync(recursive: true);
  });
  final File probe = File(p.join(scratch.path, 'probe.dart'))
    ..writeAsStringSync(source);
  final ProcessResult result = await Process.run(
    'dart',
    <String>['analyze', '--no-fatal-warnings', probe.path],
  );
  return '${result.stdout}${result.stderr}';
}

void main() {
  setUp(DVHttp.reset);
  tearDown(DVHttp.reset);

  test('a page can name every type DV.Http takes, returns and throws',
      () async {
    final String output = await analyzed('''
import 'package:dartvel_flutter/dartvel_flutter.dart';

Future<void> use() async {
  final DVHttp http = DV.Http;
  const DVHttpHostConfig config = DVHttpHostConfig(
    baseUrl: 'https://maps.example.com',
    retries: DVHttpRetryPolicy(attempts: 2),
    breaker: DVHttpBreakerPolicy(),
  );
  DV.Http.declare('maps', config);
  final DVHttpHost host = DV.Http.host('maps');
  final response = await host.get('/geocode');
  final headers = response.headers;

  final DVHttpFake fake = DV.Test.fakeHttp(<String, DVHttpStub>{
    'maps': DVHttpStub.json(<String, Object?>{'lat': 1}),
  });
  final List<DVHttpCall> calls = fake.calls;
  final DVHttpFixture fixture =
      DVHttpFixture(method: 'GET', url: Uri(), status: 200);
  final DVHttpStreamSend wire = (DVHttpRequest request) async =>
      DVHttpStreamedResponse(
        statusCode: 200,
        headers: <String, String>{},
        body: Stream<List<int>>.empty(),
      );
  DVHttp.transport = wire;

  try {
    await DV.Http.get('https://nowhere.example.com');
  } on DVHttpUndeclaredHostException catch (error) {
    print(error.code);
  } on DVHttpCircuitOpenException catch (error) {
    print(error.code);
  } on DVHttpTimeoutException catch (error) {
    print(error.timeout);
  } on DVHttpNetworkBlockedException catch (error) {
    print(error.code);
  }
  print('\$http \$headers \$calls \$fixture');
}
''');
    expect(output, isNot(contains(' error ')));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a declared host answers a fake and a test reads the response',
      () async {
    DV.Http.declare(
      'maps',
      const DVHttpHostConfig(
        baseUrl: 'https://maps.example.com',
        retries: DVHttpRetryPolicy(attempts: 1),
        breaker: DVHttpBreakerPolicy(),
      ),
    );
    final DVHttpFake fake = DV.Test.fakeHttp(<String, DVHttpStub>{
      'maps': DVHttpStub.json(
        <String, Object?>{'lat': 4.97},
        headers: <String, String>{'x-source': 'fake'},
      ),
    });

    final DVHttpHost host = DV.Http.host('maps');
    final response = await host.get('/geocode?q=uyo');
    final headers = response.headers;

    expect(response.status, 200);
    expect(headers.get('x-source'), 'fake');
    expect(await response.body!.jsonDecode(), <String, Object?>{'lat': 4.97});
    final DVHttpCall call = fake.calls.single;
    expect(call.host, 'maps');
    expect(call.method, 'GET');
    expect(call.url.path, '/geocode');
  });

  test('a test can be the wire through DVHttp.transport', () async {
    DV.Http.declare(
      'maps',
      const DVHttpHostConfig(baseUrl: 'https://maps.example.com'),
    );
    final List<DVHttpRequest> sent = <DVHttpRequest>[];
    final DVHttpStreamSend wire = (DVHttpRequest request) async {
      sent.add(request);
      return DVHttpStreamedResponse(
        statusCode: 201,
        headers: <String, String>{'content-type': 'application/json'},
        body: Stream<List<int>>.value(utf8.encode('{"ok":true}')),
      );
    };
    DVHttp.transport = wire;

    final response =
        await DV.Http.host('maps').post('/pins', json: <String, Object?>{'a': 1});

    expect(response.status, 201);
    expect(sent.single.method, 'POST');
  });

  test('the DV-HTTP exceptions can be caught by name', () async {
    await expectLater(
      DV.Http.get('https://nowhere.example.com/x'),
      throwsA(isA<DVHttpUndeclaredHostException>()),
    );

    DV.Test.fakeHttp(<String, DVHttpStub>{
      'maps': DVHttpStub.status(200),
    });
    DV.Http.declare(
      'other',
      const DVHttpHostConfig(baseUrl: 'https://other.example.com'),
    );
    await expectLater(
      DV.Http.host('other').get('/x'),
      throwsA(isA<DVHttpNetworkBlockedException>()),
    );
  });

  test('a page that also imports package:http gets no ambiguous name',
      () async {
    final String output = await analyzed('''
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:http/http.dart';

Future<void> use() async {
  final Response response = await get(Uri.parse('https://example.com'));
  final DVHttpHostConfig config =
      DVHttpHostConfig(baseUrl: 'https://example.com');
  print('\${response.statusCode} \$config');
}
''');
    expect(output, isNot(contains('ambiguous_import')));
    expect(output, isNot(contains(' error ')));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
