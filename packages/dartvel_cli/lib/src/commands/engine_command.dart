@DVCommand.group(name: 'engine', description: 'Resolve and verify a from-source Flutter engine build.')
library;

import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;

import '../build/engine_build.dart';
import '../utils/logger.dart';
import 'dv_command_adapter.dart';

/// `dartvel engine plan|verify` — building an engine for an architecture
/// Google does not publish, and proving that is what came out.
///
/// The workflow used to hold the architecture mapping itself, in a shell
/// expression that named the requested arch in the artifact filename and
/// ignored it everywhere else. A request for 32-bit ARM built x86-64 and
/// uploaded it under an arm name. Keeping the mapping here means the run and
/// the test suite read the same source.
class EngineCommand extends DVCommandGroupAdapter {
  EngineCommand()
    : super(
        'engine',
        'Resolve and verify a from-source Flutter engine build.',
        <String>['engine plan', 'engine verify'].map(dvGeneratedCommand),
      );
}

/// The architectures `--arch` accepts.
List<String> dvEngineArchNames() => EngineArch.values.map((EngineArch a) => a.gnName).toList();

/// The modes `--mode` accepts.
List<String> dvEngineModeNames() => EngineMode.values.map((EngineMode m) => m.name).toList();

EngineArch _parseArch(String value) => EngineArch.values.firstWhere(
  (EngineArch a) => a.gnName == value,
  orElse: () => throw DVCommandUsageError(
    'Unknown architecture "$value".',
    usage: 'Expected one of: ${EngineArch.values.map((EngineArch a) => a.gnName).join(', ')}',
  ),
);

EngineMode _parseMode(String value) => EngineMode.values.firstWhere(
  (EngineMode m) => m.name == value,
  orElse: () => throw DVCommandUsageError(
    'Unknown mode "$value".',
    usage: 'Expected one of: ${EngineMode.values.map((EngineMode m) => m.name).join(', ')}',
  ),
);

EngineOs _parseOs(String value) => EngineOs.values.firstWhere(
  (EngineOs os) => os.gnName == value,
  orElse: () => throw DVCommandUsageError(
    'Unknown target os "$value".',
    usage: 'Expected one of: ${EngineOs.values.map((EngineOs o) => o.gnName).join(', ')}',
  ),
);

@DVCommand(
  name: 'engine plan',
  description: 'Print the build a given architecture and mode resolves to.',
  invocation: 'dartvel engine plan --arch arm --mode release',
)
// ignore: unused_element -- read by the generator, never called here.
void _enginePlan({
  @DVCommand.option(help: 'Architecture to build for.', allowedFrom: dvEngineArchNames) String arch = 'x64',
  @DVCommand.option(help: 'Target operating system.', allowed: <String>['linux']) String os = 'linux',
  @DVCommand.option(help: 'Engine runtime mode.', allowedFrom: dvEngineModeNames) String mode = 'release',
  @DVCommand.option(help: 'Absolute path to engine/src, so paths handed to gn resolve.') String? srcRoot,
  @DVCommand.option(help: 'Directory to assemble the custom toolchain in, when one is needed.') String? toolchainRoot,
  @DVCommand.option(negatable: false, help: r'Emit key=value lines for $GITHUB_OUTPUT instead of prose.')
  bool githubOutput = false,
}) => dvEnginePlan(
  arch: arch,
  os: os,
  mode: mode,
  srcRoot: srcRoot,
  toolchainRoot: toolchainRoot,
  githubOutput: githubOutput,
);

