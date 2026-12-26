/// The runtime a generated `commands.g.dart` dispatches `@DVCommand`
/// functions through.
///
/// Its own parser rather than `package:args`: core gains no dependency, so a
/// project's generated commands need nothing it does not already have. It
/// writes to the sinks it is given and imports no `dart:io`, so it stays
/// usable wherever core is.
library;

import 'dart:async';

import 'boot.dart';
import 'entry.dart';

/// What a command parameter holds; [strings] is a `List<String>` option,
/// given any number of times or comma-separated, and [host] a value of any
/// type the hosting program supplies (`@DVCommand.option(fromHost: true)`),
/// never read from the command line, and [line] the [DVCommandLine] itself.
enum DVCommandValueType { string, integer, decimal, flag, strings, host, line }

/// What the command line said, beyond the values: the words after the
/// command's name as they were typed, and which options were given.
///
/// A command takes it as a named parameter, `DVCommandLine? line`, when a
/// default and the same value written out mean different things (`--port`
/// only with `--release`), or when it hands the line on to another program.
/// It is supplied by whoever read the line; it is never an option.
class const DVCommandLine({required final List<String> arguments, final Set<String> given = const <String>{}}) {
  /// Whether the option named [option] (`dry-run`, without dashes) was on the
  /// line, under any spelling.
  bool wasGiven(String option) => given.contains(option);
}

/// One parameter of a command, as the generator read it off the signature.
///
/// [name] is the Dart parameter name; the option a named parameter becomes is
/// its kebab-case form (`dryRun` is `--dry-run`). [defaultText] is the default
/// as written, shown in help only: the function's own default is what applies,
/// because an omitted value is never passed. [defaultValue] is that default
/// as a value, when it is a literal the generator can read (a string, a
/// number, a bool, a list of strings), so a host parser can show it as
/// `package:args` does.
class const DVCommandParameter({
  required final String name,
  required final DVCommandValueType type,
  final bool positional = false,
  final bool required = false,
  final String? defaultText,
  final String? help,
  final List<String>? allowed,
  final List<String> Function()? allowedFrom,
  final bool negatable = true,
  final bool hidden = false,
  final Object? defaultValue,
  final String? abbr,
  final List<String> aliases = const <String>[],
  final String? valueHelp,
  final Map<String, String>? allowedHelp,
  final bool splitCommas = true,
  final String? option,
}) {
  /// The option a named parameter is given as, without the dashes: [option]
  /// when the annotation names it (`--class`, which no Dart parameter can be
  /// called), else the parameter's name in kebab-case.
  String get optionName => option ?? dvCommandKebabCase(name);

  /// The values the option accepts, or null for any: [allowed], else what
  /// [allowedFrom] answers now.
  List<String>? get allowedValues => allowed ?? allowedFrom?.call();
}

/// A command the generator found: its name, help and the function it runs.
///
/// [function] is called with `Function.apply`, positional values in order
/// and named values by symbol, each already converted to its declared type.
/// A [name] with spaces is a subcommand: `flags list` is `list` in the
/// `flags` group. [invocation] replaces the usage line `--help` derives.
class const DVCommandSpec({
  required final String name,
  required final String description,
  required final Function function,
  final List<DVCommandParameter> parameters = const <DVCommandParameter>[],
  final String? invocation,
  final List<String> aliases = const <String>[],
  final bool hidden = false,
});

/// A group of subcommands, from `@DVCommand.group(...)` on a library: the
/// line the command list shows for `flags` when its subcommands are
/// `flags list` and `flags prune`.
class const DVCommandGroupSpec({required final String name, required final String description});

/// A command line the command cannot run with. Exit status 64 (EX_USAGE).
///
/// A command may raise one itself, for a value only its body can judge;
/// [usage] is the text printed under the message when it is not the
/// command's own help (`dartvel analyze performance [--json]`), and
/// [withDescription] asks for the command's description above its usage
/// (a host whose usage text leaves it out by default prints it then).
class DVCommandUsageError implements Exception {
  DVCommandUsageError(this.message, {this.usage, this.withDescription = false});
  final String message;
  final String? usage;
  final bool withDescription;
  @override
  String toString() => message;
}

