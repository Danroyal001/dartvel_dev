import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_core/framework.dart';

/// A generated `@DVCommand` registered in the CLI's `args` runner.
///
/// The CLI moves onto `@DVCommand` one command at a time, so a moved command
/// has to sit beside the hand-written ones and look exactly as it did:
/// the same name, description, options and `dartvel help <command>` text.
/// `args` parses the line; the values go to dartvel_core's invoker, which
/// converts them to the declared types and calls the generated function.
class DVCommandAdapter extends Command<void> {
  DVCommandAdapter(this.spec) {
    for (final DVCommandParameter parameter in spec.parameters) {
      if (parameter.positional) continue;
      if (parameter.type == .flag) {
        argParser.addFlag(parameter.optionName, defaultsTo: null);
      } else {
        argParser.addOption(
          parameter.optionName,
          valueHelp: parameter.type.name,
          mandatory: parameter.required,
          help: parameter.defaultText == null ? null : '(defaults to ${parameter.defaultText})',
        );
      }
    }
  }

  /// The generated command this runs.
  final DVCommandSpec spec;

  @override
  String get name => spec.name;

  @override
  String get description => spec.description;

  @override
  String get invocation {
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
