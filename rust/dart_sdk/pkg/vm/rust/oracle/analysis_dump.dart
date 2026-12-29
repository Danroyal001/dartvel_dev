// The upstream side of the oracle for the port of
// lib/transformations/type_flow/analysis.dart (src/transformations/type_flow/
// analysis.rs).
//
//   dart --packages=<package_config.json> analysis_dump.dart <input.dill> <outdir>
//
// <input.dill> is what `gen_kernel --aot` hands the type-flow stage. This
// runs the stage's steps up to the end of the analysis exactly as
// transformer.dart's `transformComponent` does (CleanupAnnotations, rapid
// type analysis, MoveFieldInitializers, TypeFlowAnalysis with main and the
// RTA classes as roots, process), and writes:
//
//   c0.dill        the component the analysis ran on (after the two
//                  transformations), read back before the analysis runs,
//                  so the analysis below is the analysis of this file
//   roots.txt      the roots, in the order they were added: the calls the
//                  constructor's PragmaEntryPointsVisitor made (native_code.dart,
//                  ported separately), `main`, then RTA's classes
//   analysis.txt   everything the transformer can ask the analysis, one
//                  fact per line, sorted (see `_Dump`)
//
// The port reads c0.dill and roots.txt, runs its analysis and prints the
// same lines (tests/analysis_oracle.rs); the two files must be identical.
import 'dart:io';

import 'package:kernel/ast.dart';
import 'package:kernel/binary/ast_from_binary.dart';
import 'package:kernel/binary/ast_to_binary.dart';
import 'package:kernel/class_hierarchy.dart';
import 'package:kernel/core_types.dart';
import 'package:kernel/library_index.dart';
import 'package:kernel/target/targets.dart';
import 'package:kernel/type_environment.dart';
import 'package:vm/modular/target/vm.dart';
import 'package:vm/modular/transformations/pragma.dart';
import 'package:vm/transformations/type_flow/analysis.dart';
import 'package:vm/transformations/type_flow/calls.dart';
import 'package:vm/transformations/type_flow/config.dart';
import 'package:vm/transformations/type_flow/native_code.dart';
import 'package:vm/transformations/type_flow/rta.dart' show RapidTypeAnalysis;
import 'package:vm/transformations/type_flow/summary.dart';
import 'package:vm/transformations/type_flow/transformer.dart';
import 'package:vm/transformations/type_flow/types.dart';

Component _read(String path) {
  final component = Component();
  BinaryBuilderWithMetadata(File(path).readAsBytesSync(), filename: path)
      .readComponent(component);
  return component;
}

void _write(Component component, String path) {
  final sink = BytesSink();
  BinaryPrinter(sink).writeComponentFile(component);
  File(path).writeAsBytesSync(sink.builder.takeBytes());
}

String _name(Reference r) => r.canonicalName!.toStringInternal();
String _member(Member m) => _name(m.reference);

String _selector(Selector s) {
  final kind = s.callKind.name;
  if (s is DirectSelector) return 'direct $kind ${_member(s.member)}';
  if (s is VirtualSelector) return 'virtual $kind ${_member(s.member)}';
  if (s is InterfaceSelector) return 'interface $kind ${_member(s.member)}';
  throw 'unexpected root selector $s';
}

/// Records what PragmaEntryPointsVisitor tells its listener.
class _Recorder implements EntryPointsListener {
  final List<String> lines;
  _Recorder(this.lines);

  @override
  void addRawCall(Selector selector) => lines.add('call ${_selector(selector)}');
  @override
  ConcreteType addAllocatedClass(Class c) {
    lines.add('allocate ${_name(c.reference)}');
    return _dummy(c);
  }

  @override
  void addDynamicallyExtendableClass(Class c) =>
      lines.add('extendable ${_name(c.reference)}');
  @override
  void recordMemberCalledDynamically(Member target, {required bool isGetter}) =>
      lines.add('dynamic ${isGetter ? 'getter' : 'method'} ${_member(target)}');

  // The visitor does not use the type it gets back.
  ConcreteType _dummy(Class c) => TFClass(0, c, {}, null).concreteType;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw 'PragmaEntryPointsVisitor called ${i.memberName}';
}

