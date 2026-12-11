// `dartvel migrate-code` keeps existing nested models embedded.
//
// A field typed with another data model used to be stored inside its record
// as JSON. Now it is a relationship: a stored key with a foreign key, loaded
// with every read. Without this step, upgrading would change what every
// existing nested field means -- its column, its data, and what a read
// returns -- without a line of the application's own code changing.
import 'dart:io';

import 'package:dartvel_cli/src/upgrade/code_migrations.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _models = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Address {
  final String id;
  final String street;
  const _Address({required this.id, required this.street});
}

@DVModel()
class const _Person({
  required final String id,
  required final Address home,
  final Address? work,
  @DVModel.sensitiveField() final Address secret,
  final List<Address> past,
  // final Address mentioned in a comment,
  final String name,
});

@DVModel()
class _Pet {
  final String id;
  final Address address;
  @DVModel.embedded()
  final Address already;
  const _Pet({required this.id, required this.address, required this.already});
}
''';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('dartvel_embed_');
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('name: app\n');
    Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
    File(p.join(root.path, 'lib', 'models', 'models.dart')).writeAsStringSync(_models);
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('every single nested model field is marked embedded; lists and marked ones are left', () {
    final DVCodeMigrationPlan plan = dvPlanCodeMigration(root.path);
    expect(plan.countsByRule['embed-nested-model'], 4);
    final String after = plan.files['lib/models/models.dart']!.source;
    expect(after, contains('@DVModel.embedded() required final Address home,'));
    expect(after, contains('@DVModel.embedded() final Address? work,'));
    expect(after, contains('@DVModel.embedded() final Address address;'));
    // Already marked: not marked twice.
    expect(after, isNot(contains('@DVModel.embedded() @DVModel.embedded()')));
    expect(after, contains('@DVModel.embedded()\n  final Address already;'));
    // A list of models was always embedded, and a comment is not a field.
    expect(after, contains('final List<Address> past,'));
    expect(after, isNot(contains('@DVModel.embedded() final List')));
    expect(after, contains('// final Address mentioned in a comment,'));
    // The sensitive field is marked as well, keeping both annotations.
    expect(after, contains('@DVModel.sensitiveField() @DVModel.embedded() final Address secret,'));
  });

  test('applied, a second run finds nothing, and no line moved', () {
    final DVCodeMigrationPlan plan = dvPlanCodeMigration(root.path);
    final int lines = _models.split('\n').length;
    expect(plan.files['lib/models/models.dart']!.source.split('\n').length, lines);
    expect(dvApplyCodeMigration(plan).applied, isTrue);
    expect(dvPlanCodeMigration(root.path).isEmpty, isTrue);
  });

  test('a project with no data model typed field has nothing to migrate', () {
    File(p.join(root.path, 'lib', 'models', 'models.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Plain {
  final String id;
  final int n;
  const _Plain({required this.id, required this.n});
}
''');
    expect(dvPlanCodeMigration(root.path).isEmpty, isTrue);
  });
}