/// `dryRun` as `dry-run`, `_backfillVectors` as `backfill-vectors`.
String dvCommandKebabCase(String name) {
  final String bare = name.replaceFirst(RegExp(r'^_+'), '');
  return bare.replaceAllMapped(RegExp(r'(?<=[a-z0-9])([A-Z])'), (Match m) => '-${m.group(1)}').toLowerCase();
}

/// What runs once a command line has been read and is valid, just before the
/// command: the boot steps of a command entry. Not called for `--help` or a
/// usage error.
typedef DVBeforeCommand = FutureOr<void> Function(DVCommandSpec spec, List<String> args);

/// Dispatches [args] to one of [commands]: `<command> [arguments]`, `help`,
/// `help <command>` and no arguments at all, which lists the commands.
/// Returns the exit status.
Future<int> dvRunCommands(
  List<String> args,
  List<DVCommandSpec> commands, {
  required String executable,
  String description = '',
  List<DVCommandGroupSpec> groups = const <DVCommandGroupSpec>[],
  required StringSink out,
  required StringSink err,
  DVBeforeCommand? beforeRun,
}) async {
  final String overview = dvCommandsUsage(commands, groups: groups, executable: executable, description: description);
  if (args.isEmpty || args.first == '--help' || args.first == '-h' || (args.first == 'help' && args.length == 1)) {
    out.write(overview);
    return 0;
  }
  final bool asksForHelp = args.first == 'help';
  final List<String> words = asksForHelp ? args.sublist(1) : args;
  // The longest name the words start with: `flags list` before `flags`.
  DVCommandSpec? spec;
  var used = 0;
  for (final DVCommandSpec candidate in commands) {
    for (final String name in <String>[candidate.name, ...candidate.aliases.map(
      (String alias) => <String>[...candidate.name.split(' ')..removeLast(), alias].join(' '),
    )]) {
      final List<String> parts = name.split(' ');
      if (parts.length <= used || words.length < parts.length) continue;
      var matches = true;
      for (var index = 0; index < parts.length; index++) {
        if (words[index] != parts[index]) matches = false;
      }
      if (matches) {
        spec = candidate;
        used = parts.length;
      }
    }
  }
  if (spec == null) {
    final String wanted = words.first;
    final bool isGroup = commands.any((DVCommandSpec command) => command.name.startsWith('$wanted '));
    if (!isGroup) {
      err
        ..writeln('Could not find a command named "$wanted".')
        ..writeln()
        ..write(overview);
      return 64;
    }
    final String groupUsage = dvCommandGroupUsage(wanted, commands, groups: groups, executable: executable);
    if (words.length == 1 || words[1] == '--help' || words[1] == '-h') {
      out.write(groupUsage);
      return 0;
    }
    err
      ..writeln('Could not find a subcommand named "${words[1]}" for "$executable $wanted".')
      ..writeln()
      ..write(groupUsage);
    return 64;
  }
  if (asksForHelp) {
    out.write(dvCommandUsage(spec, executable: executable));
    return 0;
  }
  final DVCommandSpec found = spec;
  return dvRunCommand(
    found,
    words.sublist(used),
    executable: executable,
    out: out,
    err: err,
    beforeRun: beforeRun == null ? null : (DVCommandSpec spec, List<String> _) => beforeRun(spec, args),
  );
}

