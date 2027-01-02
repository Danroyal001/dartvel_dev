// `dartvel dev` serves a project's pages as bytecode on the pairing server,
// for a release build of Dartvel Preview: behind the run's token, refused to a
// Preview bridging something else, and answered again when a file changes.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/devclient/dev_client_server.dart';
import 'package:dartvel_cli/src/devclient/preview_program.dart';
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

import 'support/preview_project.dart';

void main() {
  late Directory root;
  late DVDevClientBundleServer server;
  late HttpClient http;

  setUp(() async {
    root = project();
    server = await DVDevClientBundleServer.start(
      root: root.path,
      branch: 'main',
      address: InternetAddress.loopbackIPv4,
      port: 0,
      advertisedHost: '127.0.0.1',
      programWait: const Duration(seconds: 3),
    );
    http = dvDevClientHttpClient(server.pairing);
  });

  tearDown(() async {
    http.close(force: true);
    await server.close();
  });

  Future<(int, Map<String, Object?>?)> fetch({
    String? token,
    String bridges = dvPreviewBridgesDigest,
    int? after,
  }) async {
    final Uri uri = server.pairing.server.replace(
      path: dvDevClientProgramPath,
      queryParameters: <String, String>{
        'bridges': bridges,
        if (after != null) 'after': '$after',
      },
    );
    final HttpClientRequest request = await http.getUrl(uri);
    if (token != null) request.headers.set('authorization', 'Bearer $token');
    final HttpClientResponse response = await request.close();
    final String body = await utf8.decodeStream(response);
    return (
      response.statusCode,
      response.statusCode == 200
          ? (jsonDecode(body) as Map).cast<String, Object?>()
          : null,
    );
  }

  test('without the token there is no program', () async {
    final (int status, _) = await fetch();
    expect(status, HttpStatus.unauthorized);
  });

  test('a paired Preview gets the compiled pages', () async {
    final (int status, Map<String, Object?>? json) =
        await fetch(token: server.pairing.token);
    expect(status, HttpStatus.ok);
    expect(json!['program'], isA<String>());
    expect(json['library'], 'package:shop/dartvel_preview_entry.dart');
    expect(json['sequence'], 1);
  });

  test('a Preview bridging a different set is refused by name', () async {
    final (_, Map<String, Object?>? json) =
        await fetch(token: server.pairing.token, bridges: 'older');
    expect(json!['refusal'], isA<Map>());
    expect(json.containsKey('program'), isFalse);
  });

  test('waiting for a change answers when a page is saved', () async {
    final (_, Map<String, Object?>? first) =
        await fetch(token: server.pairing.token);
    final int sequence = first!['sequence']! as int;
    final Future<(int, Map<String, Object?>?)> waiting =
        fetch(token: server.pairing.token, after: sequence);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    writePreviewBody(root, previewFixtureBody.replaceAll('Welcome', 'Hello'));
    final (int status, Map<String, Object?>? next) = await waiting;
    expect(status, HttpStatus.ok);
    expect(next!['sequence'], sequence + 1);
    expect(next['program'], isNot(first['program']));
  });

  test('waiting with nothing changed answers 204 when the wait runs out',
      () async {
    final (_, Map<String, Object?>? first) =
        await fetch(token: server.pairing.token);
    final (int status, _) = await fetch(
        token: server.pairing.token, after: first!['sequence']! as int);
    expect(status, HttpStatus.noContent);
  });
}