/// Numbers the nodes of a member in pre-order (`visitChildren` order), by
/// kind: expressions `e`, initializers `i`, variables `v`, functions `f`.
class _Numbering extends RecursiveVisitor {
  final Map<TreeNode, String> keys = {};
  int e = 0, i = 0, v = 0, f = 0;

  @override
  void defaultExpression(Expression node) {
    keys[node] = 'e${e++}';
    node.visitChildren(this);
  }

  @override
  void defaultInitializer(Initializer node) {
    keys[node] = 'i${i++}';
    node.visitChildren(this);
  }

  @override
  void defaultVariable(Variable node) {
    keys[node] = 'v${v++}';
    node.visitChildren(this);
  }

  @override
  void visitFunctionNode(FunctionNode node) {
    keys[node] = 'f${f++}';
    node.visitChildren(this);
  }
}

String _bits(Map<String, bool> flags) =>
    flags.entries.where((e) => e.value).map((e) => e.key).join(',');

void main(List<String> args) {
  final input = args[0];
  final out = args[1];
  Directory(out).createSync(recursive: true);
  final Target target = VmTarget(TargetFlags(supportMirrors: false));

  // transformComponent, up to the analysis.
  var component = _read(input);
  var coreTypes = CoreTypes(component);
  var hierarchy = ClassHierarchy(component, coreTypes,
      onAmbiguousSupertypes: (_, _, _) {}) as ClosedWorldClassHierarchy;
  var libraryIndex = LibraryIndex.all(component);
  CleanupAnnotations(coreTypes, libraryIndex, null).visitComponent(component);
  final allocatedClasses = RapidTypeAnalysis(
    component,
    coreTypes,
    target,
    hierarchy,
    libraryIndex,
    null,
  ).run();
  final rtaNames = [for (final c in allocatedClasses) _name(c.reference)];
  MoveFieldInitializers().transformComponent(component);
  _write(component, '$out/c0.dill');

  // The analysis, on c0.dill as the port reads it.
  component = _read('$out/c0.dill');
  coreTypes = CoreTypes(component);
  hierarchy = ClassHierarchy(component, coreTypes,
      onAmbiguousSupertypes: (_, _, _) {}) as ClosedWorldClassHierarchy;
  libraryIndex = LibraryIndex.all(component);
  final types = TypeEnvironment(coreTypes, hierarchy);
  final matcher = ConstantPragmaAnnotationParser(coreTypes, target);

  final roots = <String>[];
  final nativeCodeOracle = NativeCodeOracle(libraryIndex, matcher);
  component.accept(
      PragmaEntryPointsVisitor(_Recorder(roots), nativeCodeOracle, matcher));
  for (final library in component.libraries) {
    for (final cls in library.classes) {
      for (final m in [...cls.fields, ...cls.procedures, ...cls.constructors]) {
        if (nativeCodeOracle.isDynamicallyOverriddenMember(m)) {
          roots.add('overridden ${_member(m)}');
        }
      }
    }
  }

  final analysis = TypeFlowAnalysis(
    defaultTFAConfiguration,
    target,
    component,
    coreTypes,
    hierarchy,
    GenericInterfacesInfoImpl(coreTypes, hierarchy),
    types,
    libraryIndex,
    null,
    matcher,
  );
  final main = component.mainMethod;
  if (main != null) {
    analysis.addRawCall(DirectSelector(main));
    roots.add('main ${_member(main)}');
  }
  for (final c in allocatedClasses) {
    // Same classes, in c0.dill.
    final cls = libraryIndex.getClass(
        c.enclosingLibrary.importUri.toString(), c.name);
    analysis.addAllocatedClass(cls);
  }
  for (final name in rtaNames) {
    roots.add('rta $name');
  }
  analysis.process();
  File('$out/roots.txt').writeAsStringSync('${roots.join('\n')}\n');
  // Which upstream this is (its Dart version), so the port answers as it.
  File('$out/upstream.txt')
      .writeAsStringSync('${Platform.version.split(' ').first}\n');

  final lines = <String>[];
  for (final library in component.libraries) {
    for (final cls in library.classes) {
      if (analysis.isClassAllocated(cls)) {
        lines.add('allocated ${_name(cls.reference)}');
      }
    }
    final members = <Member>[
      ...library.fields,
      ...library.procedures,
      for (final cls in library.classes) ...[
        ...cls.fields,
        ...cls.constructors,
        ...cls.procedures,
      ],
    ];
    for (final m in members) {
      _dumpMember(analysis, m, lines);
    }
  }
  lines.sort();
  File('$out/analysis.txt').writeAsStringSync('${lines.join('\n')}\n');
}

