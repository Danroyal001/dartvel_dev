// Studio's Media screen: the files an application keeps in DV.FileStorage,
// catalogued in its database (name, type, size, picture size, alt text, who
// uploaded it and when) and managed through Studio's API like everything
// else it shows. Each file has its own Studio URL, and the server writes the
// screen and each file as a real document.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Request _request(String method, String path, {Object? body}) => Request(
      method: method,
      url: Uri.parse('http://localhost/__studio/api/$path'),
      headers: Headers(<String, String>{
        'x-dartvel-csrf-token': 'test-token-test-token-test-token',
        if (body != null) 'content-type': 'application/json',
      }),
      bodyStream: body == null
          ? const Stream<List<int>>.empty()
          : Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
    );

/// The smallest PNG header that says 3 x 2 pixels.
Uint8List _png(int width, int height) {
  final BytesBuilder bytes = BytesBuilder()
    ..add(<int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    ..add(<int>[0, 0, 0, 13])
    ..add(ascii.encode('IHDR'))
    ..add(<int>[
      (width >> 24) & 0xff, (width >> 16) & 0xff, (width >> 8) & 0xff,
      width & 0xff, //
      (height >> 24) & 0xff, (height >> 16) & 0xff, (height >> 8) & 0xff,
      height & 0xff,
    ])
    ..add(<int>[8, 6, 0, 0, 0, 0, 0, 0, 0]);
  return bytes.toBytes();
}

void main() {
  late DVMemoryRecordEngine database;
  late DVMemoryFileStorageAdapter files;
  late DVStudioApi api;

  setUp(() {
    database = DVMemoryRecordEngine();
    files = DVMemoryFileStorageAdapter();
    api = DVStudioApi(
      database: database,
      files: files,
      caller: (_) async => 'owner-1',
    );
  });

  Future<(int, Map<String, Object?>)> call(String method, String path,
      {Object? body}) async {
    final Response response =
        await api.respond(_request(method, path, body: body), path.split('?').first);
    final List<int> bytes = await response.body?.bytes() ?? const <int>[];
    final Object? decoded = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    return (
      response.status,
      decoded is Map ? decoded.cast<String, Object?>() : <String, Object?>{},
    );
  }

  Future<Map<String, Object?>> upload(String name, List<int> bytes,
      {String? type}) async {
    final (int status, Map<String, Object?> body) = await call('POST', 'media',
        body: <String, Object?>{
          'name': name,
          'contentType': ?type,
          'data': base64Encode(bytes),
        });
    expect(status, 200, reason: '$body');
    return (body['file']! as Map).cast<String, Object?>();
  }

  group('the library', () {
    test('an upload is stored under a safe key and catalogued', () async {
      final Map<String, Object?> file =
          await upload('../../Team Photo (1).PNG', _png(3, 2));
      final String key = '${file['key']}';
      expect(key, startsWith('uploads/team-photo-1-'));
      expect(key, endsWith('.png'));
      expect(key, isNot(contains('..')));
      expect(file['name'], 'Team Photo (1).PNG');
      expect(file['contentType'], 'image/png');
      expect(file['size'], _png(3, 2).length);
      expect(file['width'], 3);
      expect(file['height'], 2);
      expect(file['uploadedBy'], 'owner-1');
      expect(file['uploadedAt'], isA<String>());
      expect(file['link'], '/_dartvel/media/$key');
      expect(await files.get(key), _png(3, 2));
    });

    test('a file over the size limit or of a refused type is refused',
        () async {
      api = DVStudioApi(
        database: database,
        files: files,
        media: const DVStudioMediaLimits(maxBytes: 10),
      );
      final (int big, Map<String, Object?> bigBody) = await call('POST', 'media',
          body: <String, Object?>{
            'name': 'big.png',
            'data': base64Encode(_png(1, 1)),
          });
      expect(big, 413);
      expect(bigBody['error'], 'too_large');
      final (int svg, Map<String, Object?> svgBody) = await call('POST', 'media',
          body: <String, Object?>{
            'name': 'logo.svg',
            'data': base64Encode(utf8.encode('<svg/>')),
          });
      expect(svg, 415);
      expect(svgBody['error'], 'refused_type');
      expect(await files.list(), isEmpty);
    });

    test('a file whose bytes say another type than its name is refused',
        () async {
      final (int status, Map<String, Object?> body) = await call('POST',
          'media', body: <String, Object?>{
        'name': 'holiday.png',
        'data': base64Encode(utf8.encode('%PDF-1.7 not a picture')),
      });
      expect(status, 415);
      expect(body['error'], 'refused_type');
    });

    test('the list searches names and alt text, pages, and includes files '
        'already in storage that were never catalogued', () async {
      await upload('beach.png', _png(10, 10));
      await upload('mountain.png', _png(10, 10));
      await files.put('reports/2026.pdf', utf8.encode('%PDF-1.7'));
      final (_, Map<String, Object?> all) = await call('GET', 'media');
      expect(all['total'], 3);
      final List<Object?> listed = all['files']! as List<Object?>;
      expect(
          listed.map((Object? f) => (f! as Map)['key']), contains('reports/2026.pdf'));
      final Map<Object?, Object?> stray = listed
          .cast<Map<Object?, Object?>>()
          .firstWhere((Map<Object?, Object?> f) => f['key'] == 'reports/2026.pdf');
      expect(stray['catalogued'], false);
      expect(stray['name'], '2026.pdf');
      // Not uploaded through the library: never served publicly.
      expect(stray['link'], isNull);

      final (_, Map<String, Object?> found) =
          await call('GET', 'media?search=BEACH');
      expect(found['total'], 1);
      final (_, Map<String, Object?> page) =
          await call('GET', 'media?limit=1&offset=1');
      expect((page['files']! as List<Object?>).length, 1);
      expect(page['total'], 3);
    });

    test('one file: read, its bytes, alt text, where it is used, delete',
        () async {
      final Map<String, Object?> file = await upload('cat.png', _png(4, 4));
      final String key = '${file['key']}';
      final String segment = Uri.encodeComponent(key);

      final (int saved, Map<String, Object?> savedBody) = await call(
          'PUT', 'media/$segment',
          body: <String, Object?>{'alt': 'A grey cat asleep'});
      expect(saved, 200);
      expect((savedBody['file']! as Map)['alt'], 'A grey cat asleep');
      final (_, Map<String, Object?> searched) =
          await call('GET', 'media?search=asleep');
      expect(searched['total'], 1);

      final (int read, Map<String, Object?> readBody) =
          await call('GET', 'media/$segment/data');
      expect(read, 200);
      expect(base64Decode('${readBody['data']}'), _png(4, 4));
      expect(readBody['contentType'], 'image/png');

      final Response raw =
          await api.respond(_request('GET', 'media/$segment/bytes'), 'media/$segment/bytes');
      expect(raw.status, 200);
      expect(raw.headers.get('content-type'), 'image/png');
      expect(raw.headers.get('x-content-type-options'), 'nosniff');
      expect(await raw.body!.bytes(), _png(4, 4));

      // A page that shows it.
      await database.ensure(dvStudioPagesShape);
      await database.insert(dvStudioPagesTable, <String, Object?>{
        'route': '/about',
        'title': 'About',
        'document': jsonEncode(<String, Object?>{
          'route': '/about',
          'root': <String, Object?>{
            'type': 'image',
            'properties': <String, Object?>{'src': '/_dartvel/media/$key'},
          },
        }),
      });
      final (_, Map<String, Object?> one) = await call('GET', 'media/$segment');
      expect(one['usedOn'], <Object?>['/about']);

      final (int refused, Map<String, Object?> refusedBody) =
          await call('DELETE', 'media/$segment');
      expect(refused, 409);
      expect(refusedBody['error'], 'in_use');
      expect('${refusedBody['message']}', contains('/about'));

      final (int deleted, _) = await call('DELETE', 'media/$segment?force=true');
      expect(deleted, 200);
      expect(await files.exists(key), isFalse);
      final (_, Map<String, Object?> after) = await call('GET', 'media');
      expect(after['total'], 0);
    });

    test('alt text on a file never catalogued catalogues it', () async {
      await files.put('legacy/logo.png', _png(8, 2));
      final (int status, Map<String, Object?> body) = await call(
          'PUT', 'media/${Uri.encodeComponent('legacy/logo.png')}',
          body: <String, Object?>{'alt': 'Our logo'});
      expect(status, 200);
      final Map<Object?, Object?> file = body['file']! as Map;
      expect(file['catalogued'], true);
      expect(file['width'], 8);
      expect(file['alt'], 'Our logo');
    });

    test('an uploaded file is served to everybody; a file code put elsewhere '
        'is not', () async {
      final Map<String, Object?> file = await upload('sun.png', _png(2, 2));
      final Response? served = await api.publicMedia('${file['key']}');
      expect(served?.status, 200);
      expect(served?.headers.get('content-type'), 'image/png');
      expect(await served!.body!.bytes(), _png(2, 2));

      await files.put('private/invoice.pdf', utf8.encode('%PDF-1.7'));
      await call('PUT', 'media/${Uri.encodeComponent('private/invoice.pdf')}',
          body: <String, Object?>{'alt': 'An invoice'});
      expect(await api.publicMedia('private/invoice.pdf'), isNull);
      expect(await api.publicMedia('uploads/never-uploaded.png'), isNull);
    });

    test('an uploaded file\'s bytes are what the image endpoint resizes; '
        'nothing else is handed to it', () async {
      final Map<String, Object?> file = await upload('sun.png', _png(2, 2));
      expect(await api.publicMediaBytes('${file['key']}'), _png(2, 2));
      await files.put('private/invoice.png', _png(2, 2));
      expect(await api.publicMediaBytes('private/invoice.png'), isNull);
      expect(await api.publicMediaBytes('uploads/never-uploaded.png'), isNull);
    });

    test('a Studio server hands the image endpoint its Media library', () async {
      DVStudioMediaLibrary.publicReader = null;
      addTearDown(() => DVStudioMediaLibrary.publicReader = null);
      DVAdminServer(mount: const DVAdminMount(path: '/__studio', enabled: true, requiresAuth: true), root: '/nowhere', database: database);
      expect(DVStudioMediaLibrary.publicReader, isNotNull);
    });

    test('a key that does not exist is a 404', () async {
      final (int status, _) = await call('GET', 'media/nothing.png');
      expect(status, 404);
    });

    test('writes need the CSRF header', () async {
      final Response response = await api.respond(
        Request(
          method: 'DELETE',
          url: Uri.parse('http://localhost/__studio/api/media/x'),
          headers: Headers(),
          bodyStream: const Stream<List<int>>.empty(),
        ),
        'media/x',
      );
      expect(response.status, 403);
    });
  });

  group('who uploaded a file', () {
    test('is named by the address the accounts give, as Redirects and '
        'Activity name people', () async {
      api = DVStudioApi(
        database: database,
        files: files,
        caller: (_) async => 'acct_ada',
        accounts: _Directory(),
      );
      final Map<String, Object?> file = await upload('cat.png', _png(3, 2));
      expect(file['uploadedBy'], 'ada@example.com');
      final (int status, Map<String, Object?> body) =
          await call('GET', 'media/${Uri.encodeComponent('${file['key']}')}');
      expect(status, 200, reason: '$body');
      expect((body['file']! as Map)['uploadedBy'], 'ada@example.com');
    });

    test('a file catalogued under an account id before is shown by address',
        () async {
      // Uploaded while the accounts could not say, so the id was kept.
      final Map<String, Object?> file = await upload('dog.png', _png(3, 2));
      expect(file['uploadedBy'], 'owner-1');
      api = DVStudioApi(
        database: database,
        files: files,
        caller: (_) async => 'owner-1',
        accounts: _Directory(),
      );
      final (int status, Map<String, Object?> one) =
          await call('GET', 'media/${Uri.encodeComponent('${file['key']}')}');
      expect(status, 200, reason: '$one');
      expect((one['file']! as Map)['uploadedBy'], 'owner@example.com');
      final (_, Map<String, Object?> list) = await call('GET', 'media');
      expect(((list['files']! as List).single as Map)['uploadedBy'],
          'owner@example.com');
      // The file's own server-rendered page says it too.
      expect((await api.mediaForDocument(key: '${file['key']}'))!.single['uploadedBy'],
          'owner@example.com');
      expect((await api.mediaForDocument())!.single['uploadedBy'], 'owner@example.com');
    });
  });

  group('the documents', () {
    final DVStudioScreenSpec screen = dvStudioScreenFor('media')!;
    final Map<String, Object?> cat = <String, Object?>{
      'key': 'uploads/cat-abc123.png',
      'name': 'cat.png',
      'contentType': 'image/png',
      'size': 2048,
      'width': 640,
      'height': 480,
      'alt': 'A grey cat asleep',
      'uploadedBy': 'owner-1',
      'uploadedAt': '2026-12-28T10:00:00.000Z',
      'catalogued': true,
      'link': '/_dartvel/media/uploads/cat-abc123.png',
    };

    test('the screen is listed with its own URL, and each file has one', () {
      expect(dvStudioScreens.map((DVStudioScreenSpec s) => s.id),
          contains('media'));
      final DVStudioTarget? file = dvStudioTargetFor(
          '/__studio/media/uploads/cat-abc123.png',
          mount: '/__studio');
      expect(file?.screen.id, 'media');
      expect(file?.objectName, 'uploads/cat-abc123.png');
    });

    test('the screen lists every file with a link to it', () {
      final DVStudioDocument document = dvStudioDocumentFor(
        DVStudioTarget(screen: screen),
        mount: '/__studio',
        data: DVStudioProjectData(media: <Map<String, Object?>>[cat]),
      );
      expect(document.html, contains('<caption>Files</caption>'));
      expect(document.html,
          contains('href="/__studio/media/uploads/cat-abc123.png"'));
      expect(document.text, contains('cat.png'));
      expect(document.text, contains('A grey cat asleep'));
    });

    test('one file: its details and a preview with its alt text', () {
      final DVStudioDocument document = dvStudioDocumentFor(
        const DVStudioTarget(
            screen: DVStudioScreenSpec(id: 'media', label: 'Media', summary: ''),
            object: <String>['uploads', 'cat-abc123.png']),
        mount: '/__studio',
        data: DVStudioProjectData(media: <Map<String, Object?>>[cat]),
      );
      expect(document.heading, 'cat.png');
      expect(
          document.html,
          contains('<img src="/__studio/api/media/uploads%2Fcat-abc123.png/bytes" '
              'alt="A grey cat asleep"'));
      expect(document.text, contains('640 × 480 pixels'));
      expect(document.text, contains('2.0 KB'));
      expect(document.html, contains('/_dartvel/media/uploads/cat-abc123.png'));
    });

    test('a file nobody has opens the screen', () {
      final DVStudioDocument document = dvStudioDocumentFor(
        DVStudioTarget(screen: screen, object: const <String>['gone.png']),
        mount: '/__studio',
        data: const DVStudioProjectData(),
      );
      expect(document.heading, 'Media');
    });
  });
}

class _Directory implements DVAccountDirectory {
  @override
  Future<AuthUser?> userById(String id) async => switch (id) {
        'acct_ada' => const AuthUser(id: 'acct_ada', email: 'ada@example.com'),
        'owner-1' => const AuthUser(id: 'owner-1', email: 'owner@example.com'),
        _ => null,
      };
}
