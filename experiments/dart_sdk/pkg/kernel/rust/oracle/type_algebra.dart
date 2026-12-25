// The upstream side of the type algebra oracle (not a mirrored file; see
// ../README.md): runs this package's subtype test, standard bounds, type
// equality, `norm`, `computeNonNull`, the type-parameter eliminators and
// the `CoreTypes` predicates (lib/src/types.dart,
// lib/src/standard_bounds.dart, lib/src/norm.dart, lib/src/non_null.dart,
// lib/type_algebra.dart) on type pairs, and writes each question with
// upstream's answer, as tests/type_algebra_oracle.rs asks the Rust port.
//
// Two sources of pairs:
//
//   corpus <out dir> <seed> <pairs> <input.dill>...
//     for each component, <pairs> pairs of types over its real class
//     hierarchy: types taken from its members' signatures and random types
//     built from its classes, typedefs, extension types and class type
//     parameters (with function, record, FutureOr, Never, Null, top types
//     and intersections), writing <out dir>/<input name>.types.
//
//   tests <out dir>
//     the vectors of upstream's own tests of these functions
//     (pkg/kernel/test/norm_test.dart, non_null_test.dart and the subtype
//     vectors of pkg/front_end/test/types/shared_type_tests.dart), each
//     parsed in the test's own environment (lib/testing/
//     type_parser_environment.dart); writes the environment's component as
//     <out dir>/<test>.dill and its questions as <out dir>/<test>.types,
//     with the test's expected answer and upstream's actual answer.
//
// The .types format, one question per line, tab separated:
//
//   <op> <params> <s> <t> <answer>
//
// op: sub (s <: t), eq (s == t), lub, glb (standard upper/lower bound),
// norm (of s), nonnull (computeNonNull of s), elim (eliminateToGreatest and
// eliminateToLeast of s's nominal parameters), pred (nullability, isTop,
// isBottom, isNull, isObject of s); answers that throw are `throw`.
// params: the free parameters the case declares (`-` for none),
// `;`-separated `<kind><name>=<bound>`, kind `N` (TypeParameter) or `S`
// (StructuralParameter). Types are written in the grammar of
// [TypeWriter]. Questions are answered in file order against one
// hierarchy per file, as the port does (upstream's hierarchy caches the
// ranked superclass lists it builds, and the legacy upper bound reads that
// cache).
//
// Usage: dart --packages=<config> type_algebra.dart corpus|tests ...
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:kernel/ast.dart';
import 'package:kernel/binary/ast_from_binary.dart';
import 'package:kernel/binary/ast_to_binary.dart';
import 'package:kernel/class_hierarchy.dart';
import 'package:kernel/core_types.dart';
import 'package:kernel/src/non_null.dart';
import 'package:kernel/src/norm.dart';
import 'package:kernel/src/bounds_checks.dart';
import 'package:kernel/src/hierarchy_based_type_environment.dart';
import 'package:kernel/src/types.dart';
import 'package:kernel/testing/type_parser_environment.dart';
import 'package:kernel/type_algebra.dart';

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
      CorpusCases(component, Random(seed), buffer).run(pairs);
      File('${out.path}/$name.types').writeAsStringSync('$buffer');
    }
    return;
  }
  if (arguments.length == 2 && arguments[0] == 'tests') {
    UpstreamTests(Directory(arguments[1])..createSync(recursive: true)).run();
    return;
  }
  stderr.writeln('usage: type_algebra.dart corpus <out dir> <seed> <pairs> <input.dill>...\n'
      '       type_algebra.dart tests <out dir>');
  exit(64);
}

/// Writes types in the oracle's grammar:
///
///   dyn | void | inv | null | never<n>
///   C"<library uri>::<class>"<n>[<args>]     interface type
///   D"<library uri>::<typedef>"<n>[<args>]   typedef type
///   E"<library uri>::<extension type>"<n>[<args>]
///   O<n>[<arg>]                              FutureOr
///   R<n>(<positional>,...|#name=<type>,...)  record
///   L<n>{<bound>;...}{<required>,...}{<optional>,...}{*#name=<type>,...}{<return>}
///   P<k><n>        the k-th structural parameter bound by an enclosing L
///   T"<library uri>::<class>"#<i><n>         a class's i-th type parameter
///   V<name><n>     a parameter the case declares
///   X(<left>&<right>)                        intersection
///
/// <n> is `!` (non-nullable), `?` (nullable) or `%` (undetermined), the
/// declared nullability; `*` marks a required named parameter.
class TypeWriter {
  final Map<Object, String> declared;
  final Map<StructuralParameter, int> _bound = {};

  TypeWriter([Map<Object, String>? declared]) : declared = declared ?? {};

  static String nullability(Nullability n) => switch (n) {
        Nullability.nonNullable => '!',
        Nullability.nullable => '?',
        Nullability.undetermined => '%',
      };

  static String declarationName(Library library, String name) => '"${library.importUri}::$name"';

  String write(DartType type) {
    _bound.clear();
    final StringBuffer buffer = StringBuffer();
    _write(type, buffer);
    return '$buffer';
  }

  void _list(List<DartType> types, StringBuffer buffer) {
    for (int i = 0; i < types.length; i++) {
      if (i > 0) buffer.write(',');
      _write(types[i], buffer);
    }
  }

  void _named(List<NamedType> types, StringBuffer buffer) {
    for (int i = 0; i < types.length; i++) {
      if (i > 0) buffer.write(',');
      if (types[i].isRequired) buffer.write('*');
      buffer.write('#${types[i].name}=');
      _write(types[i].type, buffer);
    }
  }

