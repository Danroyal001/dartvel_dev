// Captures the constant evaluation of the VM platform (not a mirrored file;
// see ../README.md): the same front-end calls as
// pkg/front_end/tool/compile_platform.dart, with the same arguments, the VM
// target replaced by capture.dart's `CaptureTarget` (which writes
// <out>.pre.dill, <out>.inproc.dill and <out>.libs), <out> taken from the
// CAPTURE_OUT environment variable.
//
// Usage: CAPTURE_OUT=<out> dart --packages=<oracle package config>
//   capture_platform.dart <compile_platform.dart's arguments>
import 'dart:io';

import 'package:front_end/src/base/compiler_context.dart' show CompilerContext;
import 'package:front_end/src/base/file_system_dependency_tracker.dart';
import 'package:front_end/src/kernel_generator_impl.dart'
    show InternalCompilerResult, generateKernelInternal;
import 'package:kernel/target/targets.dart';
import 'package:vm/modular/target/install.dart' as vm_target_install;

// front_end_tool: the oracle's package config maps it to pkg/front_end/tool/.
import 'package:front_end_tool/command_line.dart'
    show runProtectedFromAbort, withGlobalOptions;
import 'capture.dart' show CaptureTarget;

Future<void> main(List<String> arguments) async {
  vm_target_install.installAdditionalTargets();
  String out = Platform.environment['CAPTURE_OUT']!;
  CaptureTarget? target;
  targets['vm'] = (TargetFlags flags) => target = new CaptureTarget(out, flags);
  await runProtectedFromAbort<void>(() async {
    await withGlobalOptions(
      "compile_platform",
      arguments,
      false,
      tracker: new FileSystemDependencyTracker(),
      (CompilerContext c, List<String> restArguments) async {
        c.compilingPlatform = true;
        await generateKernelInternal(c, buildSummary: true, buildComponent: true);
      },
    );
  });
  if (target == null || !target!.captured) {
    stderr.writeln('constant evaluation did not run');
    exit(1);
  }
}
