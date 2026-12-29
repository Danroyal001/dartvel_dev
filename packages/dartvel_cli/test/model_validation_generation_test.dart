// What a generated data model does with the rules its fields declare.
//
// Saved, the model is checked against every rule before it is written, and the
// whole set is registered so a backend function that takes the model as a
// parameter holds a request body to the same rules. A model that declares
// only the five attributes it always had keeps the generated save() it had.
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  late String models;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('dartvel_model_validation_');
    Directory(p.join(root.path, '.dart_tool')).createSync();
    Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
    File(p.join(root.path, 'lib/models/member.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class const _Member({
  required final String id,
  @DVModel.uniqueField()
  @DVModel.validate(
    minLength: 3,
    rules: [DVRule.required, DVRule.email, DVRule.unique(Member)],
    label: 'email address',
    messages: {'required': 'We need your email.'},
  )
  required final String email,
  @DVModel.validate(rules: [DVRule.between(18, 120)])
  final int age = 18,
  required final String nickname,
});
''');
    File(p.join(root.path, 'lib/models/booking.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class const _Booking({
  required final String id,
  @DVModel.validate(min: 1, max: 12)
  required final int seats,
});
''');
    await ModelGenerator.generate(root: root.path, pkgName: 'shop', buildId: 'b');
    models = File(p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart')).readAsStringSync();
  });
  tearDownAll(() => root.deleteSync(recursive: true));

  String classBody(String name) {
    final int start = models.indexOf('class const $name(');
    expect(start, greaterThan(-1), reason: 'no class $name');
    final int next = models.indexOf('\nclass ', start + 1);
    return models.substring(start, next == -1 ? models.length : next);
  }

  test('a model declaring rules carries them as one constant set', () {
    final String member = classBody('Member');
    expect(member, contains('static const DVModelRules _dvRules = DVModelRules('));
    expect(member, contains("model: 'Member'"));
    expect(member, contains("key: 'id'"));
    expect(member, contains('type: Member'));
    expect(member, contains("'email': DVFieldRules("));
    expect(member, contains('DVRule.email'));
    expect(member, contains('DVRule.unique(Member)'));
    expect(member, contains("label: 'email address'"));
    expect(member, contains("'required': 'We need your email.'"));
    expect(member, contains('DVRule.between(18, 120)'));
  });

  test('the five older attributes become rules in the same set, with their old words', () {
    final String member = classBody('Member');
    expect(member, contains('DVRule.min(3)'), reason: 'minLength: 3 on a text');
  });

  test('save checks the whole set before it writes, in place of the old check', () {
    final String member = classBody('Member');
    final int check = member.indexOf('await _dvRules.check(');
    final int write = member.indexOf('final read = _dvRead[model];');
    expect(check, greaterThan(-1));
    expect(write, greaterThan(check));
    expect(member, isNot(contains("dvCheckModelRules('Member'")));
  });

  test('the rules and the probe are registered, so a request body and unique/exists reach them', () {
    expect(models, contains('dvRegisterModelRules<Member>(Member._dvRules);'));
    expect(models, contains('dvRegisterModelProbe<Member>('));
    expect(models, contains('_dvRecords().hasValue('));
  });

  test('a model with only the old attributes keeps its old save and gains the registration', () {
    final String booking = classBody('Booking');
    expect(booking, contains("dvCheckModelRules('Booking'"));
    expect(booking, isNot(contains('_dvRules.check(')));
    expect(models, contains('dvRegisterModelRules<Booking>(Booking._dvRules);'));
    expect(booking, contains('DVRule.min(1)'));
    expect(booking, contains('DVRule.max(12)'));
  });

  test('a module\'s model names itself as Studio lists it, so Studio holds a '
      'workflow draft to its rules', () async {
    final Directory module = await Directory.systemTemp.createTemp('dartvel_module_rules_');
    addTearDown(() => module.deleteSync(recursive: true));
    Directory(p.join(module.path, '.dart_tool')).createSync();
    Directory(p.join(module.path, 'lib', 'models')).createSync(recursive: true);
    File(p.join(module.path, 'pubspec.yaml'))
        .writeAsStringSync('name: news\ndartvel:\n  module:\n    id: news\n');
    File(p.join(module.path, 'lib/models/story.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class const _Story({
  required final String id,
  @DVModel.validate(rules: [DVRule.required])
  required final String slug,
});
''');
    await ModelGenerator.generate(root: module.path, pkgName: 'news', buildId: 'b');
    final String generated =
        File(p.join(module.path, 'lib', 'dartvel_client', 'models.g.dart')).readAsStringSync();
    expect(generated, contains("model: 'Story',\n    id: 'news.Story',"));
    // An application's own model is listed by its name, which it already is.
    expect(classBody('Member'), isNot(contains("id: '")));
  });
}
