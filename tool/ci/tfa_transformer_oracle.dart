// The upstream side of the oracle for the Rust port of the TFA transformer
// (experiments/dart_sdk/pkg/vm/rust, transformer.rs).
//
// It runs upstream's type-flow stage of `gen_kernel --aot`
// (pkg/vm/lib/transformations/type_flow/transformer.dart,
// `transformComponent`) on a component, step by step, and writes what the
// Rust port needs to be checked against at each step:
//
//   input.dill     the component TFA is given
//   stock.dill     upstream's `transformComponent` on input.dill, untouched
//   c0.dill        after `CleanupAnnotations` and `MoveFieldInitializers`
//   analysis.dill  c0 with upstream's analysis results in a metadata
//                  repository (`dartvel.tfa.analysis`) and the nodes they
//                  are about named by keys carried in their file offsets
//   c1.dill        after the tree shaker
//   final.dill     after the whole stage; must equal stock.dill, which
//                  proves the steps above are upstream's stage
//
// Upstream must be the checkout the port follows (Dart 3.15.0-dev), so run
// it with that checkout's packages:
//
//   dart --packages=<package_config.json> tool/ci/tfa_transformer_oracle.dart \
//       prepare <plain.dill> <out/input.dill>   # gen_kernel's passes before TFA
//   dart --packages=... tool/ci/tfa_transformer_oracle.dart \
//       compile <test.dart> <vm_platform.dill> <out/input.dill>  # a TFA testcase
//   dart --packages=... tool/ci/tfa_transformer_oracle.dart \
//       run <input.dill> <outdir> <stage> [--testcase]
//   dart --packages=... tool/ci/tfa_transformer_oracle.dart \
//       testcase <test.dart> <vm_platform.dill> <outdir>  # compile + all
//
// <stage> is stock, c0, analysis, c1, final or all: each step reads
// input.dill afresh and stops after writing its file (writing a component
// in the middle of the stage disturbs what follows, so each file comes from
// its own pass over a fresh copy).
//
// `--testcase` runs the stage as pkg/vm's transformer_test.dart does
// (protobuf tree shaking on, a pragma parser given); without it, as
// gen_kernel --aot does.
import 'dart:io';
import 'dart:typed_data';

import 'package:front_end/src/api_unstable/vm.dart'
    show CompilerOptions, kernelForProgram, CfeDiagnosticMessage;
import 'package:kernel/ast.dart';
import 'package:kernel/binary/ast_from_binary.dart';
import 'package:kernel/binary/ast_to_binary.dart';
import 'package:kernel/class_hierarchy.dart';
import 'package:kernel/core_types.dart';
import 'package:kernel/library_index.dart';
import 'package:kernel/target/targets.dart';
import 'package:kernel/type_environment.dart';
import 'package:vm/metadata/closure_id.dart';
import 'package:vm/modular/target/vm.dart';
import 'package:vm/modular/transformations/pragma.dart';
import 'package:vm/transformations/mixin_deduplication.dart'
    as mixin_deduplication;
import 'package:vm/transformations/type_flow/analysis.dart';
import 'package:vm/transformations/type_flow/calls.dart';
import 'package:vm/transformations/type_flow/config.dart';
import 'package:vm/transformations/type_flow/protobuf_handler.dart';
import 'package:vm/transformations/type_flow/rta.dart';
import 'package:vm/transformations/type_flow/signature_shaking.dart';
import 'package:vm/transformations/type_flow/summary.dart';
import 'package:vm/transformations/type_flow/table_selector_assigner.dart';
import 'package:vm/transformations/type_flow/transformer.dart';
import 'package:vm/transformations/type_flow/types.dart';
import 'package:vm/transformations/type_flow/unboxing_info.dart';
import 'package:vm/transformations/type_flow/utils.dart' show Statistics;
import 'package:vm/transformations/unreachable_code_elimination.dart'
    as unreachable_code_elimination;
import 'package:vm/transformations/vm_constant_evaluator.dart';

/// The version of the analysis dump; the Rust reader refuses others.
const int dumpVersion = 1;

