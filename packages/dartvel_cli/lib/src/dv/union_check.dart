/// The union-type checker: the part of `.dv` that needs types.
///
/// A union type lowers to its members' common supertype (`Object` for
/// `int | String`), so Dart alone would accept any object where an `Id` is
/// expected. After lowering, this pass resolves the generated Dart with the
/// stock analyzer and holds every union to its members:
///
/// - an argument, a typed variable's initializer, an assignment, a return or
///   a list element whose target type is a union must be one of the members
///   (or the union itself);
/// - a `switch` expression over a union must handle every member, and when it
///   does, the generated Dart gets the `_` arm Dart needs to accept it.
///
/// It uses the analyzer as a library, with the generated files as in-memory
/// overlays, so the check needs no file written and no analyzer fork.
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/dart/element/type_system.dart';
import 'package:analyzer/file_system/overlay_file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:path/path.dart' as p;

import 'source_map.dart';

/// One problem the checker found, at an offset in a generated file.
final class DvUnionFinding {
  const DvUnionFinding(
    this.dartPath,
    this.offset,
    this.length,
    this.code,
    this.message,
  );
  final String dartPath;
  final int offset;
  final int length;
  final String code;
  final String message;
}

final class DvUnionCheck {
  DvUnionCheck(this.findings, this.edits);
  final List<DvUnionFinding> findings;

  /// Per generated file, the `_` arms to add to exhaustive switches.
  final Map<String, List<DvEdit>> edits;
}

/// The checker's name for the record that carries a union's member types
/// into the analysis (only in the overlay, never in a written file).
String _carrier(String union) => '_dv\$$union';

/// Checks [files] (generated path to Dart text) of the project at [root].
/// [declared] gives, per generated path, the unions that file declares.
Future<DvUnionCheck> checkUnions({
  required String root,
  required Map<String, String> files,
  required Map<String, Map<String, List<String>>> declared,
}) async {
  final overlay = OverlayResourceProvider(PhysicalResourceProvider.INSTANCE);
  files.forEach((path, dart) {
    final unions = declared[path] ?? const {};
    final carriers = StringBuffer(dart);
    unions.forEach((name, members) {
      carriers.write('\ntypedef ${_carrier(name)} = (${members.join(', ')});');
    });
    overlay.setOverlay(
      path,
      content: carriers.toString(),
      modificationStamp: DateTime.now().microsecondsSinceEpoch,
    );
  });
  final collection = AnalysisContextCollection(
    includedPaths: [p.normalize(p.absolute(root))],
    resourceProvider: overlay,
    sdkPath: dvDartSdkPath(),
  );

  // The member types of every union, keyed by library and name.
  final members = <String, (List<DartType>, String)>{};
  final resolved = <String, ResolvedUnitResult>{};
  for (final path in files.keys) {
    final context = collection.contextFor(path);
    final result = await context.currentSession.getResolvedUnit(path);
    if (result is! ResolvedUnitResult) continue;
    resolved[path] = result;
    final unions = declared[path] ?? const {};
    for (final alias in result.libraryElement.typeAliases) {
      final name = alias.name;
      if (name == null || !name.startsWith('_dv\$')) continue;
      final union = name.substring(4);
      final record = alias.aliasedType;
      if (record is! RecordType || !unions.containsKey(union)) continue;
      members['${result.libraryElement.uri}#$union'] = (
        [for (final field in record.positionalFields) field.type],
        unions[union]!.join(' | '),
      );
    }
  }

  final findings = <DvUnionFinding>[];
  final edits = <String, List<DvEdit>>{};
  for (final MapEntry(key: path, value: result) in resolved.entries) {
    final visitor = _Checker(
      path: path,
      text: files[path]!,
      typeSystem: result.libraryElement.typeSystem,
      nullType: result.typeProvider.nullType,
      members: members,
    );
    result.unit.accept(visitor);
    findings.addAll(visitor.findings);
    if (visitor.edits.isNotEmpty) edits[path] = visitor.edits;
  }
  await collection.dispose();
  return DvUnionCheck(findings, edits);
}

final class _Checker extends RecursiveAstVisitor<void> {
  _Checker({
    required this.path,
    required this.text,
    required this.typeSystem,
    required this.nullType,
    required this.members,
  });

  final String path;
  final String text;
  final TypeSystem typeSystem;
  final DartType nullType;
  final Map<String, (List<DartType>, String)> members;
  final findings = <DvUnionFinding>[];
  final edits = <DvEdit>[];

  String? _key(DartType? type) {
    final alias = type?.alias;
    if (alias == null) return null;
    final key = '${alias.element.library.uri}#${alias.element.name}';
    return members.containsKey(key) ? key : null;
  }

  bool _inFile(AstNode node) => node.end <= text.length;

  void _check(Expression expression, DartType? target) {
    final key = _key(target);
    if (key == null || !_inFile(expression)) return;
    final type = expression.staticType;
    if (type == null || type is DynamicType || type is NeverType) return;
    if (type is InvalidType) return;
    if (_key(type) == key) return;
    final (types, shown) = members[key]!;
    if (types.any((member) => typeSystem.isSubtypeOf(type, member))) return;
    findings.add(
      DvUnionFinding(
        path,
        expression.offset,
        expression.length,
        'dv_union_type',
        'a `${type.getDisplayString()}` is not one of `$shown`',
      ),
    );
  }

