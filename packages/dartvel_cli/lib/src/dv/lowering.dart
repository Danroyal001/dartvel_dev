/// The `.dv` compiler: turns a `.dv` file into plain, readable Dart.
///
/// `.dv` is Dart with a few additions the Dart team has not shipped. Every
/// addition is invalid Dart today, so every Dart file is already a valid
/// `.dv` file with the same meaning, and lowering such a file gives it back
/// byte for byte. What lowering writes is ordinary Dart that the analyzer,
/// the compilers and Flutter read like any other file.
///
/// The additions, in the order lowering handles them:
///
/// 1. Optional semicolons at line ends (see `semicolons.dart`).
/// 2. `data class`: a class whose fields come from its header, with
///    `==`, `hashCode`, `toString` and `copyWith`.
/// 3. Tagged unions: `typedef Shape = Circle(double r) | Square(double s)`,
///    or `case` members inside a `sealed class`. They lower to a sealed class
///    and one final class per case, so Dart's `switch` checks them
///    exhaustively.
/// 4. Union types: `typedef Id = int | String`, an alias of the members'
///    common supertype; `is Id` checks every member, and the checker
///    (`union_check.dart`) holds assignments and switches to the members.
/// 5. `as?`: a cast that gives `null` instead of throwing.
/// 6. Imports of `.dv` files name the generated `.dart` file.
library;

import 'package:analyzer/dart/analysis/features.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
// ignore: implementation_imports
import 'package:_fe_analyzer_shared/src/scanner/token.dart' show BeginToken;
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:path/path.dart' as p;

import 'semicolons.dart';
import 'source_map.dart';

enum DvSeverity { error, warning }

/// A problem in a `.dv` file, at a `.dv` position.
final class DvDiagnostic {
  const DvDiagnostic({
    required this.code,
    required this.message,
    required this.offset,
    required this.length,
    required this.line,
    required this.column,
    this.severity = DvSeverity.error,
  });

  final String code;
  final String message;
  final int offset;
  final int length;

  /// 1-based.
  final int line;

  /// 1-based.
  final int column;
  final DvSeverity severity;

  @override
  String toString() => '$line:$column: $message ($code)';
}

final class DvLowered {
  DvLowered({
    required this.source,
    required this.dart,
    required this.map,
    required this.diagnostics,
    required this.unions,
  });

  /// The `.dv` text.
  final String source;

  /// The Dart it lowers to.
  final String dart;

  /// From [dart] back to [source].
  final DvSourceMap map;
  final List<DvDiagnostic> diagnostics;

  /// The union types this file declares: name to member types, as written.
  final Map<String, List<String>> unions;

  Iterable<DvDiagnostic> get errors =>
      diagnostics.where((d) => d.severity == DvSeverity.error);

  /// The 1-based `.dv` line of a `.dv` offset.
  int lineOf(int offset) => _lineAndColumn(source, offset).$1;
}

/// The header every generated file starts with.
String dvHeader(String dvPath) =>
    '// Generated from ${p.basename(dvPath)} by dartvel. Do not edit.\n';

/// Lowers one `.dv` file. [unions] are the union types declared by the
/// project's other `.dv` files (see [declaredUnions]), so `is` checks on
/// them work across files.
DvLowered lowerDv(
  String source, {
  String path = 'file.dv',
  Map<String, List<String>> unions = const {},
}) {
  final diagnostics = <DvDiagnostic>[];

  // 1. Semicolons.
  final semicolons = toDart(source);
  final semicolonWriter = DvWriter(source);
  var at = 0;
  for (final insertion in semicolons.insertions) {
    semicolonWriter.copy(at, insertion);
    semicolonWriter.generate(';', insertion > 0 ? insertion - 1 : 0, insertion);
    at = insertion;
  }
  semicolonWriter.copy(at, source.length);
  var map = semicolonWriter.finish();
  for (final warning in semicolons.warnings) {
    diagnostics.add(
      DvDiagnostic(
        code: 'dv_new_statement',
        message: warning.message,
        offset: _offsetOfLine(source, warning.line),
        length: 0,
        line: warning.line,
        column: 1,
        severity: DvSeverity.warning,
      ),
    );
  }

  void report(String code, String message, int offsetInStage, int length) {
    final offset = map.toSource(offsetInStage);
    final (line, column) = _lineAndColumn(source, offset);
    diagnostics.add(
      DvDiagnostic(
        code: code,
        message: message,
        offset: offset,
        length: length,
        line: line,
        column: column,
      ),
    );
  }

  // 2-4. Declarations.
  final declarations = _Declarations(map.output, report);
  final declarationMap = declarations.lower();
  final fileUnions = declarations.unions;
  map = map.then(declarationMap);

  // 4-6. Expressions and directives, innermost first.
  final allUnions = {...unions, ...fileUnions};
  var firstRound = true;
  for (var round = 0; round < 64; round++) {
    final edits = _expressionEdits(map.output, allUnions, firstRound);
    firstRound = false;
    if (edits.isEmpty) break;
    map = map.then(applyEdits(map.output, edits));
  }
  final leftover = _asQuestionOffsets(scanTokens(map.output));
  for (final offset in leftover) {
    report(
      'dv_safe_cast',
      '`as?` needs an expression on its left and a '
          'type on its right',
      offset,
      3,
    );
  }

  // The header.
  final header = DvWriter(map.output)
    ..generate(dvHeader(path), 0, 0)
    ..copy(0, map.output.length);
  map = map.then(header.finish());

  return DvLowered(
    source: source,
    dart: map.output,
    map: map,
    diagnostics: diagnostics,
    unions: fileUnions,
  );
}