/// See `nodeKeyBase` in analysis_results.rs.
const int nodeKeyBase = 1 << 29;

const _stages = ['stock', 'c0', 'analysis', 'c1', 'final'];

Target _target() => VmTarget(TargetFlags(supportMirrors: false));

Component _read(String path) {
  final component = Component();
  BinaryBuilderWithMetadata(
    File(path).readAsBytesSync(),
    filename: path,
  ).readComponent(component);
  return component;
}

void _write(Component component, String path) {
  final sink = _BytesSink();
  BinaryPrinter(sink).writeComponentFile(component);
  File(path).writeAsBytesSync(sink.builder.takeBytes());
}

class _BytesSink implements Sink<List<int>> {
  final builder = BytesBuilder(copy: false);
  @override
  void add(List<int> data) => builder.add(data);
  @override
  void close() {}
}

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('usage: prepare|compile|run ... (see the top of the file)');
    exit(64);
  }
  switch (args.first) {
    case 'prepare':
      _prepare(args[1], args[2]);
    case 'compile':
      await _compile(args[1], args[2], args[3]);
    case 'testcase':
      final dir = args[3];
      await _compile(args[1], args[2], '$dir/input.dill');
      for (final stage in _stages) {
        _run('$dir/input.dill', dir, stage, testcase: true);
      }
    case 'run' when args[3] == 'all':
      for (final stage in _stages) {
        _run(args[1], args[2], stage, testcase: args.contains('--testcase'));
      }
    case 'run':
      _run(
        args[1],
        args[2],
        args[3],
        testcase: args.contains('--testcase'),
      );
    default:
      stderr.writeln('unknown command ${args.first}');
      exit(64);
  }
}

/// gen_kernel --aot's passes before TFA (`runGlobalTransformations` in
/// pkg/vm/lib/kernel_front_end.dart, with gen_kernel's defaults: no dynamic
/// interface, asserts off, no target OS).
void _prepare(String plainDill, String out) {
  final component = _read(plainDill);
  final target = _target();
  final coreTypes = CoreTypes(component);
  mixin_deduplication.transformComponent(component, coreTypes, target);
  final evaluator = VMConstantEvaluator.create(
    target,
    component,
    null,
    enableAsserts: false,
    environmentDefines: target.updateEnvironmentDefines({}),
    coreTypes: coreTypes,
  );
  unreachable_code_elimination.transformComponent(
    target,
    component,
    evaluator,
    false,
  );
  _write(component, out);
}

/// What pkg/vm's `compileTestCaseToKernelProgram` does for a testcase with
/// no `.options` file.
Future<void> _compile(String source, String platform, String out) async {
  final options = CompilerOptions()
    ..target = _target()
    ..sdkSummary = Uri.file(File(platform).absolute.path)
    ..environmentDefines = <String, String>{}
    // Testcases import package:expect; resolve it as this tool's packages
    // do (upstream's test runs with the SDK's package config).
    ..packagesFileUri = Platform.packageConfig == null
        ? null
        : Uri.parse(Platform.packageConfig!)
    ..onDiagnostic = (CfeDiagnosticMessage message) {
      stderr.writeln(message.plainTextFormatted.join('\n'));
      exit(1);
    };
  final component = (await kernelForProgram(
    Uri.file(File(source).absolute.path),
    options,
  ))!.component!;
  component.mainMethod!.enclosingLibrary.name = '#lib';
  _write(component, out);
}

