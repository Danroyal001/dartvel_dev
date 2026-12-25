// The runtime a generated `commands.g.dart` dispatches through.
//
// `@DVCommand` turns a private function into a command: positional
// parameters are arguments, named ones are options, a bool is a flag, and the
// defaults are the ones written in the signature. These tests drive the
// runtime with hand-written specs of the shape the generator emits, so the
// parsing rules are pinned independently of the generator.
import 'package:dartvel_core/dartvel.dart' show DVBoot, DVCommand, DVCommandEntry, DVEntryKind;
import 'package:dartvel_core/dv.dart' show DV;
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

final List<String> calls = <String>[];

Future<void> reindex(String tenant, {bool dryRun = false, int batch = 500}) async {
  calls.add('reindex $tenant dryRun=$dryRun batch=$batch');
}

int status(String name, [int code = 3]) {
  calls.add('status $name $code');
  return code;
}

void ratio({required double weight, String? label}) {
  calls.add('ratio $weight $label');
}

const DVCommandSpec reindexSpec = DVCommandSpec(
  name: 'reindex',
  description: 'Backfill search vectors for one tenant',
  function: reindex,
  parameters: <DVCommandParameter>[
    DVCommandParameter(name: 'tenant', type: .string, positional: true, required: true),
    DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false'),
    DVCommandParameter(name: 'batch', type: .integer, defaultText: '500'),
  ],
);

const DVCommandSpec statusSpec = DVCommandSpec(
  name: 'status',
  description: 'Exit with a status',
  function: status,
  parameters: <DVCommandParameter>[
    DVCommandParameter(name: 'name', type: .string, positional: true, required: true),
    DVCommandParameter(name: 'code', type: .integer, positional: true, defaultText: '3'),
  ],
);

const DVCommandSpec ratioSpec = DVCommandSpec(
  name: 'ratio',
  description: 'Take a decimal',
  function: ratio,
  parameters: <DVCommandParameter>[
    DVCommandParameter(name: 'weight', type: .decimal, required: true),
    DVCommandParameter(name: 'label', type: .string),
  ],
);

void check({List<String> target = const <String>[], bool modules = false, String? root}) {
  calls.add('check target=$target modules=$modules root=$root');
}

List<String> checkTargets() => <String>['android', 'ios', 'tizen'];

const DVCommandSpec checkSpec = DVCommandSpec(
  name: 'check',
  description: 'Check things',
  function: check,
  parameters: <DVCommandParameter>[
    DVCommandParameter(
      name: 'target',
      type: .strings,
      defaultText: 'const <String>[]',
      help: 'Targets to check.',
      allowedFrom: checkTargets,
    ),
    DVCommandParameter(name: 'modules', type: .flag, defaultText: 'false', help: 'Check modules.', negatable: false),
    DVCommandParameter(name: 'root', type: .string, hidden: true),
  ],
);

void probe({bool verbose = false, void Function(String line)? runner}) {
  calls.add('probe verbose=$verbose runner=${runner == null ? 'no' : 'yes'}');
  runner?.call('probed');
}

const DVCommandSpec probeSpec = DVCommandSpec(
  name: 'probe',
  description: 'Probe with a host value',
  function: probe,
  parameters: <DVCommandParameter>[
    DVCommandParameter(name: 'verbose', type: .flag, defaultText: 'false'),
    DVCommandParameter(name: 'runner', type: .host),
  ],
);

const List<DVCommandSpec> table = <DVCommandSpec>[reindexSpec, statusSpec, ratioSpec, checkSpec];

class Run {
  Run(this.code, this.out, this.err);
  final int code;
  final String out;
  final String err;
}

Future<Run> run(List<String> args) async {
  final StringBuffer out = StringBuffer();
  final StringBuffer err = StringBuffer();
  final int code = await dvRunCommands(
    args,
    table,
    executable: 'tool',
    description: 'A tool.',
    out: out,
    err: err,
  );
  return Run(code, out.toString(), err.toString());
}

