// `dartvel create` offers a choice of what to start from: app (the default),
// site, and blank, an empty page with no sample content. An interactive run
// with no --template asks; a run with no terminal takes the default.
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_cli/dartvel_impl.dart' show dartvelCommandRunner;
import 'package:dartvel_cli/src/commands/init_command.dart';
import 'package:dartvel_cli/src/templates/site_template.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

String _never(String question) => throw StateError('asked: $question');

void main() {
  test('the templates are app, site and blank, app first', () {
    expect(dvCreateTemplates, <String>['app', 'site', 'blank']);
    expect(dvDefaultCreateTemplate, 'app');
  });

  test('create --template allows blank and its help names app as the default', () {
    final create = dartvelCommandRunner().commands['create']!;
    final option = create.argParser.options['template']!;
    expect(option.allowed, <String>['app', 'site', 'blank']);
    expect(option.help, contains('app'));
    expect(option.allowedHelp!['blank'], isNotEmpty);
  });

  group('dvChooseCreateTemplate', () {
    test('a template on the line is used and nothing is asked', () {
      expect(dvChooseCreateTemplate(given: 'site', ask: _never), 'site');
      expect(dvChooseCreateTemplate(given: 'blank', ask: _never), 'blank');
    });

    test('no template and no terminal is the default', () {
      expect(dvChooseCreateTemplate(given: null, ask: null), 'app');
    });

    test('an interactive run is asked, by number or by name', () {
      expect(dvChooseCreateTemplate(given: null, ask: (_) => '3'), 'blank');
      expect(dvChooseCreateTemplate(given: null, ask: (_) => 'site'), 'site');
      expect(dvChooseCreateTemplate(given: null, ask: (_) => ' Blank '), 'blank');
    });

    test('Enter takes the default, and the question lists every template', () {
      final List<String> asked = <String>[];
      expect(dvChooseCreateTemplate(given: null, ask: (String q) {
        asked.add(q);
        return '';
      }), 'app');
      for (final String name in dvCreateTemplates) {
        expect(asked.single, contains(name));
      }
    });

    test('an answer that is no template is asked again', () {
      final List<String> answers = <String>['shop', '9', '2'];
      expect(dvChooseCreateTemplate(given: null, ask: (_) => answers.removeAt(0)), 'site');
      expect(answers, isEmpty);
    });

    test('end of input takes the default', () {
      expect(dvChooseCreateTemplate(given: null, ask: (_) => null), 'app');
    });
  });

  test('create --template blank writes a page with only its title and no sample code', () async {
    final Directory home = Directory.systemTemp.createTempSync('dv_blank_home_');
    final Directory parent = Directory.systemTemp.createTempSync('dv_blank_');
    addTearDown(() {
      home.deleteSync(recursive: true);
      parent.deleteSync(recursive: true);
    });
    final String target = p.join(parent.path, 'notes');
    final CommandRunner<void> runner = CommandRunner<void>('dartvel', 'x')..addCommand(InitCommand(home: home.path));
    final int before = exitCode;
    await runner.run(<String>['create', target, '--domain', 'acme.dev', '--template', 'blank']);
    expect(exitCode, before);

    final String index = File(p.join(target, 'lib', 'pages', 'index.dart')).readAsStringSync();
    expect(index, contains('@DVPage('));
    expect(index, contains("title: 'Notes'"));
    // One thing on it: the page's title as its heading. A page with an empty
    // body is refused by the build (crawlers and readers with scripting off
    // would get nothing), so blank is the title and nothing else.
    expect(RegExp(r'DVText\(').allMatches(index), hasLength(1));
    expect(index, contains("DVText('Notes')"));
    expect(index, contains('semanticHeading(1)'));
    expect(index, isNot(contains('Welcome')));
    for (final String sample in <String>[
      'lib/pages/index.loading.dart',
      'lib/pages/index.error.dart',
      'lib/pages/_layout.dart',
      'lib/backend/functions/contact.dart',
      'lib/backend/functions/health.get.dart',
    ]) {
      expect(File(p.join(target, sample)).existsSync(), isFalse, reason: sample);
    }
    // Still a project: main, the starting test and the pubspec are there.
    expect(File(p.join(target, 'lib', 'main.dart')).existsSync(), isTrue);
    expect(File(p.join(target, 'test', 'widget_test.dart')).existsSync(), isTrue);
    expect(File(p.join(target, 'pubspec.yaml')).readAsStringSync(), isNot(contains('modules:')));
  }, timeout: const Timeout(Duration(minutes: 4)));
}