void _run(
  String input,
  String outDir,
  String stage, {
  required bool testcase,
}) {
  Directory(outDir).createSync(recursive: true);
  String out(String name) => '$outDir/$name';
  final target = _target();

  // Upstream's stage, untouched.
  if (stage == 'stock') {
    final component = _read(input);
    final coreTypes = CoreTypes(component);
    transformComponent(
      target,
      coreTypes,
      component,
      matcher: testcase
          ? ConstantPragmaAnnotationParser(coreTypes, target)
          : null,
      treeShakeProtobufs: testcase,
      treeShakeProtobufMixins: testcase,
    );
    _write(component, out('stock.dill'));
    return;
  }

  // The same stage, step by step: the body of `transformComponent`.
  final component = _read(input);
  final coreTypes = CoreTypes(component);
  final matcher = testcase
      ? ConstantPragmaAnnotationParser(coreTypes, target)
      : null;
  const config = defaultTFAConfiguration;
  void ignoreAmbiguousSupertypes(Class cls, Supertype a, Supertype b) {}
  final hierarchy =
      ClassHierarchy(
            component,
            coreTypes,
            onAmbiguousSupertypes: ignoreAmbiguousSupertypes,
          )
          as ClosedWorldClassHierarchy;
  final types = TypeEnvironment(coreTypes, hierarchy);
  final libraryIndex = LibraryIndex.all(component);
  final genericInterfacesInfo = GenericInterfacesInfoImpl(
    coreTypes,
    hierarchy,
  );
  final protobufHandler = testcase
      ? ProtobufHandler.forComponent(component, coreTypes, handleMixins: true)
      : null;
  Statistics.reset();
  CleanupAnnotations(
    coreTypes,
    libraryIndex,
    protobufHandler,
  ).visitComponent(component);
  final protobufHandlerRta = testcase
      ? ProtobufHandler.forComponent(component, coreTypes)
      : null;
  final allocatedClasses = RapidTypeAnalysis(
    component,
    coreTypes,
    target,
    hierarchy,
    libraryIndex,
    protobufHandlerRta,
  ).run();
  MoveFieldInitializers().transformComponent(component);
  if (stage == 'c0') {
    _write(component, out('c0.dill'));
    return;
  }

  final typeFlowAnalysis = TypeFlowAnalysis(
    config,
    target,
    component,
    coreTypes,
    hierarchy,
    genericInterfacesInfo,
    types,
    libraryIndex,
    protobufHandler,
    matcher,
  );
  final main = component.mainMethod;
  if (main != null) {
    typeFlowAnalysis.addRawCall(DirectSelector(main));
  }
  for (final c in allocatedClasses) {
    typeFlowAnalysis.addAllocatedClass(c);
  }
  typeFlowAnalysis.process();

  final dump = _AnalysisDump(component, typeFlowAnalysis);
  dump.assignKeys();
  component.addMetadataRepository(dump);
  if (stage == 'analysis') _write(component, out('analysis.dill'));
  component.metadata.remove(_AnalysisDump.repositoryTag);
  dump.restoreOffsets();
  stdout.writeln(
    'analysis: ${dump.keyCount} keys, ${dump.unkeyedResults} results on '
    'nodes outside the tree',
  );
  if (stage == 'analysis') return;

  final (:fieldMorpher, treeShakeConstant: treeShakeConstant) = TreeShaker(
    component,
    typeFlowAnalysis,
    coreTypes,
    hierarchy,
  ).transformComponent(component);
  if (stage == 'c1') {
    _write(component, out('c1.dill'));
    return;
  }

  final closureIdMetadata = ClosureIdMetadataRepository();
  TFADevirtualization(
    component,
    typeFlowAnalysis,
    hierarchy,
    fieldMorpher,
    closureIdMetadata,
  ).visitComponent(component);
  final tableSelectorAssigner = TableSelectorAssigner(component);
  SignatureShaker(
    typeFlowAnalysis,
    tableSelectorAssigner,
    treeShakeConstant,
  ).transformComponent(component);
  final unboxingInfo = UnboxingInfoManager(typeFlowAnalysis)
    ..analyzeComponent(component, typeFlowAnalysis, tableSelectorAssigner);
  AnnotateKernel(
    component,
    typeFlowAnalysis,
    hierarchy,
    fieldMorpher,
    treeShakeConstant,
    tableSelectorAssigner,
    unboxingInfo,
    closureIdMetadata,
  ).visitComponent(component);
  _write(component, out('final.dill'));

  final same = _sameBytes(out('final.dill'), out('stock.dill'));
  stdout.writeln('steps == stock: $same');
  if (!same) exit(1);
}

