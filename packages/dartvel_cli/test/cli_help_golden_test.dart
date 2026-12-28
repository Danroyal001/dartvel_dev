// The help of every command, pinned.
//
// The CLI is moving onto @DVCommand one command at a time, and a moved
// command must read exactly as it did: the same `dartvel help <command>`
// text, the same options (hidden ones included, which help does not show),
// the same aliases. Each command path has a fixture under
// test/fixtures/cli_help/, captured from the hand-written commands before
// any of them moved. A command whose help changes on purpose regenerates its
// fixture with DARTVEL_UPDATE_HELP_GOLDENS=1 and the diff is reviewed.
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:dartvel_cli/dartvel_impl.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final String _fixtures = p.join('test', 'fixtures', 'cli_help');

/// Every option of [parser], hidden ones too, one line each, in the order the
/// parser holds them.
String _options(ArgParser parser) {
  final StringBuffer out = StringBuffer();
  for (final Option option in parser.options.values) {
    out.writeln(<String>[
      option.name,
      'type=${option.type == OptionType.flag ? 'flag' : option.type == OptionType.multiple ? 'multiple' : 'single'}',
      if (option.abbr != null) 'abbr=${option.abbr}',
      if (option.aliases.isNotEmpty) 'aliases=${option.aliases.join(',')}',
      if (option.defaultsTo != null) 'defaultsTo=${option.defaultsTo}',
      if (option.allowed != null) 'allowed=${option.allowed!.join(',')}',
      if (option.valueHelp != null) 'valueHelp=${option.valueHelp}',
      if (option.hide) 'hidden',
      if (option.negatable == true) 'negatable',
      if (option.mandatory) 'mandatory',
      if (option.type == OptionType.multiple && !option.splitCommas) 'no-split-commas',
    ].join(' '));
  }
  return out.toString();
}

String _describe(Command<void> command) => <String>[
      'name: ${command.name}',
      if (command.aliases.isNotEmpty) 'aliases: ${command.aliases.join(', ')}',
      if (command.hidden) 'hidden',
      'subcommands: ${command.subcommands.keys.where((String key) => command.subcommands[key]!.name == key).join(', ')}',
      '--- options',
      _options(command.argParser).trimRight(),
      '--- help',
      command.usage,
      '',
    ].join('\n');

/// Every command, subcommands included, by its full path (`db migrate`).
Map<String, Command<void>> _commands(Map<String, Command<void>> table, [String prefix = '']) {
  final Map<String, Command<void>> found = <String, Command<void>>{};
  for (final MapEntry<String, Command<void>> entry in table.entries) {
    // Aliases appear in the table under their own key; the command is pinned once.
    if (entry.value.name != entry.key) continue;
    final String path = '$prefix${entry.key}';
    found[path] = entry.value;
    found.addAll(_commands(entry.value.subcommands, '$path '));
  }
  return found;
}

void main() {
  final bool update = Platform.environment['DARTVEL_UPDATE_HELP_GOLDENS'] == '1';
  final CommandRunner<void> runner = dartvelCommandRunner();
  final Map<String, Command<void>> commands = _commands(runner.commands);

  void check(String name, String actual) {
    final File fixture = File(p.join(_fixtures, '${name.replaceAll(' ', '__')}.txt'));
    if (update) {
      fixture
        ..createSync(recursive: true)
        ..writeAsStringSync(actual);
      return;
    }
    expect(fixture.existsSync(), isTrue, reason: 'no help fixture for "$name": ${fixture.path}');
    expect(actual, fixture.readAsStringSync(), reason: name);
  }

  test('dartvel --help', () {
    check('_dartvel', '${_options(runner.argParser)}--- help\n${runner.usage}\n');
  });

  test('every pinned command still exists', () {
    if (update) return;
    final Set<String> pinned = <String>{
      for (final FileSystemEntity file in Directory(_fixtures).listSync())
        if (p.basename(file.path) != '_dartvel.txt')
          p.basenameWithoutExtension(file.path).replaceAll('__', ' '),
    };
    expect(commands.keys.toSet(), pinned);
  });

  for (final MapEntry<String, Command<void>> entry in commands.entries) {
    test('dartvel help ${entry.key}', () => check(entry.key, _describe(entry.value)));
  }
}