  void _write(DartType type, StringBuffer buffer) {
    switch (type) {
      case DynamicType():
        buffer.write('dyn');
      case VoidType():
        buffer.write('void');
      case InvalidType():
        buffer.write('inv');
      case NullType():
        buffer.write('null');
      case NeverType():
        buffer.write('never${nullability(type.declaredNullability)}');
      case InterfaceType():
        buffer.write('C${declarationName(type.classNode.enclosingLibrary, type.classNode.name)}');
        buffer.write(nullability(type.declaredNullability));
        buffer.write('[');
        _list(type.typeArguments, buffer);
        buffer.write(']');
      case TypedefType():
        buffer.write('D${declarationName(type.typedefNode.enclosingLibrary, type.typedefNode.name)}');
        buffer.write(nullability(type.declaredNullability));
        buffer.write('[');
        _list(type.typeArguments, buffer);
        buffer.write(']');
      case ExtensionType():
        final ExtensionTypeDeclaration declaration = type.extensionTypeDeclaration;
        buffer.write('E${declarationName(declaration.enclosingLibrary, declaration.name)}');
        buffer.write(nullability(type.declaredNullability));
        buffer.write('[');
        _list(type.typeArguments, buffer);
        buffer.write(']');
      case FutureOrType():
        buffer.write('O${nullability(type.declaredNullability)}[');
        _write(type.typeArgument, buffer);
        buffer.write(']');
      case RecordType():
        buffer.write('R${nullability(type.declaredNullability)}(');
        _list(type.positional, buffer);
        buffer.write('|');
        _named(type.named, buffer);
        buffer.write(')');
      case FunctionType():
        buffer.write('L${nullability(type.declaredNullability)}{');
        for (final StructuralParameter parameter in type.typeParameters) {
          _bound[parameter] = _bound.length;
        }
        for (int i = 0; i < type.typeParameters.length; i++) {
          if (i > 0) buffer.write(';');
          _write(type.typeParameters[i].bound, buffer);
        }
        buffer.write('}{');
        _list(type.positionalParameters.sublist(0, type.requiredParameterCount), buffer);
        buffer.write('}{');
        _list(type.positionalParameters.sublist(type.requiredParameterCount), buffer);
        buffer.write('}{');
        _named(type.namedParameters, buffer);
        buffer.write('}{');
        _write(type.returnType, buffer);
        buffer.write('}');
      case StructuralParameterType():
        final String? name = declared[type.parameter];
        final int? index = _bound[type.parameter];
        if (name != null) {
          buffer.write('V$name');
        } else if (index != null) {
          buffer.write('P$index');
        } else {
          buffer.write('P?');
        }
        buffer.write(nullability(type.declaredNullability));
      case TypeParameterType():
        _parameter(type.parameter, buffer);
        buffer.write(nullability(type.declaredNullability));
      case IntersectionType():
        buffer.write('X(');
        _write(type.left, buffer);
        buffer.write('&');
        _write(type.right, buffer);
        buffer.write(')');
      default:
        // front_end's `UnknownType` (the `_` of type schemas), by name: this
        // tool does not import the front end.
        if ('${type.runtimeType}' == 'UnknownType') {
          buffer.write('unk');
          return;
        }
        throw 'unsupported type ${type.runtimeType}';
    }
  }

  void _parameter(TypeParameter parameter, StringBuffer buffer) {
    final String? name = declared[parameter];
    if (name != null) {
      buffer.write('V$name');
      return;
    }
    final GenericDeclaration? declaration = parameter.declaration;
    if (declaration is Class) {
      buffer.write('T${declarationName(declaration.enclosingLibrary, declaration.name)}'
          '#${declaration.typeParameters.indexOf(parameter)}');
    } else {
      buffer.write('T?');
    }
  }
}

/// Asks upstream each question and writes it.
class Questions {
  final Types types;
  final CoreTypes coreTypes;
  final StringBuffer out;
  int count = 0;

  /// Whether to ask about lib/src/bounds_checks.dart too.
  bool boundsChecks = false;
  late final HierarchyBasedTypeEnvironment environment =
      HierarchyBasedTypeEnvironment(coreTypes, types.hierarchy as ClassHierarchy);

  Questions(this.types, this.coreTypes, this.out);

  /// The case's declared parameters, `-` for none.
  static String params(TypeWriter writer, List<Object> parameters) {
    if (parameters.isEmpty) return '-';
    return parameters.map((Object p) {
      final String kind = p is StructuralParameter ? 'S' : 'N';
      final DartType bound = p is StructuralParameter ? p.bound : (p as TypeParameter).bound;
      return '$kind${writer.declared[p]}=${writer.write(bound)}';
    }).join(';');
  }

  static String _answer(String Function() compute) {
    try {
      return compute();
    } catch (_) {
      return 'throw';
    }
  }

  void ask(String op, TypeWriter writer, List<Object> parameters, DartType s, DartType t, String answer) {
    out.writeln('$op\t${params(writer, parameters)}\t${writer.write(s)}\t${writer.write(t)}\t$answer');
    count++;
  }

  static String _bool(bool value) => value ? 'true' : 'false';