/// Parses [args] against [spec] and runs it. `-h`/`--help` prints its usage.
Future<int> dvRunCommand(
  DVCommandSpec spec,
  List<String> args, {
  required String executable,
  required StringSink out,
  required StringSink err,
  DVBeforeCommand? beforeRun,
}) async {
  final List<String> positional = <String>[];
  final Map<String, Object> named = <String, Object>{};
  final _DVPreparedCall call;
  try {
    var optionsEnded = false;
    for (var index = 0; index < args.length; index++) {
      final String arg = args[index];
      if (optionsEnded || !arg.startsWith('-') || arg == '-') {
        positional.add(arg);
        continue;
      }
      if (arg == '--') {
        optionsEnded = true;
        continue;
      }
      if (arg == '-h' || arg == '--help') {
        out.write(dvCommandUsage(spec, executable: executable));
        return 0;
      }
      if (!arg.startsWith('--')) {
        final DVCommandParameter? short = arg.length == 2 ? _abbreviated(spec, arg.substring(1)) : null;
        if (short == null) throw DVCommandUsageError('Could not find an option named "$arg".');
        if (short.type == .flag) {
          named[short.optionName] = true;
          continue;
        }
        if (index + 1 >= args.length) throw DVCommandUsageError('Option $arg needs a value.');
        _put(named, short, args[++index]);
        continue;
      }
      final int equals = arg.indexOf('=');
      final String key = equals < 0 ? arg.substring(2) : arg.substring(2, equals);
      final String? inlineValue = equals < 0 ? null : arg.substring(equals + 1);
      final DVCommandParameter? option = _option(spec, key);
      if (option != null && option.type == .flag) {
        if (inlineValue != null) throw DVCommandUsageError('Flag --$key does not take a value.');
        named[option.optionName] = true;
        continue;
      }
      if (option == null) {
        final DVCommandParameter? negated = key.startsWith('no-') ? _option(spec, key.substring(3)) : null;
        if (negated != null && negated.type == .flag && negated.negatable && inlineValue == null) {
          named[negated.optionName] = false;
          continue;
        }
        throw DVCommandUsageError('Could not find an option named "--$key".');
      }
      final String value;
      if (inlineValue != null) {
        value = inlineValue;
      } else if (index + 1 < args.length) {
        value = args[++index];
      } else {
        throw DVCommandUsageError('Option --$key needs a value.');
      }
      _put(named, option, value);
    }
    call = _prepare(
      spec,
      positional: positional,
      named: named,
      line: DVCommandLine(arguments: List<String>.unmodifiable(args), given: named.keys.toSet()),
    );
  } on DVCommandUsageError catch (error) {
    err
      ..writeln(error.message)
      ..writeln()
      ..write(dvCommandUsage(spec, executable: executable));
    return 64;
  }
  if (beforeRun != null) await beforeRun(spec, args);
  return call.run();
}

DVCommandParameter? _option(DVCommandSpec spec, String optionName) {
  for (final DVCommandParameter parameter in spec.parameters) {
    if (parameter.positional || parameter.type == .host || parameter.type == .line) continue;
    if (parameter.optionName == optionName || parameter.aliases.contains(optionName)) return parameter;
  }
  return null;
}

DVCommandParameter? _abbreviated(DVCommandSpec spec, String letter) {
  for (final DVCommandParameter parameter in spec.parameters) {
    if (!parameter.positional && parameter.type != .host && parameter.type != .line && parameter.abbr == letter) return parameter;
  }
  return null;
}

/// Records [value] for [option] under its own name, whichever spelling the
/// line used; a list option collects repeats (and commas, unless it keeps
/// them).
void _put(Map<String, Object> named, DVCommandParameter option, String value) {
  if (option.type == .strings) {
    final List<String> values = (named[option.optionName] as List<String>?) ?? <String>[];
    values.addAll(option.splitCommas ? value.split(',') : <String>[value]);
    named[option.optionName] = values;
  } else {
    named[option.optionName] = value;
  }
}

/// Runs [spec] with values a host has already split off the command line:
/// [positional] in order, [named] by option name, each a `String` (a `bool`
/// for a flag, a `List<String>` for a list option). Values are converted to
/// their declared types and checked against the allowed values; an option
/// that is absent is not passed, so the signature's default applies.
///
/// Throws [DVCommandUsageError] for a missing, extra or ill-typed value.
Future<int> dvInvokeCommand(
  DVCommandSpec spec, {
  List<String> positional = const <String>[],
  Map<String, Object> named = const <String, Object>{},
  DVCommandLine? line,
}) =>
    _prepare(spec, positional: positional, named: named, line: line).run();