/// The union types a `.dv` file declares, without lowering it.
Map<String, List<String>> declaredUnions(String source) {
  final text = toDart(source).source;
  final declarations = _Declarations(text, (_, _, _, _) {})..lower();
  return declarations.unions;
}

// ---------------------------------------------------------------------------
// Declarations: data classes, tagged unions, union types.

typedef _Report = void Function(
  String code,
  String message,
  int offset,
  int length,
);

bool _isKeyword(Token token, String lexeme) =>
    token.lexeme == lexeme && token.type != TokenType.STRING;

bool _opens(Token token) =>
    token is BeginToken &&
    token.endGroup != null &&
    (token.type == TokenType.OPEN_PAREN ||
        token.type == TokenType.OPEN_CURLY_BRACKET ||
        token.type == TokenType.OPEN_SQUARE_BRACKET ||
        token.type == TokenType.STRING_INTERPOLATION_EXPRESSION);

/// The token after [token], skipping a whole bracket group if it opens one.
Token _after(Token token) =>
    _opens(token) ? (token as BeginToken).endGroup!.next! : token.next!;

/// The `>` that closes the `<` at [open], or null.
Token? _closeAngle(Token open) {
  var depth = 0;
  for (var token = open; token.type != TokenType.EOF; token = _after(token)) {
    switch (token.lexeme) {
      case '<':
        depth++;
      case '>':
        depth--;
      case '>>':
        depth -= 2;
      case '>>>':
        depth -= 3;
      case ';' || '{' || '=':
        return null;
    }
    if (depth <= 0) return token;
  }
  return null;
}

/// The names declared by a type parameter list `<A extends X, B>`.
List<String> _typeParameterNames(Token open, Token close) {
  final names = <String>[];
  var depth = 0;
  var expectName = true;
  for (var token = open; token != close; token = _after(token)) {
    switch (token.lexeme) {
      case '<':
        depth++;
        if (depth == 1) expectName = true;
        continue;
      case '>':
        depth--;
        continue;
      case '>>':
        depth -= 2;
        continue;
      case ',':
        if (depth == 1) expectName = true;
        continue;
    }
    if (depth == 1 && expectName && token.type == TokenType.IDENTIFIER ||
        depth == 1 && expectName && token.isIdentifier) {
      names.add(token.lexeme);
      expectName = false;
    }
  }
  return names;
}

final class _Field {
  _Field({
    required this.name,
    required this.type,
    required this.named,
    required this.nullable,
  });
  final String name;
  final String type;
  final bool named;
  final bool nullable;
}

/// The parameters of a `data class` header or a `case`, parsed.
final class _Parameters {
  _Parameters(this.open, this.fields, this.finalAt);

  /// The `(`.
  final BeginToken open;
  final List<_Field> fields;

  /// Where `final ` goes in, before each type that lacks it.
  final List<int> finalAt;
}

final class _Declarations {
  _Declarations(this.text, this.report);

  final String text;
  final _Report report;
  final unions = <String, List<String>>{};
  final _edits = <DvEdit>[];
  var _needsAbsent = false;

