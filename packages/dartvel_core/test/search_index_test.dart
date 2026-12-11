// Keyword search indexing: what a save writes to a hosted engine.
//
// Hosted providers could only query, so a Meilisearch, Algolia or OpenSearch
// index was filled by something outside Dartvel or not at all, and a search
// box over it returned nothing, or stale rows, and said so to nobody. The
// silent failures are the ones tested here: a sensitive field that reaches the
// engine in a document, a tenant's rows that reach another tenant's search, a
// save that waits on a network call, and an index job that failed and left the
// record simply never found.
import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

class Product {
  Product(this.id, this.title, {this.tenant = 'acme', this.secret = ''});

  final String id;
  final String title;
  final String tenant;
  final String secret;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'title': title,
        'tenantId': tenant,
      };
}

Product productFrom(Map<String, Object?> hit) =>
    Product(hit['id']! as String, hit['title']! as String);

class _Recorder {
  final List<DVHttpRequest> requests = <DVHttpRequest>[];
  DVHttpResponse Function(DVHttpRequest request) answer =
      (DVHttpRequest _) => const DVHttpResponse(statusCode: 202, body: '{}');

  Future<DVHttpResponse> send(DVHttpRequest request) async {
    requests.add(request);
    return answer(request);
  }

  DVHttpRequest get last => requests.last;

  Map<String, Object?> bodyOf(DVHttpRequest request) =>
      jsonDecode(utf8.decode(request.body)) as Map<String, Object?>;
}

