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
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:kernel/ast.dart' show Component;
import 'package:kernel/binary/ast_from_binary.dart'
    show BinaryBuilderWithMetadata;
import 'package:kernel/kernel.dart' show writeComponentToBytes;
import 'package:vm/metadata/closure_id.dart';
import 'package:vm/metadata/direct_call.dart';
import 'package:vm/metadata/inferred_type.dart';
import 'package:vm/metadata/procedure_attributes.dart';
import 'package:vm/metadata/table_selector.dart';
import 'package:vm/metadata/unboxing_info.dart';
import 'package:vm/metadata/unreachable.dart';

/// The exit code of a driver whose Rust stage declined, or was not there.
const int rustTypeFlowDeclined = 75;

/// The version of the library's interface this driver speaks.
const int _interfaceVersion = 1;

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
    Pointer<Uint8>, IntPtr, Pointer<Pointer<Uint8>>, Pointer<IntPtr>);
typedef _Stage = int Function(
    Pointer<Uint8>, int, Pointer<Pointer<Uint8>>, Pointer<IntPtr>);
typedef _FreeNative = Void Function(Pointer<Uint8>, IntPtr);
typedef _Free = void Function(Pointer<Uint8>, int);

/// Runs the whole type-flow stage on [component] in Rust and returns the
/// component it answers. [component] itself is left as it was.
Component rustTypeFlow(Component component) {
  final String? named = Platform.environment['DARTVEL_TFA_LIBRARY'];
  final String path = named != null && named.isNotEmpty
      ? named
      : File.fromUri(Platform.script).parent.uri.resolve(_libraryName).toFilePath();
  if (!File(path).existsSync()) {
    throw RustTypeFlowDeclined('no library at $path');
  }
  final DynamicLibrary library;
  try {
    library = DynamicLibrary.open(path);
  } on ArgumentError catch (e) {
    throw RustTypeFlowDeclined('cannot load $path: $e');
  }
  final _Version version =
      library.lookupFunction<_VersionNative, _Version>('dartvel_tfa_version');
  if (version() != _interfaceVersion) {
    throw RustTypeFlowDeclined('$path speaks interface ${version()}, not '
        '$_interfaceVersion');
  }
  final _Stage stage =
      library.lookupFunction<_StageNative, _Stage>('dartvel_tfa_stage');
  final _Free free =
      library.lookupFunction<_FreeNative, _Free>('dartvel_tfa_free');

  final Stopwatch clock = Stopwatch()..start();
  final Uint8List input = writeComponentToBytes(component);
  final int writing = clock.elapsedMilliseconds;
  int staged = writing;
  final Pointer<Uint8> inputPointer = _malloc(input.length);
  final Pointer<Pointer<Uint8>> outputPointer = _malloc(sizeOf<Pointer<Uint8>>()).cast();
  final Pointer<IntPtr> outputLength = _malloc(sizeOf<IntPtr>()).cast();
  final Uint8List answer;
  final int code;
  try {
    inputPointer.asTypedList(input.length).setAll(0, input);
    code = stage(inputPointer, input.length, outputPointer, outputLength);
    staged = clock.elapsedMilliseconds;
    answer = Uint8List.fromList(outputPointer.value.asTypedList(outputLength.value));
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
  // (TFADevirtualization's, then AnnotateKernel's), so the component reads
  // and writes its metadata as the one upstream's stage leaves.
  final Component transformed = Component()
    ..addMetadataRepository(DirectCallMetadataRepository())
    ..addMetadataRepository(InferredTypeMetadataRepository())
    ..addMetadataRepository(InferredArgTypeMetadataRepository())
    ..addMetadataRepository(InferredReturnTypeMetadataRepository())
    ..addMetadataRepository(UnreachableNodeMetadataRepository())
    ..addMetadataRepository(ProcedureAttributesMetadataRepository())
    ..addMetadataRepository(TableSelectorMetadataRepository())
    ..addMetadataRepository(ClosureIdMetadataRepository())
    ..addMetadataRepository(UnboxingInfoMetadataRepository());
  BinaryBuilderWithMetadata(answer, disableLazyReading: true)
      .readComponent(transformed);
  // What the dartvel CLI reads to say which stage ran, with where the time
  // went: writing the component for the stage, the stage, reading it back.
  stdout.writeln('dartvel_tfa: rust (write ${writing} ms, stage '
      '${staged - writing} ms, read ${clock.elapsedMilliseconds - staged} ms)');
  return transformed;
}

// The C allocator, without package:ffi (the driver is built from the SDK's
// packages alone).
typedef _MallocNative = Pointer<Void> Function(IntPtr);
typedef _Malloc = Pointer<Void> Function(int);
typedef _FreeCNative = Void Function(Pointer<Void>);
typedef _FreeC = void Function(Pointer<Void>);
final DynamicLibrary _process = DynamicLibrary.process();
final _Malloc _mallocC = _process.lookupFunction<_MallocNative, _Malloc>('malloc');
final _FreeC _freeC = _process.lookupFunction<_FreeCNative, _FreeC>('free');

Pointer<Uint8> _malloc(int bytes) {
  final Pointer<Void> pointer = _mallocC(bytes == 0 ? 1 : bytes);
  if (pointer.address == 0) throw RustTypeFlowDeclined('out of memory');
  return pointer.cast();
}

void _free(Pointer<NativeType> pointer) => _freeC(pointer.cast());
