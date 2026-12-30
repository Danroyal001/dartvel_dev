// Ours, not a port: the one step the driver does differently from
// gen_kernel. Where gen_kernel --aot runs pkg/vm's type-flow stage
// (`transformComponent` in transformations/type_flow/transformer.dart), the
// driver hands the component to the Rust port of that stage (rust/dartvel_tfa)
// and carries on with what it answers: the same component, byte for byte,
// as upstream's stage leaves it (the transformer oracle checks that on 101
// components).
//
// The library is the one beside the driver (`libdartvel_tfa.so`, where the
// CLI installs both), or the one DARTVEL_TFA_LIBRARY names. Without it, or
// when the port declines a component, the driver exits with
// [rustTypeFlowDeclined] and the dartvel CLI compiles again with the SDK's
// own gen_kernel, so a gap in the port costs time, never a different
// program.
import 'dart:convert' show utf8;
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:kernel/ast.dart'
    show Class, Component, Library, MetadataRepository, Source;
import 'package:kernel/binary/ast_from_binary.dart'
    show BinaryBuilderWithMetadata;
import 'package:kernel/canonical_name.dart' show CanonicalName;
import 'package:kernel/kernel.dart' show writeComponentToBytes;
import 'package:vm/metadata/closure_id.dart';
import 'package:vm/metadata/direct_call.dart';
import 'package:vm/metadata/inferred_type.dart';
import 'package:vm/metadata/procedure_attributes.dart';
import 'package:vm/metadata/table_selector.dart';
import 'package:vm/metadata/unboxing_info.dart';
import 'package:vm/metadata/unreachable.dart';

import 'call_site_marks.dart';

/// The exit code of a driver whose Rust stage declined, or was not there.
const int rustTypeFlowDeclined = 75;

/// The version of the library's interface this driver speaks.
const int _interfaceVersion = 2;

/// The library beside the driver's snapshot, as the CLI installs them.
const String _libraryName = 'libdartvel_tfa.so';

/// Thrown when the Rust stage cannot answer; the driver exits with
/// [rustTypeFlowDeclined].
final class RustTypeFlowDeclined implements Exception {
  RustTypeFlowDeclined(this.reason);
  final String reason;
  @override
  String toString() => 'dartvel_tfa declined: $reason';
}

typedef _VersionNative = Uint32 Function();
typedef _Version = int Function();
typedef _StageNative = Int32 Function(
  Pointer<Uint8>,
  IntPtr,
  Pointer<Pointer<Uint8>>,
  Pointer<IntPtr>,
);
typedef _Stage = int Function(
  Pointer<Uint8>,
  int,
  Pointer<Pointer<Uint8>>,
  Pointer<IntPtr>,
);
typedef _KernelNative = Int32 Function(
  Pointer<Uint8>,
  IntPtr,
  Pointer<Uint8>,
  IntPtr,
  Pointer<Pointer<Uint8>>,
  Pointer<IntPtr>,
);
typedef _Kernel = int Function(
  Pointer<Uint8>,
  int,
  Pointer<Uint8>,
  int,
  Pointer<Pointer<Uint8>>,
  Pointer<IntPtr>,
);
typedef _FreeNative = Void Function(Pointer<Uint8>, IntPtr);
typedef _Free = void Function(Pointer<Uint8>, int);

/// Runs the whole type-flow stage on [component] in Rust and returns the
/// component it answers. [component] itself is left as it was.
Component rustTypeFlow(Component component) {
  final DynamicLibrary library = _openLibrary();
  final _Stage stage = library.lookupFunction<_StageNative, _Stage>(
    'dartvel_tfa_stage',
  );
  final _Free free = library.lookupFunction<_FreeNative, _Free>(
    'dartvel_tfa_free',
  );
  return _roundTrip(component, stage, free);
}

/// The library, checked to speak this driver's interface.
DynamicLibrary _openLibrary() {
  final String? named = Platform.environment['DARTVEL_TFA_LIBRARY'];
  final String path = named != null && named.isNotEmpty
      ? named
      : File.fromUri(Platform.script).parent.uri
            .resolve(_libraryName)
            .toFilePath();
  if (!File(path).existsSync()) {
    throw RustTypeFlowDeclined('no library at $path');
  }
  final DynamicLibrary library;
  try {
    library = DynamicLibrary.open(path);
  } on ArgumentError catch (e) {
    throw RustTypeFlowDeclined('cannot load $path: $e');
  }
  final _Version version = library.lookupFunction<_VersionNative, _Version>(
    'dartvel_tfa_version',
  );
  if (version() != _interfaceVersion) {
    throw RustTypeFlowDeclined(
      '$path speaks interface ${version()}, not '
      '$_interfaceVersion',
    );
  }
  return library;
}