/// A command with its values converted, ready to call.
class const _DVPreparedCall(final DVCommandSpec spec, final List<Object?> positional, final Map<Symbol, Object?> named) {
  Future<int> run() async {
    Object? result = Function.apply(spec.function, positional, named);
    if (result is Future) result = await result;
    return result is int ? result : 0;
  }
}

_DVPreparedCall _prepare(
  DVCommandSpec spec, {
  required List<String> positional,
  required Map<String, Object> named,
  DVCommandLine? line,
}) {
  final List<DVCommandParameter> positionals = <DVCommandParameter>[
    for (final DVCommandParameter parameter in spec.parameters)
      if (parameter.positional) parameter,
  ];
  final bool takesRest = positionals.isNotEmpty && positionals.last.type == .strings;
  if (!takesRest && positional.length > positionals.length) {
    throw DVCommandUsageError('Unexpected argument "${positional[positionals.length]}".');
  }
  final List<Object?> positionalValues = <Object?>[];
  for (var index = 0; index < positionals.length; index++) {
    final DVCommandParameter parameter = positionals[index];
    if (parameter.type == .strings) {
      // The last positional: every argument left, possibly none.
      positionalValues.add(<String>[
        for (final String value in positional.skip(index)) _convert(parameter, value, '<${parameter.name}>') as String,
      ]);
      break;
    }
    if (index >= positional.length) {
      if (parameter.required) throw DVCommandUsageError('Missing argument <${parameter.name}>.');
      break;
    }
    positionalValues.add(_convert(parameter, positional[index], '<${parameter.name}>'));
  }
  final Map<Symbol, Object?> namedValues = <Symbol, Object?>{};
  for (final DVCommandParameter parameter in spec.parameters) {
    if (parameter.positional) continue;
    if (parameter.type == .line) {
      namedValues[Symbol(parameter.name)] =
          line ?? DVCommandLine(arguments: const <String>[], given: named.keys.toSet());
      continue;
    }
    final Object? raw = named[parameter.optionName];
    if (raw == null) {
      if (parameter.required) throw DVCommandUsageError('Missing option --${parameter.optionName}.');
      continue;
    }
    final String label = '--${parameter.optionName}';
    if (parameter.type == .host) {
      namedValues[Symbol(parameter.name)] = raw;
      continue;
    }
    namedValues[Symbol(parameter.name)] = switch (raw) {
      bool() => raw,
      List<Object?>() => <String>[for (final Object? value in raw) _convert(parameter, '$value', label) as String],
      _ => _convert(parameter, raw as String, label),
    };
  }
  for (final String key in named.keys) {
    final bool fromHost = spec.parameters
        .any((DVCommandParameter parameter) => parameter.type == .host && parameter.optionName == key);
    if (!fromHost && _option(spec, key) == null) throw DVCommandUsageError('Could not find an option named "--$key".');
  }
  return _DVPreparedCall(spec, positionalValues, namedValues);
}

Object _convert(DVCommandParameter parameter, String raw, String label) {
  final List<String>? allowed = parameter.allowedValues;
  if (allowed != null && !allowed.contains(raw)) {
    throw DVCommandUsageError('"$raw" is not an allowed value for option "$label".');
  }
  switch (parameter.type) {
    case .string:
    case .strings:
    case .host:
    case .line:
      return raw;
    case .integer:
      final int? value = int.tryParse(raw);
      if (value == null) throw DVCommandUsageError('$label expects an integer, got "$raw".');
      return value;
    case .decimal:
      final double? value = double.tryParse(raw);
      if (value == null) throw DVCommandUsageError('$label expects a number, got "$raw".');
      return value;
    case .flag:
      if (raw == 'true') return true;
      if (raw == 'false') return false;
      throw DVCommandUsageError('$label expects true or false, got "$raw".');
  }
}

