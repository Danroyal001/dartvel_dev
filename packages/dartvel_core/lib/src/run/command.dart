/// The runtime a generated `commands.g.dart` dispatches `@DVCommand`
/// functions through.
///
/// Its own parser rather than `package:args`: core gains no dependency, so a
/// project's generated commands need nothing it does not already have. It
/// writes to the sinks it is given and imports no `dart:io`, so it stays
/// usable wherever core is.
library;

import 'dart:async';

/// What a command parameter holds.
enum DVCommandValueType { string, integer, decimal, flag }

/// One parameter of a command, as the generator read it off the signature.
///
/// [name] is the Dart parameter name; the option a named parameter becomes is
/// its kebab-case form (`dryRun` is `--dry-run`). [defaultText] is the default
/// as written, shown in help only: the function's own default is what applies,
/// because an omitted value is never passed.
class const DVCommandParameter({
  required final String name,
  required final DVCommandValueType type,
  final bool positional = false,
  final bool required = false,
  final String? defaultText,
}) {
  /// The option a named parameter is given as, without the dashes.
  String get optionName => dvCommandKebabCase(name);
}

/// A command the generator found: its name, help and the function it runs.
///
/// [function] is called with `Function.apply`, positional values in order
/// and named values by symbol, each already converted to its declared type.
class const DVCommandSpec({
  required final String name,
  required final String description,
  required final Function function,
  final List<DVCommandParameter> parameters = const <DVCommandParameter>[],
});

/// A command line the command cannot run with. Exit status 64 (EX_USAGE).
class DVCommandUsageError implements Exception {
  DVCommandUsageError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// `dryRun` as `dry-run`, `_backfillVectors` as `backfill-vectors`.
String dvCommandKebabCase(String name) {
  final String bare = name.replaceFirst(RegExp(r'^_+'), '');
  return bare.replaceAllMapped(RegExp(r'(?<=[a-z0-9])([A-Z])'), (Match m) => '-${m.group(1)}').toLowerCase();
}

/// Dispatches [args] to one of [commands]: `<command> [arguments]`, `help`,
/// `help <command>` and no arguments at all, which lists the commands.
/// Returns the exit status.
Future<int> dvRunCommands(
  List<String> args,
  List<DVCommandSpec> commands, {
  required String executable,
  String description = '',
  required StringSink out,
  required StringSink err,
}) async {
  final String overview = dvCommandsUsage(commands, executable: executable, description: description);
  if (args.isEmpty || args.first == '--help' || args.first == '-h' || (args.first == 'help' && args.length == 1)) {
    out.write(overview);
    return 0;
  }
  final bool asksForHelp = args.first == 'help';
  final String wanted = asksForHelp ? args[1] : args.first;
  DVCommandSpec? spec;
  for (final DVCommandSpec candidate in commands) {
    if (candidate.name == wanted) spec = candidate;
  }
  if (spec == null) {
    err
      ..writeln('Could not find a command named "$wanted".')
      ..writeln()
      ..write(overview);
    return 64;
  }
  if (asksForHelp) {
    out.write(dvCommandUsage(spec, executable: executable));
    return 0;
  }
  return dvRunCommand(spec, args.sublist(1), executable: executable, out: out, err: err);
}

/// Parses [args] against [spec] and runs it. `-h`/`--help` prints its usage.
Future<int> dvRunCommand(
  DVCommandSpec spec,
  List<String> args, {
  required String executable,
  required StringSink out,
  required StringSink err,
}) async {
  final List<String> positional = <String>[];
  final Map<String, Object> named = <String, Object>{};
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
        throw DVCommandUsageError('Could not find an option named "$arg".');
      }
      final int equals = arg.indexOf('=');
      final String key = equals < 0 ? arg.substring(2) : arg.substring(2, equals);
      final String? inlineValue = equals < 0 ? null : arg.substring(equals + 1);
      final DVCommandParameter? option = _option(spec, key);
      if (option != null && option.type == .flag) {
        if (inlineValue != null) throw DVCommandUsageError('Flag --$key does not take a value.');
        named[key] = true;
        continue;
      }
      if (option == null) {
        final DVCommandParameter? negated = key.startsWith('no-') ? _option(spec, key.substring(3)) : null;
        if (negated != null && negated.type == .flag && inlineValue == null) {
          named[negated.optionName] = false;
          continue;
        }
        throw DVCommandUsageError('Could not find an option named "--$key".');
      }
      if (inlineValue != null) {
        named[key] = inlineValue;
      } else if (index + 1 < args.length) {
        named[key] = args[++index];
      } else {
        throw DVCommandUsageError('Option --$key needs a value.');
      }
    }
    return await dvInvokeCommand(spec, positional: positional, named: named);
  } on DVCommandUsageError catch (error) {
    err
      ..writeln(error.message)
      ..writeln()
      ..write(dvCommandUsage(spec, executable: executable));
    return 64;
  }
}

