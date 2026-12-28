/// `@DVCommand` functions, lowered into `lib/dartvel_client/commands.g.dart`.
///
/// Each private annotated function becomes a command: its body is copied
/// into the generated library (its file's public names reached through an
/// aliased import, its file's imports carried), and a `DVCommandSpec` table
/// describes the arguments read off its signature. `dartvelRunCommand(args)`
/// dispatches against the table through dartvel_core's command runtime.
///
/// The signature is read with the analyzer's parser rather than patterns:
/// parameters, defaults and bodies are exactly what the compiler sees.
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:dartvel_core/framework.dart' show dvCommandKebabCase;
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'client_generator.dart' show ClientGenerator, DVBootHook;
import 'job_generator.dart' show JobGenerator;
import 'symbol_qualifier.dart';

/// One discovered command, ready to render.
class _Command {
  _Command({
    required this.name,
    required this.description,
    required this.functionName,
    required this.source,
    required this.parameters,
    this.invocation,
    this.aliases = const <String>[],
    this.hidden = false,
  });

  /// Other names the command answers to.
  final List<String> aliases;

  /// Whether the command runs but is left out of the command list.
  final bool hidden;

  final String name;
  final String description;
  final String? invocation;

  /// The lowered function's name in the generated library.
  final String functionName;

  /// The lowered declaration: return type, parameters and body.
  final String source;
  final List<String> parameters;
}

class CommandGenerator {
  /// The generated library's path inside [root].
  static String outputPath(String root) =>
      p.join(root, 'lib', 'dartvel_client', 'commands.g.dart');

  /// Whether [root] declares any `@DVCommand`.
  static bool hasCommands(String root) =>
      _files(root).any((File file) => file.readAsStringSync().contains('@DVCommand'));

  /// Writes `commands.g.dart`, or removes it when no command is declared (a
  /// table left behind by a removed command would keep dispatching it).
  ///
  /// With [entry] (a pure-Dart project), also writes
  /// `lib/dartvel_client/main.g.dart` when the project has a lib/main.dart:
  /// it hands the process's arguments, the commands and the command entry's
  /// boot steps to `DV.run()`, then calls that main.
  static Future<void> generate({required String root, required String pkgName, bool entry = false}) async {
    final String? rendered = render(root: root, pkgName: pkgName);
    final File output = File(outputPath(root));
    if (rendered == null) {
      if (output.existsSync()) output.deleteSync();
      return;
    }
    _write(output, rendered);
    if (entry && File(p.join(root, 'lib', 'main.dart')).existsSync()) {
      _write(File(entryPath(root)), renderEntry(root: root, pkgName: pkgName));
    }
  }

  /// The pure-Dart program entry's path inside [root].
  static String entryPath(String root) => p.join(root, 'lib', 'dartvel_client', 'main.g.dart');

  /// The entry a pure-Dart program is compiled from: `bin/<name>.dart` can be
  /// `export 'package:<package>/dartvel_client/main.g.dart';`.
  static String renderEntry({required String root, required String pkgName}) {
    final bool boots = _commandBootHooks(root, pkgName).isNotEmpty;
    return '''
// GENERATED – do not edit. `dartvel routes` writes this for a program with no pages.
//
// Keeps this process's arguments for DV.run(), which takes nothing, with the
// program's @DVCommand table and the @DVBoot steps of a command entry, then
// calls the program's own main.
import 'dart:io' as dv_io;

import 'package:dartvel_core/framework.dart' as dv_framework;
import 'package:$pkgName/dartvel_client/commands.g.dart' as dv_commands;
import 'package:$pkgName/main.dart' as app;

void main(List<String> args) {
  dv_framework.dvSetCommandProgram(dv_framework.DVCommandProgram(
    args: args,
    commands: dv_commands.dartvelCommands,
    groups: dv_commands.dartvelCommandGroups,
    executable: '${_escape(_executable(root, pkgName))}',
${boots ? '    boot: dv_commands.dartvelCommandBoot,\n' : ''}    out: dv_io.stdout,
    err: dv_io.stderr,
    exit: (int status) => dv_io.exitCode = status,
  ));
  app.main();
}
''';
  }