/// A pure-Dart program's commands, set by its generated entry
/// (`lib/dartvel_client/main.g.dart`) before the application's own
/// `main`, which is `void main() => DV.run();`.
///
/// [args] are the process's arguments, which Dart hands only to a
/// `main(List<String>)`; [boot] the program's `@DVBoot` steps; [exit]
/// receives the status (the generated entry sets `exitCode`), so this
/// library stays free of `dart:io`.
class const DVCommandProgram({
  required final List<String> args,
  required final List<DVCommandSpec> commands,
  required final String executable,
  final String description = '',
  final List<DVCommandGroupSpec> groups = const <DVCommandGroupSpec>[],
  final List<DVBootStep> boot = const <DVBootStep>[],
  required final StringSink out,
  required final StringSink err,
  required final void Function(int status) exit,
});

DVCommandProgram? _program;

/// Called by the generated entry of a pure-Dart program.
void dvSetCommandProgram(DVCommandProgram program) => _program = program;

/// Lets a test set a different program, or none.
void dvResetCommandProgramForTest() => _program = null;

/// `DV.run()` in a pure-Dart program: boots for the command the arguments
/// name (`DVEntry.command(name)`, only the steps whose entries include
/// commands) and runs it, reporting its exit status. `--help`, `help` and a
/// usage error print and exit without booting.
Future<void> dvRunCommandProgram() async {
  final DVCommandProgram? program = _program;
  if (program == null) {
    throw StateError('DV.run() in a program with no pages runs its @DVCommand functions, and needs the '
        'entry `dartvel routes` generates: run dartvel routes, then compile lib/dartvel_client/main.g.dart '
        "(bin/<name>.dart can be `export 'package:<package>/dartvel_client/main.g.dart';`).");
  }
  final int status = await dvRunCommands(
    program.args,
    program.commands,
    executable: program.executable,
    description: program.description,
    groups: program.groups,
    out: program.out,
    err: program.err,
    beforeRun: (DVCommandSpec spec, List<String> args) =>
        dvRunBoot(program.boot, DVBoot(entry: DVEntry.command(spec.name), args: args)),
  );
  program.exit(status);
}

/// The text `--help` prints for [spec].
String dvCommandUsage(DVCommandSpec spec, {required String executable}) {
  final List<DVCommandParameter> positionals = <DVCommandParameter>[
    for (final DVCommandParameter parameter in spec.parameters)
      if (parameter.positional) parameter,
  ];
  final List<DVCommandParameter> options = <DVCommandParameter>[
    for (final DVCommandParameter parameter in spec.parameters)
      if (!parameter.positional && !parameter.hidden && parameter.type != .host && parameter.type != .line) parameter,
  ];
  final String invocation = spec.invocation ??
      <String>[
        executable,
        spec.name,
        for (final DVCommandParameter parameter in positionals)
          parameter.type == .strings
              ? '[<${parameter.name}>...]'
              : parameter.required
                  ? '<${parameter.name}>'
                  : '[<${parameter.name}>]',
        '[options]',
      ].join(' ');

  final List<(String, String)> argumentRows = <(String, String)>[
    for (final DVCommandParameter parameter in positionals)
      (
        '<${parameter.name}>',
        <String>[
          _typeName(parameter.type),
          if (parameter.required) 'required',
          if (parameter.defaultText != null) '(defaults to ${parameter.defaultText})',
        ].join(', '),
      ),
  ];
  final List<(String, String)> optionRows = <(String, String)>[
    for (final DVCommandParameter parameter in options)
      (
        '${parameter.abbr == null ? '' : '-${parameter.abbr}, '}${parameter.type == .flag
            ? (parameter.negatable ? '--[no-]${parameter.optionName}' : '--${parameter.optionName}')
            : '--${parameter.optionName} <${parameter.valueHelp ?? _typeName(parameter.type)}>'}',
        <String>[
          if (parameter.help != null) parameter.help!,
          if (parameter.allowedValues case final List<String> allowed) '[${allowed.join(', ')}]',
          <String>[
            if (parameter.required) 'required',
            if (parameter.defaultText != null) '(defaults to ${parameter.defaultText})',
          ].join(', '),
        ].where((String part) => part.isNotEmpty).join(' '),
      ),
    ('-h, --help', 'Print this usage information.'),
  ];
  var width = 0;
  for (final (String left, String _) in <(String, String)>[...argumentRows, ...optionRows]) {
    if (left.length > width) width = left.length;
  }
  String rows(List<(String, String)> list) => <String>[
        for (final (String left, String right) in list)
          right.isEmpty ? '  $left' : '  ${left.padRight(width)}  $right',
      ].join('\n');

  final StringBuffer buffer = StringBuffer()
    ..writeln(spec.description)
    ..writeln()
    ..writeln('Usage: $invocation');
  if (argumentRows.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('Arguments:')
      ..writeln(rows(argumentRows));
  }
  buffer
    ..writeln()
    ..writeln('Options:')
    ..writeln(rows(optionRows));
  return buffer.toString();
}

