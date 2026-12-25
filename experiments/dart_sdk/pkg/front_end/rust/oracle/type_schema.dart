// The upstream side of the type-schema oracle (not a mirrored file; see
// ../README.md): runs this checkout's `TypeSchemaEnvironment` (subtyping and
// standard bounds of type schemas), `greatestClosure`/`leastClosure`,
// `isKnown` and the context types of the special-cased `int`/`double`
// operators (lib/src/type_inference/type_schema*.dart, standard_bounds.dart)
// and writes each question with upstream's answer, as
// tests/type_schema_oracle.rs asks the Rust port. It reuses pkg/kernel's
// oracle tool (../../../kernel/rust/oracle/type_algebra.dart) for the type
// grammar (with `unk` for the unknown type `_`), the random types and the
// question format.
//
//   corpus <out dir> <seed> <pairs> <input.dill>...
//     for each component, <pairs> pairs of schemas: random and related
//     types over its own hierarchy (as the kernel oracle builds them) with
//     the unknown type put in place of some of their parts, and pairs of a
//     context schema with a numeric operand type.
//
//   tests <out dir>
//     the vectors of upstream's own tests: type_schema_elimination_nnbd_test
//     (greatest and least closures) and the literal `checkLowerBound`,
//     `checkUpperBound`, `checkIsSubtype` and `checkIsNotSubtype` calls of
//     type_schema_environment_test, each in its test's environment.
//
// Questions: ssub (s <: t), slub, sglb, gclosure and lclosure (of s),
// isknown (of s), envtop (`TypeSchemaEnvironment.isTop` of s), binop and
// ternop (the operator context types for context s and operand t).
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:front_end/src/type_inference/type_schema.dart';
import 'package:front_end/src/type_inference/type_schema_elimination.dart';
import 'package:front_end/src/type_inference/type_schema_environment.dart';
import 'package:kernel/ast.dart';
import 'package:kernel/binary/ast_from_binary.dart';
import 'package:kernel/binary/ast_to_binary.dart';
import 'package:kernel/class_hierarchy.dart';
import 'package:kernel/testing/type_parser_environment.dart';

import '../../../kernel/rust/oracle/type_algebra.dart' as kernel_oracle;

void main(List<String> arguments) {
  if (arguments.isNotEmpty && arguments[0] == 'corpus' && arguments.length >= 5) {
    final Directory out = Directory(arguments[1])..createSync(recursive: true);
    final int seed = int.parse(arguments[2]);
    final int pairs = int.parse(arguments[3]);
    for (final String input in arguments.skip(4)) {
      final Component component = Component();
      BinaryBuilder(File(input).readAsBytesSync()).readComponent(component);
      final String name = input.substring(input.lastIndexOf('/') + 1);
      final StringBuffer buffer = StringBuffer();
      SchemaCases(component, Random(seed), buffer).run(pairs);
      File('${out.path}/$name.types').writeAsStringSync('$buffer');
    }
    return;
  }
  if (arguments.length == 2 && arguments[0] == 'tests') {
    UpstreamSchemaTests(Directory(arguments[1])..createSync(recursive: true)).run();
    return;
  }
  stderr.writeln('usage: type_schema.dart corpus <out dir> <seed> <pairs> <input.dill>...\n'
      '       type_schema.dart tests <out dir>');
  exit(64);
}

String _answer(String Function() compute) {
  try {
    return compute();
  } catch (_) {
    return 'throw';
  }
}

String _bool(bool value) => value ? 'true' : 'false';

/// Asks [environment] every schema question about the pair.
void askAll(kernel_oracle.Questions questions, TypeSchemaEnvironment environment, kernel_oracle.TypeWriter writer,
    List<Object> parameters, DartType s, DartType t) {
  final DartType objectNullable = environment.coreTypes.objectNullableRawType;
  questions.ask('ssub', writer, parameters, s, t, _answer(() => _bool(environment.isSubtypeOf(s, t))));
  questions.ask('ssub', writer, parameters, t, s, _answer(() => _bool(environment.isSubtypeOf(t, s))));
  questions.ask('slub', writer, parameters, s, t, _answer(() => writer.write(environment.getStandardUpperBound(s, t))));
  questions.ask('sglb', writer, parameters, s, t, _answer(() => writer.write(environment.getStandardLowerBound(s, t))));
  questions.ask('gclosure', writer, parameters, s, t,
      _answer(() => writer.write(greatestClosure(s, topType: objectNullable))));
  questions.ask('lclosure', writer, parameters, s, t,
      _answer(() => writer.write(leastClosure(s, coreTypes: environment.coreTypes))));
  questions.ask('isknown', writer, parameters, s, t, _answer(() => _bool(isKnown(s))));
  questions.ask('envtop', writer, parameters, s, t, _answer(() => _bool(environment.isTop(s))));
}