  /// Every question about the pair, in the order the port answers them.
  void all(TypeWriter writer, List<Object> parameters, DartType s, DartType t) {
    ask('sub', writer, parameters, s, t, _answer(() => _bool(types.isSubtypeOf(s, t))));
    ask('sub', writer, parameters, t, s, _answer(() => _bool(types.isSubtypeOf(t, s))));
    ask('eq', writer, parameters, s, t, _answer(() => _bool(s == t)));
    ask('lub', writer, parameters, s, t, _answer(() => writer.write(types.getStandardUpperBound(s, t))));
    ask('glb', writer, parameters, s, t, _answer(() => writer.write(types.getStandardLowerBound(s, t))));
    ask('norm', writer, parameters, s, t, _answer(() => writer.write(norm(coreTypes, s))));
    ask('nonnull', writer, parameters, s, t, _answer(() => writer.write(computeNonNull(s))));
    ask('elim', writer, parameters, s, t, _answer(() => elim(s)));
    ask('pred', writer, parameters, s, t, _answer(() => pred(s)));
    if (!boundsChecks) return;
    ask('superbounded', writer, parameters, s, t, _answer(() {
      final DartType? inverted = convertSuperBoundedToRegularBounded(environment, s);
      return inverted == null ? 'null' : writer.write(inverted);
    }));
    ask('issues', writer, parameters, s, t, _answer(() {
      final String a = issues(writer, findTypeArgumentIssues(s, environment, allowSuperBounded: true, areGenericArgumentsAllowed: false));
      final String b = issues(writer, findTypeArgumentIssues(s, environment, allowSuperBounded: false, areGenericArgumentsAllowed: true));
      return '$a~$b';
    }));
    ask('variance', writer, parameters, s, t, _answer(() {
      final Set<TypeParameter> nominal = {};
      _collectNominal(s, nominal);
      return nominal.map((TypeParameter p) => computeVariance(p, s).name).join(',');
    }));
    ask('hasgen', writer, parameters, s, t, _answer(() => _bool(hasGenericFunctionTypeAsTypeArgument(s))));
    if (s is InterfaceType && s.typeArguments.isNotEmpty) {
      ask('invissues', writer, parameters, s, t, _answer(() => issues(writer,
          findTypeArgumentIssuesForInvocation(s.classNode.typeParameters, s.typeArguments, environment,
              const NeverType.nonNullable(), areGenericArgumentsAllowed: false))));
    }
  }

  /// Questions about declarations rather than pairs: the bounds that
  /// instantiate to bounds gives each generic class and typedef, and
  /// `calculateBounds` of each extension type declaration.
  void declarations(Component component) {
    final TypeWriter writer = TypeWriter();
    for (final Library library in component.libraries) {
      for (final Class c in library.classes) {
        if (c.typeParameters.isEmpty) continue;
        final DartType raw = InterfaceType(c, Nullability.nonNullable, DartTypeList.filledWithDynamic(c.typeParameters.length));
        ask('bounds', writer, const [], raw, raw, _answer(() => writer.write(instantiateToBounds(raw, coreTypes.objectClass))));
      }
      for (final Typedef t in library.typedefs) {
        if (t.typeParameters.isEmpty || t.type == null) continue;
        final DartType raw = TypedefType(t, Nullability.nonNullable, DartTypeList.filledWithDynamic(t.typeParameters.length));
        ask('bounds', writer, const [], raw, raw, _answer(() => writer.write(instantiateToBounds(raw, coreTypes.objectClass))));
      }
      for (final ExtensionTypeDeclaration e in library.extensionTypeDeclarations) {
        if (e.typeParameters.isEmpty) continue;
        final DartType raw = ExtensionType(e, Nullability.nonNullable, DartTypeList.filledWithDynamic(e.typeParameters.length));
        ask('calcbounds', writer, const [], raw, raw,
            _answer(() => calculateBounds(e.typeParameters, coreTypes.objectClass).map(writer.write).join(',')));
      }
    }
  }

  /// `TypeArgumentIssue`s as text.
  static String issues(TypeWriter writer, List<TypeArgumentIssue> issues) {
    return '[' +
        issues.map((TypeArgumentIssue i) {
          final DartType? enclosing = i.enclosingType;
          final DartType? inverted = i.invertedType;
          return '${i.index}:${writer.write(i.argument)}|'
              '${enclosing == null ? '-' : writer.write(enclosing)}|'
              '${inverted == null ? '-' : writer.write(inverted)}|${i.isGenericTypeAsArgumentIssue ? 1 : 0}';
        }).join(',') +
        ']';
  }

  String elim(DartType s) {
    final Set<TypeParameter> nominal = {};
    _collectNominal(s, nominal);
    final TypeParameterEliminator eliminator = TypeParameterEliminator(
      structuralEliminationTargets: {},
      nominalEliminationTargets: nominal,
      coreTypes: coreTypes,
    );
    final TypeWriter writer = TypeWriter();
    return '${writer.write(eliminator.eliminateToGreatest(s))}~${writer.write(eliminator.eliminateToLeast(s))}';
  }

  String pred(DartType s) {
    return '${TypeWriter.nullability(s.nullability)}'
        '${coreTypes.isTop(s) ? 1 : 0}${coreTypes.isBottom(s) ? 1 : 0}'
        '${coreTypes.isNull(s) ? 1 : 0}${coreTypes.isObject(s) ? 1 : 0}';
  }