  DvSourceMap lower() {
    final first = scanTokens(text);
    for (var token = first; token.type != TokenType.EOF;) {
      if (token.lexeme == 'data' &&
          token.type == TokenType.IDENTIFIER &&
          _isKeyword(token.next!, 'class')) {
        token = _dataClass(token);
        continue;
      }
      if (_isKeyword(token, 'typedef')) {
        token = _typedef(token);
        continue;
      }
      if (_isKeyword(token, 'class')) {
        token = _classBody(token);
        continue;
      }
      token = _after(token);
    }
    if (_needsAbsent) {
      _edits.add(
        DvEdit(text.length, text.length, (writer) {
          final end = text.length;
          writer.generate(
            '${text.endsWith('\n') ? '' : '\n'}\n'
            '/// Stands for "not passed" in `copyWith`, so `null` can be '
            'passed.\nconst Object _dvAbsent = Object();\n',
            end,
            end,
          );
        }),
      );
    }
    return applyEdits(text, _edits);
  }

  // -- data class ----------------------------------------------------------

  Token _dataClass(Token data) {
    final classKeyword = data.next!;
    final name = classKeyword.next!;
    if (!name.isIdentifier) {
      report(
        'dv_data_class',
        'a data class needs a name',
        classKeyword.offset,
        5,
      );
      return name;
    }
    var token = name.next!;
    Token? typeOpen;
    Token? typeClose;
    if (token.lexeme == '<') {
      typeOpen = token;
      typeClose = _closeAngle(token);
      if (typeClose == null) return token;
      token = typeClose.next!;
    }
    if (token.type != TokenType.OPEN_PAREN || !_opens(token)) {
      report(
        'dv_data_class_parameters',
        'a data class lists its fields in parentheses after its name: '
            '`data class ${name.lexeme}(String field)`',
        name.offset,
        name.length,
      );
      return token;
    }
    final paren = token as BeginToken;
    // Clauses up to the body or the end.
    final clausesStart = paren.endGroup!.next!;
    var clausesEnd = paren.endGroup!;
    token = clausesStart;
    while (token.type != TokenType.EOF &&
        token.type != TokenType.OPEN_CURLY_BRACKET &&
        token.type != TokenType.SEMICOLON) {
      clausesEnd = token;
      token = _after(token);
    }
    BeginToken? body;
    Token end;
    if (token.type == TokenType.OPEN_CURLY_BRACKET && _opens(token)) {
      body = token as BeginToken;
      end = body.endGroup!;
    } else {
      end = token; // the `;`, or EOF
    }
    final next = end.type == TokenType.EOF ? end : end.next!;

    final parameters = _parameters(paren, typeOpen, typeClose);
    if (parameters == null) return next;
    final typeNames = typeOpen == null
        ? const <String>[]
        : _typeParameterNames(typeOpen, typeClose!);
    final declStart = data.offset;
    final declEnd = paren.endGroup!.end;
    final editEnd = end.type == TokenType.EOF ? text.length : end.end;
    _edits.add(
      DvEdit(declStart, editEnd, (writer) {
        writer
          ..generate('final class const ', declStart, declEnd)
          ..copy(name.offset, paren.offset);
        _writeParameters(writer, parameters);
        writer.copy(paren.endGroup!.end, clausesEnd.end);
        _writeBody(
          writer,
          body: body,
          className: name.lexeme,
          typeNames: typeNames,
          fields: parameters.fields,
          declStart: declStart,
          declEnd: declEnd,
        );
      }),
    );
    return next;
  }

  _Parameters? _parameters(
    BeginToken paren,
    Token? typeOpen,
    Token? typeClose,
  ) {
    final typeNames = typeOpen == null
        ? const <String>{}
        : _typeParameterNames(typeOpen, typeClose!).toSet();
    final snippetBase = paren.offset - 'void f'.length;
    final snippet =
        'void f${text.substring(paren.offset, paren.endGroup!.end)} {}';
    final parsed = parseString(
      content: snippet,
      featureSet: FeatureSet.latestLanguageVersion(),
      throwIfDiagnostics: false,
    );
    final function = parsed.unit.declarations
        .whereType<FunctionDeclaration>()
        .firstOrNull;
    final list = function?.functionExpression.parameters;
    if (list == null) {
      report(
        'dv_syntax',
        'these fields do not parse',
        paren.offset,
        paren.endGroup!.end - paren.offset,
      );
      return null;
    }
    final fields = <_Field>[];
    final finalAt = <int>[];
    var ok = true;
    for (final parameter in list.parameters) {
      final at = snippetBase + parameter.offset;
      final length = parameter.length;
      final name = parameter.name?.lexeme ?? '';
      if (parameter is FieldFormalParameter ||
          parameter is SuperFormalParameter) {
        report(
          'dv_data_class_field',
          'write the field as `Type $name`, without `this.` or `super.`',
          at,
          length,
        );
        ok = false;
        continue;
      }
      if (parameter.varKeyword != null) {
        report(
          'dv_data_class_var',
          'fields of a data class are final; `var` is not allowed here '
              '(use copyWith to change a value)',
          at,
          length,
        );
        ok = false;
        continue;
      }
      if (parameter.functionTypedSuffix != null) {
        report(
          'dv_data_class_field',
          'write a function field as `void Function() $name`',
          at,
          length,
        );
        ok = false;
        continue;
      }
      final type = parameter.type;
      if (type == null) {
        report(
          'dv_data_class_untyped',
          'give the field `$name` a type',
          at,
          length,
        );
        ok = false;
        continue;
      }
      final typeText = snippet.substring(type.offset, type.end);
      if (parameter.finalKeyword == null) {
        finalAt.add(snippetBase + type.offset);
      }
      final nullable = _nullable(typeText, typeNames);
      if (nullable) _needsAbsent = true;
      fields.add(
        _Field(
          name: name,
          type: typeText,
          named: parameter.isNamed,
          nullable: nullable,
        ),
      );
    }
    if (ok && parsed.errors.isNotEmpty) {
      final error = parsed.errors.first;
      report(
        'dv_syntax',
        error.message,
        snippetBase + error.offset,
        error.length,
      );
      return null;
    }
    return ok ? _Parameters(paren, fields, finalAt) : null;
  }