/// The operator context questions for a context schema and an operand type.
void askOperators(kernel_oracle.Questions questions, TypeSchemaEnvironment environment, kernel_oracle.TypeWriter writer,
    DartType context, DartType operand) {
  questions.ask('binop', writer, const [], context, operand,
      _answer(() => writer.write(environment.getContextTypeOfSpecialCasedBinaryOperator(context, operand, context))));
  questions.ask('ternop', writer, const [], context, operand,
      _answer(() => writer.write(environment.getContextTypeOfSpecialCasedTernaryOperator(context, operand, context))));
}

class SchemaCases {
  final Component component;
  final Random random;
  final StringBuffer out;
  late final kernel_oracle.CorpusCases cases = kernel_oracle.CorpusCases(component, random, StringBuffer());
  late final TypeSchemaEnvironment environment = TypeSchemaEnvironment(cases.coreTypes, cases.hierarchy);

  SchemaCases(this.component, this.random, this.out);

  /// [type] with the unknown type in place of some of its parts.
  DartType schemaOf(DartType type, {bool top = true}) {
    if (random.nextInt(top ? 8 : 4) == 0) return const UnknownType();
    DartType go(DartType t) => schemaOf(t, top: false);
    switch (type) {
      case InterfaceType():
        if (type.typeArguments.isEmpty) return type;
        return InterfaceType(type.classNode, type.declaredNullability, DartTypeList.from(type.typeArguments.map(go).toList()));
      case FutureOrType():
        return FutureOrType(go(type.typeArgument), type.declaredNullability);
      case RecordType():
        return RecordType(
          DartTypeList.from(type.positional.map(go).toList()),
          NamedDartTypeList.from([for (final NamedType n in type.named) NamedType(n.name, go(n.type), isRequired: n.isRequired)]),
          type.declaredNullability,
        );
      case FunctionType() when type.typeParameters.isEmpty:
        return FunctionType(
          DartTypeList.from(type.positionalParameters.map(go).toList()),
          go(type.returnType),
          type.declaredNullability,
          namedParameters: NamedDartTypeList.from(
              [for (final NamedType n in type.namedParameters) NamedType(n.name, go(n.type), isRequired: n.isRequired)]),
          requiredParameterCount: type.requiredParameterCount,
        );
      default:
        return type;
    }
  }

  DartType numeric() {
    final coreTypes = cases.coreTypes;
    return switch (random.nextInt(9)) {
      0 => coreTypes.intNonNullableRawType,
      1 => coreTypes.doubleNonNullableRawType,
      2 => coreTypes.numNonNullableRawType,
      3 => coreTypes.intNullableRawType,
      4 => const NeverType.nonNullable(),
      5 => coreTypes.objectNonNullableRawType,
      6 => const UnknownType(),
      7 => FutureOrType(coreTypes.numNonNullableRawType, Nullability.nonNullable),
      _ => cases.randomType(1),
    };
  }

  void run(int pairs) {
    final kernel_oracle.Questions questions = kernel_oracle.Questions(environment, cases.coreTypes, out);
    final List<Class> generic = cases.classes.where((Class c) => c.typeParameters.isNotEmpty).toList();
    for (int i = 0; i < pairs; i++) {
      cases.context = random.nextBool() && generic.isNotEmpty ? cases.pick(generic) : null;
      final DartType s = cases.randomType(1 + random.nextInt(3));
      final DartType t = cases.related(s);
      askAll(questions, environment, kernel_oracle.TypeWriter(), const [], schemaOf(s), schemaOf(t));
      askOperators(questions, environment, kernel_oracle.TypeWriter(), numeric(), numeric());
    }
  }
}

/// The vectors of upstream's own tests.
class UpstreamSchemaTests {
  final Directory out;

  UpstreamSchemaTests(this.out);

  static final Map<String, DartType Function()> additionalTypes = {'UNKNOWN': () => const UnknownType()};

  void run() {
    _elimination();
    _environment();
  }

  void _writeDill(String name, Component component) {
    final BytesSink sink = BytesSink();
    BinaryPrinter(sink).writeComponentFile(component);
    File('${out.path}/$name.dill').writeAsBytesSync(sink.builder.takeBytes());
  }

