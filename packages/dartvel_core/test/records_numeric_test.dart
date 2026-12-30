// A number kept in a text field still orders as a number when asked to.
//
// A field a person designed in Studio is kept as text on every engine, so
// its values compare as text: "10" < "9", "100" < "20". A list sorted by a
// price, or filtered to prices above 9, then answers the wrong records in a
// plausible order -- the kind of wrong nobody notices. `numeric: true` on a
// sort or a comparison asks every engine to compare the values as numbers.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

const DVRecordShape _items = DVRecordShape(
  collection: 'items',
  key: 'id',
  fields: <String, DVFieldType>{
    'id': DVFieldType.text,
    'price': DVFieldType.text,
  },
);

Future<DVRecordAdapter> _seeded(DVDatabaseAdapter database) async {
  final DVRecordAdapter records = DVRecordAdapter.over(database);
  await records.ensure(_items);
  for (final (String id, String? price) in <(String, String?)>[
    ('a', '9'),
    ('b', '10'),
    ('c', '100'),
    ('d', '2.5'),
    ('e', null),
  ]) {
    await records.insert('items', <String, Object?>{'id': id, 'price': price});
  }
  return records;
}

void main() {
  final Map<String, DVDatabaseAdapter Function()> engines =
      <String, DVDatabaseAdapter Function()>{
    'the development database': MemoryDVDatabaseAdapter.new,
    'SQLite': SqliteDVDatabaseAdapter.memory,
    'a record engine with no SQL': DVMemoryRecordEngine.new,
  };

  for (final MapEntry<String, DVDatabaseAdapter Function()> engine
      in engines.entries) {
    group(engine.key, () {
      test('sorts a number kept as text by its value', () async {
        final DVRecordAdapter records = await _seeded(engine.value());
        final List<Map<String, Object?>> up = await records.find('items',
            orderBy: const <DVSort>[DVSort('price', numeric: true)]);
        expect(up.map((Map<String, Object?> r) => r['id']),
            <String>['e', 'd', 'a', 'b', 'c'],
            reason: 'nulls first ascending, then 2.5 < 9 < 10 < 100');
        final List<Map<String, Object?>> down = await records.find('items',
            orderBy: const <DVSort>[
              DVSort('price', descending: true, numeric: true)
            ]);
        expect(down.map((Map<String, Object?> r) => r['id']),
            <String>['c', 'b', 'a', 'd', 'e']);
      });

      test('compares a number kept as text by its value', () async {
        final DVRecordAdapter records = await _seeded(engine.value());
        final List<Map<String, Object?>> above = await records.find('items',
            where: const DVFilter.compare('price', DVCompare.greater, 9,
                numeric: true),
            orderBy: const <DVSort>[DVSort('id')]);
        expect(above.map((Map<String, Object?> r) => r['id']),
            <String>['b', 'c'],
            reason: 'as text, "9" > every other value and nothing is above it');
        final List<Map<String, Object?>> upTo = await records.find('items',
            where: const DVFilter.compare('price', DVCompare.lessOrEqual, 9,
                numeric: true),
            orderBy: const <DVSort>[DVSort('id')]);
        expect(upTo.map((Map<String, Object?> r) => r['id']),
            <String>['a', 'd']);
      });
    });
  }

  test('the SQL each dialect is given casts the field, never the value', () {
    for (final (DVSqlDialect dialect, String cast) in <(DVSqlDialect, String)>[
      (DVSqlDialect.standard, 'CAST("price" AS REAL)'),
      (DVSqlDialect.sqlite, 'CAST("price" AS REAL)'),
      (DVSqlDialect.postgres,
          "CAST(NULLIF(CAST(\"price\" AS TEXT), '') AS DOUBLE PRECISION)"),
      (DVSqlDialect.mysql, '(`price` + 0.0)'),
    ]) {
      final DVSqlCompiler sql = DVSqlCompiler(dialect);
      final List<Object?> params = <Object?>[];
      expect(
          sql.condition(
              const DVFilter.compare('price', DVCompare.greater, 9,
                  numeric: true),
              params),
          contains(cast),
          reason: '$dialect');
      expect(params, <Object?>[9]);
      expect(sql.orderBy(const <DVSort>[DVSort('price', numeric: true)]),
          contains(cast),
          reason: '$dialect');
    }
  });
}