/// The text a bare invocation or `help` prints: every command, by name, a
/// group of subcommands once.
String dvCommandsUsage(
  List<DVCommandSpec> commands, {
  required String executable,
  String description = '',
  List<DVCommandGroupSpec> groups = const <DVCommandGroupSpec>[],
}) {
  final Map<String, String> rows = <String, String>{};
  for (final DVCommandSpec spec in commands) {
    if (spec.hidden) continue;
    final String word = spec.name.split(' ').first;
    if (word == spec.name) {
      rows[word] = spec.description;
    } else {
      rows.putIfAbsent(word, () => _groupDescription(word, commands, groups));
    }
  }
  final StringBuffer buffer = StringBuffer();
  if (description.isNotEmpty) {
    buffer
      ..writeln(description)
      ..writeln();
  }
  buffer
    ..writeln('Usage: $executable <command> [arguments]')
    ..writeln()
    ..writeln('Available commands:')
    ..write(_listing(rows))
    ..writeln()
    ..writeln('Run "$executable help <command>" for more information about a command.');
  return buffer.toString();
}

/// What `<executable> <group>` prints: the group's subcommands.
String dvCommandGroupUsage(
  String group,
  List<DVCommandSpec> commands, {
  required String executable,
  List<DVCommandGroupSpec> groups = const <DVCommandGroupSpec>[],
}) {
  final Map<String, String> rows = <String, String>{
    for (final DVCommandSpec spec in commands)
      if (spec.name.startsWith('$group ')) spec.name.substring(group.length + 1): spec.description,
  };
  return (StringBuffer()
        ..writeln(_groupDescription(group, commands, groups))
        ..writeln()
        ..writeln('Usage: $executable $group <subcommand> [arguments]')
        ..writeln()
        ..writeln('Available subcommands:')
        ..write(_listing(rows))
        ..writeln()
        ..writeln('Run "$executable help $group <subcommand>" for more information about a subcommand.'))
      .toString();
}

String _groupDescription(String group, List<DVCommandSpec> commands, List<DVCommandGroupSpec> groups) {
  for (final DVCommandGroupSpec spec in groups) {
    if (spec.name == group) return spec.description;
  }
  final List<String> children = <String>[
    for (final DVCommandSpec spec in commands)
      if (spec.name.startsWith('$group ')) spec.name.substring(group.length + 1),
  ]..sort();
  return 'Commands: ${children.join(', ')}';
}

String _listing(Map<String, String> rows) {
  final List<String> names = rows.keys.toList()..sort();
  var width = 0;
  for (final String name in names) {
    if (name.length > width) width = name.length;
  }
  return <String>[for (final String name in names) '  ${name.padRight(width)}  ${rows[name]}\n'].join();
}

String _typeName(DVCommandValueType type) => switch (type) {
      .string => 'string',
      .integer => 'integer',
      .decimal => 'number',
      .flag => 'flag',
      .strings => 'string,...',
      .host || .line => 'value',
    };