  static void _collectNominal(DartType type, Set<TypeParameter> into) {
    switch (type) {
      case TypeParameterType():
        into.add(type.parameter);
      case IntersectionType():
        into.add(type.left.parameter);
        _collectNominal(type.right, into);
      case InterfaceType():
        type.typeArguments.forEach((DartType t) => _collectNominal(t, into));
      case TypedefType():
        type.typeArguments.forEach((DartType t) => _collectNominal(t, into));
      case ExtensionType():
        type.typeArguments.forEach((DartType t) => _collectNominal(t, into));
      case FutureOrType():
        _collectNominal(type.typeArgument, into);
      case RecordType():
        type.positional.forEach((DartType t) => _collectNominal(t, into));
        type.named.forEach((NamedType t) => _collectNominal(t.type, into));
      case FunctionType():
        type.typeParameters.forEach((StructuralParameter p) => _collectNominal(p.bound, into));
        type.positionalParameters.forEach((DartType t) => _collectNominal(t, into));
        type.namedParameters.forEach((NamedType t) => _collectNominal(t.type, into));
        _collectNominal(type.returnType, into);
      default:
    }
  }
}

/// Random and corpus-derived pairs over one component.
class CorpusCases {
  final Component component;
  final Random random;
  final StringBuffer out;
  late final CoreTypes coreTypes = CoreTypes(component);
  late final ClassHierarchy hierarchy = ClassHierarchy(component, coreTypes);
  late final Types types = Types(hierarchy);
  final List<Class> classes = [];
  final List<Typedef> typedefs = [];
  final List<ExtensionTypeDeclaration> extensionTypes = [];
  final List<DartType> signatures = [];

  /// The class whose type parameters random types may use.
  Class? context;

  /// The structural parameters of the function types being built.
  final List<StructuralParameter> scope = [];

  CorpusCases(this.component, this.random, this.out) {
    for (final Library library in component.libraries) {
      classes.addAll(library.classes);
      typedefs.addAll(library.typedefs.where((Typedef t) => t.type != null));
      extensionTypes.addAll(library.extensionTypeDeclarations);
      for (final Class c in library.classes) {
        for (final Member member in [...c.fields, ...c.procedures]) {
          _signature(member, c);
        }
      }
    }
  }

  void _signature(Member member, Class enclosing) {
    final List<DartType> found = [];
    if (member is Field) {
      found.add(member.type);
    } else if (member is Procedure) {
      if (member.function.typeParameters.isNotEmpty) return;
      found.add(member.function.returnType);
      found.addAll(member.function.positionalParameters.map((v) => v.type));
      found.addAll(member.function.namedParameters.map((v) => v.type));
    }
    for (final DartType type in found) {
      if (_closedOver(type, enclosing, {})) signatures.add(type);
    }
  }

  /// Whether [type] names no parameter but [enclosing]'s and the
  /// structural parameters of its own function types.
  bool _closedOver(DartType type, Class enclosing, Set<StructuralParameter> bound) {
    bool go(DartType t) => _closedOver(t, enclosing, bound);
    switch (type) {
      case TypeParameterType():
        return type.parameter.declaration == enclosing;
      case StructuralParameterType():
        return bound.contains(type.parameter);
      case IntersectionType():
        return go(type.left) && go(type.right);
      case InterfaceType():
        return type.typeArguments.every(go);
      case TypedefType():
        return type.typeArguments.every(go);
      case ExtensionType():
        return type.typeArguments.every(go);
      case FutureOrType():
        return go(type.typeArgument);
      case RecordType():
        return type.positional.every(go) && type.named.every((NamedType n) => go(n.type));
      case FunctionType():
        final Set<StructuralParameter> inner = {...bound, ...type.typeParameters};
        bool goInner(DartType t) => _closedOver(t, enclosing, inner);
        return type.typeParameters.every((StructuralParameter p) => goInner(p.bound)) &&
            type.positionalParameters.every(goInner) &&
            type.namedParameters.every((NamedType n) => goInner(n.type)) &&
            goInner(type.returnType);
      case AuxiliaryType():
        return false;
      default:
        return true;
    }
  }

  T pick<T>(List<T> list) => list[random.nextInt(list.length)];

  Nullability randomNullability() => random.nextInt(10) < 7 ? Nullability.nonNullable : Nullability.nullable;

  DartType randomType(int depth) {
    final int roll = random.nextInt(100);
    if (depth <= 0 || roll < 8) {
      return switch (random.nextInt(9)) {
        0 => const DynamicType(),
        1 => const VoidType(),
        2 => const NullType(),
        3 => const NeverType.nonNullable(),
        4 => const NeverType.nullable(),
        5 => coreTypes.objectRawType(randomNullability()),
        6 => _parameterType() ?? coreTypes.intRawType(randomNullability()),
        _ => _interface(0),
      };
    }
    if (roll < 50) return _interface(depth);
    if (roll < 58) return FutureOrType(randomType(depth - 1), randomNullability());
    if (roll < 68) return _function(depth);
    if (roll < 74) return _record(depth);
    if (roll < 84) return _parameterType() ?? _interface(depth);
    if (roll < 88) return _intersection() ?? _interface(depth);
    if (roll < 91 && typedefs.isNotEmpty) {
      final Typedef typedef = pick(typedefs);
      return TypedefType(typedef, randomNullability(),
          DartTypeList.generate(typedef.typeParameters.length, (_) => randomType(depth - 1)));
    }
    if (roll < 95 && extensionTypes.isNotEmpty) {
      final ExtensionTypeDeclaration declaration = pick(extensionTypes);
      return ExtensionType(declaration, randomNullability(),
          DartTypeList.generate(declaration.typeParameters.length, (_) => randomType(depth - 1)));
    }
    if (roll < 98 && signatures.isNotEmpty && context == null) return pick(signatures);
    return _interface(depth);
  }

