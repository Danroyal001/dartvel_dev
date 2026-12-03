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

import 'symbol_qualifier.dart';

/// One discovered command, ready to render.
class _Command {
  _Command({
    required this.name,
    required this.description,
    required this.functionName,
    required this.source,
    required this.parameters,
  });

  final String name;
  final String description;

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
  static Future<void> generate({required String root, required String pkgName}) async {
    final String? rendered = render(root: root, pkgName: pkgName);
    final File output = File(outputPath(root));
    if (rendered == null) {
      if (output.existsSync()) output.deleteSync();
      return;
    }
    output.parent.createSync(recursive: true);
    if (!output.existsSync() || output.readAsStringSync() != rendered) {
      output.writeAsStringSync(rendered);
    }
  }

  /// The generated library for [root], or null when it declares no command.
  ///
  /// Throws [StateError] naming the file for an input it cannot generate.
  static String? render({required String root, required String pkgName}) {
    final Set<String> imports = <String>{};
    final List<_Command> commands = <_Command>[];
    var fileIndex = 0;
    for (final File file in _files(root)) {
      final String source = file.readAsStringSync();
      if (!source.contains('@DVCommand')) continue;
      final String rel = p.relative(file.path, from: root).replaceAll('\\', '/');
      final String alias = 'command_source$fileIndex';
      final int before = commands.length;
      _collect(source: source, rel: rel, pkgName: pkgName, alias: alias, imports: imports, into: commands);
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

    final List<String> sortedImports = imports.toList()..sort();
    final StringBuffer out = StringBuffer()
      ..writeln('// GENERATED – do not edit. `dartvel routes` writes this from the @DVCommand functions in lib/.')
      ..writeln('// ignore_for_file: unused_import, prefer_final_locals, avoid_print')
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
    out.writeln('/// Every command this project declares, in path then declaration order.');
    out.writeln('const List<dv_framework.DVCommandSpec> dartvelCommands = <dv_framework.DVCommandSpec>[');
    for (final _Command command in commands) {
      out
        ..writeln('  dv_framework.DVCommandSpec(')
        ..writeln("    name: '${_escape(command.name)}',")
        ..writeln("    description: '${_escape(command.description)}',")
        ..writeln('    function: ${command.functionName},');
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
      ..writeln()
      ..writeln('/// Runs the command [args] names and returns its exit status.')
      ..writeln('Future<int> dartvelRunCommand(List<String> args) => dv_framework.dvRunCommands(')
      ..writeln('      args,')
      ..writeln('      dartvelCommands,')
      ..writeln("      executable: '${_escape(_executable(root, pkgName))}',")
      ..writeln('      out: dv_io.stdout,')
      ..writeln('      err: dv_io.stderr,')
      ..writeln('    );');
    return out.toString();
  }

  static void _collect({
    required String source,
    required String rel,
    required String pkgName,
    required String alias,
    required Set<String> imports,
    required List<_Command> into,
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
    if (annotated.isEmpty) return;

    for (final ImportDirective directive in unit.directives.whereType<ImportDirective>()) {
      final String? uri = directive.uri.stringValue;
      if (uri == null) continue;
      if (uri.startsWith('package:flutter/') || uri.startsWith('package:dartvel_flutter/') || uri.contains('dartvel_client/dartvel_client.dart')) {
        throw StateError('$rel: @DVCommand functions are pure Dart, and this file imports $uri. '
            'Move the command to a file that does not reach Flutter.');
      }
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
        final String? valueType = switch (type) {
          'String' || 'String?' => 'string',
          'int' || 'int?' => 'integer',
          'double' || 'double?' => 'decimal',
          'bool' || 'bool?' => 'flag',
          _ => null,
        };
        if (valueType == null) {
          throw StateError('$rel: @DVCommand $declared parameter $parameterName is '
              '${type ?? 'untyped'}; a command parameter is String, int, double or bool.');
        }
        if (valueType == 'flag' && !parameter.isNamed) {
          throw StateError('$rel: @DVCommand $declared parameter $parameterName is a positional bool, which has no '
              'spelling on a command line. Make it named: {bool $parameterName = false} is --$parameterName.');
        }
        final String? defaultText = parameter.defaultClause?.value.toSource();
        parameters.add('${<String>[
          "dv_framework.DVCommandParameter(name: '$parameterName'",
          'type: .$valueType',
          if (parameter.isPositional) 'positional: true',
          if (parameter.isRequired) 'required: true',
          if (defaultText != null) "defaultText: '${_escape(defaultText)}'",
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
        name: name,
        description: description,
        functionName: functionName,
        source: lowered,
        parameters: parameters,
      ));
    }
  }

  static bool _isCommandAnnotation(Annotation annotation) =>
      annotation.name.name == 'DVCommand' && annotation.constructorName == null;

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
