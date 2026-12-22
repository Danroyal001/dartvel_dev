// A generated model's table has typed columns, a primary key, and the indexes
// its model asks for.
//
// Every column was TEXT: `totalCents > 10000` compared strings, a declared
// index was never created, and the key was not a primary key.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _models = '''
import 'package:dartvel_core/dartvel.dart';

enum LineState { open, closed }

@DVModel(indexes: <DVIndex>[DVIndex(<String>['state', 'placedAt'])])
class _Line {
  final String id;
  final int quantity;
  final double price;
  final bool paid;
  final DateTime placedAt;
  final LineState state;
  @DVModel.uniqueField()
  final String? sku;
  final String note;
  final List<String> tags;

  const _Line({
    required this.id,
    required this.quantity,
    required this.price,
    required this.paid,
    required this.placedAt,
    required this.state,
    this.sku,
    required this.note,
    required this.tags,
  });
}

@DVModel(tenantScoped: true)
class _Seat {
  final String id;
  final String label;

  const _Seat({required this.id, required this.label});
}
''';

Future<Map<String, Map<String, Object?>>> _schema() async {
  final Directory root = await Directory.systemTemp.createTemp('dartvel_typed_cols_');
  try {
    Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    File(p.join(root.path, 'lib', 'models', 'models.dart')).writeAsStringSync(_models);
    await ModelGenerator.generate(root: root.path, pkgName: 'typed_app', buildId: 'b');
    final Map<String, Object?> json = jsonDecode(
      File(p.join(root.path, '.dart_tool', 'dartvel_schema.g.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    return <String, Map<String, Object?>>{
      for (final Object? t in json['tables']! as List<Object?>)
        '${(t! as Map)['table']}': (t as Map).cast<String, Object?>(),
    };
  } finally {
    root.deleteSync(recursive: true);
  }
}

void main() {
  late Map<String, Map<String, Object?>> schema;
  setUpAll(() async => schema = await _schema());

  String typeOf(Map<String, Object?> table, String column) =>
      ((table['columnTypes']! as Map)[column]! as Map)['type'] as String;

  test('numbers, booleans and times are typed, text stays text', () {
    final Map<String, Object?> lines = schema['lines']!;
    expect(typeOf(lines, 'quantity'), 'BIGINT');
    expect(typeOf(lines, 'price'), 'DOUBLE PRECISION');
    expect(typeOf(lines, 'paid'), 'BIGINT');
    expect(typeOf(lines, 'note'), 'TEXT');
    expect(typeOf(lines, 'tags'), 'TEXT', reason: 'a list is stored as JSON text');
    final String sql = lines['createSql']! as String;
    expect(sql, contains('"quantity" BIGINT'));
    expect(sql, contains('"price" DOUBLE PRECISION'));
    expect(sql, isNot(contains('"quantity" TEXT')));
  });

  test('the key is the primary key, a bounded text', () {
    final String sql = schema['lines']!['createSql']! as String;
    expect(sql, contains('"id" VARCHAR(255) PRIMARY KEY'));
  });

  test('a column in an index is bounded text, because MySQL cannot index TEXT', () {
    final Map<String, Object?> lines = schema['lines']!;
    expect(typeOf(lines, 'sku'), 'VARCHAR(255)');
    expect(typeOf(lines, 'state'), 'VARCHAR(255)');
    expect(typeOf(lines, 'placedAt'), 'VARCHAR(255)');
  });

  test('declared indexes and unique fields are listed for the migration', () {
    final List<Object?> indexes = schema['lines']!['indexes']! as List<Object?>;
    expect(
      indexes,
      containsAll(<Object?>[
        <String, Object?>{'columns': <Object?>['sku'], 'unique': true},
        <String, Object?>{'columns': <Object?>['state', 'placedAt'], 'unique': false},
      ]),
    );
  });

  test('a tenant-scoped model has no primary key: its key is unique per tenant', () {
    final Map<String, Object?> seats = schema['seats']!;
    final String sql = seats['createSql']! as String;
    expect(sql, isNot(contains('PRIMARY KEY')));
    expect(sql, contains('"dv_tenant" VARCHAR(255)'));
    expect(
      seats['indexes'],
      <Object?>[
        <String, Object?>{'columns': <Object?>['dv_tenant', 'id'], 'unique': true},
      ],
    );
  });
}