bool _sameBytes(String a, String b) {
  final x = File(a).readAsBytesSync();
  final y = File(b).readAsBytesSync();
  if (x.length != y.length) return false;
  for (int i = 0; i < x.length; i++) {
    if (x[i] != y[i]) return false;
  }
  return true;
}

/// Codes of `KeyedNodeKind` in analysis_results.rs, in its order.
int _kindOf(TreeNode node) => switch (node) {
  InstanceInvocation() => 0,
  DynamicInvocation() => 1,
  LocalFunctionInvocation() => 2,
  FunctionInvocation() => 3,
  EqualsCall() => 4,
  EqualsNull() => 5,
  InstanceGet() => 6,
  InstanceTearOff() => 7,
  DynamicGet() => 8,
  RecordIndexGet() => 9,
  RecordNameGet() => 10,
  InstanceSet() => 11,
  DynamicSet() => 12,
  SuperMethodInvocation() => 13,
  AbstractSuperPropertyGet() || SuperPropertyGet() => 14,
  AbstractSuperPropertySet() || SuperPropertySet() => 15,
  StaticInvocation() => 16,
  StaticGet() => 17,
  StaticSet() => 18,
  StaticTearOff() => 19,
  ConstructorInvocation() => 20,
  RedirectingInitializer() => 21,
  SuperInitializer() => 22,
  FieldInitializer() => 23,
  IsExpression() => 24,
  AsExpression() => 25,
  NullCheck() => 26,
  FunctionExpression() => 27,
  FunctionDeclaration() => 28,
  Variable() => 29,
  _ => 30,
};

/// Upstream's analysis results, as a metadata repository on the component
/// (format: analysis_dump.rs in the Rust port).
class _AnalysisDump extends MetadataRepository<int> {
  static const repositoryTag = 'dartvel.tfa.analysis';

  @override
  final String tag = repositoryTag;

  @override
  final Map<TreeNode, int> mapping = <TreeNode, int>{};

  final Component component;
  final TypeFlowAnalysis analysis;
  final Map<TreeNode, int> keys = <TreeNode, int>{};
  final List<TreeNode> keyed = <TreeNode>[];
  final List<int> originalOffsets = <int>[];
  final List<Member> members = <Member>[];
  final List<Class> classes = <Class>[];
  final List<Library> libraries = <Library>[];
  final Map<int, TFClass> tfClasses = <int, TFClass>{};
  int unkeyedResults = 0;

  _AnalysisDump(this.component, this.analysis) {
    mapping[component] = 0;
  }

  int get keyCount => keyed.length;

  /// Gives every node the results name a key, carried in its file offset.
  void assignKeys() {
    final collector = analysis.summaryCollector;
    final wanted = <TreeNode>{
      ...collector.callSites.keys,
      ...collector.explicitCasts.keys,
      ...collector.isTests.keys,
      ...collector.nullTests.keys,
    };
    final visitor = _KeyVisitor(this, wanted);
    for (final library in component.libraries) {
      libraries.add(library);
      for (final c in library.classes) {
        classes.add(c);
        members.addAll(c.members);
      }
      members.addAll(library.members);
    }
    component.accept(visitor);
    unkeyedResults = wanted.where((n) => !keys.containsKey(n)).length;
  }

  void key(TreeNode node) {
    if (keys.containsKey(node)) return;
    keys[node] = keyed.length;
    keyed.add(node);
    originalOffsets.add(node.fileOffset);
    node.fileOffset = nodeKeyBase + keys[node]!;
  }

  void restoreOffsets() {
    for (int i = 0; i < keyed.length; i++) {
      keyed[i].fileOffset = originalOffsets[i];
    }
  }

  @override
  int readFromBinary(Node node, BinarySource source) =>
      throw UnsupportedError('write only');