  void _writeParameters(DvWriter writer, _Parameters parameters) {
    var at = parameters.open.offset;
    for (final insertion in parameters.finalAt) {
      writer
        ..copy(at, insertion)
        ..generate('final ', insertion, insertion + 1);
      at = insertion;
    }
    writer.copy(at, parameters.open.endGroup!.end);
  }

  /// ` {`, the class's own body, the generated members, `}`.
  void _writeBody(
    DvWriter writer, {
    required BeginToken? body,
    required String className,
    required List<String> typeNames,
    required List<_Field> fields,
    required int declStart,
    required int declEnd,
  }) {
    final members = _valueMembers(className, typeNames, fields);
    if (body == null) {
      writer.generate(' {\n$members}', declStart, declEnd);
      return;
    }
    final close = body.endGroup!;
    var innerEnd = close.offset;
    while (innerEnd > body.end && _isSpace(text.codeUnitAt(innerEnd - 1))) {
      innerEnd--;
    }
    writer.copy(body.offset, body.offset + 1);
    if (innerEnd > body.end) {
      writer
        ..copy(body.end, innerEnd)
        ..generate('\n\n$members', declStart, declEnd);
    } else {
      writer.generate('\n$members', declStart, declEnd);
    }
    writer.copy(close.offset, close.end);
  }

  String _valueMembers(
    String className,
    List<String> typeNames,
    List<_Field> fields,
  ) {
    final self = typeNames.isEmpty
        ? className
        : '$className<${typeNames.join(', ')}>';
    final out = StringBuffer();
    if (fields.isNotEmpty) {
      final parameters = <String>[];
      final arguments = <String>[];
      for (final field in fields) {
        final String value;
        if (field.nullable) {
          _needsAbsent = true;
          parameters.add('Object? ${field.name} = _dvAbsent');
          value =
              'identical(${field.name}, _dvAbsent) ? this.${field.name} : '
              '${field.name} as ${field.type}';
        } else {
          parameters.add('${_nullableType(field.type)} ${field.name}');
          value = '${field.name} ?? this.${field.name}';
        }
        arguments.add(field.named ? '${field.name}: $value' : value);
      }
      final head = '  $self copyWith({${parameters.join(', ')}}) =>';
      final oneLine = '$head $self(${arguments.join(', ')});';
      if (oneLine.length <= 80) {
        out.writeln(oneLine);
      } else {
        out.writeln('$head $self(');
        for (final argument in arguments) {
          out.writeln('    $argument,');
        }
        out.writeln('  );');
      }
      out.writeln();
    }
    final comparisons = [
      'other is $self',
      for (final field in fields) 'other.${field.name} == ${field.name}',
    ];
    final equality = comparisons.join(' && ');
    out
      ..writeln('  @override')
      ..writeln('  bool operator ==(Object other) =>')
      ..writeln('      $equality;')
      ..writeln()
      ..writeln('  @override');
    final names = [for (final field in fields) field.name];
    final String hash;
    if (names.isEmpty) {
      hash = 'runtimeType.hashCode';
    } else if (names.length == 1) {
      hash = '${names.single}.hashCode';
    } else if (names.length <= 20) {
      hash = 'Object.hash(${names.join(', ')})';
    } else {
      hash = 'Object.hashAll([${names.join(', ')}])';
    }
    out
      ..writeln('  int get hashCode => $hash;')
      ..writeln()
      ..writeln('  @override');
    final shown = [for (final name in names) '$name: \$$name'].join(', ');
    out.writeln("  String toString() => '$className($shown)';");
    return out.toString();
  }

