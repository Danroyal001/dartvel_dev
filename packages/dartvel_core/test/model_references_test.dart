// What a stored reference is when it is read back: a key, or -- for a row
// written when the field was embedded -- the JSON that held the model.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

class Team {
  const Team(this.id, [this.parent]);
  final String id;
  final String? parent;
}

void main() {
  group('dvReferenceKey', () {
    test('a key is the key', () {
      expect(dvReferenceKey('red', 'id'), 'red');
      expect(dvReferenceKey(42, 'id'), 42);
    });
    test('null and empty are no reference', () {
      expect(dvReferenceKey(null, 'id'), isNull);
      expect(dvReferenceKey('  ', 'id'), isNull);
    });
    test('JSON from before the field was a reference still reads: the key inside it', () {
      expect(dvReferenceKey('{"id":"blue","name":"Blue"}', 'id'), 'blue');
      expect(dvReferenceKey('{"slug":"x"}', 'slug'), 'x');
      expect(dvReferenceKey('{"name":"no key"}', 'id'), isNull);
    });
    test('braces that are not JSON are a key, not a crash', () {
      expect(dvReferenceKey('{not json', 'id'), '{not json');
    });
  });

  group('dvLoadReferences', () {
    late SqliteDVDatabaseAdapter db;
    late List<String> statements;
    DVRecordTable table() => DVRecordTable(
      table: 'rf_teams',
      key: 'id',
      columns: const <String>['id', 'parent'],
      types: const <String, String>{'id': 'VARCHAR(255)', 'parent': 'VARCHAR(255)'},
      softDelete: true,
      database: _Recording(db, statements),
    );
    DVQuery<Team> teams() => DVQuery<Team>(
      DVQuerySource<Team>(
        table: table,
        load: (DVRecord r) => Team(r.values['id']! as String, r.values['parent'] as String?),
      ),
    );

    setUp(() async {
      db = SqliteDVDatabaseAdapter.memory();
      statements = <String>[];
      await table().ensureSchema();
      for (final String id in <String>['a', 'b', 'c']) {
        await table().write(<String, Object?>{'id': id, 'parent': null});
      }
      statements.clear();
    });
    tearDown(() => db.close());

    test('every key of a result is loaded in one statement, once each', () async {
      final Map<Object, Team> found = await dvLoadReferences<Team>(
        <Object?>['a', 'b', 'a', '{"id":"c"}', null],
        teams,
        'id',
        (Team t) => t.id,
      );
      expect(found.keys, unorderedEquals(<Object>['a', 'b', 'c']));
      expect(statements.where((String s) => s.startsWith('SELECT')).length, 1);
    });

    test('a soft-deleted model still reads: the record that points at it does not break', () async {
      await table().delete('b');
      final Map<Object, Team> found = await dvLoadReferences<Team>(<Object?>['b'], teams, 'id', (Team t) => t.id);
      expect(found['b']?.id, 'b');
    });

    test('a key nothing has is absent, so the caller can say so', () async {
      final Map<Object, Team> found = await dvLoadReferences<Team>(<Object?>['ghost'], teams, 'id', (Team t) => t.id);
      expect(found, isEmpty);
    });

    test('references that point round in a circle are stopped and named, not looped for ever', () async {
      late Future<Map<Object, Team>> Function() again;
      DVQuery<Team> circular() => DVQuery<Team>(
        DVQuerySource<Team>(
          table: table,
          load: (DVRecord r) => Team(r.values['id']! as String),
          loadMany: (List<DVRecord> records) async {
            await again();
            return <Team>[for (final DVRecord r in records) Team(r.values['id']! as String)];
          },
        ),
      );
      again = () => dvLoadReferences<Team>(<Object?>['a'], circular, 'id', (Team t) => t.id);
      await expectLater(again(), throwsA(isA<StateError>().having((StateError e) => '$e', 'message', contains('circle'))));
    });
  });
}

class _Recording implements DVDatabaseAdapter, DVSqlDialectAware {
  _Recording(this.inner, this.log);
  final DVDatabaseAdapter inner;
  final List<String> log;

  @override
  DVSqlDialect get sqlDialect => dvSqlDialectOf(inner);

  @override
  Future<List<Map<String, Object?>>> query(String sql, [List<Object?>? params]) {
    log.add(sql);
    return inner.query(sql, params);
  }

  @override
  Future<int> execute(String sql, [List<Object?>? params]) => inner.execute(sql, params);
}