  @override
  void writeToBinary(int metadata, Node node, BinarySink sink) {
    final collector = analysis.summaryCollector;
    sink.writeUInt30(dumpVersion);

    sink.writeUInt30(keyed.length);
    for (int i = 0; i < keyed.length; i++) {
      sink.writeByte(_kindOf(keyed[i]));
      sink.writeUInt30(originalOffsets[i] + 1);
    }

    final callSites = collector.callSites.entries
        .where((e) => keys.containsKey(e.key))
        .toList();
    sink.writeUInt30(callSites.length);
    for (final MapEntry(key: node, value: call) in callSites) {
      sink.writeUInt30(keys[node]!);
      sink.writeByte(
        (call.isReachable ? 1 : 0) |
            (call.useCheckedEntry ? 2 : 0) |
            (call.receiverMayBeInt ? 4 : 0) |
            (call.isResultUsed ? 8 : 0) |
            (call.isNullableReceiver ? 16 : 0) |
            (call.isPolymorphic ? 32 : 0),
      );
      // Upstream reads `resultType` only of a reachable call whose result
      // is used (AnnotateKernel); it is not set on the others.
      if (call.isReachable && call.isResultUsed) {
        sink.writeByte(1);
        writeType(sink, call.resultType);
      } else {
        sink.writeByte(0);
      }
      final selector = call.selector;
      switch (selector) {
        case DirectSelector():
          sink.writeByte(0);
          writeMember(sink, selector.member);
        case InterfaceSelector():
          sink.writeByte(1);
          writeMember(sink, selector.member);
        case DynamicSelector():
          sink.writeByte(2);
        default:
          sink.writeByte(3);
      }
      writeCallTarget(sink, call.isReachable ? call.monomorphicTarget : null);
    }

    void writeChecks(Map<TreeNode, TypeCheck> checks) {
      final entries = checks.entries
          .where((e) => keys.containsKey(e.key))
          .toList();
      sink.writeUInt30(entries.length);
      for (final MapEntry(key: node, value: check) in entries) {
        sink.writeUInt30(keys[node]!);
        sink.writeByte(
          (check.alwaysPass ? 1 : 0) | (check.alwaysFail ? 2 : 0),
        );
      }
    }

    writeChecks(collector.explicitCasts);
    writeChecks(collector.isTests);

    final nullTests = collector.nullTests.entries
        .where((e) => keys.containsKey(e.key))
        .toList();
    sink.writeUInt30(nullTests.length);
    for (final MapEntry(key: node, value: test) in nullTests) {
      sink.writeUInt30(keys[node]!);
      sink.writeByte(
        (test.isAlwaysNull ? 1 : 0) | (test.isAlwaysNotNull ? 2 : 0),
      );
    }

    // Variables and local functions, in key order.
    final captured = <(int, Type)>[];
    final localFunctions = <(int, Member)>[];
    for (int i = 0; i < keyed.length; i++) {
      final node = keyed[i];
      if (node is Variable) {
        final type = analysis.capturedVariableType(node);
        if (type != null) captured.add((i, type));
      } else if (node is LocalFunction) {
        localFunctions.add((i, _enclosingMember(node)));
      }
    }
    sink.writeUInt30(captured.length);
    for (final (key, type) in captured) {
      sink.writeUInt30(key);
      writeType(sink, type);
    }
    sink.writeUInt30(localFunctions.length);
    for (final (key, member) in localFunctions) {
      sink.writeUInt30(key);
      writeMember(sink, member);
      sink.writeByte(_isLocalFunctionUsed(member, keyed[key]) ? 1 : 0);
    }

    final oracle = analysis.nativeCodeOracle;
    sink.writeUInt30(libraries.length);
    for (final library in libraries) {
      sink.writeNullAllowedCanonicalNameReference(library.reference);
      sink.writeByte(
        oracle.isLibraryReferencedFromNativeCode(library) ? 1 : 0,
      );
    }
    sink.writeUInt30(classes.length);
    for (final c in classes) {
      sink.writeNullAllowedCanonicalNameReference(c.reference);
      sink.writeByte(
        (analysis.isClassAllocated(c) ? 1 : 0) |
            (oracle.isClassReferencedFromNativeCode(c) ? 2 : 0) |
            (oracle.isClassWithPersistentShape(c) ? 4 : 0) |
            (oracle.hasDynamicallyExtendableSubtypes(c) ? 8 : 0),
      );
    }

    sink.writeUInt30(members.length);
    for (final m in members) {
      writeMember(sink, m);
      final used = analysis.isMemberUsed(m);
      int flags =
          (used ? 1 : 0) |
          (analysis.isTearOffTaken(m) ? 1 << 4 : 0) |
          (analysis.isCalledDynamically(m) ? 1 << 5 : 0) |
          (analysis.isGetterCalledDynamically(m) ? 1 << 6 : 0) |
          (analysis.isCalledViaThis(m) ? 1 << 7 : 0) |
          (analysis.isCalledNotViaThis(m) ? 1 << 8 : 0) |
          (oracle.isMemberReferencedFromNativeCode(m) ? 1 << 9 : 0) |
          (oracle.isRecognized(m) ? 1 << 10 : 0) |
          (oracle.isDynamicallyOverriddenMember(m) ? 1 << 11 : 0) |
          (oracle.hasDisableUnboxedParameters(m) ? 1 << 12 : 0);
      if (m is Field) {
        flags |=
            (1 << 13) |
            (analysis.isFieldInitializerUsed(m) ? 2 : 0) |
            (analysis.isFieldGetterUsed(m) ? 4 : 0) |
            (analysis.isFieldSetterUsed(m) ? 8 : 0);
      }
      sink.writeUInt30(flags);
      if (!used) continue;
      if (m is Field) {
        writeType(sink, analysis.fieldType(m)!);
      } else {
        final args = analysis.argumentTypes(m)!;
        sink.writeUInt30(args.values.length);
        for (final t in args.values) {
          writeType(sink, t);
        }
        sink.writeUInt30(args.names.length);
        for (final n in args.names) {
          sink.writeStringReference(n);
        }
        final unchecked = analysis.uncheckedParameters(m)!;
        sink.writeUInt30(unchecked.length);
        for (final v in unchecked) {
          sink.writeUInt30(keys[v]! + 1);
        }
        writeType(sink, analysis.resultType(m)!);
      }
    }

    // The classes the types above name, last, so they are all known.
    sink.writeUInt30(tfClasses.length);
    for (final cls in tfClasses.values) {
      sink.writeUInt30(cls.id);
      sink.writeNullAllowedCanonicalNameReference(cls.classNode.reference);
      final shape = cls.recordShape;
      if (shape == null) {
        sink.writeByte(0);
      } else {
        sink.writeByte(1);
        sink.writeUInt30(shape.numPositionalFields);
        sink.writeUInt30(shape.namedFields.length);
        for (final n in shape.namedFields) {
          sink.writeStringReference(n);
        }
      }
      final supers = cls.supertypes.map((s) => s.id).toList()..sort();
      sink.writeUInt30(supers.length);
      for (final id in supers) {
        sink.writeUInt30(id);
      }
    }
  }