void main() {
  groupedMain();
  argsParityMain();
  commandLineMain();
  optionNameMain();
  setUp(calls.clear);

  test('the annotation carries a description and an optional name', () {
    const DVCommand plain = DVCommand(description: 'Reindex');
    const DVCommand named = DVCommand(description: 'Reindex', name: 'search reindex');
    expect(plain.description, 'Reindex');
    expect(plain.name, isNull);
    expect(named.name, 'search reindex');
  });

  group('dispatch', () {
    test('typed positional and named arguments reach the function', () async {
      final Run result = await run(<String>['reindex', 'acme', '--dry-run', '--batch', '20']);
      expect(result.code, 0);
      expect(calls, <String>['reindex acme dryRun=true batch=20']);
    });

    test('an omitted option takes the default written in the signature', () async {
      await run(<String>['reindex', 'acme']);
      expect(calls, <String>['reindex acme dryRun=false batch=500']);
    });

    test('--name=value and --no-flag are understood', () async {
      await run(<String>['reindex', 'acme', '--batch=7', '--no-dry-run']);
      expect(calls, <String>['reindex acme dryRun=false batch=7']);
    });

    test('an int return is the exit status, and an optional positional may be left out', () async {
      expect((await run(<String>['status', 'a'])).code, 3);
      expect((await run(<String>['status', 'b', '9'])).code, 9);
      expect(calls, <String>['status a 3', 'status b 9']);
    });

    test('a decimal and a nullable option', () async {
      await run(<String>['ratio', '--weight', '0.25']);
      await run(<String>['ratio', '--weight=2', '--label', 'x']);
      expect(calls, <String>['ratio 0.25 null', 'ratio 2.0 x']);
    });

    test('after -- an argument that looks like an option is positional', () async {
      await run(<String>['reindex', '--', '--acme']);
      expect(calls, <String>['reindex --acme dryRun=false batch=500']);
    });
  });

  group('usage errors exit 64 with the command usage and run nothing', () {
    Future<void> refused(List<String> args, String message) async {
      final Run result = await run(args);
      expect(result.code, 64, reason: args.join(' '));
      expect(result.err, contains(message));
      expect(result.err, contains('Usage: tool ${args.first}'));
      expect(calls, isEmpty);
    }

    test('unknown option', () => refused(<String>['reindex', 'acme', '--fast'], 'Could not find an option named "--fast".'));
    test('wrong type', () => refused(<String>['reindex', 'acme', '--batch', 'many'], '--batch expects an integer, got "many".'));
    test('missing positional', () => refused(<String>['reindex'], 'Missing argument <tenant>.'));
    test('extra positional', () => refused(<String>['reindex', 'acme', 'beta'], 'Unexpected argument "beta".'));
    test('missing required option', () => refused(<String>['ratio'], 'Missing option --weight.'));
    test('option without a value', () => refused(<String>['reindex', 'acme', '--batch'], 'Option --batch needs a value.'));
    test('a value given to a flag', () => refused(<String>['reindex', 'acme', '--dry-run=yes'], 'Flag --dry-run does not take a value.'));
  });

  group('help', () {
    test('--help prints the command usage, exits 0 and runs nothing', () async {
      final Run result = await run(<String>['reindex', '--help']);
      expect(result.code, 0);
      expect(calls, isEmpty);
      expect(result.out, '''
Backfill search vectors for one tenant

Usage: tool reindex <tenant> [options]

Arguments:
  <tenant>           string, required

Options:
  --[no-]dry-run     (defaults to false)
  --batch <integer>  (defaults to 500)
  -h, --help         Print this usage information.
''');
    });

    test('help <command> is the same text', () async {
      expect((await run(<String>['help', 'reindex'])).out, (await run(<String>['reindex', '-h'])).out);
    });

    test('no arguments lists the commands', () async {
      final Run result = await run(const <String>[]);
      expect(result.code, 0);
      expect(result.out, '''
A tool.

Usage: tool <command> [arguments]

Available commands:
  check    Check things
  ratio    Take a decimal
  reindex  Backfill search vectors for one tenant
  status   Exit with a status

Run "tool help <command>" for more information about a command.
''');
    });

    test('an unknown command exits 64 and lists the commands', () async {
      final Run result = await run(<String>['reindx']);
      expect(result.code, 64);
      expect(result.err, contains('Could not find a command named "reindx".'));
      expect(result.err, contains('Available commands:'));
    });
  });

  group('list options, allowed values, option help, hidden and non-negatable options', () {
    test('a List<String> option collects repeats and comma-separated values', () async {
      expect((await run(<String>['check', '--target', 'android', '--target=ios,tizen'])).code, 0);
      expect(calls, <String>['check target=[android, ios, tizen] modules=false root=null']);
    });

    test('an omitted list option takes the signature default', () async {
      await run(<String>['check']);
      expect(calls, <String>['check target=[] modules=false root=null']);
    });

    test('a value outside the allowed list is a usage error naming it', () async {
      final Run result = await run(<String>['check', '--target', 'android,webos']);
      expect(result.code, 64);
      expect(result.err, contains('"webos" is not an allowed value for option "--target".'));
      expect(calls, isEmpty);
    });

    test('a non-negatable flag refuses --no-', () async {
      final Run result = await run(<String>['check', '--no-modules']);
      expect(result.code, 64);
      expect(result.err, contains('Could not find an option named "--no-modules".'));
    });

    test('a hidden option is accepted and not listed', () async {
      final Run result = await run(<String>['check', '--root', '/srv/app', '--modules']);
      expect(result.code, 0);
      expect(calls, <String>['check target=[] modules=true root=/srv/app']);
      expect((await run(<String>['check', '--help'])).out, '''
Check things

Usage: tool check [options]

Options:
  --target <string,...>  Targets to check. [android, ios, tizen] (defaults to const <String>[])
  --modules              Check modules. (defaults to false)
  -h, --help             Print this usage information.
''');
    });

    test('the annotation names option help, allowed values and visibility', () {
      const DVCommand option = DVCommand.option(help: 'Targets', allowed: <String>['a'], negatable: false, hidden: true);
      expect(option.help, 'Targets');
      expect(option.allowed, <String>['a']);
      expect(option.negatable, isFalse);
      expect(option.hidden, isTrue);
      const DVCommand computed = DVCommand.option(allowedFrom: checkTargets);
      expect(computed.allowedFrom!(), <String>['android', 'ios', 'tizen']);
    });
  });

  group('DV.run, for a pure-Dart program', () {
    late StringBuffer out;
    late StringBuffer err;
    late List<int> exits;
    late List<String> booted;

    void program(List<String> args) {
      out = StringBuffer();
      err = StringBuffer();
      exits = <int>[];
      booted = <String>[];
      dvResetBootForTest();
      dvSetCommandProgram(DVCommandProgram(
        args: args,
        commands: table,
        executable: 'tool',
        description: 'A tool.',
        boot: <DVBootStep>[
          DVBootStep(
            entries: const <DVEntryKind>{.command},
            run: (DVBoot boot) => booted.add('command ${(boot.entry as DVCommandEntry).name} ${boot.args}'),
          ),
          DVBootStep(entries: const <DVEntryKind>{.server}, run: (DVBoot boot) => booted.add('server')),
          DVBootStep(run: (DVBoot boot) => booted.add('every entry')),
        ],
        out: out,
        err: err,
        exit: exits.add,
      ));
    }

    tearDown(dvResetCommandProgramForTest);

    test('dispatches the process arguments to the typed command and reports its status', () async {
      program(<String>['status', 'a', '7']);
      await DV.run();
      expect(calls, <String>['status a 7']);
      expect(exits, <int>[7]);
    });

    test('runs the boot steps for the command entry, named, before the command', () async {
      program(<String>['reindex', 'acme']);
      await DV.run();
      expect(booted, <String>['command reindex [reindex, acme]', 'every entry']);
      expect(calls, <String>['reindex acme dryRun=false batch=500']);
      expect(exits, <int>[0]);
    });

    test('help and usage errors boot nothing', () async {
      program(<String>['reindex', '--help']);
      await DV.run();
      expect(booted, isEmpty);
      expect(out.toString(), contains('Usage: tool reindex <tenant> [options]'));
      program(<String>['reindex', 'acme', '--batch', 'many']);
      await DV.run();
      expect(booted, isEmpty);
      expect(exits, <int>[64]);
    });

    test('with no generated entry, DV.run says what to do', () {
      expect(
        DV.run,
        throwsA(isA<StateError>().having((StateError e) => e.message, 'message', contains('dartvel routes'))),
      );
    });
  });

  group('values a host supplies', () {
    test('a fromHost parameter is not an option: the line cannot set it and help does not list it', () async {
      final Run given = await runProbe(<String>['probe', '--runner', 'x']);
      expect(given.code, 64);
      expect(given.err, contains('Could not find an option named "--runner".'));
      expect(calls, isEmpty);
      expect((await runProbe(<String>['probe', '--help'])).out, isNot(contains('runner')));
    });

    test('a host passes any value through dvInvokeCommand, unconverted', () async {
      final List<String> seen = <String>[];
      void runner(String line) => seen.add(line);
      expect(await dvInvokeCommand(probeSpec, named: <String, Object>{'runner': runner, 'verbose': true}), 0);
      expect(calls, <String>['probe verbose=true runner=yes']);
      expect(seen, <String>['probed']);
    });

    test('left out, the signature default applies', () async {
      expect((await runProbe(<String>['probe'])).code, 0);
      expect(calls, <String>['probe verbose=false runner=no']);
    });

    test('the annotation says so', () {
      const DVCommand option = DVCommand.option(fromHost: true);
      expect(option.fromHost, isTrue);
      expect(const DVCommand.option().fromHost, isFalse);
    });
  });

  group('dvInvokeCommand, for a host that parsed the line itself', () {
    test('converts raw values by declared type and keeps signature defaults', () async {
      final int code = await dvInvokeCommand(
        reindexSpec,
        positional: <String>['acme'],
        named: <String, Object>{'batch': '42'},
      );
      expect(code, 0);
      expect(calls, <String>['reindex acme dryRun=false batch=42']);
    });

    test('refuses a bad value with a usage error', () async {
      expect(
        () => dvInvokeCommand(statusSpec, positional: <String>['a', 'x']),
        throwsA(isA<DVCommandUsageError>().having((DVCommandUsageError e) => e.message, 'message', '<code> expects an integer, got "x".')),
      );
      expect(calls, isEmpty);
    });
  });
}