Component _roundTrip(Component component, _Stage stage, _Free free) {
  final Stopwatch clock = Stopwatch()..start();
  // Writing the component names every named node that had no canonical name
  // yet; gen_kernel names those only when it writes its output, after the
  // stage. [_namedForTheStage] are the names the write added, so the
  // component read back can drop them again (see [_unnameForTheStage]).
  final Set<CanonicalName> namedBefore = _canonicalNames(component);
  // The stage never reads source text or line starts: it gets each file's
  // URIs only, and the component read back gets the real sources again
  // (see [_restoreSources]). That leaves out most of what crosses over.
  final Map<Uri, Source> sources = Map<Uri, Source>.of(component.uriToSource);
  component.uriToSource.updateAll(
    (Uri uri, Source source) =>
        Source.emptySource(const <int>[], source.importUri, source.fileUri)
          ..constantCoverageConstructors = source.constantCoverageConstructors,
  );
  final Uint8List input;
  try {
    input = writeComponentToBytes(component);
  } finally {
    component.uriToSource.addAll(sources);
  }
  final Set<String> namedForTheStage = _namedForTheStage(
    component,
    namedBefore,
  );
  final int writing = clock.elapsedMilliseconds;
  int staged = writing;
  final Pointer<Uint8> inputPointer = _malloc(input.length);
  final Pointer<Pointer<Uint8>> outputPointer = _malloc(
    sizeOf<Pointer<Uint8>>(),
  ).cast();
  final Pointer<IntPtr> outputLength = _malloc(sizeOf<IntPtr>()).cast();
  final Uint8List answer;
  final int code;
  try {
    inputPointer.asTypedList(input.length).setAll(0, input);
    code = stage(inputPointer, input.length, outputPointer, outputLength);
    staged = clock.elapsedMilliseconds;
    answer = Uint8List.fromList(
      outputPointer.value.asTypedList(outputLength.value),
    );
    free(outputPointer.value, outputLength.value);
  } finally {
    _free(inputPointer);
    _free(outputPointer.cast());
    _free(outputLength.cast());
  }
  // For comparing the stage with upstream's on a real build: the component
  // the stage was given and what it answered.
  final String? keep = Platform.environment['DARTVEL_TFA_KEEP'];
  if (keep != null && keep.isNotEmpty) {
    Directory(keep).createSync(recursive: true);
    File('$keep/input.dill').writeAsBytesSync(input);
    if (code == 0) File('$keep/stage.dill').writeAsBytesSync(answer);
  }
  if (code != 0) {
    throw RustTypeFlowDeclined(String.fromCharCodes(answer));
  }

  // The repositories upstream's stage adds, in the order it adds them
  // (TFADevirtualization's, then AnnotateKernel's), after those gen_kernel's
  // component had before the stage (the call-site annotator's, made empty
  // by the VM target, comes first there): the writer lays out metadata
  // payloads in the order of the repositories.
  final List<MetadataRepository<Object?>> stageRepositories =
      <MetadataRepository<Object?>>[
        DirectCallMetadataRepository(),
        InferredTypeMetadataRepository(),
        InferredArgTypeMetadataRepository(),
        InferredReturnTypeMetadataRepository(),
        UnreachableNodeMetadataRepository(),
        ProcedureAttributesMetadataRepository(),
        TableSelectorMetadataRepository(),
        ClosureIdMetadataRepository(),
        UnboxingInfoMetadataRepository(),
      ];
  final Component transformed = Component();
  // What those repositories held before the stage (the call-site
  // annotator's, run once by the VM target before it and again after it):
  // read here and put back on the component the stage returns, so a call
  // only the first run marked keeps its mark as it does in the SDK.
  final CallSiteMarks callSiteMarks = CallSiteMarks.of(component);
  for (final MetadataRepository<Object?> repository
      in component.metadata.values) {
    repository.mapping.clear();
  }
  for (final MetadataRepository<Object?> repository
      in component.metadata.values) {
    transformed.addMetadataRepository(
      stageRepositories
              .where((MetadataRepository<Object?> r) => r.tag == repository.tag)
              .firstOrNull ??
          repository,
    );
  }
  for (final MetadataRepository<Object?> repository in stageRepositories) {
    if (!transformed.metadata.containsKey(repository.tag)) {
      transformed.addMetadataRepository(repository);
    }
  }
  BinaryBuilderWithMetadata(
    answer,
    disableLazyReading: true,
  ).readComponent(transformed);
  _restoreSources(transformed, sources);
  // Found by canonical name, so before the names made for the stage go.
  callSiteMarks.applyTo(transformed);
  _unnameForTheStage(transformed, namedForTheStage);
  // What the dartvel CLI reads to say which stage ran, with where the time
  // went: writing the component for the stage, the stage, reading it back.
  stdout.writeln(
    'dartvel_tfa: rust (write ${writing} ms, stage '
    '${staged - writing} ms, read ${clock.elapsedMilliseconds - staged} ms)',
  );
  return transformed;
}

