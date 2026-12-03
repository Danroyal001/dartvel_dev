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
