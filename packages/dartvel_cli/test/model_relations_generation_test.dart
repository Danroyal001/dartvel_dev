// A field `customerId` that names a declared model is a relation, and the
// generated code and the schema carry it: a typed predicate, a lazy accessor,
// the inverse, eager loading and a foreign key.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _models = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Customer {
  final String id;
  final String name;
  const _Customer({required this.id, required this.name});
}

@DVModel()
class _Order {
  final String id;
  final String? customerId;
  final int total;
  const _Order({required this.id, this.customerId, required this.total});
}

@DVModel()
class _Note {
  final String id;
  final String orderId;
  final String ownerKey;
  final String body;
  const _Note({required this.id, required this.orderId, required this.ownerKey, required this.body});
}

@DVModel(tenantScoped: true)
class _Seat {
  final String id;
  const _Seat({required this.id});
}

@DVModel()
class _Ticket {
  final String id;
  final String seatId;
  const _Ticket({required this.id, required this.seatId});
}
''';

Future<({String code, Map<String, Map<String, Object?>> schema})> _generate() async {
  final Directory root = await Directory.systemTemp.createTemp('dartvel_rel_gen_');
  try {
    Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    File(p.join(root.path, 'lib', 'models', 'models.dart')).writeAsStringSync(_models);
    await ModelGenerator.generate(root: root.path, pkgName: 'rel_app', buildId: 'b');
    final Map<String, Object?> json = jsonDecode(
      File(p.join(root.path, '.dart_tool', 'dartvel_schema.g.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    return (
      code: File(p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart')).readAsStringSync(),
      schema: <String, Map<String, Object?>>{
        for (final Object? t in json['tables']! as List<Object?>)
          '${(t! as Map)['table']}': (t as Map).cast<String, Object?>(),
      },
    );
  } finally {
    root.deleteSync(recursive: true);
  }
}

void main() {
  late String code;
  late Map<String, Map<String, Object?>> schema;
  setUpAll(() async {
    final r = await _generate();
    code = r.code;
    schema = r.schema;
  });

  test('the model that holds the key gets a typed relation, a lazy accessor and a loader', () {
    expect(code, contains('DVBelongsTo<Order, Customer> get customer =>'));
    expect(code, contains("column: 'customerId'"));
    expect(code, contains('DVRelation<Order, Customer> get customer =>'));
    // A nullable key does not look the target up.
    expect(code, contains('() => customerId == null ? Future<Customer?>.value() : Customer.find(customerId!)'));
    // A required key does.
    expect(code, contains('DVRelation<Note, Order> get order =>'));
    expect(code, contains('() => Order.find(orderId)'));
  });

  test('the model that is pointed at gets the inverse as a query and as a loader', () {
    expect(code, contains('DVHasMany<Customer, Order> get orders =>'));
    expect(code, contains('DVRelationList<Customer, Order> get orders =>'));
    expect(code, contains('DVHasMany<Order, Note> get notes =>'));
  });

  test('a field that merely ends in Key and names no model is not a relation', () {
    expect(code, isNot(contains('get owner =>')));
  });

  test('the schema carries a foreign key and an index per relation', () {
    expect(schema['orders']!['foreignKeys'], <Object?>[
      <String, Object?>{'column': 'customerId', 'references': 'customers', 'referencesColumn': 'id', 'onDelete': 'restrict'},
    ]);
    expect(
      schema['orders']!['indexes'],
      <Object?>[
        <String, Object?>{'columns': <Object?>['customerId'], 'unique': false},
      ],
    );
    expect(schema['customers']!['foreignKeys'], isEmpty);
    // The key column is bounded text so the index can exist on MySQL.
    expect(((schema['orders']!['columnTypes']! as Map)['customerId']! as Map)['type'], 'VARCHAR(255)');
  });

  test('a model whose key is unique per tenant is not a foreign key target', () {
    // The relation is still there; the database cannot enforce it.
    expect(code, contains('DVBelongsTo<Ticket, Seat> get seat =>'));
    expect(schema['tickets']!['foreignKeys'], isEmpty);
  });
}