  void _elimination() {
    final String source = File(_test('type_schema_elimination_nnbd_test.dart')).readAsStringSync();
    final Env env = Env('');
    final TypeSchemaEnvironment environment = TypeSchemaEnvironment(env.coreTypes, ClassHierarchy(env.component, env.coreTypes));
    final StringBuffer buffer = StringBuffer();
    final kernel_oracle.Questions questions = kernel_oracle.Questions(environment, env.coreTypes, buffer);
    final kernel_oracle.TypeWriter writer = kernel_oracle.TypeWriter();
    int count = 0;
    for (final RegExpMatch m in RegExp(r'\b(testGreatest|testLeast)\(\s*"([^"]*)"\s*,\s*"([^"]*)"\s*,?\s*\)').allMatches(source)) {
      final DartType type = env.parseType(m.group(2)!, additionalTypes: additionalTypes);
      final DartType expected = env.parseType(m.group(3)!, additionalTypes: additionalTypes);
      final bool greatest = m.group(1) == 'testGreatest';
      final DartType actual = greatest
          ? greatestClosure(type, topType: env.coreTypes.objectNullableRawType)
          : leastClosure(type, coreTypes: env.coreTypes);
      if (actual != expected) throw 'type_schema_elimination_nnbd_test: upstream disagrees with its test on ${m.group(0)}';
      questions.ask(greatest ? 'gclosure' : 'lclosure', writer, const [], type, type, writer.write(expected));
      count++;
    }
    stderr.writeln('type_schema_elimination_nnbd_test: $count vectors');
    File('${out.path}/type_schema_elimination_nnbd_test.types').writeAsStringSync('$buffer');
    _writeDill('type_schema_elimination_nnbd_test', env.component);
  }

  /// type_schema_environment_test: one environment (and file pair) per
  /// test method that calls `parseTestLibrary` with a literal.
  void _environment() {
    final String source = File(_test('type_schema_environment_test.dart')).readAsStringSync();
    final List<String> methods = source.split(RegExp(r'\n  void test_')).skip(1).toList();
    int count = 0;
    int skipped = 0;
    int index = 0;
    final StringBuffer list = StringBuffer();
    for (final String method in methods) {
      final String name = 'env_${method.substring(0, method.indexOf('('))}';
      final List<String>? library = _literalArguments(method, 'parseTestLibrary');
      if (library == null || library.length != 1) continue;
      final List<_Vector> vectors = [];
      for (final (String call, String arguments) in _calls(method, const ['checkLowerBound', 'checkUpperBound', 'checkIsSubtype', 'checkIsNotSubtype'])) {
        final _Vector? v = _Vector.parse(call, arguments);
        if (v == null) {
          skipped++;
        } else {
          vectors.add(v);
        }
      }
      if (vectors.isEmpty) continue;
      final Env env = Env(library.single);
      final TypeSchemaEnvironment environment = TypeSchemaEnvironment(env.coreTypes, ClassHierarchy(env.component, env.coreTypes));
      final StringBuffer buffer = StringBuffer();
      final kernel_oracle.Questions questions = kernel_oracle.Questions(environment, env.coreTypes, buffer);
      for (final _Vector v in vectors) {
        final TypeWriter writer = TypeWriter();
        final List<Object> declared = [];
        if (v.typeParameters.isNotEmpty) {
          for (final TypeParameter p in env.extendWithTypeParameters(v.typeParameters)) {
            writer.declared[p] = p.name!;
            declared.add(p);
          }
        }
        DartType parse(String text) => env.parseType(text, additionalTypes: additionalTypes);
        DartType type1 = parse(v.type1);
        DartType type2 = parse(v.type2);
        if (v.nonNull1) type1 = type1.toNonNull();
        if (v.nonNull2) type2 = type2.toNonNull();
        switch (v.call) {
          case 'checkIsSubtype' || 'checkIsNotSubtype':
            final bool expected = v.call == 'checkIsSubtype';
            if (environment.performSubtypeCheck(type1, type2).isSuccess() != expected) {
              throw 'type_schema_environment_test: upstream disagrees with its test on $name ${v.type1} <: ${v.type2}';
            }
            questions.ask('ssub', writer, declared, type1, type2, _bool(expected));
          default:
            final bool upper = v.call == 'checkUpperBound';
            final DartType expected = parse(v.bound!);
            final DartType actual =
                upper ? environment.getStandardUpperBound(type1, type2) : environment.getStandardLowerBound(type1, type2);
            if (actual != expected) {
              throw 'type_schema_environment_test: upstream disagrees with its test on $name ${v.type1} ${v.type2}';
            }
            questions.ask(upper ? 'slub' : 'sglb', writer, declared, type1, type2, writer.write(expected));
        }
        count++;
      }
      final String file = '${index.toString().padLeft(2, '0')}_$name';
      index++;
      File('${out.path}/$file.types').writeAsStringSync('$buffer');
      _writeDill(file, env.component);
      list.writeln(file);
    }
    File('${out.path}/environment_tests.txt').writeAsStringSync('$list');
    stderr.writeln('type_schema_environment_test: $count vectors ($skipped calls not literal)');
  }
}

typedef TypeWriter = kernel_oracle.TypeWriter;

class _Vector {
  final String call, type1, type2, typeParameters;
  final String? bound;
  final bool nonNull1, nonNull2;

  _Vector(this.call, this.type1, this.type2, this.bound, this.typeParameters, this.nonNull1, this.nonNull2);