  /// Classes most programs name: the public classes of the core libraries
  /// and every class outside `dart:`.
  late final List<Class> hot = [
    for (final Class c in classes)
      if (!c.enclosingLibrary.importUri.isScheme('dart') ||
          (!c.name.startsWith('_') &&
              const {'dart:core', 'dart:async', 'dart:collection', 'dart:typed_data'}
                  .contains('${c.enclosingLibrary.importUri}')))
        c,
  ];

  /// Each class's subclasses (closed world), for sibling pairs.
  late final Map<Class, List<Class>> subclasses = () {
    final Map<Class, List<Class>> map = {};
    for (final Class c in hot) {
      for (final Class sup in (hierarchy as ClosedWorldClassHierarchy).getAllSupertypeClassesForTesting(c)) {
        (map[sup] ??= []).add(c);
      }
    }
    return map;
  }();

  DartType _interface(int depth) {
    final Class c = hot.isNotEmpty && random.nextInt(10) < 7 ? pick(hot) : pick(classes);
    if (depth <= 0) return coreTypes.rawType(c, randomNullability());
    return InterfaceType(c, randomNullability(), DartTypeList.generate(c.typeParameters.length, (_) => randomType(depth - 1)));
  }

  DartType? _parameterType() {
    final List<DartType> candidates = [
      if (context != null)
        for (final TypeParameter p in context!.typeParameters) TypeParameterType.withDefaultNullability(p),
      for (final StructuralParameter p in scope) StructuralParameterType.withDefaultNullability(p),
    ];
    if (candidates.isEmpty) return null;
    final DartType type = pick(candidates);
    return random.nextInt(4) == 0 ? type.withDeclaredNullability(Nullability.nullable) : type;
  }

  DartType? _intersection() {
    if (context == null || context!.typeParameters.isEmpty) return null;
    final TypeParameter parameter = pick(context!.typeParameters);
    final TypeParameterType left = TypeParameterType.withDefaultNullability(parameter);
    DartType right = computeNonNull(parameter.bound);
    if (random.nextBool()) {
      // A promotion to a subtype of the bound.
      for (int i = 0; i < 8; i++) {
        final DartType candidate = _interface(1);
        if (types.isSubtypeOf(candidate, parameter.bound)) {
          right = candidate;
          break;
        }
      }
    }
    if (right is TypeParameterType || right is IntersectionType) return null;
    return IntersectionType(left, right);
  }

  DartType _function(int depth) {
    final int typeParameterCount = random.nextInt(5) == 0 ? 1 + random.nextInt(2) : 0;
    final List<StructuralParameter> parameters = [
      for (int i = 0; i < typeParameterCount; i++) StructuralParameter('X$i', const DynamicType(), const DynamicType()),
    ];
    scope.addAll(parameters);
    for (final StructuralParameter p in parameters) {
      p.bound = random.nextInt(3) == 0 ? randomType(depth - 1) : coreTypes.objectNullableRawType;
      p.defaultType = p.bound;
    }
    final int positional = random.nextInt(3);
    final bool named = random.nextInt(4) == 0;
    final int required = named ? positional : random.nextInt(positional + 1);
    final List<NamedType> namedTypes = [];
    if (named) {
      final List<String> names = ['a', 'b', 'c', 'd']..shuffle(random);
      final List<String> chosen = names.take(1 + random.nextInt(3)).toList()..sort();
      for (final String name in chosen) {
        namedTypes.add(NamedType(name, randomType(depth - 1), isRequired: random.nextInt(3) == 0));
      }
    }
    final FunctionType type = FunctionType(
      DartTypeList.generate(positional, (_) => randomType(depth - 1)),
      randomType(depth - 1),
      randomNullability(),
      namedParameters: NamedDartTypeList.from(namedTypes),
      typeParameters: StructuralParameterList.from(parameters),
      requiredParameterCount: required,
    );
    scope.removeRange(scope.length - parameters.length, scope.length);
    return type;
  }

  DartType _record(int depth) {
    final int positional = random.nextInt(3);
    final List<String> names = ['x', 'y', 'z']..shuffle(random);
    final List<String> chosen = names.take(random.nextInt(3)).toList()..sort();
    return RecordType(
      DartTypeList.generate(positional, (_) => randomType(depth - 1)),
      NamedDartTypeList.from([for (final String name in chosen) NamedType(name, randomType(depth - 1))]),
      randomNullability(),
    );
  }

  /// A type related to [s] (a supertype instance, the same class with other
  /// arguments, a nullability variant), or a random one.
  DartType related(DartType s) {
    if (s is InterfaceType && random.nextBool()) {
      final List<Class> supers = (hierarchy as ClosedWorldClassHierarchy).getAllSupertypeClassesForTesting(s.classNode);
      if (supers.isNotEmpty && random.nextBool()) {
        final Class sup = pick(supers);
        final InterfaceType? asInstance = hierarchy.getInterfaceTypeAsInstanceOfClass(s, sup);
        if (asInstance != null) return asInstance.withDeclaredNullability(randomNullability());
      }
      if (supers.isNotEmpty && random.nextBool()) {
        // A sibling: another subclass of one of its supertypes.
        final List<Class>? siblings = subclasses[pick(supers)];
        if (siblings != null && siblings.isNotEmpty) {
          final Class sibling = pick(siblings);
          return InterfaceType(
              sibling,
              randomNullability(),
              sibling.typeParameters.length == s.typeArguments.length && random.nextBool()
                  ? s.typeArguments
                  : DartTypeList.generate(sibling.typeParameters.length, (_) => randomType(1)));
        }
      }
      return InterfaceType(s.classNode, randomNullability(),
          DartTypeList.generate(s.classNode.typeParameters.length, (_) => randomType(1)));
    }
    if (random.nextInt(4) == 0) return s.withDeclaredNullability(randomNullability());
    return randomType(2 + random.nextInt(2));
  }

