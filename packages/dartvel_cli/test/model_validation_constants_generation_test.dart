// `@DVModel.validate(rules: someRules, messages: someWords)` names constants
// rather than writing the lists out. The generated model has to reach those
// constants: it used to drop the rules and paste the identifier after a type
// argument (`<String, String>someWords`), which is not Dart, inside a folder
// `dart analyze` skips, so the first anyone heard of it was a failed build.
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<Directory> _project(Map<String, String> files) async {
  final Directory root = await Directory.systemTemp.createTemp('dartvel_model_rule_constants_');
  Directory(p.join(root.path, '.dart_tool')).createSync();
  Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  for (final MapEntry<String, String> file in files.entries) {
    File(p.join(root.path, file.key))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(file.value);
  }
  return root;
}

const String _rules = '''
import 'package:dartvel_core/dartvel.dart';

const List<DVRule> emailRules = <DVRule>[DVRule.required, DVRule.email];
const Map<String, String> emailWords = <String, String>{'email': 'Type an address.'};
''';

void main() {
  group('constants a model imports', () {
    late Directory root;
    late String models;
    late String server;

    setUpAll(() async {
      root = await _project(<String, String>{
        'lib/src/rules.dart': _rules,
        'lib/models/member.dart': '''
import 'package:dartvel_core/dartvel.dart';

import '../src/rules.dart';

const List<DVRule> nameRules = [DVRule.required, DVRule.max(40)];

@DVModel()
class const _Member({
  required final String id,
  @DVModel.validate(rules: emailRules, messages: emailWords)
  required final String email,
  @DVModel.validate(maxLength: 80, rules: nameRules)
  required final String name,
  @DVModel.validate(rules: <DVRule>[DVRule.required])
  required final String code,
});
''',
      });
      await ModelGenerator.generate(root: root.path, pkgName: 'shop', buildId: 'b');
      models = File(p.join(root.path, 'lib/dartvel_client/models.g.dart')).readAsStringSync();
      server = File(p.join(root.path, 'lib/dartvel_client/models_server.g.dart')).readAsStringSync();
    });
    tearDownAll(() => root.deleteSync(recursive: true));

    test('are imported under a prefix and named through it', () {
      final RegExpMatch? rulesImport =
          RegExp(r"import 'package:shop/src/rules\.dart' as (\w+);").firstMatch(models);
      expect(rulesImport, isNotNull, reason: 'the library declaring emailRules is imported');
      final String prefix = rulesImport!.group(1)!;
      expect(models, contains("'email': DVFieldRules(<DVRule>[...$prefix.emailRules], messages: $prefix.emailWords)"));
      expect(models, isNot(contains('<String, String>emailWords')));
    });

    test('declared in the model file itself are reached through that file', () {
      final RegExpMatch? own =
          RegExp(r"import 'package:shop/models/member\.dart' as (\w+);").firstMatch(models);
      expect(own, isNotNull);
      expect(models, contains("'name': DVFieldRules(<DVRule>[DVRule.max(80), ...${own!.group(1)}.nameRules])"));
    });

    test('a typed list literal keeps its rules', () {
      expect(models, contains("'code': DVFieldRules(<DVRule>[DVRule.required])"));
    });

    test('the server copy carries the same imports', () {
      expect(server, contains("import 'package:shop/src/rules.dart' as "));
      expect(server, contains('.emailRules]'));
    });
  });

  test('a constant the generated file cannot reach is refused by name', () async {
    final Directory root = await _project(<String, String>{
      'lib/models/member.dart': '''
import 'package:dartvel_core/dartvel.dart';
import 'package:somewhere/rules.dart';

@DVModel()
class const _Member({
  required final String id,
  @DVModel.validate(rules: farRules)
  required final String email,
});
''',
    });
    addTearDown(() => root.deleteSync(recursive: true));
    await expectLater(
      ModelGenerator.generate(root: root.path, pkgName: 'shop', buildId: 'b'),
      throwsA(predicate((Object error) {
        final String text = '$error';
        return text.contains('farRules') && text.contains('lib/models/member.dart') && text.contains('email');
      }, 'names the constant, the file and the field')),
    );
  });
}