  @override
  void visitArgumentList(ArgumentList node) {
    for (final argument in node.arguments) {
      _check(
        argument.argumentExpression,
        argument.correspondingParameter?.type,
      );
    }
    super.visitArgumentList(node);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final initializer = node.initializer;
    final list = node.parent;
    if (initializer != null && list is VariableDeclarationList) {
      _check(initializer, list.type?.type);
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    if (node.operator.lexeme == '=') {
      _check(node.rightHandSide, node.writeType);
    }
    super.visitAssignmentExpression(node);
  }

  DartType? _returnType(AstNode node) {
    final body = node.thisOrAncestorOfType<FunctionBody>();
    if (body == null || body.isAsynchronous || body.isGenerator) return null;
    final owner = body.parent;
    if (owner is MethodDeclaration) return owner.returnType?.type;
    if (owner is FunctionExpression) {
      final declaration = owner.parent;
      if (declaration is FunctionDeclaration) {
        return declaration.returnType?.type;
      }
    }
    return null;
  }

  @override
  void visitReturnStatement(ReturnStatement node) {
    final expression = node.expression;
    if (expression != null) _check(expression, _returnType(node));
    super.visitReturnStatement(node);
  }

  @override
  void visitExpressionFunctionBody(ExpressionFunctionBody node) {
    _check(node.expression, _returnType(node.expression));
    super.visitExpressionFunctionBody(node);
  }

  @override
  void visitListLiteral(ListLiteral node) {
    final arguments = node.typeArguments?.arguments;
    if (arguments != null && arguments.length == 1) {
      for (final element in node.elements) {
        if (element is Expression) _check(element, arguments.single.type);
      }
    }
    super.visitListLiteral(node);
  }

  /// The types a pattern matches every value of; null means everything.
  List<DartType?> _covers(DartPattern pattern) => switch (pattern) {
    DeclaredVariablePattern(:final type) => [type?.type],
    WildcardPattern(:final type) => [type?.type],
    ObjectPattern(:final type, :final fields) when fields.isEmpty => [
      type.type,
    ],
    LogicalOrPattern(:final leftOperand, :final rightOperand) => [
      ..._covers(leftOperand),
      ..._covers(rightOperand),
    ],
    ParenthesizedPattern(:final pattern) => _covers(pattern),
    ConstantPattern(:final expression) when expression is NullLiteral => [
      nullType,
    ],
    _ => const [],
  };

  @override
  void visitSwitchExpression(SwitchExpression node) {
    super.visitSwitchExpression(node);
    final key = _key(node.expression.staticType);
    if (key == null || !_inFile(node)) return;
    final covered = <DartType>[];
    for (final arm in node.cases) {
      if (arm.guardedPattern.whenClause != null) continue;
      for (final type in _covers(arm.guardedPattern.pattern)) {
        if (type == null) return; // `_` or `var x`: Dart is satisfied
        covered.add(type);
      }
    }
    final (types, shown) = members[key]!;
    final missing = [
      for (final member in types)
        if (!covered.any((type) => typeSystem.isSubtypeOf(member, type)))
          member,
    ];
    if (missing.isNotEmpty) {
      final names = missing.map((t) => '`${t.getDisplayString()}`').join(', ');
      findings.add(
        DvUnionFinding(
          path,
          node.switchKeyword.offset,
          node.switchKeyword.length,
          'dv_union_switch',
          'this switch does not handle $names (it is a `$shown`)',
        ),
      );
      return;
    }
    edits.add(_unreachableArm(node, shown));
  }

  /// The `_` arm Dart needs: the switch already handles every member.
  DvEdit _unreachableArm(SwitchExpression node, String shown) {
    final close = node.rightBracket;
    final arm = "_ => throw StateError('not one of $shown')";
    var lineStart = close.offset;
    while (lineStart > 0 && text.codeUnitAt(lineStart - 1) == 0x20) {
      lineStart--;
    }
    final ownLine = lineStart == 0 || text.codeUnitAt(lineStart - 1) == 0x0A;
    final start = node.offset;
    final end = node.end;
    if (ownLine) {
      final indent = ' ' * (close.offset - lineStart + 2);
      return DvEdit(lineStart, lineStart, (writer) {
        writer.generate('$indent$arm,\n', start, end);
      });
    }
    final previous = close.previous!;
    if (previous.lexeme == ',') {
      return DvEdit(close.offset, close.offset, (writer) {
        writer.generate('$arm, ', start, end);
      });
    }
    return DvEdit(previous.end, previous.end, (writer) {
      writer.generate(', $arm', start, end);
    });
  }
}

/// The Dart SDK the analyzer reads `dart:` libraries from: the running
/// `dart`, then `DART_SDK`, then Flutter's, then the `dart` on PATH.
String? dvDartSdkPath() {
  bool isSdk(String path) =>
      File(p.join(path, 'version')).existsSync() &&
      Directory(p.join(path, 'lib')).existsSync();

  final executable = Platform.resolvedExecutable;
  final name = p.basenameWithoutExtension(executable);
  if (name == 'dart') {
    final sdk = p.dirname(p.dirname(executable));
    if (isSdk(sdk)) return sdk;
  }
  final fromEnv = Platform.environment['DART_SDK'];
  if (fromEnv != null && isSdk(fromEnv)) return fromEnv;
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    final sdk = p.join(flutterRoot, 'bin', 'cache', 'dart-sdk');
    if (isSdk(sdk)) return sdk;
  }
  final separator = Platform.isWindows ? ';' : ':';
  for (final dir in (Platform.environment['PATH'] ?? '').split(separator)) {
    final candidate = File(
      p.join(dir, Platform.isWindows ? 'dart.exe' : 'dart'),
    );
    if (!candidate.existsSync()) continue;
    final real = candidate.resolveSymbolicLinksSync();
    final bin = p.dirname(real);
    final flutterSdk = p.join(bin, 'cache', 'dart-sdk');
    if (isSdk(flutterSdk)) return flutterSdk;
    final sdk = p.dirname(bin);
    if (isSdk(sdk)) return sdk;
  }
  return null;
}