DVCommandParameter? _option(DVCommandSpec spec, String optionName) {
  for (final DVCommandParameter parameter in spec.parameters) {
    if (!parameter.positional && parameter.optionName == optionName) return parameter;
  }
  return null;
}

/// Runs [spec] with values a host has already split off the command line:
/// [positional] in order, [named] by option name, each a `String` (or a
/// `bool` for a flag). Values are converted to their declared types; an
/// option that is absent is not passed, so the signature's default applies.
///
/// Throws [DVCommandUsageError] for a missing, extra or ill-typed value.
Future<int> dvInvokeCommand(
  DVCommandSpec spec, {
  List<String> positional = const <String>[],
  Map<String, Object> named = const <String, Object>{},
}) async {
  final List<DVCommandParameter> positionals = <DVCommandParameter>[
    for (final DVCommandParameter parameter in spec.parameters)
      if (parameter.positional) parameter,
  ];
  if (positional.length > positionals.length) {
    throw DVCommandUsageError('Unexpected argument "${positional[positionals.length]}".');
  }
  final List<Object?> positionalValues = <Object?>[];
  for (var index = 0; index < positionals.length; index++) {
    final DVCommandParameter parameter = positionals[index];
    if (index >= positional.length) {
      if (parameter.required) throw DVCommandUsageError('Missing argument <${parameter.name}>.');
      break;
    }
    positionalValues.add(_convert(parameter, positional[index], '<${parameter.name}>'));
  }
  final Map<Symbol, Object?> namedValues = <Symbol, Object?>{};
  for (final DVCommandParameter parameter in spec.parameters) {
    if (parameter.positional) continue;
    final Object? raw = named[parameter.optionName];
    if (raw == null) {
      if (parameter.required) throw DVCommandUsageError('Missing option --${parameter.optionName}.');
      continue;
    }
    namedValues[Symbol(parameter.name)] =
        raw is bool ? raw : _convert(parameter, raw as String, '--${parameter.optionName}');
  }
  for (final String key in named.keys) {
    if (_option(spec, key) == null) throw DVCommandUsageError('Could not find an option named "--$key".');
  }
  Object? result = Function.apply(spec.function, positionalValues, namedValues);
  if (result is Future) result = await result;
  return result is int ? result : 0;
}

Object _convert(DVCommandParameter parameter, String raw, String label) {
  switch (parameter.type) {
    case .string:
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

/// The text `--help` prints for [spec].
String dvCommandUsage(DVCommandSpec spec, {required String executable}) {
  final List<DVCommandParameter> positionals = <DVCommandParameter>[
    for (final DVCommandParameter parameter in spec.parameters)
      if (parameter.positional) parameter,
  ];
  final List<DVCommandParameter> options = <DVCommandParameter>[
    for (final DVCommandParameter parameter in spec.parameters)
      if (!parameter.positional) parameter,
  ];
  final String invocation = <String>[
    executable,
    spec.name,
    for (final DVCommandParameter parameter in positionals)
      parameter.required ? '<${parameter.name}>' : '[<${parameter.name}>]',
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
        parameter.type == .flag
            ? '--[no-]${parameter.optionName}'
            : '--${parameter.optionName} <${_typeName(parameter.type)}>',
        <String>[
          if (parameter.required) 'required',
          if (parameter.defaultText != null) '(defaults to ${parameter.defaultText})',
        ].join(', '),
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

/// The text a bare invocation or `help` prints: every command, by name.
String dvCommandsUsage(List<DVCommandSpec> commands, {required String executable, String description = ''}) {
  final List<DVCommandSpec> sorted = <DVCommandSpec>[...commands]
    ..sort((DVCommandSpec a, DVCommandSpec b) => a.name.compareTo(b.name));
  var width = 0;
  for (final DVCommandSpec spec in sorted) {
    if (spec.name.length > width) width = spec.name.length;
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
    ..writeln('Available commands:');
  for (final DVCommandSpec spec in sorted) {
    buffer.writeln('  ${spec.name.padRight(width)}  ${spec.description}');
  }
  buffer
    ..writeln()
    ..writeln('Run "$executable help <command>" for more information about a command.');
  return buffer.toString();
}

String _typeName(DVCommandValueType type) => switch (type) {
      .string => 'string',
      .integer => 'integer',
      .decimal => 'number',
      .flag => 'flag',
    };