  // -- typedef: tagged unions and union types ------------------------------

  Token _typedef(Token keyword) {
    // typedef Name<T> = ... ;
    final name = keyword.next!;
    var token = name.next!;
    Token? typeOpen;
    Token? typeClose;
    if (token.lexeme == '<') {
      typeOpen = token;
      typeClose = _closeAngle(token);
      if (typeClose == null) return token;
      token = typeClose.next!;
    }
    if (token.type != TokenType.EQ) return _after(keyword);
    final equals = token;
    // The members, split at top-level `|`.
    final members = <(Token first, Token last)>[];
    Token? first;
    Token? last;
    token = equals.next!;
    while (token.type != TokenType.EOF && token.type != TokenType.SEMICOLON) {
      if (token.type == TokenType.BAR) {
        if (first != null) members.add((first, last!));
        first = null;
      } else {
        first ??= token;
        last = _opens(token) ? (token as BeginToken).endGroup! : token;
      }
      token = _after(token);
    }
    if (first != null) members.add((first, last!));
    final end = token;
    final next = end.type == TokenType.EOF ? end : end.next!;
    if (members.length < 2) return next;

    final tagged = [for (final (first, _) in members) _isCaseStart(first)];
    // A bare name among cases is a case with no fields: `Red | Green(int s)`.
    if (tagged.contains(true)) {
      for (var i = 0; i < members.length; i++) {
        final (first, last) = members[i];
        if (identical(first, last) && first.isIdentifier) tagged[i] = true;
      }
    }
    if (tagged.every((t) => t)) {
      _taggedTypedef(keyword, name, typeOpen, typeClose, members, end);
    } else if (tagged.every((t) => !t)) {
      _unionTypedef(keyword, name, typeOpen, equals, members, end);
    } else {
      report(
        'dv_union_mixed',
        'a union is either all cases (`Circle(double radius)`) or all '
            'types (`int | String`), not both',
        keyword.offset,
        end.end - keyword.offset,
      );
    }
    return next;
  }

  /// `Name(` or `Name<...>(` starts a case; a bare name with no `<` or `(`
  /// after it is a type, unless every member is a case.
  bool _isCaseStart(Token first) {
    if (!first.isIdentifier || first.lexeme == 'Function') return false;
    var token = first.next!;
    if (token.lexeme == '<') {
      final close = _closeAngle(token);
      if (close == null) return false;
      token = close.next!;
    }
    return token.type == TokenType.OPEN_PAREN;
  }

  void _unionTypedef(
    Token keyword,
    Token name,
    Token? typeOpen,
    Token equals,
    List<(Token, Token)> members,
    Token end,
  ) {
    if (typeOpen != null) {
      report(
        'dv_union_generic',
        'generic union types are not supported yet; name the members',
        name.offset,
        name.length,
      );
      return;
    }
    final types = [
      for (final (first, last) in members)
        text.substring(first.offset, last.end).trim(),
    ];
    unions[name.lexeme] = types;
    final nullable = types.any(
      (type) =>
          type.endsWith('?') ||
          type == 'Null' ||
          type == 'dynamic' ||
          type == 'Object?',
    );
    final numbers = types.every(
      (type) => const {'int', 'double', 'num'}.contains(
        type.endsWith('?') ? type.substring(0, type.length - 1) : type,
      ),
    );
    final erased = '${numbers ? 'num' : 'Object'}${nullable ? '?' : ''}';
    final rhsStart = members.first.$1.offset;
    final rhsEnd = members.last.$2.end;
    final declStart = keyword.offset;
    final declEnd = end.type == TokenType.EOF ? rhsEnd : end.end;
    final doc = types.map((type) => '`$type`').join(', ');
    _edits
      ..add(
        DvEdit(keyword.offset, keyword.offset, (writer) {
          writer.generate('/// One of: $doc.\n', declStart, declEnd);
        }),
      )
      ..add(
        DvEdit(rhsStart, rhsEnd, (writer) {
          writer.generate(erased, rhsStart, rhsEnd);
        }),
      );
  }

