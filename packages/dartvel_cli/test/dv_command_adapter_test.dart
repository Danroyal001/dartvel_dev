// A generated @DVCommand registered in the CLI's args runner reads exactly
// as the hand-written command it replaces: the same options with the same
// abbreviations, aliases, defaults, value help, allowed values and per-value
// help, the same command aliases and visibility, and the same help text.
import 'package:args/command_runner.dart';
import 'package:dartvel_cli/src/commands/dv_command_adapter.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

final List<String> calls = <String>[];

void serve({
  String port = '8080',
  bool verbose = false,
  bool color = true,
  String? expectColour,
  List<String> header = const <String>[],
  int retries = 3,
  required String target,
  String? secret,
}) =>
    calls.add('serve port=$port verbose=$verbose color=$color colour=$expectColour header=$header retries=$retries '
        'target=$target secret=$secret');

const DVCommandSpec serveSpec = DVCommandSpec(
  name: 'serve',
  description: 'Serve the app.',
  function: serve,
  aliases: <String>['run', 'start'],
  hidden: true,
  parameters: <DVCommandParameter>[
    DVCommandParameter(
        name: 'port', type: .string, defaultText: "'8080'", defaultValue: '8080', abbr: 'p', valueHelp: 'port', help: 'The port.'),
    DVCommandParameter(name: 'verbose', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'v', help: 'Say more.', negatable: false),
    DVCommandParameter(name: 'color', type: .flag, defaultText: 'true', defaultValue: true, help: 'Colour the output.'),
    DVCommandParameter(
      name: 'expectColour',
      type: .string,
      aliases: <String>['expect-color'],
      allowed: <String>['red', 'blue'],
      allowedHelp: <String, String>{'red': 'Warm', 'blue': 'Cold'},
      help: 'The colour expected.',
    ),
    DVCommandParameter(name: 'header', type: .strings, defaultText: 'const <String>[]', defaultValue: <String>[], splitCommas: false, help: 'A header.'),
    DVCommandParameter(name: 'retries', type: .integer, defaultText: '3', defaultValue: 3, help: 'Tries.'),
    DVCommandParameter(name: 'target', type: .string, required: true, help: 'Where.'),
    DVCommandParameter(name: 'secret', type: .string, hidden: true),
  ],
);

/// The same command, written by hand the way the CLI's commands were.
class HandWritten extends Command<void> {
  HandWritten() {
    argParser
      ..addOption('port', abbr: 'p', valueHelp: 'port', help: 'The port.', defaultsTo: '8080')
      ..addFlag('verbose', abbr: 'v', help: 'Say more.', negatable: false)
      ..addFlag('color', help: 'Colour the output.', defaultsTo: true)
      ..addOption(
        'expect-colour',
        aliases: <String>['expect-color'],
        allowed: <String>['red', 'blue'],
        allowedHelp: <String, String>{'red': 'Warm', 'blue': 'Cold'},
        help: 'The colour expected.',
      )
      ..addMultiOption('header', splitCommas: false, help: 'A header.')
      ..addOption('retries', help: 'Tries.', defaultsTo: '3')
      ..addOption('target', help: 'Where.', mandatory: true)
      ..addOption('secret', hide: true);
  }

  @override
  final String name = 'serve';

  @override
  final String description = 'Serve the app.';

  @override
  final List<String> aliases = const <String>['run', 'start'];

  @override
  final bool hidden = true;
}

String shape(Command<void> command) => <String>[
      command.usage,
      'aliases: ${command.aliases}',
      'hidden: ${command.hidden}',
      for (final option in command.argParser.options.values)
        '${option.name} ${option.type} abbr=${option.abbr} aliases=${option.aliases} default=${option.defaultsTo} '
            'allowed=${option.allowed} allowedHelp=${option.allowedHelp} valueHelp=${option.valueHelp} hide=${option.hide} '
            'negatable=${option.negatable} mandatory=${option.mandatory} splitCommas=${option.splitCommas}',
    ].join('\n');

void main() {
  setUp(calls.clear);
  argsSemanticsMain();

  test('the adapter registers what the hand-written command registered', () {
    final CommandRunner<void> handRunner = CommandRunner<void>('dartvel', 'x')..addCommand(HandWritten());
    final CommandRunner<void> generatedRunner = CommandRunner<void>('dartvel', 'x')..addCommand(DVCommandAdapter(serveSpec));
    expect(shape(generatedRunner.commands['serve']!), shape(handRunner.commands['serve']!));
  });

  test('values given by abbreviation and alias reach the function typed; omitted ones keep the signature default', () async {
    final CommandRunner<void> runner = CommandRunner<void>('dartvel', 'x')..addCommand(DVCommandAdapter(serveSpec));
    await runner.run(<String>['start', '-p', '9000', '-v', '--expect-color', 'red', '--header', 'a,b', '--target', 'prod']);
    expect(calls, <String>['serve port=9000 verbose=true color=true colour=red header=[a,b] retries=3 target=prod secret=null']);
  });
}