  void run(int pairs) {
    final Questions questions = Questions(types, coreTypes, out);
    questions.boundsChecks = true;
    questions.declarations(component);
    final List<Class> generic = classes.where((Class c) => c.typeParameters.isNotEmpty).toList();
    for (int i = 0; i < pairs; i++) {
      context = random.nextBool() && generic.isNotEmpty ? pick(generic) : null;
      final DartType s = random.nextInt(5) == 0 && signatures.isNotEmpty && context == null
          ? pick(signatures)
          : randomType(1 + random.nextInt(3));
      final DartType t = related(s);
      questions.all(TypeWriter(), const [], s, t);
    }
  }
}

/// The vectors of upstream's own tests.
class UpstreamTests {
  final Directory out;

  UpstreamTests(this.out);

  void run() {
    _norm();
    _nonNull();
    _subtypes();
  }

  /// One environment's cases: [cases] gets the environment and records
  /// questions with [Questions.ask].
  void _write(String name, Env env, void Function(Env env, Questions questions) cases) {
    final ClassHierarchy hierarchy = ClassHierarchy(env.component, env.coreTypes);
    final StringBuffer buffer = StringBuffer();
    final Questions questions = Questions(Types(hierarchy), env.coreTypes, buffer);
    cases(env, questions);
    File('${out.path}/$name.types').writeAsStringSync('$buffer');
    final BytesSink sink = BytesSink();
    BinaryPrinter(sink).writeComponentFile(env.component);
    File('${out.path}/$name.dill').writeAsBytesSync(sink.builder.takeBytes());
  }

  /// Declares [typeParameters] (`T extends B, ...`) in a copy of the
  /// environment and names them for the writer.
  static (TypeWriter, List<Object>, DartType Function(String)) _declare(
      Env base, String typeParameters, String structuralParameters) {
    final TypeWriter writer = TypeWriter();
    final List<Object> declared = [];
    final List<TypeParameter> nominal = base.extendWithTypeParameters(typeParameters);
    final List<StructuralParameter> structural = base.extendWithStructuralParameters(structuralParameters);
    for (final TypeParameter p in nominal) {
      writer.declared[p] = p.name!;
      declared.add(p);
    }
    for (final StructuralParameter p in structural) {
      writer.declared[p] = p.name!;
      declared.add(p);
    }
    return (writer, declared, base.parseType);
  }

  void _norm() {
    _write('norm_test', Env(''), (Env base, Questions questions) {
      for (final (String input, String output, String typeParameters) in normVectors) {
        final Env env = Env('');
        final (TypeWriter writer, List<Object> declared, DartType Function(String) parse) =
            _declare(env, typeParameters, '');
        final DartType inputType = parse(input);
        final DartType expected = parse(output);
        final DartType actual = norm(env.coreTypes, inputType);
        if (actual != expected) throw 'norm_test: upstream disagrees with its test on $input';
        questions.ask('norm', writer, declared, inputType, inputType, writer.write(expected));
      }
    });
  }

  void _nonNull() {
    _write('non_null_test', Env(''), (Env base, Questions questions) {
      for (final MapEntry<String, String> vector in nonNullVectors.entries) {
        final (String input, String output) = (vector.key, vector.value);
        final Env env = Env('');
        final (TypeWriter writer, List<Object> declared, DartType Function(String) parse) =
            _declare(env, nonNullTypeParameters, '');
        final DartType inputType = parse(input);
        final DartType expected = parse(output);
        final DartType actual = computeNonNull(inputType);
        if (actual != expected) throw 'non_null_test: upstream disagrees with its test on $input';
        questions.ask('nonnull', writer, declared, inputType, inputType, writer.write(expected));
      }
    });
  }

  void _subtypes() {
    final String sdk = File(_frontEndTest('kernel_type_parser_test.dart').toFilePath())
        .readAsStringSync();
    final int start = sdk.indexOf('const String testSdk = """');
    final String testSdk = sdk.substring(start + 'const String testSdk = """'.length, sdk.indexOf('"""', start + 30));
    final String source = File(_frontEndTest('shared_type_tests.dart').toFilePath())
        .readAsStringSync();
    _write('shared_type_tests', Env(testSdk), (Env base, Questions questions) {
      int checked = 0;
      for (final SubtypeVector v in subtypeVectors(source)) {
        final Env env = Env(testSdk);
        final (TypeWriter writer, List<Object> declared, DartType Function(String) parse) =
            _declare(env, v.typeParameters, v.functionTypeTypeParameters);
        final DartType s = parse(v.subtype);
        final DartType t = parse(v.supertype);
        final Types types = Types(ClassHierarchy(env.component, env.coreTypes));
        final bool actual = types.performSubtypeCheck(s, t).isSuccess();
        if (actual != v.expected) throw 'shared_type_tests: upstream disagrees with its test on ${v.subtype} <: ${v.supertype}';
        questions.ask('sub', writer, declared, s, t, v.expected ? 'true' : 'false');
        checked++;
      }
      stderr.writeln('shared_type_tests: $checked vectors');
    });
  }
}

class SubtypeVector {
  final bool expected;
  final String subtype, supertype, typeParameters, functionTypeTypeParameters;
  SubtypeVector(this.expected, this.subtype, this.supertype, this.typeParameters, this.functionTypeTypeParameters);
}