  void _taggedTypedef(
    Token keyword,
    Token name,
    Token? typeOpen,
    Token? typeClose,
    List<(Token, Token)> members,
    Token end,
  ) {
    final baseTypeNames = typeOpen == null
        ? const <String>[]
        : _typeParameterNames(typeOpen, typeClose!);
    final cases = <_Case>[];
    for (final (first, last) in members) {
      final parsed = _case(first, last);
      if (parsed == null) return;
      cases.add(parsed);
    }
    final declStart = keyword.offset;
    final declEnd = end.type == TokenType.EOF ? text.length : end.end;
    final nameEnd = typeClose?.end ?? name.end;
    _edits.add(
      DvEdit(declStart, declEnd, (writer) {
        writer
          ..generate('sealed class ', declStart, declEnd)
          ..copy(name.offset, nameEnd)
          ..generate(' {\n  const ${name.lexeme}();\n}', declStart, declEnd);
        for (final entry in cases) {
          writer.generate('\n\n', entry.start, entry.end);
          _writeCase(writer, entry, name.lexeme, baseTypeNames);
        }
      }),
    );
  }

  /// A case from its name to its last token: `Name<T>(fields) { body }`.
  _Case? _case(Token first, Token last) {
    final name = first;
    if (!name.isIdentifier) {
      report('dv_case', 'a case needs a name', name.offset, name.length);
      return null;
    }
    var token = name.next!;
    Token? typeOpen;
    Token? typeClose;
    if (token.lexeme == '<') {
      typeOpen = token;
      typeClose = _closeAngle(token);
      if (typeClose == null) return null;
      token = typeClose.next!;
    }
    _Parameters? parameters;
    if (token.type == TokenType.OPEN_PAREN && _opens(token)) {
      parameters = _parameters(token as BeginToken, typeOpen, typeClose);
      if (parameters == null) return null;
      token = token.endGroup!.next!;
    }
    BeginToken? body;
    if (token.type == TokenType.OPEN_CURLY_BRACKET &&
        _opens(token) &&
        token.offset <= last.offset) {
      body = token as BeginToken;
      token = body.endGroup!.next!;
    }
    final endToken =
        body?.endGroup ?? parameters?.open.endGroup ?? typeClose ?? name;
    if (endToken.end < last.end) {
      report(
        'dv_case',
        'unexpected `${endToken.next!.lexeme}` in a case',
        endToken.next!.offset,
        endToken.next!.length,
      );
      return null;
    }
    return _Case(
      name: name,
      typeOpen: typeOpen,
      typeClose: typeClose,
      parameters: parameters,
      body: body,
      start: name.offset,
      end: endToken.end,
    );
  }

  void _writeCase(
    DvWriter writer,
    _Case entry,
    String baseName,
    List<String> baseTypeNames,
  ) {
    final caseTypeNames = entry.typeOpen == null
        ? const <String>[]
        : _typeParameterNames(entry.typeOpen!, entry.typeClose!);
    final arguments = [
      for (final name in baseTypeNames)
        caseTypeNames.contains(name) ? name : 'Never',
    ];
    final superclass = arguments.isEmpty
        ? baseName
        : '$baseName<${arguments.join(', ')}>';
    writer
      ..generate('final class const ', entry.start, entry.end)
      ..copy(entry.name.offset, entry.typeClose?.end ?? entry.name.end);
    if (entry.parameters != null) {
      _writeParameters(writer, entry.parameters!);
    } else {
      writer.generate('()', entry.start, entry.end);
    }
    writer.generate(' extends $superclass', entry.start, entry.end);
    _writeBody(
      writer,
      body: entry.body,
      className: entry.name.lexeme,
      typeNames: caseTypeNames,
      fields: entry.parameters?.fields ?? const [],
      declStart: entry.start,
      declEnd: entry.end,
    );
  }

  // -- sealed class with case members --------------------------------------