// Subcommands, a command's own invocation line, and positional rest
// arguments: what the CLI's grouped commands (`flags list`) and free-form
// ones (`explain [DV-WINDOW-004 | DV-WINDOW]`) need.
void flagsList({bool json = false}) => calls.add('flags list json=$json');
void flagsPrune() => calls.add('flags prune');
void explain(List<String> codes) => calls.add('explain $codes');

const List<DVCommandSpec> groupedTable = <DVCommandSpec>[
  DVCommandSpec(
    name: 'flags list',
    description: 'List flags',
    function: flagsList,
    parameters: <DVCommandParameter>[DVCommandParameter(name: 'json', type: .flag, defaultText: 'false')],
  ),
  DVCommandSpec(name: 'flags prune', description: 'Prune flags', function: flagsPrune),
  DVCommandSpec(name: 'cache clear', description: 'Clear the cache', function: flagsPrune),
  DVCommandSpec(
    name: 'explain',
    description: 'Explain a code',
    invocation: 'tool explain [DV-WINDOW-004 | DV-WINDOW]',
    function: explain,
    parameters: <DVCommandParameter>[DVCommandParameter(name: 'codes', type: .strings, positional: true)],
  ),
];

const List<DVCommandGroupSpec> groups = <DVCommandGroupSpec>[
  DVCommandGroupSpec(name: 'flags', description: 'Manage feature flags.'),
];

