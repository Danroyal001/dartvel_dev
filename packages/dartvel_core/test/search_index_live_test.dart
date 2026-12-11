// Saving a record puts it in a real search engine, and a search finds only the
// current tenant's.
//
// The unit tests pin the request shapes. This is what they cannot say: that
// the engine accepts them, that a document written is a document found, that
// destroying removes it, and that a tenant filter is exact. OpenSearch is the
// one that matters for the last: its text fields are analysed, so a phrase
// match on tenant "acme" also finds tenant "acme-2". The tenant is a keyword
// and the filter a term, and only the engine can show that works.
@Tags(<String>['live'])
library;

import 'dart:convert';
import 'dart:io' as io;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

class Lamp {
  const Lamp(this.id, this.name, this.tenant);

  final String id;
  final String name;
  final String tenant;

  static Lamp fromJson(Map<String, Object?> d) =>
      Lamp('${d['id']}', '${d['name']}', '${d['tenantId']}');

  Map<String, Object?> toJson() =>
      <String, Object?>{'id': id, 'name': name};
}

/// One engine under test.
class _Engine {
  _Engine(this.name, this.endpoint, this.provider, this.settle);

  final String name;
  final Uri endpoint;
  final DVHttpSearchProvider<Lamp, Object> Function(String index) provider;

  /// Waits until what was written can be searched.
  final Future<void> Function(Uri base, String index) settle;
}

Future<Map<String, Object?>> _call(
  Uri base,
  String method,
  String path, {
  Object? body,
}) async {
  final io.HttpClient client = io.HttpClient();
  try {
    final io.HttpClientRequest request =
        await client.openUrl(method, base.replace(path: path));
    request.headers.set('content-type', 'application/json');
    if (body != null) request.add(utf8.encode(jsonEncode(body)));
    final io.HttpClientResponse response = await request.close();
    final String text = await response.transform(utf8.decoder).join();
    final Object? decoded = text.isEmpty ? null : jsonDecode(text);
    return decoded is Map<String, Object?> ? decoded : const <String, Object?>{};
  } finally {
    client.close(force: true);
  }
}

void main() {
  final List<_Engine> engines = <_Engine>[
    if ((io.Platform.environment['DARTVEL_MEILISEARCH'] ?? '').isNotEmpty)
      _Engine(
        'meilisearch',
        Uri.parse(io.Platform.environment['DARTVEL_MEILISEARCH']!),
        (String index) => MeilisearchProvider<Lamp, Object>(
          baseUrl: Uri.parse(io.Platform.environment['DARTVEL_MEILISEARCH']!),
          apiKey: io.Platform.environment['DARTVEL_MEILISEARCH_KEY'] ?? '',
          indexName: index,
          fromJson: Lamp.fromJson,
          tenantField: 'tenantId',
        ),
        // Meilisearch indexes asynchronously: wait for the queue to empty.
        (Uri base, String index) async {
          for (int attempt = 0; attempt < 300; attempt++) {
            final Map<String, Object?> tasks = await _call(
              base,
              'GET',
              '/tasks?statuses=enqueued,processing',
            );
            if ((tasks['results'] as List<Object?>? ?? const <Object?>[]).isEmpty) {
              return;
            }
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
          fail('Meilisearch tasks never finished');
        },
      ),
    if ((io.Platform.environment['DARTVEL_OPENSEARCH'] ?? '').isNotEmpty)
      _Engine(
        'opensearch',
        Uri.parse(io.Platform.environment['DARTVEL_OPENSEARCH']!),
        (String index) => OpenSearchProvider<Lamp, Object>(
          baseUrl: Uri.parse(io.Platform.environment['DARTVEL_OPENSEARCH']!),
          indexName: index,
          fromJson: Lamp.fromJson,
          searchFields: const <String>['name'],
          tenantField: 'tenantId',
        ),
        (Uri base, String index) async {
          await _call(base, 'POST', '/$index/_refresh');
        },
      ),
  ];

  if (engines.isEmpty) {
    test('skipped: neither DARTVEL_MEILISEARCH nor DARTVEL_OPENSEARCH is set',
        () {}, skip: true);
    return;
  }

  for (final _Engine engine in engines) {
    group('${engine.name}: saving indexes, destroying removes', () {
      const DVQueues queues = DVQueues();
      late String index;
      late Map<String, Lamp> store;
      late DVSearchIndex<Lamp> indexer;
      late DVHttpSearchProvider<Lamp, Object> provider;

      Future<void> drain() async {
        while (await queues.work(queue: 'search', maxJobs: 50) > 0) {}
        await engine.settle(engine.endpoint, index);
      }

      Future<List<String>> found(String tenant, String text) =>
          const DVTenants().withTenant(
            tenant,
            () async => <String>[
              for (final Lamp lamp in (await provider.query(text)).items) lamp.id,
            ]..sort(),
          );

      setUp(() {
        index = 'lamps${DateTime.now().microsecondsSinceEpoch}';
        provider = engine.provider(index);
        store = <String, Lamp>{};
        queues.useAdapter(DVInMemoryQueueAdapter());
        DVSearchIndex.resetRegistry();
        indexer = DVSearchIndex<Lamp>(
          name: 'lamps',
          writer: provider,
          idField: 'id',
          idOf: (Lamp l) => l.id,
          document: (Lamp l) => l.toJson(),
          load: (String id) async => store[id],
          tenantOf: (Lamp l) => l.tenant,
        );
      });

      tearDown(() async {
        await _call(engine.endpoint, 'DELETE', '/indexes/$index');
        await _call(engine.endpoint, 'DELETE', '/$index');
        DVTenants.reset();
      });

      test('a saved record is found by its tenant, and by nobody else',
          () async {
        store['1'] = const Lamp('1', 'brass reading lamp', 'acme');
        store['2'] = const Lamp('2', 'brass desk lamp', 'acme-2');
        for (final Lamp lamp in store.values) {
          await indexer.indexed(lamp);
        }
        await drain();

        expect(await found('acme', 'brass'), <String>['1'],
            reason: 'acme must not see acme-2\'s lamp');
        expect(await found('acme-2', 'brass'), <String>['2']);
        expect(await found('globex', 'brass'), isEmpty);
      });

      test('the document is the record as it is when the job runs', () async {
        store['1'] = const Lamp('1', 'brass reading lamp', 'acme');
        await indexer.indexed(store['1']!);
        store['1'] = const Lamp('1', 'copper reading lamp', 'acme');
        await drain();

        expect(await found('acme', 'copper'), <String>['1']);
        expect(await found('acme', 'brass'), isEmpty);
      });

      test('destroying removes the document', () async {
        store['1'] = const Lamp('1', 'brass reading lamp', 'acme');
        await indexer.indexed(store['1']!);
        await drain();
        expect(await found('acme', 'brass'), <String>['1']);

        store.remove('1');
        await indexer.removed('1');
        await drain();

        expect(await found('acme', 'brass'), isEmpty);
      });

      test('an index that held the tenant filter already keeps its other '
          'settings', () async {
        // Preparing twice is the second process starting: nothing changes.
        await provider.prepare();
        await provider.prepare();
        store['1'] = const Lamp('1', 'brass reading lamp', 'acme');
        await indexer.indexed(store['1']!);
        await drain();
        expect(await found('acme', 'brass'), <String>['1']);
      });
    });
  }
}