  Token _classBody(Token classKeyword) {
    // Find the body: the first `{` after the header, skipping groups.
    var token = classKeyword.next!;
    while (token.type != TokenType.EOF &&
        token.type != TokenType.OPEN_CURLY_BRACKET &&
        token.type != TokenType.SEMICOLON) {
      token = _after(token);
    }
    if (token.type != TokenType.OPEN_CURLY_BRACKET || !_opens(token)) {
      return token.type == TokenType.EOF ? token : token.next!;
    }
    final body = token as BeginToken;
    final close = body.endGroup!;
    final next = close.next!;
    final name = classKeyword.next!;

    // `case` members directly in the body.
    final caseTokens = <Token>[];
    for (var member = body.next!; member != close; member = _after(member)) {
      if (_isKeyword(member, 'case') && member.type.isKeyword) {
        caseTokens.add(member);
      }
    }
    if (caseTokens.isEmpty) return next;

    var sealed = false;
    for (
      var before = classKeyword.previous;
      before != null && before.type != TokenType.EOF;
      before = before.previous
    ) {
      if (const {
        'sealed',
        'abstract',
        'base',
        'final',
        'interface',
      }.contains(before.lexeme)) {
        if (before.lexeme == 'sealed') sealed = true;
        continue;
      }
      break;
    }
    if (!sealed) {
      for (final keyword in caseTokens) {
        report(
          'dv_case_needs_sealed',
          '`case` members belong in a `sealed class`',
          keyword.offset,
          4,
        );
      }
      return next;
    }

    // The base may not declare constructors yet.
    for (var member = body.next!; member != close; member = _after(member)) {
      if (member.lexeme == name.lexeme &&
          (member.next!.type == TokenType.OPEN_PAREN ||
              member.next!.type == TokenType.PERIOD) &&
          !(member.previous?.lexeme == 'case')) {
        report(
          'dv_sealed_constructor',
          'a sealed class with cases gets its constructor from dartvel; '
              'remove this one',
          member.offset,
          member.length,
        );
        return next;
      }
    }

    Token? typeOpen;
    Token? typeClose;
    if (name.next!.lexeme == '<') {
      typeOpen = name.next!;
      typeClose = _closeAngle(typeOpen);
    }
    final baseTypeNames = typeOpen == null || typeClose == null
        ? const <String>[]
        : _typeParameterNames(typeOpen, typeClose);

    final cases = <_Case>[];
    for (final keyword in caseTokens) {
      // From the name to the `;` (or the body's `}`).
      var last = keyword.next!;
      var token = keyword.next!;
      while (token != close && token.type != TokenType.SEMICOLON) {
        last = _opens(token) ? (token as BeginToken).endGroup! : token;
        if (token.type == TokenType.OPEN_CURLY_BRACKET) {
          token = _after(token);
          break;
        }
        token = _after(token);
      }
      final parsed = _case(keyword.next!, last);
      if (parsed == null) return next;
      // The whole line the case is on.
      var removeStart = keyword.offset;
      while (removeStart > 0 &&
          (text.codeUnitAt(removeStart - 1) == 0x20 ||
              text.codeUnitAt(removeStart - 1) == 0x09)) {
        removeStart--;
      }
      var removeEnd = token.type == TokenType.SEMICOLON ? token.end : last.end;
      var probe = removeEnd;
      while (probe < text.length &&
          (text.codeUnitAt(probe) == 0x20 || text.codeUnitAt(probe) == 0x09)) {
        probe++;
      }
      if (probe < text.length && text.codeUnitAt(probe) == 0x0A) {
        removeEnd = probe + 1;
      } else if (removeStart > 0 && text.codeUnitAt(removeStart - 1) == 0x0A) {
        removeStart--;
      }
      _edits.add(DvEdit(removeStart, removeEnd, (_) {}));
      cases.add(parsed);
    }

    final declStart = classKeyword.offset;
    _edits
      ..add(
        DvEdit(body.end, body.end, (writer) {
          writer.generate('\n  const ${name.lexeme}();', declStart, body.end);
        }),
      )
      ..add(
        DvEdit(close.end, close.end, (writer) {
          for (final entry in cases) {
            writer.generate('\n\n', entry.start, entry.end);
            _writeCase(writer, entry, name.lexeme, baseTypeNames);
          }
        }),
      );
    return next;
  }
}

final class _Case {
  _Case({
    required this.name,
    required this.typeOpen,
    required this.typeClose,
    required this.parameters,
    required this.body,
    required this.start,
    required this.end,
  });
  final Token name;
  final Token? typeOpen;
  final Token? typeClose;
  final _Parameters? parameters;
  final BeginToken? body;
  final int start;
  final int end;
}

bool _isSpace(int unit) =>
    unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0D;

bool _nullable(String type, Set<String> typeNames) =>
    type.endsWith('?') ||
    type == 'dynamic' ||
    type == 'Null' ||
    type == 'Object?' ||
    typeNames.contains(type);

String _nullableType(String type) => type.endsWith('?') ? type : '$type?';

// ---------------------------------------------------------------------------
// Expressions and directives.

List<int> _asQuestionOffsets(Token first) {
  final offsets = <int>[];
  for (var token = first; token.type != TokenType.EOF; token = token.next!) {
    if (token.lexeme == 'as' &&
        token.type.isKeyword &&
        token.next!.type == TokenType.QUESTION &&
        token.next!.offset == token.end) {
      offsets.add(token.offset);
    }
  }
  return offsets;
}

