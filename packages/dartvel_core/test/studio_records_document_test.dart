// A data model's screen in Studio is a document with its records in it.
//
// The page the server renders for `<mount>/models/<Model>` used to name the
// model and its fields and then say nothing about the records until the app
// had booted: a printer, a reader whose browser will not run the app and the
// browser's own find all got "Loading". The first page of the list the
// address names is now in the document, read through the same list the
// Studio API answers, so the app takes over on the same page.
//
// The silent failures worth a test:
//  * a sensitive field's value in the page source;
//  * the document showing a different page, order or filter than the
//    address names, so the app's first frame jumps;
//  * a page with no way on to the next without the app;
//  * the record the address opens missing from its own document.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

const DVAdminMount _guarded = DVAdminMount(
  path: '/__studio',
  enabled: true,
  requiresAuth: true,
);

const List<DVStudioModelSpec> _models = <DVStudioModelSpec>[
  DVStudioModelSpec(
    model: 'Post',
    table: 'posts',
    key: 'slug',
    fields: <DVStudioFieldSpec>[
      DVStudioFieldSpec(name: 'slug', type: 'String'),
      DVStudioFieldSpec(name: 'title', type: 'String'),
      DVStudioFieldSpec(name: 'secret', type: 'String', sensitive: true),
    ],
  ),
];

const String _shell =
    '<!DOCTYPE html>\n<html>\n<head>\n<meta charset="UTF-8">\n'
    '<title>Shop</title>\n</head>\n<body>\n'
    '<script src="flutter_bootstrap.js" async></script>\n</body>\n</html>\n';

Request _request(String path) => Request(
      method: 'GET',
      url: Uri.parse('http://localhost:8080$path'),
      headers: Headers(<String, String>{}),
      bodyStream: const Stream<List<int>>.empty(),
    );

void main() {
  late Directory root;
  late DVAdminServer server;

  Future<String> page(String path) async {
    final Response response = (await server.respond(_request(path)))!;
    expect(response.status, 200, reason: path);
    return utf8.decode(await response.body!.bytes());
  }

  setUp(() async {
    root = Directory.systemTemp.createTempSync('dartvel_records_document_');
    File('${root.path}/index.html').writeAsStringSync(_shell);
    addTearDown(() => root.deleteSync(recursive: true));
    final MemoryDVDatabaseAdapter database = MemoryDVDatabaseAdapter();
    server = DVAdminServer(
      mount: _guarded,
      root: root.path,
      webRoot: root.path,
      authenticated: (Request _) async => true,
      caller: (Request _) async => 'u-ada',
      models: _models,
      database: database,
    );
    final DVRecordTable posts = DVRecordTable(
      table: 'posts',
      key: 'slug',
      columns: const <String>['slug', 'title', 'secret'],
      sensitive: const <String>{'secret'},
      database: database,
    );
    await posts.ensureSchema();
    for (int i = 1; i <= 60; i++) {
      final String n = i.toString().padLeft(2, '0');
      await posts.write(<String, Object?>{
        'slug': 'post-$n',
        'title': i == 7 ? 'Hello <world>' : 'Post $n',
        'secret': 'hidden-$n',
      });
    }
  });

  test('the first page of records is in the server-rendered page', () async {
    final String html = await page('/__studio/models/Post');
    expect(html, contains('<caption>Post records</caption>'));
    expect(html, contains('post-01'));
    expect(html, contains('post-50'));
    expect(html, isNot(contains('post-51')), reason: '50 a page');
    expect(html, contains('1-50 of 60'));
    expect(html, contains('Hello &lt;world&gt;'), reason: 'values are escaped');
    expect(html, isNot(contains('Loading')));
  });

  test('a sensitive value is never in the page', () async {
    final String html = await page('/__studio/models/Post');
    expect(html, isNot(contains('hidden-')));
  });

  test('the next page is a link, and the address names the page shown',
      () async {
    final String first = await page('/__studio/models/Post');
    expect(first, contains('href="/__studio/models/Post?page=2"'));
    final String second = await page('/__studio/models/Post?page=2');
    expect(second, contains('post-51'));
    expect(second, contains('post-60'));
    expect(second, isNot(contains('post-01<')));
    expect(second, contains('51-60 of 60'));
    expect(second, contains('href="/__studio/models/Post"'),
        reason: 'the way back to page 1');
  });

  test('the order, search and filter in the address are the ones shown',
      () async {
    final String sorted =
        await page('/__studio/models/Post?sort=slug&order=desc');
    expect(sorted.indexOf('post-60'), lessThan(sorted.indexOf('post-59')));
    expect(sorted, isNot(contains('post-01<')));

    final String searched = await page('/__studio/models/Post?q=hello');
    expect(searched, contains('post-07'));
    expect(searched, contains('1-1 of 1'));
    expect(searched, isNot(contains('post-08')));

    final String filtered =
        await page('/__studio/models/Post?filter=title%3APost%2012');
    expect(filtered, contains('post-12'));
    expect(filtered, contains('1-1 of 1'));
  });

  test('each record links to its own address, which is a document of the '
      'record', () async {
    final String list = await page('/__studio/models/Post');
    expect(list, contains('href="/__studio/models/Post/post-07"'));
    final String record = await page('/__studio/models/Post/post-07');
    expect(record, contains('Hello &lt;world&gt;'));
    expect(record, contains('post-07'));
    expect(record, isNot(contains('hidden-07')));
  });
}
