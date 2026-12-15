// A data model that lives on the device and nowhere else.
//
// `@DVModel(offline:)` queues every save for the generated backend, which a
// desktop app with no backend never has. `@DVModel(local: true)` is the same
// model read and written the same way, kept in the device's own database:
// `save()` returns once the record is stored, nothing is queued, and the
// server build neither exposes nor reads it.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

class _Generated {
  _Generated(this.root);

  final Directory root;

  String get client =>
      File(p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'))
          .readAsStringSync();

  String get specs =>
      File(p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart'))
          .readAsStringSync();

  Map<String, Object?> get schema => jsonDecode(
        File(p.join(root.path, '.dart_tool', 'dartvel_schema.g.json'))
            .readAsStringSync(),
      ) as Map<String, Object?>;
}

Future<_Generated> generated(
  String annotation, {
  String extraFields = '',
}) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_local_gen_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'models', 'song.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

$annotation
class _Song {
  final String id;
  final String title;
  final int timesUsed;
$extraFields

  const _Song({
    required this.id,
    required this.title,
    required this.timesUsed,
  });
}
''');
  await ModelGenerator.generate(
    root: root.path,
    pkgName: 'local_app',
    buildId: 'test-build',
  );
  return _Generated(root);
}

void main() {
  /// The generated member starting at [signature], up to the next member.
  String member(String content, String signature) {
    final int start = content.indexOf(signature);
    expect(start, isNonNegative, reason: 'no $signature generated');
    final int end = content.indexOf(RegExp(r'\n  (static |///)|\n}'), start);
    return content.substring(start, end < 0 ? content.length : end);
  }

  test('saving writes the device database and queues nothing', () async {
    final String content = (await generated('@DVModel(local: true)')).client;

    expect(content, contains("DVLocalModels.database('Song'"));
    final String save = member(content, 'static Future<Song> save(');
    expect(save, contains('_dvRecords().write('));
    // One writer: a record built by hand replaces the one under its key.
    expect(save, contains('onConflict: DVConflict.lastWriteWins'));
    expect(save, isNot(contains('DVOfflineSync')));
    expect(content, isNot(contains('DVOfflineSync.')));
    expect(content, isNot(contains('_dvOffline()')));
    expect(content, isNot(contains('syncState')));

    final String destroy = member(content, 'static Future<void> destroy(');
    expect(destroy, contains('_dvRecords().delete(model.id);'));
  });

  test('reads are the ones every model has: all, find, where, orderBy, query',
      () async {
    final String content = (await generated('@DVModel(local: true)')).client;

    expect(content, contains('static Future<core.List<Song>> all('));
    expect(content, contains('static Future<Song?> find(String id)'));
    expect(content, contains('static DVQuery<Song> get query'));
    expect(content, contains('static DVQuery<Song> where('));
    expect(content, contains('static DVQuery<Song> orderBy('));
    // The typed fields a query lambda reads: `Song.where((s) => s.title...)`.
    expect(content, contains('extension \$SongFields on DVRow<Song>'));
    expect(content, contains('DVNumberField<Song, int> get timesUsed'));
  });

  test('the model has no server: no spec, no table, no GraphQL, no pages',
      () async {
    final _Generated output = await generated('@DVModel(local: true)');

    // The backend is built from these specs and this schema; a local model
    // in them would be a table and an API for rows the server never holds.
    expect(output.specs, isNot(contains("model: 'Song'")));
    expect(output.specs, isNot(contains('offline:')));
    final List<Object?> tables = output.schema['tables']! as List<Object?>;
    expect(tables, isEmpty);
    expect(output.client, isNot(contains('DVGraphQL.registerType')));
    expect(output.client, isNot(contains('DVGraphQLField(\n    \'songs\'')));
    expect(output.client, contains('static const bool generatePages = false;'));
  });

  test('the model\'s indexes are made on the device', () async {
    final String content = (await generated(
      '@DVModel(local: true, indexes: <DVIndex>[DVIndex(<String>[\'title\']), '
      'DVIndex(<String>[\'timesUsed\', \'title\'], unique: true)])',
    ))
        .client;

    expect(content, contains("DVIndex(<String>['title'])"));
    expect(
      content,
      contains("DVIndex(<String>['timesUsed', 'title'], unique: true)"),
    );
  });

  test('a model that is not local is generated as before', () async {
    final _Generated output = await generated('@DVModel()');

    expect(output.client, isNot(contains('DVLocalModels')));
    expect(output.client, contains('DVGraphQL.registerType'));
    expect(output.specs, contains("model: 'Song'"));
    expect((output.schema['tables']! as List<Object?>), isNotEmpty);
    final String save = member(output.client, 'static Future<Song> save(');
    expect(save, contains('onConflict: onConflict'));
  });

  test('an offline model is generated as before', () async {
    final _Generated output =
        await generated('@DVModel(offline: DVConflict.lastWriteWins)');

    expect(output.client, isNot(contains('DVLocalModels')));
    expect(output.client, contains("DVOfflineSync.store('Song')"));
    expect(output.specs, contains('offline: DVConflict.lastWriteWins'));
  });

  group('contradictions stop the build', () {
    test('local and offline', () async {
      await expectLater(
        generated('@DVModel(local: true, offline: DVConflict.lastWriteWins)'),
        throwsA(isA<StateError>().having(
          (StateError e) => e.message,
          'message',
          allOf(contains('local: true'), contains('offline:')),
        )),
      );
    });

    test('local and tenantScoped', () async {
      await expectLater(
        generated('@DVModel(local: true, tenantScoped: true)'),
        throwsA(isA<StateError>().having(
          (StateError e) => e.message,
          'message',
          contains('tenantScoped'),
        )),
      );
    });

    test('local and capture', () async {
      await expectLater(
        generated('@DVModel(local: true, capture: true)'),
        throwsA(isA<StateError>().having(
          (StateError e) => e.message,
          'message',
          contains('capture'),
        )),
      );
    });

    test('local and public pages', () async {
      await expectLater(
        generated('@DVModel(local: true, generatePages: true)'),
        throwsA(isA<StateError>().having(
          (StateError e) => e.message,
          'message',
          contains('generatePages: true'),
        )),
      );
    });

    test('a value the generator cannot read', () async {
      await expectLater(
        generated('@DVModel(local: isLocal)'),
        throwsA(isA<StateError>()),
      );
    });
  });
}