  Member _enclosingMember(TreeNode node) {
    TreeNode? n = node.parent;
    while (n is! Member) {
      n = n!.parent;
    }
    return n;
  }

  /// A member: tag 1 and its reference (a field's field reference), or
  /// tag 0 for one with no canonical name (a member the analysis made).
  void writeMember(BinarySink sink, Member? member) {
    final ref = member == null
        ? null
        : (member is Field ? member.fieldReference : member.reference);
    if (ref == null || ref.canonicalName == null) {
      sink.writeByte(0);
    } else {
      sink.writeByte(1);
      sink.writeNullAllowedCanonicalNameReference(ref);
    }
  }

  void writeClosure(BinarySink sink, Closure closure) {
    writeMember(sink, closure.member);
    final function = closure.function;
    if (function == null) {
      sink.writeUInt30(0);
    } else {
      final key = keys[function as TreeNode];
      sink.writeUInt30(key == null ? 1 : key + 2);
    }
  }

  void writeCallTarget(BinarySink sink, Member? target) {
    if (target == null) {
      sink.writeByte(0);
      return;
    }
    final closure = analysis.getClosureByCallMethod(target);
    if (closure != null) {
      sink.writeByte(2);
      writeClosure(sink, closure);
    } else {
      sink.writeByte(1);
      writeMember(sink, target);
    }
  }

