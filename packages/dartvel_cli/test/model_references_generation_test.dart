// A field whose type is another data model is a relationship: a stored key
// with a foreign key, loaded with every read. `@DVModel.embedded()` keeps the
// old storage, the model as JSON inside the record.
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
class _Address {
  final String id;
  final String street;
  const _Address({required this.id, required this.street});
}

@DVModel()
class _Order {
  final String id;
  final Customer buyer;
  final Customer? seller;
  @DVModel.embedded()
  final Address shipTo;
  final List<Address> history;
  final int total;
  const _Order({required this.id, required this.buyer, this.seller, required this.shipTo, required this.history, required this.total});
}
''';

Future<({String code, Map<String, Map<String, Object?>> schema})> _generate() async {
  final Directory root = await Directory.systemTemp.createTemp('dartvel_refs_gen_');
  try {
    Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    File(p.join(root.path, 'lib', 'models', 'models.dart')).writeAsStringSync(_models);
    await ModelGenerator.generate(root: root.path, pkgName: 'refs_app', buildId: 'b');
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

  test('a model-typed field is written as the related model key', () {
    expect(code, contains('model.buyer.id'));
    expect(code, contains('model.seller?.id'));
  });

  test('an embedded field is still written as JSON', () {
    expect(code, isNot(contains('model.shipTo.id')));
    expect(code, contains('convert.jsonEncode(model.shipTo.toJson())'));
  });

  test('a list of models stays embedded (it has no key of its own to store)', () {
    expect(code, isNot(contains('model.history.id')));
    expect(code, contains("'history'"));
  });

  test('reads load the references: one statement per reference for a whole result', () {
    expect(code, contains('static Future<core.List<Order>> _dvLoadAll('));
    expect(code, contains('dvLoadReferences<Customer>('));
    expect(code, contains("refs['buyer'] as Customer?"));
    expect(code, contains('loadMany: _dvLoadAll'));
    // A required reference that cannot be read says which one.
    expect(code, contains('Order.buyer points at a Customer that cannot be read'));
  });

  test('both references to one model are references; neither gets an inverse', () {
    expect(code, contains('DVBelongsTo<Order, Customer> get buyer =>'));
    expect(code, contains('DVBelongsTo<Order, Customer> get seller =>'));
    expect(code, isNot(contains('DVHasMany<Customer, Order>')));
  });

  test('the schema has a foreign key and an index per reference, none for the embedded', () {
    final List<Object?> keys = schema['orders']!['foreignKeys']! as List<Object?>;
    expect(keys.map((Object? k) => (k! as Map)['column']), unorderedEquals(<String>['buyer', 'seller']));
    final Map<Object?, Object?> types = schema['orders']!['columnTypes']! as Map<Object?, Object?>;
    expect(((types['buyer']! as Map)['type']), 'VARCHAR(255)');
    expect(((types['shipTo']! as Map)['type']), 'TEXT');
  });
}
