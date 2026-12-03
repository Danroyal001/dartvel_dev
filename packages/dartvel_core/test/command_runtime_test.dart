// The runtime a generated `commands.g.dart` dispatches through.
//
// `@DVCommand` turns a private function into a command: positional
// parameters are arguments, named ones are options, a bool is a flag, and the
// defaults are the ones written in the signature. These tests drive the
// runtime with hand-written specs of the shape the generator emits, so the
// parsing rules are pinned independently of the generator.
import 'package:dartvel_core/dartvel.dart' show DVCommand;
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

const List<DVCommandSpec> table = <DVCommandSpec>[reindexSpec, statusSpec, ratioSpec];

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
