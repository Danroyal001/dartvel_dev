// A relation can be reached through: `order.customer.region.equals('EU')`.
//
// The model that is pointed at gets its fields on the relation, typed as its
// own, so a condition written on them is a condition on the model that holds
// the key.
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _models = '''
import 'package:dartvel_core/dartvel.dart';

enum Tier { free, pro }

@DVModel()
class _Customer {
  final String id;
  final String name;
  final int age;
  final bool vip;
  final String? region;
  final Tier tier;
  final DateTime joined;
  @DVModel.sensitiveField()
  final String has;
  const _Customer({required this.id, required this.name, required this.age, required this.vip, this.region, required this.tier, required this.joined, required this.has});
}

@DVModel()
class _Order {
  final String id;
  final String? customerId;
  final Customer buyer;
  final int total;
  const _Order({required this.id, this.customerId, required this.buyer, required this.total});
}

@DVModel()
class _Plain {
  final String id;
  final String label;
  const _Plain({required this.id, required this.label});
}
''';

Future<String> _generate() async {
  final Directory root = await Directory.systemTemp.createTemp('dartvel_relpath_gen_');
  try {
    Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    File(p.join(root.path, 'lib', 'models', 'models.dart')).writeAsStringSync(_models);
    await ModelGenerator.generate(root: root.path, pkgName: 'relpath_app', buildId: 'b');
    return File(p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart')).readAsStringSync();
  } finally {
    root.deleteSync(recursive: true);
  }
}

void main() {
  late String code;
  late String path;
  setUpAll(() async {
    code = await _generate();
    final int start = code.indexOf(r'extension $CustomerPath<M extends Object> on DVBelongsTo<M, Customer>');
    expect(start, isNonNegative, reason: 'the target of a relation has no path extension');
    // The generated lines wrap where the formatter likes; what is asserted is
    // the declaration, not where its line breaks.
    path = code.substring(start, code.indexOf('\n}', start)).replaceAll(RegExp(r'\s+'), ' ');
  });

  test('the model pointed at has one typed member per field, through the relation', () {
    expect(path, contains("DVTextField<M> get name => DVTextField<M>('name', through: through);"));
    expect(path, contains("DVNumberField<M, int> get age => DVNumberField<M, int>('age', through: through);"));
    expect(path, contains("DVBoolField<M> get vip => DVBoolField<M>('vip', through: through);"));
    expect(path, contains("DVNullableTextField<M> get region => DVNullableTextField<M>('region', through: through);"));
    expect(path, contains("DVEnumField<M, Tier> get tier => DVEnumField<M, Tier>('tier', Tier.values, through: through);"));
    expect(path, contains("DVDateField<M> get joined => DVDateField<M>('joined', through: through);"));
  });

  test('a field named like a member of the relation is not shadowed into the extension', () {
    // `has` is the relation's own method; a getter of that name in an
    // extension would never be reached, and would read as if it were.
    expect(path, isNot(contains('get has ')));
  });

  test('a model nothing points at gets no path extension', () {
    expect(code, isNot(contains(r'extension $PlainPath')));
    expect(code, isNot(contains(r'extension $OrderPath')));
  });

  test('a relation held as a model-typed field is reached the same way', () {
    // `final Customer buyer` is a DVBelongsTo<Order, Customer> too, so
    // `o.buyer.name` is the same extension.
    expect(code, contains('DVBelongsTo<Order, Customer> get buyer =>'));
  });
}