/// The `isSubtype`/`isNotSubtype` calls of shared_type_tests.dart's `run`,
/// read from its source (string literal arguments only; calls built in
/// loops or with computed strings are left out and counted by the caller).
Iterable<SubtypeVector> subtypeVectors(String source) sync* {
  final RegExp call = RegExp(r'\b(isSubtype|isNotSubtype)\(\s*((?:[^;])*?)\);', dotAll: true);
  final RegExp literal = RegExp(r"""'((?:[^'\\]|\\.)*)'""");
  final String body = source
      .substring(source.indexOf('void run() {'))
      .split('\n')
      .where((String line) => !line.trimLeft().startsWith('//'))
      .join('\n');
  for (final RegExpMatch m in call.allMatches(body)) {
    final String arguments = m.group(2)!;
    // Positional strings, then named ones.
    final int namedStart = arguments.indexOf(RegExp(r'\b(typeParameters|functionTypeTypeParameters):'));
    final String positional = namedStart < 0 ? arguments : arguments.substring(0, namedStart);
    final List<String> strings = [for (final RegExpMatch s in literal.allMatches(positional)) s.group(1)!];
    if (strings.length != 2) continue;
    String named(String name) {
      final RegExpMatch? n = RegExp('\\b$name:\\s*\'((?:[^\'\\\\]|\\\\.)*)\'').firstMatch(arguments);
      return n?.group(1) ?? '';
    }
    // A concatenated or computed argument is not a plain literal pair.
    if (RegExp(r"'\s*\+|\+\s*'|\$").hasMatch(positional)) continue;
    yield SubtypeVector(m.group(1) == 'isSubtype', strings[0], strings[1], named('typeParameters'),
        named('functionTypeTypeParameters'));
  }
}

/// pkg/kernel/test/norm_test.dart's `check`/`checkNormToSame` vectors:
/// (input, expected, type parameters).
const List<(String, String, String)> normVectors = [
  ('Null', 'Null', ''),
  ('Never', 'Never', ''),
  ('Never?', 'Null', ''),
  ('void', 'void', ''),
  ('dynamic', 'dynamic', ''),
  ('Object?', 'Object?', ''),
  ('FutureOr<dynamic>', 'dynamic', ''),
  ('FutureOr<void>', 'void', ''),
  ('FutureOr<Object>', 'Object', ''),
  ('FutureOr<Object?>', 'Object?', ''),
  ('FutureOr<Never>', 'Future<Never>', ''),
  ('FutureOr<Never?>', 'Future<Null>?', ''),
  ('FutureOr<Null>', 'Future<Null>?', ''),
  ('FutureOr<FutureOr<dynamic>>', 'dynamic', ''),
  ('FutureOr<FutureOr<void>>', 'void', ''),
  ('FutureOr<FutureOr<Object>>', 'Object', ''),
  ('FutureOr<FutureOr<Object?>>', 'Object?', ''),
  ('FutureOr<FutureOr<Never>>', 'FutureOr<Future<Never>>', ''),
  ('FutureOr<FutureOr<Never?>>', 'FutureOr<Future<Null>?>?', ''),
  ('FutureOr<FutureOr<Null>>', 'FutureOr<Future<Null>?>?', ''),
  ('bool', 'bool', ''),
  ('bool?', 'bool?', ''),
  ('List<bool>', 'List<bool>', ''),
  ('List<bool?>', 'List<bool?>', ''),
  ('List<bool>?', 'List<bool>?', ''),
  ('List<bool?>?', 'List<bool?>?', ''),
  ('List<FutureOr<Object?>>', 'List<Object?>', ''),
  ('List<T>', 'List<Never>', 'T extends Never'),
  ('List<T?>', 'List<Null>', 'T extends Never'),
  ('() ->? bool?', '() ->? bool?', ''),
  ('() -> bool?', '() -> bool?', ''),
  ('() ->? bool', '() ->? bool', ''),
  ('() -> bool', '() -> bool', ''),
  ('() ->? List<FutureOr<Object?>>', '() ->? List<Object?>', ''),
  ('() ->? List<T>', '() ->? List<Never>', 'T extends Never'),
  ('() ->? List<T?>', '() ->? List<Null>', 'T extends S, S extends U, U extends Never'),
  ('(int?) -> void', '(int?) -> void', ''),
  ('(int) -> void', '(int) -> void', ''),
  ('([int?]) -> void', '([int?]) -> void', ''),
  ('([int]) -> void', '([int]) -> void', ''),
  ('({int? a}) -> void', '({int? a}) -> void', ''),
  ('({int a}) -> void', '({int a}) -> void', ''),
  ('({required int? a}) -> void', '({required int? a}) -> void', ''),
  ('({required int a}) -> void', '({required int a}) -> void', ''),
  ('(List<FutureOr<Object?>>) -> void', '(List<Object?>) -> void', ''),
  ('([List<FutureOr<Object?>>]) -> void', '([List<Object?>]) -> void', ''),
  ('({List<FutureOr<Object?>> x}) -> void', '({List<Object?> x}) -> void', ''),
  ('({required List<FutureOr<Object?>> x}) -> void', '({required List<Object?> x}) -> void', ''),
  ('<T>(T) -> void', '<T>(T) -> void', ''),
  ('<T>(T?) -> void', '<T>(T?) -> void', ''),
  ('<T extends bool>(T) -> void', '<T extends bool>(T) -> void', ''),
  ('<T extends List<T>>(T) -> void', '<T extends List<T>>(T) -> void', ''),
  ('<T extends List<FutureOr<Object?>>>(T) -> void', '<T extends List<Object?>>(T) -> void', ''),
  ('T', 'T', 'T extends Object?'),
  ('T?', 'T?', 'T extends Object?'),
  ('T', 'T', 'T extends FutureOr<Never>'),
  ('T', 'Never', 'T extends Never'),
  ('T & Never', 'Never', 'T extends Object?'),
  ('T', 'Never', 'T extends S, S extends Never'),
  ('List<T?>', 'List<Null>', 'T extends S, S extends Never'),
  ('FutureOr<T?>', 'Future<Null>?', 'T extends S, S extends Never'),
  ('FutureOr<FutureOr<dynamic>>', 'dynamic', ''),
  ('FutureOr<FutureOr<void>>', 'void', ''),
  ('FutureOr<FutureOr<Object?>>', 'Object?', ''),
  ('FutureOr<FutureOr<dynamic>?>?', 'dynamic', ''),
  ('FutureOr<FutureOr<void>?>?', 'void', ''),
  ('FutureOr<FutureOr<Object?>?>?', 'Object?', ''),
  ('FutureOr<int?>', 'FutureOr<int?>?', ''),
  ('FutureOr<FutureOr<int?>>', 'FutureOr<FutureOr<int?>?>?', ''),
  ('FutureOr<FutureOr<int>?>', 'FutureOr<FutureOr<int>?>?', ''),
  ('FutureOr<FutureOr<FutureOr<int>>?>', 'FutureOr<FutureOr<FutureOr<int>>?>?', ''),
  ('(T, S & Never, {R foo})', '(Never, Never, {Never foo})', 'T extends Never, S extends Object?, R extends T'),
  ('(T, bool?, {FutureOr<Null> foo, FutureOr<dynamic> bar})', '(Never, bool?, {Future<Null>? foo, dynamic bar})', 'T extends Never'),
  ('() -> List<({FutureOr<dynamic> foo})>', '() -> List<({dynamic foo})>', ''),
  ('<T extends Never>((T, T)) -> void', '<T extends Never>((Never, Never)) -> void', ''),
  ('(int, {String? foo})', '(int, {String? foo})', ''),
  ('(int, String?, {List<int> foo, T bar})', '(int, String?, {List<int> foo, T bar})', 'T extends num'),
  ('()', '()', ''),
  ('(int?)', '(int?)', ''),
  ('List<(int, {String foo})>', 'List<(int, {String foo})>', ''),
];