  static void _write(File output, String text) {
    output.parent.createSync(recursive: true);
    if (!output.existsSync() || output.readAsStringSync() != text) {
      output.writeAsStringSync(text);
    }
  }

  /// The `@DVBoot` steps a command entry runs: those whose entries include
  /// commands and whose file a pure-Dart process can load. One that names the
  /// command entry from a file importing Flutter is refused.
  static List<DVBootHook> _commandBootHooks(String root, String pkgName) {
    final List<DVBootHook> hooks = <DVBootHook>[];
    for (final DVBootHook hook in ClientGenerator.bootHooks(root: root, pkgName: pkgName, aliasPrefix: 'boot')) {
      if (hook.uiBound) {
        if (hook.entries.contains('command')) {
          throw StateError('DV-RUN-008: the @DVBoot function in ${hook.rel} names the command entry, but its file '
              'imports Flutter, which a command cannot load. Move it to a file that imports only package:dartvel_core.');
        }
        continue;
      }
      if (hook.runsIn('command')) hooks.add(hook);
    }
    return hooks;
  }

  /// The generated library for [root], or null when it declares no command.
  ///
  /// Throws [StateError] naming the file for an input it cannot generate.
  static String? render({required String root, required String pkgName}) {
    final Set<String> imports = <String>{};
    final List<_Command> commands = <_Command>[];
    final Map<String, String> groups = <String, String>{};
    var fileIndex = 0;
    for (final File file in _files(root)) {
      final String source = file.readAsStringSync();
      if (!source.contains('@DVCommand')) continue;
      final String rel = p.relative(file.path, from: root).replaceAll('\\', '/');
      final String alias = 'command_source$fileIndex';
      final int before = commands.length;
      _collect(source: source, root: root, rel: rel, pkgName: pkgName, alias: alias, imports: imports, into: commands, groups: groups);
      if (commands.length > before) {
        imports.add("import 'package:$pkgName/${rel.substring('lib/'.length)}' as $alias;");
        fileIndex++;
      }
    }
    if (commands.isEmpty) return null;

    final Map<String, int> seen = <String, int>{};
    for (final _Command command in commands) {
      if (seen.containsKey(command.name)) {
        throw StateError('Two @DVCommand functions are named "${command.name}". Give one a different name: @DVCommand(name: ...).');
      }
      seen[command.name] = 1;
    }

    final List<DVBootHook> boot = _commandBootHooks(root, pkgName);
    if (boot.isNotEmpty) {
      imports
        ..add("import 'package:dartvel_core/dartvel.dart' as core;")
        ..add("import 'package:dartvel_core/framework.dart' as framework;");
      for (final DVBootHook hook in boot) {
        imports.addAll(hook.imports);
      }
    }
    final List<String> sortedImports = imports.toList()..sort();
    final StringBuffer out = StringBuffer()
      ..writeln('// GENERATED – do not edit. `dartvel routes` writes this from the @DVCommand functions in lib/.')
      ..writeln('// ignore_for_file: unused_import, unused_shown_name, prefer_final_locals, avoid_print')
      ..writeln("import 'dart:io' as dv_io;")
      ..writeln()
      ..writeln("import 'package:dartvel_core/framework.dart' as dv_framework;")
      ..writeln(sortedImports.join('\n'))
      ..writeln();
    for (final _Command command in commands) {
      out
        ..writeln(command.source)
        ..writeln();
    }
    final List<String> groupNames = groups.keys.toList()..sort();
    out
      ..writeln('/// The groups of subcommands this project declares with @DVCommand.group.')
      ..writeln('const List<dv_framework.DVCommandGroupSpec> dartvelCommandGroups = <dv_framework.DVCommandGroupSpec>[');
    for (final String group in groupNames) {
      out.writeln("  dv_framework.DVCommandGroupSpec(name: '${_escape(group)}', description: '${_escape(groups[group]!)}'),");
    }
    out
      ..writeln('];')
      ..writeln();
    out.writeln('/// Every command this project declares, in path then declaration order.');
    out.writeln('const List<dv_framework.DVCommandSpec> dartvelCommands = <dv_framework.DVCommandSpec>[');
    for (final _Command command in commands) {
      out
        ..writeln('  dv_framework.DVCommandSpec(')
        ..writeln("    name: '${_escape(command.name)}',")
        ..writeln("    description: '${_escape(command.description)}',")
        ..writeln('    function: ${command.functionName},');
      if (command.invocation != null) out.writeln("    invocation: '${_escape(command.invocation!)}',");
      if (command.aliases.isNotEmpty) {
        out.writeln("    aliases: <String>[${command.aliases.map((String alias) => "'${_escape(alias)}'").join(', ')}],");
      }
      if (command.hidden) out.writeln('    hidden: true,');
      if (command.parameters.isNotEmpty) {
        out.writeln('    parameters: <dv_framework.DVCommandParameter>[');
        for (final String parameter in command.parameters) {
          out.writeln('      $parameter,');
        }
        out.writeln('    ],');
      }
      out.writeln('  ),');
    }
    out
      ..writeln('];')
      ..writeln();
    if (boot.isNotEmpty) {
      out
        ..writeln('/// The @DVBoot steps a command entry runs, in path then declaration order.')
        ..writeln('final List<framework.DVBootStep> dartvelCommandBoot = <framework.DVBootStep>[')
        ..writeln(<String>[for (final DVBootHook hook in boot) '  ${hook.step},'].join('\n'))
        ..writeln('];')
        ..writeln();
    }
    out
      ..writeln('/// Runs the command [args] names and returns its exit status.')
      ..writeln('Future<int> dartvelRunCommand(List<String> args) => dv_framework.dvRunCommands(')
      ..writeln('      args,')
      ..writeln('      dartvelCommands,')
      ..writeln('      groups: dartvelCommandGroups,')
      ..writeln("      executable: '${_escape(_executable(root, pkgName))}',")
      ..writeln('      out: dv_io.stdout,')
      ..writeln('      err: dv_io.stderr,')
      ..writeln('    );');
    return out.toString();
  }