// The C allocator, without package:ffi (the driver is built from the SDK's
// packages alone).
typedef _MallocNative = Pointer<Void> Function(IntPtr);
typedef _Malloc = Pointer<Void> Function(int);
typedef _FreeCNative = Void Function(Pointer<Void>);
typedef _FreeC = void Function(Pointer<Void>);
final DynamicLibrary _process = DynamicLibrary.process();
final _Malloc _mallocC = _process.lookupFunction<_MallocNative, _Malloc>(
  'malloc',
);
final _FreeC _freeC = _process.lookupFunction<_FreeCNative, _FreeC>('free');

Pointer<Uint8> _malloc(int bytes) {
  final Pointer<Void> pointer = _mallocC(bytes == 0 ? 1 : bytes);
  if (pointer.address == 0) throw RustTypeFlowDeclined('out of memory');
  return pointer.cast();
}

void _free(Pointer<NativeType> pointer) => _freeC(pointer.cast());

// The canonical names of the round trip. gen_kernel's component keeps, in
// memory, the canonical names its nodes had before the stage (the
// platform's, and those the front end gave) and the stage unbinds those of
// the nodes it removes; the rest are made when gen_kernel writes its output,
// in the order the writer visits the nodes. The binary writer lists every
// name in a library's subtree, bound or not, in the order the names were
// made. Written for the stage, every node is named before it: the stage then
// keeps names gen_kernel never made (typedefs and members it removes) and
// the names it did make sit in another order, so the output differs in its
// link table and in every reference into it, never in the program. Dropping
// what writing the input added, after the stage, leaves the names gen_kernel
// has at that point; its own writer then makes the rest as gen_kernel does.

/// Every canonical name in the subtrees of [component]'s libraries.
Set<CanonicalName> _canonicalNames(Component component) {
  final Set<CanonicalName> names = Set<CanonicalName>.identity();
  void walk(CanonicalName name) {
    names.add(name);
    final Iterable<CanonicalName>? children = name.childrenOrNull;
    if (children != null) {
      for (final CanonicalName child in children) {
        walk(child);
      }
    }
  }

  for (final Library library in component.libraries) {
    final CanonicalName? name = library.reference.canonicalName;
    if (name != null) walk(name);
  }
  return names;
}

/// The names (paths of names, "::"-joined) in [component]'s libraries that
/// are not in [before].
Set<String> _namedForTheStage(Component component, Set<CanonicalName> before) {
  final Set<String> added = <String>{};
  void walk(CanonicalName name, String path) {
    if (!before.contains(name)) added.add(path);
    final Iterable<CanonicalName>? children = name.childrenOrNull;
    if (children != null) {
      for (final CanonicalName child in children) {
        walk(child, '$path::${child.name}');
      }
    }
  }

  for (final Library library in component.libraries) {
    final CanonicalName? name = library.reference.canonicalName;
    if (name != null) walk(name, name.name);
  }
  return added;
}

