// A query's records drawn a page at a time: what Model.List(query:) and
// Model.Table(query:) are made of. Real SQLite under it, so "a page" is a
// LIMIT and a keyset filter, not a slice of a list somebody already loaded.
import 'package:dartvel_core/dartvel.dart' show DVSqlDialect, DVSqlDialectAware;
import 'package:dartvel_core/framework.dart' show DVQuerySource, DVRecordTable, DVRecord, dvSqlDialectOf;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class Note {
  const Note(this.id, this.n);
  final String id;
  final int n;
}

extension $NoteFields on DVRow<Note> {
  DVTextField<Note> get id => const DVTextField<Note>('id');
  DVNumberField<Note, int> get n => const DVNumberField<Note, int>('n');
}

void main() {
  late SqliteDVDatabaseAdapter database;
  final List<String> statements = <String>[];

  setUp(() async {
    database = SqliteDVDatabaseAdapter.memory();
    DV.Database.configure(_Recording(database, statements));
    final DVRecordTable table = _table();
    await table.ensureSchema();
    for (int i = 1; i <= 5; i++) {
      await table.write(<String, Object?>{'id': 'n$i', 'n': i});
    }
    statements.clear();
  });
  tearDown(() {
    DV.Test.resetAuth();
    database.close();
  });

  DVQuery<Note> query() => DVQuery<Note>(
    DVQuerySource<Note>(
      table: _table,
      load: (DVRecord r) => Note(r.values['id']! as String, (r.values['n']! as num).toInt()),
    ),
  );

  testWidgets('the first page is read, and Load more reads the next', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Material(
        child: DVPagedModels<Note>(
          query: query().orderBy((DVRow<Note> r) => <DVOrder<Note>>[r.n.asc]),
          perPage: 2,
          builder: (List<Note> notes) => DVBox.list(<Widget>[for (final Note n in notes) DVText(n.id)]),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('n1'), findsOneWidget);
    expect(find.text('n2'), findsOneWidget);
    expect(find.text('n3'), findsNothing);
    expect(statements.where((String s) => s.startsWith('SELECT')).length, 1);
    expect(statements.single, contains('LIMIT 3'), reason: 'one more than the page, to know there is more');

    await tester.tap(find.byKey(const ValueKey<String>('dv-paged-more')));
    await tester.pumpAndSettle();
    expect(find.text('n3'), findsOneWidget);
    expect(find.text('n1'), findsOneWidget, reason: 'what was read stays');
    expect(statements.last, contains('WHERE'), reason: 'a keyset filter, not an offset');
    expect(statements.last, isNot(contains('OFFSET')));

    await tester.tap(find.byKey(const ValueKey<String>('dv-paged-more')));
    await tester.pumpAndSettle();
    expect(find.text('n5'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('dv-paged-more')), findsNothing);
  });
}

DVRecordTable _table() => DVRecordTable(
  table: 'notes',
  key: 'id',
  columns: const <String>['id', 'n'],
  types: const <String, String>{'id': 'VARCHAR(255)', 'n': 'BIGINT'},
);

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
