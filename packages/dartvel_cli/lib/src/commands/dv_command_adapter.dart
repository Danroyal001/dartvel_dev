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
      final String? help = parameter.help ??
          (parameter.defaultText == null || parameter.type == .flag || parameter.type == .strings
              ? null
              : '(defaults to ${parameter.defaultText})');
      switch (parameter.type) {
        case .flag:
          argParser.addFlag(
            parameter.optionName,
            help: help,
            defaultsTo: parameter.negatable ? null : false,
            negatable: parameter.negatable,
            hide: parameter.hidden,
          );
        case .strings:
          argParser.addMultiOption(
            parameter.optionName,
            help: help,
            allowed: parameter.allowedValues,
            hide: parameter.hidden,
          );
        case .host:
          // Supplied by the host through [presets], never the command line.
          break;
        case .string || .integer || .decimal:
          argParser.addOption(
            parameter.optionName,
            help: help,
            allowed: parameter.allowedValues,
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
    try {
      final int status = await dvInvokeCommand(spec, positional: results.rest, named: named);
      if (status != 0) exitCode = status;
    } on DVCommandUsageError catch (error) {
      usageException(error.message);
    }
  }
}

/// A `@DVCommand.group` and its generated subcommands, as an `args` command
/// with subcommands: `dartvel flags` lists them, `dartvel flags list` runs
/// one, and `dartvel help flags` reads as it did when they were hand-written.
class DVCommandGroupAdapter extends Command<void> {
  DVCommandGroupAdapter(this.name, this.description, Iterable<DVCommandSpec> commands) {
    for (final DVCommandSpec command in commands) {
      addSubcommand(DVCommandAdapter(command));
    }
  }

  /// The group [name] from the table `dartvel routes` generated over this
  /// package: its description and every `<name> <subcommand>`.
  factory DVCommandGroupAdapter.generated(String name) => DVCommandGroupAdapter(
        name,
        dartvelCommandGroups.firstWhere((DVCommandGroupSpec group) => group.name == name).description,
        dartvelCommands.where((DVCommandSpec command) => command.name.startsWith('$name ')),
      );

  @override
  final String name;

  @override
  final String description;
}