/// Unbinds and removes the names at [paths] in [component] (read back from
/// the stage), as if writing the stage's input had never made them.
void _unnameForTheStage(Component component, Set<String> paths) {
  if (paths.isEmpty) return;
  final List<CanonicalName> found = <CanonicalName>[];
  void walk(CanonicalName name, String path) {
    if (paths.contains(path)) {
      // Its whole subtree was made with it.
      found.add(name);
      return;
    }
    final Iterable<CanonicalName>? children = name.childrenOrNull;
    if (children != null) {
      for (final CanonicalName child in children) {
        walk(child, '$path::${child.name}');
      }
    }
  }

  for (final Library library in component.libraries) {
    final CanonicalName? name = library.reference.canonicalName;
    if (name != null) walk(name, name.name);
  }
  for (final CanonicalName name in found) {
    name.unbindAll();
    name.parent?.removeChild(name.name);
  }
  // A class read from a file names its members only once marked dirty, as
  // every class of gen_kernel's own component is.
  for (final Library library in component.libraries) {
    for (final Class c in library.classes) {
      c.dirty = true;
    }
  }
}

/// Gives each of [component]'s sources back the text and line starts of
/// [sources] (the component's own before the stage). The stage's constant
/// coverage stays: it drops the constructors it removed, as upstream's does.
void _restoreSources(Component component, Map<Uri, Source> sources) {
  for (final MapEntry<Uri, Source> entry
      in component.uriToSource.entries.toList()) {
    final Source? original = sources[entry.key];
    if (original == null) continue;
    component.uriToSource[entry.key] = Source(
      original.lineStarts,
      original.source,
      entry.value.importUri,
      entry.value.fileUri,
    )..constantCoverageConstructors = entry.value.constantCoverageConstructors;
  }
}

/// The kernel gen_kernel would write, when the Rust library also ran the
/// passes after the stage (see [rustTypeFlowKernel]); null otherwise.
Uint8List? rustKernel;

/// Runs the type-flow stage and the passes gen_kernel runs after it (the
/// call-site annotator, obfuscation prohibitions, deferred loading) on
/// [component] in Rust, and returns the kernel gen_kernel would write. The
/// component is not read back: the driver writes these bytes as its output.
/// [component] itself is left as it was.
Uint8List rustTypeFlowKernel(Component component) {
  final DynamicLibrary library = _openLibrary();
  final _Kernel kernel = library.lookupFunction<_KernelNative, _Kernel>(
    'dartvel_tfa_kernel',
  );
  final _Free free = library.lookupFunction<_FreeNative, _Free>(
    'dartvel_tfa_free',
  );
  final Stopwatch clock = Stopwatch()..start();
  // The names writing the input makes, which gen_kernel would make only
  // when writing its output (see names.rs in the library).
  final Set<CanonicalName> namedBefore = _canonicalNames(component);
  final Uint8List input = writeComponentToBytes(component);
  final List<int> madeForTheStage = utf8.encode(
    _namedForTheStage(component, namedBefore).join('\n'),
  );
  final int writing = clock.elapsedMilliseconds;
  final Pointer<Uint8> namesPointer = _malloc(madeForTheStage.length);
  final Pointer<Uint8> inputPointer = _malloc(input.length);
  final Pointer<Pointer<Uint8>> outputPointer = _malloc(
    sizeOf<Pointer<Uint8>>(),
  ).cast();
  final Pointer<IntPtr> outputLength = _malloc(sizeOf<IntPtr>()).cast();
  final Uint8List answer;
  final int code;
  try {
    inputPointer.asTypedList(input.length).setAll(0, input);
    namesPointer.asTypedList(madeForTheStage.length).setAll(0, madeForTheStage);
    code = kernel(
      inputPointer,
      input.length,
      namesPointer,
      madeForTheStage.length,
      outputPointer,
      outputLength,
    );
    answer = Uint8List.fromList(
      outputPointer.value.asTypedList(outputLength.value),
    );
    free(outputPointer.value, outputLength.value);
  } finally {
    _free(inputPointer);
    _free(namesPointer);
    _free(outputPointer.cast());
    _free(outputLength.cast());
  }
  final String? keep = Platform.environment['DARTVEL_TFA_KEEP'];
  if (keep != null && keep.isNotEmpty) {
    Directory(keep).createSync(recursive: true);
    File('$keep/input.dill').writeAsBytesSync(input);
    if (code == 0) File('$keep/kernel.dill').writeAsBytesSync(answer);
  }
  if (code != 0) {
    throw RustTypeFlowDeclined(String.fromCharCodes(answer));
  }
  // What the dartvel CLI reads to say which stage ran, with where the time
  // went: writing the component for the stage, then the stage and the passes
  // after it.
  stdout.writeln(
    'dartvel_tfa: rust (write ${writing} ms, stage and after '
    '${clock.elapsedMilliseconds - writing} ms)',
  );
  return answer;
}