void main() {
  tearDown(DVTenants.reset);

  group('MeilisearchProvider writes', () {
    late _Recorder http;
    late MeilisearchProvider<Product, Object> meili;

    setUp(() {
      http = _Recorder();
      meili = MeilisearchProvider<Product, Object>(
        baseUrl: Uri.https('search.example.com'),
        apiKey: 'master',
        indexName: 'products',
        fromJson: productFrom,
        transport: http.send,
      );
    });

    test('a document goes to the index with the key field named', () async {
      await meili.write('p-1', <String, Object?>{'id': 'p-1', 'title': 'Lamp'},
          idField: 'id');

      expect(http.last.method, 'POST');
      expect(http.last.url.path, '/indexes/products/documents');
      expect(http.last.url.queryParameters['primaryKey'], 'id',
          reason: 'with two fields ending in id Meilisearch refuses to guess');
      expect(http.last.headers['authorization'], 'Bearer master');
      expect(jsonDecode(utf8.decode(http.last.body)), <Object?>[
        <String, Object?>{'id': 'p-1', 'title': 'Lamp'},
      ]);
    });

    test('a delete names the document in the path, encoded', () async {
      await meili.delete('a/b c');

      expect(http.last.method, 'DELETE');
      expect(http.last.url.toString(),
          'https://search.example.com/indexes/products/documents/a%2Fb%20c');
    });

    test('a rejected write is an exception, never a quiet success', () async {
      http.answer = (DVHttpRequest _) =>
          const DVHttpResponse(statusCode: 403, body: '{"message":"no"}');
      await expectLater(
        meili.write('p-1', <String, Object?>{'id': 'p-1'}, idField: 'id'),
        throwsA(isA<DVSearchProviderException>()
            .having((DVSearchProviderException e) => e.statusCode, 'status', 403)),
      );
    });
  });

  group('AlgoliaSearchProvider writes', () {
    late _Recorder http;
    late AlgoliaSearchProvider<Product, Object> algolia;

    setUp(() {
      http = _Recorder();
      algolia = AlgoliaSearchProvider<Product, Object>(
        applicationId: 'APP',
        apiKey: 'write-key',
        indexName: 'products',
        fromJson: productFrom,
        transport: http.send,
      );
    });

    test('writes go to the write host, not the read (dsn) host', () async {
      await algolia.write('p-1', <String, Object?>{'id': 'p-1', 'title': 'Lamp'},
          idField: 'id');

      expect(http.last.method, 'PUT');
      expect(http.last.url.host, 'app.algolia.net');
      expect(http.last.url.path, '/1/indexes/products/p-1');
      expect(http.last.headers['x-algolia-api-key'], 'write-key');
      expect(http.last.headers['x-algolia-application-id'], 'APP');
    });

    test('a delete is a DELETE on the object', () async {
      await algolia.delete('p-1');
      expect(http.last.method, 'DELETE');
      expect(http.last.url.path, '/1/indexes/products/p-1');
    });
  });

  group('OpenSearchProvider writes', () {
    late _Recorder http;
    late OpenSearchProvider<Product, Object> open;

    setUp(() {
      http = _Recorder();
      open = OpenSearchProvider<Product, Object>(
        baseUrl: Uri.https('os.example.com'),
        indexName: 'products',
        fromJson: productFrom,
        transport: http.send,
      );
    });

    test('a document is put under its id', () async {
      await open.write('p-1', <String, Object?>{'id': 'p-1', 'title': 'Lamp'},
          idField: 'id');
      expect(http.last.method, 'PUT');
      expect(http.last.url.path, '/products/_doc/p-1');
    });

    test('deleting a document that is already gone is not an error', () async {
      http.answer = (DVHttpRequest _) =>
          const DVHttpResponse(statusCode: 404, body: '{"result":"not_found"}');
      await open.delete('p-1');
      expect(http.last.method, 'DELETE');
    });

    test('a server error on delete is an error', () async {
      http.answer = (DVHttpRequest _) =>
          const DVHttpResponse(statusCode: 500, body: 'boom');
      await expectLater(
          open.delete('p-1'), throwsA(isA<DVSearchProviderException>()));
    });
  });

  group('the tenant is filtered in the query, in the engine\'s own syntax', () {
    test('meilisearch', () async {
      final _Recorder http = _Recorder()
        ..answer = (DVHttpRequest _) => DVHttpResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{'hits': <Object?>[]}),
            );
      await const DVTenants().withTenant(
        'ac"me',
        () => MeilisearchProvider<Product, Object>(
          baseUrl: Uri.https('s.example.com'),
          apiKey: '',
          indexName: 'products',
          fromJson: productFrom,
          tenantField: 'tenantId',
          transport: http.send,
        ).query('lamp'),
      );
      expect(http.bodyOf(http.last)['filter'], <Object?>[r'tenantId = "ac\"me"'],
          reason: 'a quote in a tenant name must not end the string');
    });

    test('algolia', () async {
      final _Recorder http = _Recorder()
        ..answer = (DVHttpRequest _) => DVHttpResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{'hits': <Object?>[]}),
            );
      await const DVTenants().withTenant(
        'acme',
        () => AlgoliaSearchProvider<Product, Object>(
          applicationId: 'APP',
          apiKey: 'k',
          indexName: 'products',
          fromJson: productFrom,
          tenantField: 'tenantId',
          transport: http.send,
        ).query('lamp'),
      );
      expect(http.bodyOf(http.last)['filters'], 'tenantId:"acme"');
    });

    test('opensearch: an exact term, not a phrase over analysed words', () async {
      final _Recorder http = _Recorder()
        ..answer = (DVHttpRequest _) => DVHttpResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'hits': <String, Object?>{'hits': <Object?>[], 'total': 0},
              }),
            );
      await const DVTenants().withTenant(
        'acme-2',
        () => OpenSearchProvider<Product, Object>(
          baseUrl: Uri.https('os.example.com'),
          indexName: 'products',
          fromJson: productFrom,
          tenantField: 'tenantId',
          transport: http.send,
        ).query('lamp'),
      );
      final String body = utf8.decode(http.last.body);
      expect(body, contains('"term":{"tenantId":"acme-2"}'),
          reason: 'query_string would tokenise acme-2 and match acme');
    });

    test('a provider with no tenant field sends no tenant filter', () async {
      final _Recorder http = _Recorder()
        ..answer = (DVHttpRequest _) => DVHttpResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{'hits': <Object?>[]}),
            );
      await MeilisearchProvider<Product, Object>(
        baseUrl: Uri.https('s.example.com'),
        apiKey: '',
        indexName: 'products',
        fromJson: productFrom,
        transport: http.send,
      ).query('lamp');
      expect(http.bodyOf(http.last).containsKey('filter'), isFalse);
    });
  });

  group('preparing the engine for the tenant field', () {
    test('meilisearch keeps the filterable attributes it already had', () async {
      final _Recorder http = _Recorder()
        ..answer = (DVHttpRequest request) => request.method == 'GET'
            ? DVHttpResponse(statusCode: 200, body: '["category"]')
            : const DVHttpResponse(statusCode: 202, body: '{}');
      await MeilisearchProvider<Product, Object>(
        baseUrl: Uri.https('s.example.com'),
        apiKey: '',
        indexName: 'products',
        fromJson: productFrom,
        tenantField: 'tenantId',
        transport: http.send,
      ).prepare();
      final DVHttpRequest put =
          http.requests.firstWhere((DVHttpRequest r) => r.method == 'PUT');
      expect(put.url.path, '/indexes/products/settings/filterable-attributes');
      expect(jsonDecode(utf8.decode(put.body)),
          <Object?>['category', 'tenantId']);
    });

    test('a tenant field already filterable is not written again', () async {
      final _Recorder http = _Recorder()
        ..answer = (DVHttpRequest request) =>
            const DVHttpResponse(statusCode: 200, body: '["tenantId"]');
      await MeilisearchProvider<Product, Object>(
        baseUrl: Uri.https('s.example.com'),
        apiKey: '',
        indexName: 'products',
        fromJson: productFrom,
        tenantField: 'tenantId',
        transport: http.send,
      ).prepare();
      expect(http.requests.where((DVHttpRequest r) => r.method != 'GET'), isEmpty);
    });
  });

  group('DVSearchIndex', () {
    const DVQueues queues = DVQueues();
    late _FakeWriter writer;
    late Map<String, Product> store;

    DVSearchIndex<Product> index({bool scoped = true, _FakeWriter? using}) =>
        DVSearchIndex<Product>(
          name: 'products',
          writer: using ?? writer,
          idField: 'id',
          idOf: (Product p) => p.id,
          document: (Product p) => p.toJson(),
          load: (String id) async => store[id],
          tenantOf: scoped ? (Product p) => p.tenant : null,
        );

    Future<void> drain() async {
      while (await queues.work(queue: 'search', maxJobs: 50) > 0) {}
    }

    setUp(() {
      store = <String, Product>{};
      writer = _FakeWriter(tenantField: 'tenantId');
      queues.useAdapter(DVInMemoryQueueAdapter());
      DVSearchIndex.resetRegistry();
      const DVTenants().currentTenant = 'acme';
    });

    test('saving writes nothing inline: the queue does it', () async {
      final DVSearchIndex<Product> idx = index();
      store['p-1'] = Product('p-1', 'Lamp');

      await idx.indexed(store['p-1']!);

      expect(writer.written, isEmpty,
          reason: 'a save that waits on a hosted engine times out in its outage');
      await drain();
      expect(writer.written.keys, <String>['p-1']);
    });

    test('the document is the public JSON of the record as it is now', () async {
      final DVSearchIndex<Product> idx = index();
      store['p-1'] = Product('p-1', 'Lamp', secret: 'hunter2');
      await idx.indexed(store['p-1']!);
      store['p-1'] = Product('p-1', 'Lamp, brass', secret: 'hunter2');

      await drain();

      expect(writer.written['p-1']!['title'], 'Lamp, brass',
          reason: 'the job loads the record when it runs, not when it queued');
      expect(jsonEncode(writer.written), isNot(contains('hunter2')));
    });

    test('a tenant-scoped model\'s document carries its tenant', () async {
      final DVSearchIndex<Product> idx = index();
      store['p-1'] = Product('p-1', 'Lamp', tenant: 'globex');
      await idx.indexed(store['p-1']!);
      await drain();
      expect(writer.written['p-1']!['tenantId'], 'globex');
    });

    test('a tenant-scoped model on an engine with no tenant field is refused '
        '(DV-SEARCH-001)', () {
      expect(
        () => index(using: _FakeWriter(tenantField: null)),
        throwsA(isA<DVSearchConfigError>()
            .having((DVSearchConfigError e) => e.code, 'code', 'DV-SEARCH-001')),
      );
    });

    test('destroying removes the document', () async {
      final DVSearchIndex<Product> idx = index();
      store['p-1'] = Product('p-1', 'Lamp');
      await idx.indexed(store['p-1']!);
      await drain();

      await idx.removed('p-1');
      await drain();

      expect(writer.written, isEmpty);
      expect(writer.deleted, <String>['p-1']);
    });

    test('a record that is gone when its job runs is removed, not written',
        () async {
      final DVSearchIndex<Product> idx = index();
      store['p-1'] = Product('p-1', 'Lamp');
      await idx.indexed(store['p-1']!);
      store.remove('p-1');

      await drain();

      expect(writer.written, isEmpty);
      expect(writer.deleted, <String>['p-1']);
    });

    test('an engine that refuses the write fails the job, so it is retried '
        'and then dead-lettered rather than forgotten', () async {
      writer.failWrites = true;
      final DVSearchIndex<Product> idx = index();
      store['p-1'] = Product('p-1', 'Lamp');
      await idx.indexed(store['p-1']!);

      await drain();

      expect(writer.written, isEmpty);
      expect(writer.attempts, greaterThan(0));
      writer.failWrites = false;
    });

    test('the engine is prepared once, before the first write', () async {
      final DVSearchIndex<Product> idx = index();
      store['p-1'] = Product('p-1', 'Lamp');
      store['p-2'] = Product('p-2', 'Desk');
      await idx.indexed(store['p-1']!);
      await idx.indexed(store['p-2']!);
      await drain();
      expect(writer.prepared, 1);
      expect(writer.order.first, 'prepare');
    });

    test('reindex queues every record it is given, for a first fill or after '
        'an outage', () async {
      final DVSearchIndex<Product> idx = index();
      store['p-1'] = Product('p-1', 'Lamp');
      store['p-2'] = Product('p-2', 'Desk');

      final int queued = await idx.reindex(store.values);
      await drain();

      expect(queued, 2);
      expect(writer.written.keys.toSet(), <String>{'p-1', 'p-2'});
    });
  });
}

class _FakeWriter implements DVSearchIndexWriter {
  _FakeWriter({required this.tenantField});

  @override
  final String? tenantField;

  final Map<String, Map<String, Object?>> written =
      <String, Map<String, Object?>>{};
  final List<String> deleted = <String>[];
  final List<String> order = <String>[];
  int prepared = 0;
  int attempts = 0;
  bool failWrites = false;

  @override
  Future<void> prepare() async {
    prepared++;
    order.add('prepare');
  }

  @override
  Future<void> write(
    String id,
    Map<String, Object?> document, {
    required String idField,
  }) async {
    attempts++;
    if (failWrites) throw StateError('engine down');
    order.add('write');
    written[id] = document;
  }

  @override
  Future<void> delete(String id) async {
    written.remove(id);
    deleted.add(id);
  }
}