  static _Vector? parse(String call, String arguments) {
    if (call == 'checkIsSubtype' || call == 'checkIsNotSubtype') {
      final List<String>? strings = _positionalLiterals(arguments);
      if (strings == null || strings.length != 2) return null;
      return _Vector(call, strings[0], strings[1], null, '', false, false);
    }
    final String? type1 = _named(arguments, 'type1');
    final String? type2 = _named(arguments, 'type2');
    final String? bound = _named(arguments, call == 'checkUpperBound' ? 'upperBound' : 'lowerBound');
    if (type1 == null || type2 == null || bound == null) return null;
    final String typeParameters = _named(arguments, 'typeParameters') ?? '';
    if (RegExp(r'typeParameters:').hasMatch(arguments) && _named(arguments, 'typeParameters') == null) return null;
    return _Vector(call, type1, type2, bound, typeParameters, RegExp(r'nonNull1:\s*true').hasMatch(arguments),
        RegExp(r'nonNull2:\s*true').hasMatch(arguments));
  }
}

/// A test file of pkg/front_end/test/type_inference beside the
/// `package:kernel` the tool runs (the upstream checkout).
String _test(String name) => Isolate.resolvePackageUriSync(Uri.parse('package:kernel/ast.dart'))!
    .resolve('../../front_end/test/type_inference/$name')
    .toFilePath();

/// Each `<name>(...)` call of [names] in [text], with its argument text
/// (balanced parentheses, strings skipped).
List<(String, String)> _calls(String text, List<String> names) {
  final List<(String, String)> result = [];
  final RegExp start = RegExp('\\b(${names.join('|')})\\(');
  for (final RegExpMatch m in start.allMatches(text)) {
    final int end = _matchingParen(text, m.end - 1);
    if (end < 0) continue;
    result.add((m.group(1)!, text.substring(m.end, end)));
  }
  return result;
}

int _matchingParen(String text, int open) {
  int depth = 0;
  for (int i = open; i < text.length; i++) {
    final String c = text[i];
    if (c == '"' || c == "'") {
      final bool triple = text.startsWith(c * 3, i);
      final String quote = triple ? c * 3 : c;
      final int close = text.indexOf(quote, i + quote.length);
      if (close < 0) return -1;
      i = close + quote.length - 1;
      continue;
    }
    if (c == '(') depth++;
    if (c == ')') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

/// The literal string arguments of the first `<call>(...)` in [text], or
/// null when one is not a literal.
List<String>? _literalArguments(String text, String call) {
  final List<(String, String)> calls = _calls(text, [call]);
  if (calls.isEmpty) return null;
  return _positionalLiterals(calls.first.$2);
}

/// [arguments] as comma-separated string literals (adjacent literals
/// concatenated); null when anything else is there.
List<String>? _positionalLiterals(String arguments) {
  final List<String> result = [];
  int i = 0;
  StringBuffer? current;
  while (i < arguments.length) {
    final String c = arguments[i];
    if (c == ' ' || c == '\n' || c == '\r' || c == '\t') {
      i++;
    } else if (c == '"' || c == "'") {
      final bool triple = arguments.startsWith(c * 3, i);
      final String quote = triple ? c * 3 : c;
      final int close = arguments.indexOf(quote, i + quote.length);
      if (close < 0) return null;
      final String body = arguments.substring(i + quote.length, close);
      if (body.contains(r'$') || body.contains(r'\')) return null;
      (current ??= StringBuffer()).write(body);
      i = close + quote.length;
    } else if (c == ',') {
      if (current != null) result.add('$current');
      current = null;
      i++;
    } else if (arguments.startsWith('//', i)) {
      final int nl = arguments.indexOf('\n', i);
      i = nl < 0 ? arguments.length : nl;
    } else {
      return null;
    }
  }
  if (current != null) result.add('$current');
  return result;
}

/// The literal value of the named argument [name], or null.
String? _named(String arguments, String name) {
  final RegExpMatch? m = RegExp('\\b$name:').firstMatch(arguments);
  if (m == null) return null;
  // The value runs to the next top-level comma.
  int depth = 0;
  int i = m.end;
  final int start = i;
  for (; i < arguments.length; i++) {
    final String c = arguments[i];
    if (c == '"' || c == "'") {
      final bool triple = arguments.startsWith(c * 3, i);
      final String quote = triple ? c * 3 : c;
      final int close = arguments.indexOf(quote, i + quote.length);
      if (close < 0) return null;
      i = close + quote.length - 1;
      continue;
    }
    if (c == '(' || c == '[' || c == '{') depth++;
    if (c == ')' || c == ']' || c == '}') depth--;
    if (c == ',' && depth == 0) break;
  }
  final List<String>? literal = _positionalLiterals(arguments.substring(start, i));
  if (literal == null || literal.length != 1) return null;
  return literal.single;
}
