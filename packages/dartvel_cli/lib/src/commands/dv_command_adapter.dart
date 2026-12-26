import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_core/framework.dart';

import '../../dartvel_client/commands.g.dart' show dartvelCommandGroups, dartvelCommands;

/// A command the CLI declares with @DVCommand, from the table `dartvel routes`
/// generated over this package (lib/dartvel_client/commands.g.dart).
DVCommandSpec dvGeneratedCommand(String name) =>
    dartvelCommands.firstWhere((DVCommandSpec command) => command.name == name);

/// A generated `@DVCommand` registered in the CLI's `args` runner.
///
/// The CLI moves onto `@DVCommand` one command at a time, so a moved command
/// has to sit beside the hand-written ones and look exactly as it did:
/// the same name, description, options and `dartvel help <command>` text.
/// `args` parses the line; the values go to dartvel_core's invoker, which
/// converts them to the declared types and calls the generated function.
///
/// [presets] are option values a host supplies without the command line
/// (a test's project directory, say): used when the option was not given.
class DVCommandAdapter extends Command<void> {
  DVCommandAdapter(this.spec, {this.presets = const <String, Object>{}}) {
    for (final DVCommandParameter parameter in spec.parameters) {
      if (parameter.positional) continue;
      final Object? defaultValue = parameter.defaultValue;
      switch (parameter.type) {
        case .flag:
          argParser.addFlag(
            parameter.optionName,
            abbr: parameter.abbr,
            aliases: parameter.aliases,
            help: parameter.help,
            defaultsTo: defaultValue is bool ? defaultValue : null,
            negatable: parameter.negatable,
            hide: parameter.hidden,
          );
        case .strings:
          argParser.addMultiOption(
            parameter.optionName,
            abbr: parameter.abbr,
            aliases: parameter.aliases,
            help: parameter.help,
            valueHelp: parameter.valueHelp,
            allowed: parameter.allowedValues,
            allowedHelp: parameter.allowedHelp,
            defaultsTo: defaultValue is List ? <String>[for (final Object? value in defaultValue) '$value'] : null,
            splitCommas: parameter.splitCommas,
            hide: parameter.hidden,
          );
        case .host || .line:
          // Supplied by the host through [presets], or the line itself in
          // [run]; never an option.
          break;
        case .string || .integer || .decimal:
          argParser.addOption(
            parameter.optionName,
            abbr: parameter.abbr,
            aliases: parameter.aliases,
            help: parameter.help,
            valueHelp: parameter.valueHelp,
            allowed: parameter.allowedValues,
            allowedHelp: parameter.allowedHelp,
            defaultsTo: defaultValue?.toString(),
            mandatory: parameter.required,
            hide: parameter.hidden,
          );
      }
    }
  }

  /// The generated command this runs.
  final DVCommandSpec spec;

  /// Values for options the command line left out.
  final Map<String, Object> presets;

  /// The last word: `flags list` is `list` under the `flags` group.
  @override
  String get name => spec.name.split(' ').last;

  @override
  String get description => spec.description;

  @override
  List<String> get aliases => spec.aliases;

  @override
  bool get hidden => spec.hidden;

  @override
  String get invocation {
    if (spec.invocation case final String written) return written;
    final List<DVCommandParameter> positionals = <DVCommandParameter>[
      for (final DVCommandParameter parameter in spec.parameters)
        if (parameter.positional) parameter,
    ];
    if (positionals.isEmpty) return super.invocation;
    return <String>[
      runner?.executableName ?? 'dartvel',
      name,
      for (final DVCommandParameter parameter in positionals)
        parameter.required ? '<${parameter.name}>' : '[<${parameter.name}>]',
      '[arguments]',
    ].join(' ');
  }

  @override
  Future<void> run() async {
    final results = argResults!;
    final Map<String, Object> named = <String, Object>{
      ...presets,
      for (final String option in results.options)
        if (option != 'help' && results.wasParsed(option)) option: results[option] as Object,
    };
    // args checks a mandatory option when its value is read, and the hand-
    // written commands read theirs first: a missing one failed with this
    // ArgumentError (exit 1), not a usage error.
    for (final DVCommandParameter parameter in spec.parameters) {
      if (!parameter.positional && parameter.required && parameter.type != .host && parameter.type != .line &&
          !results.wasParsed(parameter.optionName) && !presets.containsKey(parameter.optionName)) {
        throw ArgumentError('Option ${parameter.optionName} is mandatory.');
      }
    }
    // An args command with no arguments of its own ignored any it was given;
    // a moved one does the same, so `dartvel doctor stray` still runs.
    final bool takesPositionals = spec.parameters.any((DVCommandParameter parameter) => parameter.positional);
    try {
      final int status = await dvInvokeCommand(
        spec,
        positional: takesPositionals ? results.rest : const <String>[],
        named: named,
        line: DVCommandLine(
          arguments: results.arguments,
          given: <String>{
            for (final String option in results.options)
              if (option != 'help' && results.wasParsed(option)) option,
          },
        ),
      );
      if (status != 0) exitCode = status;
    } on DVCommandUsageError catch (error) {
      if (error.usage case final String usage) throw UsageException(error.message, usage);
      // `Command.usage` starts with the description; usageException() leaves
      // it out. The hand-written commands used both.
      if (error.withDescription) throw UsageException(error.message, usage);
      usageException(error.message);
    }
  }
}

/// A `@DVCommand.group` and its generated subcommands, as an `args` command
/// with subcommands: `dartvel flags` lists them, `dartvel flags list` runs
/// one, and `dartvel help flags` reads as it did when they were hand-written.
///
/// [presets] are handed to every subcommand: values the host supplies, such
/// as a test's project directory, for each `fromHost` parameter that names
/// them.
class DVCommandGroupAdapter extends Command<void> {
  DVCommandGroupAdapter(
    this.name,
    this.description,
    Iterable<DVCommandSpec> commands, {
    Map<String, Object> presets = const <String, Object>{},
  }) {
    for (final DVCommandSpec command in commands) {
      addSubcommand(DVCommandAdapter(command, presets: <String, Object>{
        for (final MapEntry<String, Object> preset in presets.entries)
          if (command.parameters.any((DVCommandParameter parameter) =>
              parameter.type == .host && parameter.optionName == preset.key))
            preset.key: preset.value,
      }));
    }
  }

  /// The group [name] from the table `dartvel routes` generated over this
  /// package: its description and every `<name> <subcommand>`.
  ///
  /// Generative, so a group the CLI names as a class (`PushCommand`) can
  /// extend it.
  DVCommandGroupAdapter.generated(String name, {Map<String, Object> presets = const <String, Object>{}})
      : this(
          name,
          dartvelCommandGroups.firstWhere((DVCommandGroupSpec group) => group.name == name).description,
          dartvelCommands.where((DVCommandSpec command) => command.name.startsWith('$name ')),
          presets: presets,
        );

  @override
  final String name;

  @override
  final String description;
}