Future<Run> grouped(List<String> args) async {
  final StringBuffer out = StringBuffer();
  final StringBuffer err = StringBuffer();
  final int code = await dvRunCommands(args, groupedTable, groups: groups, executable: 'tool', out: out, err: err);
  return Run(code, out.toString(), err.toString());
}

void groupedMain() {
  group('subcommands', () {
    setUp(calls.clear);

    test('the overview lists a group once, with its description', () async {
      expect((await grouped(const <String>[])).out, '''
Usage: tool <command> [arguments]

Available commands:
  cache    Commands: clear
  explain  Explain a code
  flags    Manage feature flags.

Run "tool help <command>" for more information about a command.
''');
    });

    test('a group with a subcommand runs it, with its own options', () async {
      expect((await grouped(<String>['flags', 'list', '--json'])).code, 0);
      expect(calls, <String>['flags list json=true']);
    });

    test('a bare group lists its subcommands', () async {
      final Run result = await grouped(<String>['flags']);
      expect(result.code, 0);
      expect(result.out, '''
Manage feature flags.

Usage: tool flags <subcommand> [arguments]

Available subcommands:
  list   List flags
  prune  Prune flags

Run "tool help flags <subcommand>" for more information about a subcommand.
''');
    });

    test('help names the whole command', () async {
      final Run result = await grouped(<String>['help', 'flags', 'list']);
      expect(result.code, 0);
      expect(result.out, contains('Usage: tool flags list [options]'));
      expect((await grouped(<String>['flags', 'list', '--help'])).out, result.out);
    });

    test('an unknown subcommand exits 64 naming the group', () async {
      final Run result = await grouped(<String>['flags', 'bogus']);
      expect(result.code, 64);
      expect(result.err, contains('Could not find a subcommand named "bogus" for "tool flags".'));
      expect(calls, isEmpty);
    });
  });

  group('invocation and rest arguments', () {
    setUp(calls.clear);

    test('a command states its own invocation line', () async {
      expect((await grouped(<String>['explain', '--help'])).out, contains('Usage: tool explain [DV-WINDOW-004 | DV-WINDOW]\n'));
    });

    test('a positional List<String> takes every remaining argument, or none', () async {
      await grouped(<String>['explain', 'DV-WINDOW-004', 'DV-RUN']);
      await grouped(<String>['explain']);
      expect(calls, <String>['explain [DV-WINDOW-004, DV-RUN]', 'explain []']);
    });

    test('the annotation carries an invocation, and a group names itself', () {
      const DVCommand explained = DVCommand(description: 'Explain', invocation: 'tool explain [CODE]');
      const DVCommand flags = DVCommand.group(name: 'flags', description: 'Manage feature flags.');
      expect(explained.invocation, 'tool explain [CODE]');
      expect(flags.name, 'flags');
      expect(flags.description, 'Manage feature flags.');
    });
  });
}