/// pkg/kernel/test/non_null_test.dart's `data` (input to expected `NonNull`), in its
/// environment's type parameters.
const String nonNullTypeParameters = 'X, X_extends_Object extends Object, X_extends_dynamic extends dynamic, '
    'Y extends X, Y_extends_dynamic extends X_extends_dynamic';

const Map<String, String> nonNullVectors = {
  'dynamic': 'dynamic',
  'void': 'void',
  'Null': 'Never',
  'Never': 'Never',
  'Never?': 'Never',
  'Object': 'Object',
  'Object?': 'Object',
  'List<Object>': 'List<Object>',
  'List<Object>?': 'List<Object>',
  'List<Object?>': 'List<Object?>',
  'List<Object?>?': 'List<Object?>',
  'FutureOr<Null>': 'FutureOr<Null>',
  'FutureOr<dynamic>': 'FutureOr<dynamic>',
  'FutureOr<Object>': 'FutureOr<Object>',
  'FutureOr<Object>?': 'FutureOr<Object>',
  'FutureOr<Object?>': 'FutureOr<Object?>',
  'FutureOr<Object?>?': 'FutureOr<Object?>',
  'FutureOr<FutureOr<Object?>>': 'FutureOr<FutureOr<Object?>>',
  '(List<Object>, {required List<Object> a, List<Object> b}) -> List<Object>':
      '(List<Object>, {required List<Object> a, List<Object> b})'
      ' -> List<Object>',
  '(List<Object>, {required List<Object> a, List<Object> b}) ->? List<Object>':
      '(List<Object>, {required List<Object> a, List<Object> b})'
      ' -> List<Object>',
  '(List<Object>?, {required List<Object?> a, List<Object?>? b})'
          ' ->? List<Object?>':
      '(List<Object>?, {required List<Object?> a, List<Object?>? b})'
      ' -> List<Object?>',
  'X': 'X & Object',
  'X?': 'X & Object',
  'X_extends_Object': 'X_extends_Object',
  'X_extends_Object?': 'X_extends_Object',
  'X_extends_dynamic': 'X_extends_dynamic',
  'X_extends_dynamic?': 'X_extends_dynamic',
  'X & Object?': 'X & Object',
  'X & dynamic': 'X & dynamic',
  'X & Object': 'X & Object',
  'X? & Object?': 'X & Object',
  'X? & dynamic': 'X & dynamic',
  'X? & Object': 'X? & Object',
  'Y': 'Y & X & Object',
  'Y?': 'Y & X & Object',
  'Y_extends_dynamic': 'Y_extends_dynamic',
  'Y_extends_dynamic?': 'Y_extends_dynamic',
  'Y_extends_dynamic & X': 'Y_extends_dynamic & X & Object',
  'Y_extends_dynamic & X_extends_dynamic?':
      'Y_extends_dynamic & X_extends_dynamic',
};

/// A file of pkg/front_end/test/types beside the `package:kernel` the tool
/// runs (the upstream checkout).
Uri _frontEndTest(String name) =>
    Isolate.resolvePackageUriSync(Uri.parse('package:kernel/ast.dart'))!.resolve('../../front_end/test/types/$name');