@DVCommand(
  name: 'engine verify',
  description: 'Fail unless the built engine is actually the requested architecture.',
  invocation: 'dartvel engine verify <dir> --arch arm --mode release',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _engineVerify(
  List<String> directory, {
  @DVCommand.option(help: 'Architecture to build for.', allowedFrom: dvEngineArchNames) String arch = 'x64',
  @DVCommand.option(help: 'Target operating system.', allowed: <String>['linux']) String os = 'linux',
  @DVCommand.option(help: 'Engine runtime mode.', allowedFrom: dvEngineModeNames) String mode = 'release',
}) => dvEngineVerify(directory, arch: arch, os: os, mode: mode);

/// `dartvel engine plan`.
void dvEnginePlan({
  required String arch,
  required String os,
  required String mode,
  String? srcRoot,
  String? toolchainRoot,
  bool githubOutput = false,
}) {
  final plan = engineBuildPlan(
    arch: _parseArch(arch),
    mode: _parseMode(mode),
    os: _parseOs(os),
    srcRoot: srcRoot,
    // The toolchain has to be the engine's own clang directory; see
    // engineClangDirectory. An override stays available for a checkout
    // laid out differently.
    toolchainRoot: toolchainRoot ?? (srcRoot == null ? null : engineClangDirectory(srcRoot)),
  );

  if (githubOutput) {
    final out = StringBuffer()
      ..writeln('uses-host-config=${plan.usesHostConfig}')
      ..writeln('out-dir=${plan.outDirectory}')
      ..writeln('gn-args=${plan.gnArgs.join(' ')}')
      ..writeln('sysroot-arch=${plan.sysrootArch ?? ''}')
      ..writeln('engine-path=${plan.enginePath}')
      ..writeln('gen-snapshot-path=${plan.genSnapshotPath}')
      ..writeln('et-config=host_${plan.mode.name}')
      ..writeln('target-triple=${plan.targetTriple ?? ''}')
      ..writeln('extra-gn-args=${shellRenderGnArgs(plan.extraGnArgs)}')
      ..writeln('toolchain-root=${plan.toolchainRoot ?? ''}')
      ..writeln('ninja-targets=${plan.ninjaTargets.join(' ')}')
      ..writeln('runtime-dir=${plan.requiredRuntimeDirectory ?? ''}')
      ..writeln('builtins-package=${plan.builtinsPackage ?? ''}')
      ..writeln('builtins-subdir=${plan.builtinsRuntimeSubdir ?? ''}')
      ..writeln('builtins-file=${plan.builtinsFileName ?? ''}')
      ..writeln(
        'toolchain-links=${plan.toolchainLinks.entries.map((MapEntry<String, String> e) => '${e.key}:${e.value}').join(' ')}',
      );
    stdout.write(out.toString());
    return;
  }

  Logger.log(
    plan.usesHostConfig
        ? 'Host build: et build -c host_${plan.mode.name}'
        : 'Cross build: tools/gn ${plan.gnArgs.join(' ')}',
  );
  Logger.log('  output           ${plan.outDirectory}');
  Logger.log('  engine           ${plan.enginePath}');
  Logger.log('  gen_snapshot     ${plan.genSnapshotPath}');
  Logger.log('  sysroot          ${plan.sysrootArch ?? '(host)'}');
  Logger.log('  triple           ${plan.targetTriple ?? '(gn decides)'}');
  if (plan.usesCustomToolchain) {
    Logger.log('  toolchain links  ${plan.toolchainLinks.keys.join(', ')}');
  }
  Logger.log('  expect engine    ${plan.expectedEngineMachine.name}');
  Logger.log('  expect snapshot  ${plan.expectedGenSnapshotMachine.name}');
}

/// `dartvel engine verify <dir>`.
Future<void> dvEngineVerify(List<String> rest, {required String arch, required String os, required String mode}) async {
  if (rest.isEmpty) {
    throw DVCommandUsageError(
      'Give the directory holding the artifacts.',
      usage: 'dartvel engine verify <dir> --arch arm --mode release',
    );
  }
  final plan = engineBuildPlan(arch: _parseArch(arch), mode: _parseMode(mode), os: _parseOs(os));

  final failures = <String>[];
  await _check(
    directory: rest.first,
    file: 'libflutter_engine.so',
    expected: plan.expectedEngineMachine,
    failures: failures,
  );
  await _check(
    directory: rest.first,
    file: 'gen_snapshot',
    expected: plan.expectedGenSnapshotMachine,
    failures: failures,
  );

  if (failures.isNotEmpty) {
    for (final failure in failures) {
      Logger.error(failure);
    }
    throw Exception(
      'The build did not produce a ${plan.arch.gnName} engine. '
      'A job that uploads this has published a mislabelled artifact.',
    );
  }
  Logger.log('Verified ${plan.arch.gnName} ${plan.mode.name} engine artifacts.');
}

Future<void> _check({
  required String directory,
  required String file,
  required ElfMachine expected,
  required List<String> failures,
}) async {
  final handle = File('$directory/$file');
  if (!handle.existsSync()) {
    failures.add('$file is missing from $directory.');
    return;
  }
  final raf = await handle.open();
  final header = await raf.read(64);
  await raf.close();
  final actual = readElfMachine(header);
  if (actual != expected) {
    failures.add(
      '$file is ${actual?.name ?? 'not a recognised ELF'}, '
      'expected ${expected.name}.',
    );
    return;
  }
  Logger.log('$file: ${actual!.name}');
}