Future<Run> runProbe(List<String> args) async {
  final StringBuffer out = StringBuffer();
  final StringBuffer err = StringBuffer();
  final int code = await dvRunCommands(args, const <DVCommandSpec>[probeSpec], executable: 'tool', out: out, err: err);
  return Run(code, out.toString(), err.toString());
}

// What the CLI's hand-written commands use from package:args, so each one
// can move onto @DVCommand with its options unchanged: abbreviations, option
// aliases, value help, per-value help, commas kept, the default as a value,
// and command aliases and hidden commands.
void serve({String port = '8080', bool verbose = false, String? expectColour, List<String> header = const <String>[]}) =>
    calls.add('serve port=$port verbose=$verbose colour=$expectColour header=$header');

const DVCommandSpec serveSpec = DVCommandSpec(
  name: 'serve',
  description: 'Serve the app',
  function: serve,
  aliases: <String>['run', 'start'],
  parameters: <DVCommandParameter>[
    DVCommandParameter(name: 'port', type: .string, defaultText: "'8080'", defaultValue: '8080', abbr: 'p', valueHelp: 'port'),
    DVCommandParameter(name: 'verbose', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'v'),
    DVCommandParameter(name: 'expectColour', type: .string, aliases: <String>['expect-color'], allowed: <String>['red', 'blue'], allowedHelp: <String, String>{'red': 'Warm', 'blue': 'Cold'}),
    DVCommandParameter(name: 'header', type: .strings, defaultText: 'const <String>[]', defaultValue: <String>[], splitCommas: false),
  ],
);

const DVCommandSpec secretSpec = DVCommandSpec(name: 'secret', description: 'Not listed', function: flagsPrune, hidden: true);

Future<Run> runServe(List<String> args) async {
  final StringBuffer out = StringBuffer();
  final StringBuffer err = StringBuffer();
  final int code = await dvRunCommands(args, const <DVCommandSpec>[serveSpec, secretSpec], executable: 'tool', out: out, err: err);
  return Run(code, out.toString(), err.toString());
}