void tidy({bool dryRun = false}) => calls.add('tidy dryRun=$dryRun');

void pick(List<String> what) {
  if (what.isEmpty) throw DVCommandUsageError('Say what to pick.', usage: 'dartvel pick <thing>');
  calls.add('pick $what');
}

const DVCommandSpec tidySpec = DVCommandSpec(
  name: 'tidy',
  description: 'Tidy.',
  function: tidy,
  parameters: <DVCommandParameter>[DVCommandParameter(name: 'dryRun', type: .flag, defaultValue: false)],
);

const DVCommandSpec pickSpec = DVCommandSpec(
  name: 'pick',
  description: 'Pick.',
  function: pick,
  parameters: <DVCommandParameter>[DVCommandParameter(name: 'what', type: .strings, positional: true)],
);

void forward({String port = '8080', DVCommandLine? line}) =>
    calls.add('forward port=$port given=${line!.wasGiven('port')} words=${line.arguments}');

const DVCommandSpec forwardSpec = DVCommandSpec(
  name: 'forward',
  description: 'Forward.',
  function: forward,
  parameters: <DVCommandParameter>[
    DVCommandParameter(name: 'port', type: .string, defaultValue: '8080', abbr: 'p'),
    DVCommandParameter(name: 'line', type: .line),
  ],
);

void purge(List<String> keys) {
  if (keys.isEmpty) throw DVCommandUsageError('Name a key.', withDescription: true);
}

void roll({required String release}) => calls.add('roll $release');

const DVCommandSpec purgeSpec = DVCommandSpec(
  name: 'purge',
  description: 'Purge keys.',
  function: purge,
  parameters: <DVCommandParameter>[DVCommandParameter(name: 'keys', type: .strings, positional: true)],
);

const DVCommandSpec rollSpec = DVCommandSpec(
  name: 'roll',
  description: 'Roll.',
  function: roll,
  parameters: <DVCommandParameter>[DVCommandParameter(name: 'release', type: .string, required: true)],
);

void argsSemanticsMain() {
  test('a usage error raised withDescription prints the description above the usage, as UsageException(msg, usage) did', () async {
    final CommandRunner<void> runner = CommandRunner<void>('dartvel', 'x')..addCommand(DVCommandAdapter(purgeSpec));
    final String full = runner.commands['purge']!.usage;
    expect(full, startsWith('Purge keys.'));
    expect(
      () => runner.run(<String>['purge']),
      throwsA(isA<UsageException>().having((UsageException e) => e.usage, 'usage', full)),
    );
  });

  test('a mandatory option left out fails as args did: an ArgumentError, not a usage error', () async {
    final CommandRunner<void> runner = CommandRunner<void>('dartvel', 'x')..addCommand(DVCommandAdapter(rollSpec));
    expect(
      () => runner.run(<String>['roll']),
      throwsA(isA<ArgumentError>().having((ArgumentError e) => e.toString(), 'text', 'Invalid argument(s): Option release is mandatory.')),
    );
    expect(calls, isEmpty);
  });

  test('a DVCommandLine parameter gets the words as typed and which options were given', () async {
    final CommandRunner<void> runner = CommandRunner<void>('dartvel', 'x')..addCommand(DVCommandAdapter(forwardSpec));
    await runner.run(<String>['forward', '-p', '8080', 'extra']);
    await runner.run(<String>['forward']);
    expect(calls, <String>['forward port=8080 given=true words=[-p, 8080, extra]', 'forward port=8080 given=false words=[]']);
    expect(runner.commands['forward']!.argParser.options.keys, isNot(contains('line')));
  });

  test('a command with no positional parameters ignores extra arguments, as an args command did', () async {
    final CommandRunner<void> runner = CommandRunner<void>('dartvel', 'x')..addCommand(DVCommandAdapter(tidySpec));
    await runner.run(<String>['tidy', 'stray', '--dry-run']);
    expect(calls, <String>['tidy dryRun=true']);
  });

  test('a usage error the function raises with its own usage is printed with that usage', () async {
    final CommandRunner<void> runner = CommandRunner<void>('dartvel', 'x')..addCommand(DVCommandAdapter(pickSpec));
    expect(
      () => runner.run(<String>['pick']),
      throwsA(isA<UsageException>()
          .having((UsageException e) => e.message, 'message', 'Say what to pick.')
          .having((UsageException e) => e.usage, 'usage', 'dartvel pick <thing>')),
    );
  });
}