void _dumpMember(TypeFlowAnalysis analysis, Member m, List<String> lines) {
  final name = _member(m);
  if (m is Field) {
    final type = analysis.fieldType(m);
    if (type != null) {
      lines.add('field $name value=$type ${_bits({
        'init': analysis.isFieldInitializerUsed(m),
        'get': analysis.isFieldGetterUsed(m),
        'set': analysis.isFieldSetterUsed(m),
      })}');
    }
  } else if (analysis.isMemberUsed(m)) {
    lines.add('member $name args=${analysis.argumentTypes(m)} '
        'result=${analysis.resultType(m)} '
        'unchecked=${analysis.uncheckedParameters(m)!.map((v) => v.cosmeticName).join(',')}');
  }
  final flags = _bits({
    'tearoff': analysis.isTearOffTaken(m),
    'dynamic': analysis.isCalledDynamically(m),
    'getter-dynamic': analysis.isGetterCalledDynamically(m),
    'via-this': analysis.isCalledViaThis(m),
    'not-via-this': analysis.isCalledNotViaThis(m),
  });
  if (flags.isNotEmpty) lines.add('flags $name $flags');

  final numbering = _Numbering();
  m.accept(numbering);
  numbering.keys.forEach((node, key) {
    final site = analysis.callSite(node);
    if (site != null) {
      lines.add('call $name $key ${_bits({
        'reachable': site.isReachable,
        'result-used': site.isResultUsed,
        'monomorphic': site.isMonomorphic,
        'polymorphic': site.isPolymorphic,
        'nullable-receiver': site.isNullableReceiver,
        'receiver-may-be-int': site.receiverMayBeInt,
        'checked': site.useCheckedEntry,
      })} target=${site.monomorphicTarget == null ? '-' : _target(site.monomorphicTarget!)} '
          'result=${site.resultType}');
    }
    if (node is AsExpression) {
      final check = analysis.explicitCast(node);
      if (check != null) {
        lines.add('cast $name $key pass=${check.alwaysPass} fail=${check.alwaysFail}');
      }
    }
    if (node is IsExpression) {
      final check = analysis.isTest(node);
      if (check != null) {
        lines.add('is $name $key pass=${check.alwaysPass} fail=${check.alwaysFail}');
      }
    }
    final nullTest = analysis.nullTest(node);
    if (nullTest != null) {
      lines.add('null $name $key always-null=${nullTest.isAlwaysNull} '
          'always-not-null=${nullTest.isAlwaysNotNull}');
    }
    if (node is Variable) {
      final t = analysis.capturedVariableType(node);
      if (t != null) lines.add('captured $name $key $t');
    }
    if (node is FunctionNode) {
      final parent = node.parent;
      // `isLocalFunctionUsed` is new in Dart 3.15; on 3.14.2 there is no
      // such question (the transformer keeps every local function).
      if (parent is LocalFunction && _hasLocalFunctionUsed) {
        if ((analysis as dynamic).isLocalFunctionUsed(m, parent) as bool) {
          lines.add('local $name $key used');
        }
      }
    }
  });
}

String _target(Member m) =>
    m.reference.canonicalName == null ? 'call' : _member(m);

/// Whether this Dart's TypeFlowAnalysis has `isLocalFunctionUsed` (3.15).
final bool _hasLocalFunctionUsed = _tfaSourceHas('bool isLocalFunctionUsed(');

bool _tfaSourceHas(String text) {
  final config = Platform.packageConfig;
  if (config == null) return true;
  final json = File.fromUri(Uri.parse(config)).readAsStringSync();
  final match = RegExp(r'"name":\s*"vm",\s*"rootUri":\s*"([^"]+)"').firstMatch(json);
  if (match == null) return true;
  final root = Uri.parse(config).resolve(match.group(1)!);
  return File.fromUri(root.resolve('lib/transformations/type_flow/analysis.dart'))
      .readAsStringSync()
      .contains(text);
}
