// A mounted module's tables, made by the server that runs it.
//
// A web-server binary on SQLite makes its models' tables as it starts, from
// the schema the build wrote down. That schema was the application's own:
// a module's models were left out of the module's file (their tables are the
// parent's to place) and never added to the parent's, so the first query a
// mounted module made failed with "no such table".
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _product = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel(generatePages: false)
class const _Product({required final String id, final int price = 0});
''';

Directory _parent({String? data}) {
  final Directory root = Directory.systemTemp.createTempSync('dartvel_module_server_schema_');
  addTearDown(() => root.deleteSync(recursive: true));
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('''
name: shopfront
dartvel:
  modules:
    store:
      source: { path: modules/store }
      mount: /
      deployment: embedded
${data == null ? '' : '      data: $data'}
''');
  File(p.join(root.path, '.dart_tool', 'dartvel_schema.g.json'))
    ..createSync(recursive: true)
    ..writeAsStringSync(jsonEncode(<String, Object?>{
      'tables': <Object?>[
        <String, Object?>{'table': 'orders', 'model': 'Order', 'tenantScoped': false, 'columns': <String>['id'], 'createSql': 'CREATE TABLE IF NOT EXISTS orders (id TEXT)'},
      ],
    }));
  final Directory module = Directory(p.join(root.path, 'modules', 'store'))..createSync(recursive: true);
  File(p.join(module.path, 'pubspec.yaml')).writeAsStringSync('name: store\ndartvel:\n  module:\n    id: store\n');
  File(p.join(module.path, 'lib', 'models', 'product.dart'))
    ..createSync(recursive: true)
    ..writeAsStringSync(_product);
  Directory(p.join(module.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  return root;
}

Future<Directory> _generated({String? data}) async {
  final Directory root = _parent(data: data);
  await ModelGenerator.generate(root: p.join(root.path, 'modules', 'store'), pkgName: 'store');
  return root;
}

void main() {
  test('a module writes its tables down for whoever mounts it', () async {
    final Directory root = await _generated();
    final Map<String, Object?> schema = (jsonDecode(File(p.join(root.path, 'modules', 'store', '.dart_tool', 'dartvel_schema.g.json')).readAsStringSync()) as Map).cast<String, Object?>();
    final List<Object?> moduleTables = schema['moduleTables']! as List<Object?>;
    final Map<Object?, Object?> products = moduleTables.single! as Map<Object?, Object?>;
    expect(products['table'], 'products');
    expect(products['createSql'], startsWith('CREATE TABLE IF NOT EXISTS "products" ('));
    expect(products['columns'], contains('price'));
  });

  test('the server makes a shared module\'s tables beside its own', () async {
    final Directory root = await _generated();
    final List<String> names = [for (final Map<String, Object?> t in dvServerSchemaTables(root.path)) '${t['table']}'];
    expect(names, <String>['orders', 'products']);
  });

  test('a schema-isolated module\'s tables carry its name, in the statement too', () async {
    final Directory root = await _generated(data: 'schema-isolated');
    final Map<String, Object?> products = dvServerSchemaTables(root.path).firstWhere((Map<String, Object?> t) => t['model'] == 'Product');
    expect(products['table'], 'store_products');
    expect(products['createSql'], startsWith('CREATE TABLE IF NOT EXISTS "store_products" ('));
  });

  test('a module with a database of its own makes none here', () async {
    final Directory root = await _generated(data: 'database-isolated');
    expect([for (final Map<String, Object?> t in dvServerSchemaTables(root.path)) '${t['table']}'], <String>['orders']);
  });
}