List<DvEdit> _expressionEdits(
  String text,
  Map<String, List<String>> unions,
  bool directives,
) {
  final asQuestion = _asQuestionOffsets(scanTokens(text)).toSet();
  final probe = StringBuffer();
  var at = 0;
  for (final offset in asQuestion.toList()..sort()) {
    probe
      ..write(text.substring(at, offset + 2))
      ..write(' ');
    at = offset + 3;
  }
  probe.write(text.substring(at));
  final parsed = parseString(
    content: probe.toString(),
    featureSet: FeatureSet.latestLanguageVersion(),
    throwIfDiagnostics: false,
  );
  final collector = _Targets(asQuestion, unions);
  parsed.unit.accept(collector);

  final edits = <DvEdit>[];
  if (directives) {
    for (final directive in parsed.unit.directives) {
      final uri = switch (directive) {
        UriBasedDirective(:final uri) => uri,
        PartOfDirective(:final uri) => uri,
        _ => null,
      };
      if (uri is SimpleStringLiteral && uri.value.endsWith('.dv')) {
        final quoteEnd = uri.end - 1;
        edits.add(
          DvEdit(quoteEnd - 3, quoteEnd, (writer) {
            writer.generate('.dart', quoteEnd - 3, quoteEnd);
          }),
        );
      }
    }
  }

  // Innermost first: a target with another target inside waits a round.
  final targets = collector.targets;
  for (final target in targets) {
    final hasInner = targets.any(
      (other) =>
          !identical(other, target) &&
          other.offset >= target.offset &&
          other.end <= target.end,
    );
    if (hasInner) continue;
    edits.add(_rewrite(target, unions));
  }
  return edits;
}

final class _Targets extends RecursiveAstVisitor<void> {
  _Targets(this.asQuestion, this.unions);
  final Set<int> asQuestion;
  final Map<String, List<String>> unions;
  final targets = <Expression>[];

  @override
  void visitAsExpression(AsExpression node) {
    if (asQuestion.contains(node.asOperator.offset)) targets.add(node);
    super.visitAsExpression(node);
  }

  @override
  void visitIsExpression(IsExpression node) {
    if (_unionOf(node.type, unions) != null) targets.add(node);
    super.visitIsExpression(node);
  }
}

List<String>? _unionOf(TypeAnnotation type, Map<String, List<String>> unions) {
  if (type is! NamedType) return null;
  if (type.importPrefix != null ||
      type.typeArguments != null ||
      type.question != null) {
    return null;
  }
  return unions[type.name.lexeme];
}

DvEdit _rewrite(Expression target, Map<String, List<String>> unions) {
  switch (target) {
    case AsExpression(:final expression, :final type):
      final members = _unionOf(type, unions);
      return DvEdit(target.offset, target.end, (writer) {
        writer
          ..generate('(switch (', target.offset, target.end)
          ..copy(expression.offset, expression.end);
        if (members == null) {
          writer
            ..generate(') { ', target.offset, target.end)
            ..copy(type.offset, type.end)
            ..generate(
              ' dvValue => dvValue, _ => null })',
              target.offset,
              target.end,
            );
        } else {
          final checks = members.map((m) => 'dvValue is $m').join(' || ');
          writer.generate(
            ') { final dvValue when $checks => dvValue, _ => null })',
            target.offset,
            target.end,
          );
        }
      });
    case IsExpression(:final expression, :final type, :final notOperator):
      final members = _unionOf(type, unions)!;
      final negated = notOperator != null;
      return DvEdit(target.offset, target.end, (writer) {
        if (expression is SimpleIdentifier) {
          final name = expression.name;
          final checks = members
              .map((m) => negated ? '$name is! $m' : '$name is $m')
              .join(negated ? ' && ' : ' || ');
          writer.generate('($checks)', target.offset, target.end);
          return;
        }
        final patterns = members.map((m) => '$m _').join(' || ');
        writer
          ..generate('(switch (', target.offset, target.end)
          ..copy(expression.offset, expression.end)
          ..generate(
            ') { $patterns => ${!negated}, _ => $negated })',
            target.offset,
            target.end,
          );
      });
    default:
      throw StateError('not a target: $target');
  }
}

// ---------------------------------------------------------------------------

(int, int) _lineAndColumn(String text, int offset) {
  var line = 1;
  var lineStart = 0;
  final end = offset.clamp(0, text.length);
  for (var i = 0; i < end; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      line++;
      lineStart = i + 1;
    }
  }
  return (line, end - lineStart + 1);
}

int _offsetOfLine(String text, int line) {
  var current = 1;
  for (var i = 0; i < text.length; i++) {
    if (current == line) return i;
    if (text.codeUnitAt(i) == 0x0A) current++;
  }
  return text.length;
}

/// The 1-based line and column of [offset] in [text].
(int, int) dvLineAndColumn(String text, int offset) =>
    _lineAndColumn(text, offset);