void argsParityMain() {
  group('abbreviations, aliases, value help and hidden commands', () {
    test('an abbreviation sets the option and the flag', () async {
      expect((await runServe(<String>['serve', '-p', '9000', '-v'])).code, 0);
      expect(calls, <String>['serve port=9000 verbose=true colour=null header=[]']);
    });

    test('an option alias sets the option', () async {
      await runServe(<String>['serve', '--expect-color', 'red']);
      expect(calls, <String>['serve port=8080 verbose=false colour=red header=[]']);
    });

    test('splitCommas: false keeps a value with commas whole', () async {
      await runServe(<String>['serve', '--header', 'a,b', '--header', 'c']);
      expect(calls, <String>['serve port=8080 verbose=false colour=null header=[a,b, c]']);
    });

    test('a command alias runs the command, and a hidden command runs but is not listed', () async {
      await runServe(<String>['start', '-v']);
      expect(calls, <String>['serve port=8080 verbose=true colour=null header=[]']);
      expect((await runServe(<String>['secret'])).code, 0);
      expect((await runServe(<String>[])).out, isNot(contains('secret')));
    });

    test('help shows the abbreviation and the value help', () async {
      expect((await runServe(<String>['serve', '--help'])).out, contains('-p, --port <port>'));
    });

    test('the annotations carry them', () {
      const DVCommand option = DVCommand.option(
        abbr: 'p',
        valueHelp: 'port',
        aliases: <String>['listen'],
        allowedHelp: <String, String>{'a': 'A'},
        splitCommas: false,
      );
      expect(option.abbr, 'p');
      expect(option.valueHelp, 'port');
      expect(option.aliases, <String>['listen']);
      expect(option.allowedHelp, <String, String>{'a': 'A'});
      expect(option.splitCommas, isFalse);
      const DVCommand command = DVCommand(description: 'x', aliases: <String>['run'], hidden: true);
      expect(command.aliases, <String>['run']);
      expect(command.hidden, isTrue);
    });
  });
}

// A command that has to know what the line said, beyond the values: whether
// an option was given at all (a default and an explicit value differ), and
// the words as typed, to hand on to another program.
void forward({String port = '8080', bool release = false, DVCommandLine? line}) =>
    calls.add('forward port=$port release=$release given=${line!.wasGiven('port')} words=${line.arguments}');

const DVCommandSpec forwardSpec = DVCommandSpec(
  name: 'forward',
  description: 'Forward the words',
  function: forward,
  parameters: <DVCommandParameter>[
    DVCommandParameter(name: 'port', type: .string, defaultText: "'8080'", defaultValue: '8080'),
    DVCommandParameter(name: 'release', type: .flag, defaultText: 'false', defaultValue: false),
    DVCommandParameter(name: 'line', type: .line),
  ],
);

Future<Run> runForward(List<String> args) async {
  final StringBuffer out = StringBuffer();
  final StringBuffer err = StringBuffer();
  final int code = await dvRunCommands(args, const <DVCommandSpec>[forwardSpec], executable: 'tool', out: out, err: err);
  return Run(code, out.toString(), err.toString());
}

void commandLineMain() {
  group('the command line itself', () {
    test('a DVCommandLine parameter says which options were given and the words as typed', () async {
      expect((await runForward(<String>['forward', '--port=8080', '--release'])).code, 0);
      expect((await runForward(<String>['forward'])).code, 0);
      expect(calls, <String>[
        'forward port=8080 release=true given=true words=[--port=8080, --release]',
        'forward port=8080 release=false given=false words=[]',
      ]);
    });

    test('it is not an option and help does not list it', () async {
      expect((await runForward(<String>['forward', '--line', 'x'])).code, 64);
      expect((await runForward(<String>['forward', '--help'])).out, isNot(contains('line')));
    });

    test('a host that parsed the line passes it through dvInvokeCommand', () async {
      await dvInvokeCommand(
        forwardSpec,
        named: <String, Object>{'port': '9000'},
        line: const DVCommandLine(arguments: <String>['-p', '9000'], given: <String>{'port'}),
      );
      expect(calls, <String>['forward port=9000 release=false given=true words=[-p, 9000]']);
    });
  });
}

// An option whose name is a Dart keyword (`--class`) is named on the option.
void addSource({String? klass}) => calls.add('add class=$klass');

const DVCommandSpec addSpec = DVCommandSpec(
  name: 'add',
  description: 'Add',
  function: addSource,
  parameters: <DVCommandParameter>[DVCommandParameter(name: 'klass', type: .string, option: 'class')],
);

void optionNameMain() {
  test('an option named on @DVCommand.option(name:) is spelled that way on the line', () async {
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    expect(await dvRunCommands(<String>['add', '--class', 'Foo'], const <DVCommandSpec>[addSpec], executable: 'tool', out: out, err: err), 0);
    expect(calls, <String>['add class=Foo']);
    expect(const DVCommand.option(name: 'class').name, 'class');
  });
}