  static void _collect({
    required String source,
    required String root,
    required String rel,
    required String pkgName,
    required String alias,
    required Set<String> imports,
    required List<_Command> into,
    required Map<String, String> groups,
  }) {
    final CompilationUnit unit = parseString(content: source, path: rel, throwIfDiagnostics: false).unit;
    final Set<String> publicSymbols = <String>{};
    final Set<String> privateSymbols = <String>{};
    for (final CompilationUnitMember member in unit.declarations) {
      for (final String name in _declaredNames(member)) {
        (name.startsWith('_') ? privateSymbols : publicSymbols).add(name);
      }
    }

    final List<FunctionDeclaration> annotated = <FunctionDeclaration>[
      for (final CompilationUnitMember member in unit.declarations)
        if (member is FunctionDeclaration && member.metadata.any(_isCommandAnnotation)) member,
    ];
    for (final LibraryDirective library in unit.directives.whereType<LibraryDirective>()) {
      for (final Annotation annotation in library.metadata) {
        if (!_isCommandAnnotation(annotation, 'group')) continue;
        final String? groupName = _stringArgument(annotation, 'name');
        final String? groupDescription = _stringArgument(annotation, 'description');
        if (groupName == null || groupDescription == null) {
          throw StateError('$rel: @DVCommand.group needs name: and description: as string literals.');
        }
        if (groups.containsKey(groupName)) {
          throw StateError('$rel: the command group "$groupName" is declared twice. Declare it on one library.');
        }
        groups[groupName] = groupDescription;
      }
    }
    if (annotated.isEmpty) return;

    // Followed through every import and export of the project's own files,
    // so a helper that imports Flutter is found wherever it is.
    final String? reached = _flutterReachedFrom(p.join(root, rel), root: root, pkgName: pkgName, seen: <String>{});
    if (reached != null) {
      throw StateError('$rel: @DVCommand functions are pure Dart, and this file reaches Flutter through $reached. '
          'Move the command to a file that does not reach Flutter.');
    }
    for (final ImportDirective directive in unit.directives.whereType<ImportDirective>()) {
      final String? uri = directive.uri.stringValue;
      if (uri == null) continue;
      final String text = source.substring(directive.importKeyword.offset, directive.end);
      if (uri.contains(':')) {
        imports.add(text);
      } else {
        final String resolved = p.posix.normalize(p.posix.join(p.posix.dirname(rel), uri));
        if (!resolved.startsWith('lib/')) {
          throw StateError('$rel: the import $uri leaves lib/, so a generated command cannot reach it.');
        }
        final String packageUri = 'package:$pkgName/${resolved.substring('lib/'.length)}';
        imports.add(text.replaceFirst(source.substring(directive.uri.offset, directive.uri.end), "'$packageUri'"));
      }
    }

    for (final FunctionDeclaration function in annotated) {
      final String declared = function.name.lexeme;
      if (!declared.startsWith('_')) {
        throw StateError('$rel: @DVCommand input $declared must be private. Rename it to _$declared; '
            'the command is generated from it.');
      }
      final Annotation annotation = function.metadata.firstWhere(_isCommandAnnotation);
      final String? description = _stringArgument(annotation, 'description');
      if (description == null) {
        throw StateError('$rel: @DVCommand on $declared needs description: as a string literal.');
      }
      final String name = _stringArgument(annotation, 'name') ?? dvCommandKebabCase(declared);
      final FormalParameterList? parameterList = function.functionExpression.parameters;
      if (parameterList == null) {
        throw StateError('$rel: @DVCommand needs a function, and $declared is a getter.');
      }
      final FunctionBody body = function.functionExpression.body;
      if (body is EmptyFunctionBody) {
        throw StateError('$rel: @DVCommand function $declared has no body.');
      }

      final String? returnType = function.returnType?.toSource();
      const Set<String> allowedReturns = <String>{'void', 'Future<void>', 'int', 'Future<int>'};
      if (returnType != null && !allowedReturns.contains(returnType)) {
        throw StateError('$rel: @DVCommand function $declared returns $returnType. '
            'A command returns void, Future<void>, int or Future<int> (the exit status).');
      }

      final List<String> parameters = <String>[];
      final Set<String> parameterNames = <String>{};
      for (final FormalParameter parameter in parameterList.parameters) {
        final String? parameterName = parameter.name?.lexeme;
        if (parameterName == null) continue;
        parameterNames.add(parameterName);
        final String? type = parameter.type?.toSource();
        final bool fromHost = _fromHost(parameter);
        if (fromHost && (parameter.isPositional || parameter.isRequired)) {
          throw StateError('$rel: @DVCommand $declared parameter $parameterName is @DVCommand.option(fromHost: true), '
              'a value the host may leave out, so it must be named and optional.');
        }
        if ((type == 'DVCommandLine' || type == 'DVCommandLine?') && !parameter.isNamed) {
          throw StateError('$rel: @DVCommand $declared parameter $parameterName is a positional DVCommandLine; '
              'the line is supplied, never typed, so take it named: {DVCommandLine? $parameterName}.');
        }
        final String? valueType = fromHost ? 'host' : switch (type) {
          'DVCommandLine' || 'DVCommandLine?' => 'line',
          'String' || 'String?' => 'string',
          'int' || 'int?' => 'integer',
          'double' || 'double?' => 'decimal',
          'bool' || 'bool?' => 'flag',
          'List<String>' || 'List<String>?' => 'strings',
          _ => null,
        };
        if (valueType == null) {
          throw StateError('$rel: @DVCommand $declared parameter $parameterName is '
              '${type ?? 'untyped'}; a command parameter is String, int, double or bool, '
              'or a List<String> (named: an option given any number of times; the last positional: the rest).');
        }
        if (valueType == 'strings' && parameter.isPositional && parameter != parameterList.parameters.where((FormalParameter p) => p.isPositional).last) {
          throw StateError('$rel: @DVCommand $declared parameter $parameterName is a positional List<String>, which takes '
              'every argument left, so it must be the last positional parameter.');
        }
        if (valueType == 'flag' && !parameter.isNamed) {
          throw StateError('$rel: @DVCommand $declared parameter $parameterName is a positional bool, which has no '
              'spelling on a command line. Make it named: {bool $parameterName = false} is --$parameterName.');
        }
        final String? defaultText = parameter.defaultClause?.value.toSource();
        final List<String> optionFields = _optionFields(
          parameter,
          rel: rel,
          declared: declared,
          alias: alias,
          qualify: publicSymbols,
          valueType: valueType,
        );
        parameters.add('${<String>[
          "dv_framework.DVCommandParameter(name: '$parameterName'",
          'type: .$valueType',
          if (parameter.isPositional) 'positional: true',
          if (parameter.isRequired) 'required: true',
          if (defaultText != null) "defaultText: '${_escape(defaultText)}'",
          if (_literalValue(parameter.defaultClause?.value) case final String value) 'defaultValue: $value',
          ...optionFields,
        ].join(', ')})');
      }

