// Captures the input and the output of the CFE's constant evaluation (not a
// mirrored file; see ../README.md).
//
// Compiles one program with this checkout's front end, from source, for the
// VM target, and at the two target hooks around constant evaluation
// (`performPreConstantEvaluationTransformations`, which runs just before
// `constants.transformLibraries`, and
// `performModularTransformationsOnLibraries`, which runs just after) writes:
//
//   <out>.pre.dill   the whole component exactly as constant evaluation
//                    gets it: the unevaluated constant expressions;
//   <out>.libs       the libraries constant evaluation transforms (one URI
//                    per line), after a header line with the flags it ran
//                    with;
//   <out>.inproc.dill  the component just after constant evaluation, from
//                    this process (evaluate.dart's output from <out>.pre.dill
//                    must match it, which proves the capture is faithful).
//
// The VM's own modular transformations are not run, so the output is the
// constant evaluator's alone.
//
// Usage: dart --packages=<oracle package config> capture.dart (see main)
//            <platform.dill> <entry.dart> <out prefix> [<packages for entry>]
import 'dart:io';

import 'package:_fe_analyzer_shared/src/messages/severity.dart';
import 'package:front_end/src/api_prototype/compiler_options.dart';
import 'package:front_end/src/api_prototype/kernel_generator.dart';
import 'package:kernel/ast.dart';
import 'package:kernel/binary/ast_to_binary.dart';
import 'package:kernel/class_hierarchy.dart';
import 'package:kernel/core_types.dart';
import 'package:kernel/reference_from_index.dart';
import 'package:kernel/target/changed_structure_notifier.dart';
import 'package:kernel/target/targets.dart';
import 'package:vm/modular/target/vm.dart';

import 'pre_lowering_binary.dart';

class CaptureTarget extends VmTarget {
  final String out;
  bool seenError = false;
  bool captured = false;

  List<Library> converted = const [];

  new(this.out, [TargetFlags? flags]) : super(flags ?? new TargetFlags());

  @override
  void performPreConstantEvaluationTransformations(
    Component component,
    CoreTypes coreTypes,
    List<Library> libraries,
    DiagnosticReporter diagnosticReporter, {
    void Function(String msg)? logger,
    ChangedStructureNotifier? changedStructureNotifier,
  }) {
    super.performPreConstantEvaluationTransformations(
      component,
      coreTypes,
      libraries,
      diagnosticReporter,
      logger: logger,
      changedStructureNotifier: changedStructureNotifier,
    );
    writeComponent(component, '$out.pre.dill');
    converted = libraries.toList();
    captured = true;
  }

  @override
  void performModularTransformationsOnLibraries(
    Component component,
    CoreTypes coreTypes,
    ClassHierarchy hierarchy,
    List<Library> libraries,
    Map<String, String>? environmentDefines,
    DiagnosticReporter diagnosticReporter,
    ReferenceFromIndex? referenceFromIndex, {
    void Function(String msg)? logger,
    ChangedStructureNotifier? changedStructureNotifier,
  }) {
    writeComponent(component, '$out.inproc.dill');
    // The libraries converted, and the defines constant evaluation ran with
    // (`KernelTarget.environmentDefines`, which this hook is given too).
    StringBuffer libs = new StringBuffer();
    libs.writeln('hasSeenError=$seenError');
    if (environmentDefines == null) libs.writeln('nodefines');
    environmentDefines?.forEach((String key, String value) {
      libs.writeln('define $key=$value');
    });
    for (Library library in converted) {
      libs.writeln(library.importUri);
    }
    new File('$out.libs').writeAsStringSync(libs.toString());
  }
}

void writeComponent(Component component, String path) {
  BytesSink sink = new BytesSink();
  // .pre.dill holds patterns before lowering, which upstream's format cannot
  // round-trip: it is written in the oracle's pre-lowering encoding
  // (pre_lowering_binary.dart). Every other file is plain format 141.
  (path.endsWith('.pre.dill')
          ? new PreLoweringBinaryPrinter(sink)
          : new BinaryPrinter(sink))
      .writeComponentFile(component);
  new File(path).writeAsBytesSync(sink.builder.takeBytes());
}

/// Compiles one program; returns whether constant evaluation ran.
Future<bool> capture(Uri platform, Uri entry, String out, Uri? packages) async {
  CaptureTarget target = new CaptureTarget(out);
  CompilerOptions options = new CompilerOptions()
    ..sdkSummary = platform
    ..target = target
    ..environmentDefines = const {}
    ..omitPlatform = false
    ..onDiagnostic = (message) {
      if (message.severity == CfeSeverity.error) target.seenError = true;
    };
  if (packages != null) options.packagesFileUri = packages;
  try {
    await kernelForProgram(entry, options, requireMain: false);
  } catch (e, s) {
    stderr.writeln('$entry: $e\n$s');
  }
  return target.captured;
}

/// `capture.dart <platform> <entry> <out> [<packages>]`, or
/// `capture.dart <platform> --batch <list>` where each line of <list> is
/// `<entry> <out>`: one VM, so the compiler is warm after the first.
Future<void> main(List<String> args) async {
  Uri platform = Uri.base.resolve(args[0]);
  if (args[1] == '--batch') {
    int failed = 0;
    for (String line in new File(args[2]).readAsLinesSync()) {
      if (line.trim().isEmpty) continue;
      List<String> parts = line.split(' ');
      if (!await capture(platform, Uri.base.resolve(parts[0]), parts[1], null)) {
        stderr.writeln('${parts[0]}: constant evaluation did not run');
        failed++;
      }
    }
    stderr.writeln('batch done, $failed without constant evaluation');
    return;
  }
  Uri? packages = args.length > 3 ? Uri.base.resolve(args[3]) : null;
  if (!await capture(platform, Uri.base.resolve(args[1]), args[2], packages)) {
    stderr.writeln('constant evaluation did not run');
    exit(1);
  }
}