  void writeType(BinarySink sink, Type type) {
    switch (type) {
      case EmptyType():
        sink.writeByte(0);
      case NullableType():
        sink.writeByte(1);
        writeType(sink, type.baseType);
      case AnyInstanceType():
        sink.writeByte(2);
      case UnknownType():
        sink.writeByte(3);
      case SetType():
        sink.writeByte(4);
        sink.writeUInt30(type.types.length);
        for (final c in type.types) {
          writeConcrete(sink, c);
        }
      case WideConeType():
        sink.writeByte(6);
        writeTFClass(sink, type.cls);
      case ConeType():
        sink.writeByte(5);
        writeTFClass(sink, type.cls);
      case ConcreteType():
        sink.writeByte(7);
        writeConcrete(sink, type);
      case RuntimeType():
        sink.writeByte(8);
        sink.writeDartType(type.representedTypeRaw);
        final typeArgs = type.typeArgs;
        if (typeArgs == null) {
          sink.writeByte(0);
        } else {
          sink.writeByte(1);
          sink.writeUInt30(typeArgs.length);
          for (final t in typeArgs) {
            writeType(sink, t);
          }
        }
    }
  }

  void writeTFClass(BinarySink sink, TFClass cls) {
    tfClasses[cls.id] = cls;
    for (final s in cls.supertypes) {
      tfClasses[s.id] = s;
    }
    sink.writeUInt30(cls.id);
  }

  /// `isLocalFunctionUsed` (3.15): Dart 3.14's analysis has none, and its
  /// tree shaker keeps every local function, which `true` gives the port.
  bool _isLocalFunctionUsed(Member member, TreeNode function) {
    try {
      return (analysis as dynamic).isLocalFunctionUsed(member, function)
          as bool;
    } on NoSuchMethodError {
      return true;
    }
  }

  /// Dart 3.15 splits `ConcreteType` into `ClassConcreteType` and
  /// `RecordConcreteType`; Dart 3.14 has one class whose fields are the
  /// former's. Read through `dynamic` so the tool runs on both.
  void writeConcrete(BinarySink sink, ConcreteType concrete) {
    final dynamic type = concrete;
    switch (concrete.runtimeType.toString()) {
      case 'RecordConcreteType':
        sink.writeByte(1);
        writeTFClass(sink, type.cls as TFClass);
        sink.writeUInt30(type.depth as int);
        final fieldTypes = type.fieldTypes as List<Type>;
        sink.writeUInt30(fieldTypes.length);
        for (final t in fieldTypes) {
          writeType(sink, t);
        }
      default:
        sink.writeByte(0);
        writeTFClass(sink, type.cls as TFClass);
        final typeArgs = type.typeArgs as List<Type>?;
        if (typeArgs == null) {
          sink.writeByte(0);
        } else {
          sink.writeByte(1);
          sink.writeUInt30(type.numImmediateTypeArgs as int);
          sink.writeUInt30(typeArgs.length);
          for (final t in typeArgs) {
            writeType(sink, t);
          }
        }
        final attributes = type.attributes as TypeAttributes?;
        if (attributes == null) {
          sink.writeByte(0);
        } else {
          final constant = attributes.constant;
          final closure = attributes.closure;
          sink.writeByte(
            1 | (constant != null ? 2 : 0) | (closure != null ? 4 : 0),
          );
          if (constant != null) sink.writeConstantReference(constant);
          if (closure != null) writeClosure(sink, closure);
        }
    }
  }
}

/// Keys the nodes with results, every variable and every local function.
class _KeyVisitor extends RecursiveVisitor {
  final _AnalysisDump dump;
  final Set<TreeNode> wanted;

  _KeyVisitor(this.dump, this.wanted);

  @override
  void defaultTreeNode(TreeNode node) {
    if (wanted.contains(node) || node is Variable || node is LocalFunction) {
      dump.key(node);
    }
    super.defaultTreeNode(node);
  }
}