      // A private name of the source file cannot be reached from the
      // generated library, so a body using one is refused naming it.
      final Set<String> privateUsed = <String>{};
      Token? previous;
      for (Token? token = parameterList.beginToken; token != null && token != body.endToken.next; token = token.next) {
        final bool member = previous != null && (previous.lexeme == '.' || previous.lexeme == '?.');
        if (token.type == TokenType.IDENTIFIER && !member && privateSymbols.contains(token.lexeme) && token.lexeme != declared) {
          privateUsed.add(token.lexeme);
        }
        previous = token;
      }
      if (privateUsed.isNotEmpty) {
        throw StateError('$rel: @DVCommand $declared uses ${(privateUsed.toList()..sort()).join(', ')}, private to its file, '
            'which the generated command cannot reach. Make it public.');
      }

      final String functionName = '_${_camelCase(name)}Command';
      final Set<String> qualify = publicSymbols.difference(parameterNames);
      final String signatureAndBody = source.substring(parameterList.offset, body.end);
      final String lowered = '${returnType == null ? '' : '${dvQualifySourceSymbols(returnType, alias, qualify)} '}'
          '$functionName${dvQualifySourceSymbols(signatureAndBody, alias, qualify)}';
      into.add(_Command(
        aliases: _stringListArgument(annotation, 'aliases', rel: rel, declared: declared),
        hidden: _boolArgument(annotation, 'hidden') ?? false,
        invocation: _stringArgument(annotation, 'invocation'),
        name: name,
        description: description,
        functionName: functionName,
        source: lowered,
        parameters: parameters,
      ));
    }
  }

  /// Whether [parameter] is `@DVCommand.option(fromHost: true)`: a value the
  /// hosting program supplies, of any type, never an option on the line.
  static bool _fromHost(FormalParameter parameter) {
    for (final Annotation annotation in parameter.metadata) {
      if (!_isCommandAnnotation(annotation, 'option')) continue;
      for (final Argument argument in annotation.arguments?.arguments ?? const <Argument>[]) {
        if (argument is NamedArgument &&
            argument.name.lexeme == 'fromHost' &&
            argument.argumentExpression is BooleanLiteral &&
            (argument.argumentExpression as BooleanLiteral).value) {
          return true;
        }
      }
    }
    return false;
  }

  /// What a parameter's `@DVCommand.option(...)` says, as the named
  /// arguments of its generated `DVCommandParameter`.
  static List<String> _optionFields(
    FormalParameter parameter, {
    required String rel,
    required String declared,
    required String alias,
    required Set<String> qualify,
    required String valueType,
  }) {
    final Annotation? option = parameter.metadata
        .where((Annotation annotation) => _isCommandAnnotation(annotation, 'option'))
        .firstOrNull;
    if (option == null) return const <String>[];
    final String name = parameter.name!.lexeme;
    if (parameter.isPositional) {
      throw StateError('$rel: @DVCommand.option is for options, and $declared parameter $name is positional. Make it named.');
    }
    final List<String> fields = <String>[];
    for (final Argument argument in option.arguments?.arguments ?? const <Argument>[]) {
      if (argument is! NamedArgument) continue;
      final String key = argument.name.lexeme;
      final Expression value = argument.argumentExpression;
      switch (key) {
        case 'fromHost':
          if (value is! BooleanLiteral) {
            throw StateError('$rel: @DVCommand.option(fromHost:) on $declared parameter $name needs true or false.');
          }
        case 'name':
          if (value is! StringLiteral || value.stringValue == null || value.stringValue!.isEmpty) {
            throw StateError('$rel: @DVCommand.option(name:) on $declared parameter $name needs a string literal.');
          }
          fields.add("option: '${_escape(value.stringValue!)}'");
        case 'help' || 'abbr' || 'valueHelp':
          if (value is! StringLiteral || value.stringValue == null) {
            throw StateError('$rel: @DVCommand.option($key:) on $declared parameter $name needs a string literal.');
          }
          if (key == 'abbr' && value.stringValue!.length != 1) {
            throw StateError('$rel: @DVCommand.option(abbr:) on $declared parameter $name is one letter.');
          }
          fields.add("$key: '${_escape(value.stringValue!)}'");
        case 'aliases':
          final List<String>? aliases = _stringList(value);
          if (aliases == null) {
            throw StateError('$rel: @DVCommand.option(aliases:) on $declared parameter $name needs a list of string literals.');
          }
          fields.add("aliases: <String>[${aliases.map((String alias) => "'${_escape(alias)}'").join(', ')}]");
        case 'allowedHelp':
          if (value is! SetOrMapLiteral) {
            throw StateError('$rel: @DVCommand.option(allowedHelp:) on $declared parameter $name needs a map literal.');
          }
          final List<String> entries = <String>[
            for (final CollectionElement element in value.elements)
              if (element is MapLiteralEntry && element.key is StringLiteral && element.value is StringLiteral)
                "'${_escape((element.key as StringLiteral).stringValue!)}': '${_escape((element.value as StringLiteral).stringValue!)}'"
              else
                throw StateError('$rel: @DVCommand.option(allowedHelp:) on $declared parameter $name maps string literals to string literals.'),
          ];
          fields.add('allowedHelp: <String, String>{${entries.join(', ')}}');
        case 'splitCommas':
          if (value is! BooleanLiteral) {
            throw StateError('$rel: @DVCommand.option(splitCommas:) on $declared parameter $name needs true or false.');
          }
          if (valueType != 'strings') {
            throw StateError('$rel: @DVCommand.option(splitCommas:) is for a List<String>, and $declared parameter $name is not one.');
          }
          fields.add('splitCommas: ${value.value}');
        case 'negatable' || 'hidden':
          if (value is! BooleanLiteral) {
            throw StateError('$rel: @DVCommand.option($key:) on $declared parameter $name needs true or false.');
          }
          if (key == 'negatable' && valueType != 'flag') {
            throw StateError('$rel: @DVCommand.option(negatable:) is for a bool, and $declared parameter $name is not one.');
          }
          fields.add('$key: ${value.value}');
        case 'allowed' || 'allowedFrom':
          if (valueType != 'string' && valueType != 'strings') {
            throw StateError('$rel: @DVCommand.option($key:) is for a String or List<String>, and $declared parameter $name is neither.');
          }
          fields.add('$key: ${dvQualifySourceSymbols(value.toSource(), alias, qualify)}');
        default:
          throw StateError('$rel: @DVCommand.option has no $key: (on $declared parameter $name).');
      }
    }
    return fields;
  }

  /// The import through which the file at [path] reaches Flutter, or null.
  ///
  /// Read with the parser, not a pattern over the text: a generator's own
  /// templates hold `import 'package:dartvel_flutter/...'` at the start of a
  /// line inside a string, which is not an import of the file (the CLI's
  /// generators are full of them). Another package is judged as job
  /// handlers judge it, by whether it is or depends on Flutter.
  static String? _flutterReachedFrom(
    String path, {
    required String root,
    required String pkgName,
    required Set<String> seen,
  }) {
    final File file = File(path);
    if (!seen.add(p.normalize(file.absolute.path)) || !file.existsSync()) return null;
    final CompilationUnit unit = parseString(content: file.readAsStringSync(), path: path, throwIfDiagnostics: false).unit;
    final String clientDir = p.join(root, 'lib', 'dartvel_client');
    for (final NamespaceDirective directive in unit.directives.whereType<NamespaceDirective>()) {
      for (final String? uri in <String?>[
        directive.uri.stringValue,
        for (final Configuration configuration in directive.configurations) configuration.uri.stringValue,
      ]) {
        if (uri == null) continue;
        if (uri == 'dart:ui') return uri;
        if (uri.startsWith('dart:')) continue;
        final String target;
        if (uri.startsWith('package:')) {
          if (!uri.startsWith('package:$pkgName/')) {
            final String? reached = JobGenerator.flutterReachedThrough(uri, from: path, root: root, pkgName: pkgName);
            if (reached != null) return reached;
            continue;
          }
          target = p.join(root, 'lib', uri.substring('package:$pkgName/'.length));
        } else {
          target = p.normalize(p.join(p.dirname(path), uri));
        }
        if (p.isWithin(clientDir, target)) {
          // The pure-Dart halves of the generated client; everything else in
          // it is reached through the barrel, which exports Flutter.
          if (const <String>{'jobs.g.dart', 'models_server.g.dart', 'dartvel_server.dart', 'commands.g.dart'}
              .contains(p.basename(target))) {
            continue;
          }
          return '$uri, the generated client, which exports Flutter';
        }
        final String? reached = _flutterReachedFrom(target, root: root, pkgName: pkgName, seen: seen);
        if (reached != null) return reached;
      }
    }
    return null;
  }

  /// Whether [annotation] is `@DVCommand`, or with [constructor] `@DVCommand.<constructor>`.
  /// Unresolved, `DVCommand.option` parses as a prefixed name: the parser cannot
  /// tell a named constructor from an import prefix.
  static bool _isCommandAnnotation(Annotation annotation, [String? constructor]) {
    final String written = <String>[annotation.name.name, ?annotation.constructorName?.name].join('.');
    return written == (constructor == null ? 'DVCommand' : 'DVCommand.$constructor');
  }

  /// A default written as a literal (a string, a number, a bool, a list of
  /// strings), as source for `defaultValue:`; null for anything else.
  static String? _literalValue(Expression? value) => switch (value) {
        StringLiteral(:final String stringValue) => "'${_escape(stringValue)}'",
        IntegerLiteral() || DoubleLiteral() || BooleanLiteral() => value!.toSource(),
        PrefixExpression(operator: Token(lexeme: '-'), operand: IntegerLiteral() || DoubleLiteral()) => value.toSource(),
        ListLiteral() => switch (_stringList(value)) {
            final List<String> values => '<String>[${values.map((String item) => "'${_escape(item)}'").join(', ')}]',
            null => null,
          },
        _ => null,
      };

  /// The strings of a list literal of string literals, or null.
  static List<String>? _stringList(Expression value) {
    if (value is! ListLiteral) return null;
    final List<String> values = <String>[];
    for (final CollectionElement element in value.elements) {
      if (element is! StringLiteral || element.stringValue == null) return null;
      values.add(element.stringValue!);
    }
    return values;
  }

  static List<String> _stringListArgument(Annotation annotation, String name, {required String rel, required String declared}) {
    for (final Argument argument in annotation.arguments?.arguments ?? const <Argument>[]) {
      if (argument is NamedArgument && argument.name.lexeme == name) {
        final List<String>? values = _stringList(argument.argumentExpression);
        if (values == null) throw StateError('$rel: @DVCommand($name:) on $declared needs a list of string literals.');
        return values;
      }
    }
    return const <String>[];
  }

  static bool? _boolArgument(Annotation annotation, String name) {
    for (final Argument argument in annotation.arguments?.arguments ?? const <Argument>[]) {
      if (argument is NamedArgument && argument.name.lexeme == name) {
        final Expression value = argument.argumentExpression;
        return value is BooleanLiteral ? value.value : null;
      }
    }
    return null;
  }

  static String? _stringArgument(Annotation annotation, String name) {
    for (final Argument argument in annotation.arguments?.arguments ?? const <Argument>[]) {
      if (argument is NamedArgument && argument.name.lexeme == name) {
        final Expression value = argument.argumentExpression;
        return value is StringLiteral ? value.stringValue : null;
      }
    }
    return null;
  }

  static Iterable<String> _declaredNames(CompilationUnitMember member) sync* {
    switch (member) {
      case FunctionDeclaration():
        yield member.name.lexeme;
      case TopLevelVariableDeclaration():
        for (final VariableDeclaration variable in member.variables.variables) {
          yield variable.name.lexeme;
        }
      case ClassDeclaration():
        yield member.namePart.typeName.lexeme;
      case EnumDeclaration():
        yield member.namePart.typeName.lexeme;
      case ExtensionTypeDeclaration():
        yield member.namePart.typeName.lexeme;
      case MixinDeclaration():
        yield member.name.lexeme;
      case TypeAlias():
        yield member.name.lexeme;
      case ExtensionDeclaration():
        final Token? name = member.name;
        if (name != null) yield name.lexeme;
      default:
        break;
    }
  }

  /// The project's Dart files under lib/, in path order, without the
  /// generated client.
  static List<File> _files(String root) {
    final Directory lib = Directory(p.join(root, 'lib'));
    if (!lib.existsSync()) return const <File>[];
    final String generated = '${p.separator}dartvel_client${p.separator}';
    return lib
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .where((File file) => file.path.endsWith('.dart') && !file.path.contains(generated))
        .toList()
      ..sort((File a, File b) => a.path.compareTo(b.path));
  }

  /// The name the program is run by: the first `executables:` entry, or the
  /// package name.
  static String _executable(String root, String pkgName) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return pkgName;
    final Object? yaml = loadYaml(pubspec.readAsStringSync());
    if (yaml is YamlMap && yaml['executables'] is YamlMap) {
      final YamlMap executables = yaml['executables'] as YamlMap;
      if (executables.isNotEmpty) return executables.keys.first.toString();
    }
    return pkgName;
  }

  static String _camelCase(String kebab) {
    final List<String> parts = kebab.split(RegExp(r'[^A-Za-z0-9]+')).where((String part) => part.isNotEmpty).toList();
    return <String>[
      for (var index = 0; index < parts.length; index++)
        index == 0 ? parts[index] : '${parts[index][0].toUpperCase()}${parts[index].substring(1)}',
    ].join();
  }

  static String _escape(String text) =>
      text.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$').replaceAll('\n', r'\n');
}

/// Whether the project at [root] is a Flutter application: it depends on
/// Flutter or on dartvel_flutter. Anything else is a pure-Dart project.
bool dvProjectDependsOnFlutter(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return false;
  final Object? yaml = loadYaml(pubspec.readAsStringSync());
  if (yaml is! YamlMap) return false;
  final Object? dependencies = yaml['dependencies'];
  return dependencies is YamlMap &&
      (dependencies.containsKey('flutter') || dependencies.containsKey('dartvel_flutter'));
}
