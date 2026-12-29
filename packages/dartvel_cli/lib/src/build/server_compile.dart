/// Compiling the web-server binary's backend, in loading units where the
/// host can.
///
/// `dart compile exe` writes the standalone AOT runtime, the program's
/// snapshot on the next 64 KiB boundary, and a 16-byte trailer naming where
/// the snapshot starts. It compiles every library into that one snapshot:
/// a `deferred as` import compiles, and its `loadLibrary()` completes at
/// once, because the code is already there.
///
/// The SDK's own tools can do more, and `dart compile exe` only does not ask
/// them to. `gen_snapshot --loading_unit_manifest` splits the program into
/// the root unit and one ELF per group of libraries reached only through
/// deferred imports, and the runtime's embedding API loads a unit when the
/// program first asks for it (`Dart_SetDeferredLoadHandler`, `Dart_LoadELF`,
/// `Dart_DeferredLoadComplete`, all exported by `dartaotruntime`). So on a
/// Linux host this runs the same two steps `dart compile exe` runs --
/// `gen_kernel` in AOT mode and `gen_snapshot` -- with that one flag added,
/// and assembles the executable exactly as `dart compile exe` does. The
/// units come back separately, for the build to carry inside the binary
/// (see dartvel_shelf's loading_units.dart for the other half).
///
/// Elsewhere -- macOS and Windows, whose `dart compile exe` puts the
/// snapshot in a Mach-O or PE image the ELF loader cannot map, or an SDK
/// without gen_snapshot -- it is `dart compile exe`, one unit, and the same
/// program runs the same.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'server_binary.dart' show DVServerBinaryRun, dvServerBinaryEntrypoint;
import 'package:crypto/crypto.dart';

import 'build_cache.dart' show DVContentHash, dvAddCompiledSources, dvPathDependencies;
import 'rust_type_flow.dart';
import 'server_kernel.dart';
import 'source_closure.dart';

/// The magic number `dart compile exe` ends an executable with.
const int _snapshotMagic = 0xf6f6dcdc;
const int _alignment = 65536;

/// The tools of a Dart SDK that compile a program in loading units.
final class DVAotToolchain {
  const DVAotToolchain._(this.sdk);

  /// The SDK's root: the directory holding `bin/` and `lib/`.
  final String sdk;

  String get runtime => p.join(sdk, 'bin', Platform.isWindows ? 'dartaotruntime.exe' : 'dartaotruntime');
  String get genKernel => p.join(sdk, 'bin', 'snapshots', 'gen_kernel_aot.dart.snapshot');

  /// The SDK's version, as its `version` file says.
  String get version {
    final File file = File(p.join(sdk, 'version'));
    return file.existsSync() ? file.readAsStringSync().trim() : '';
  }
  String get genSnapshot => p.join(sdk, 'bin', 'utils', Platform.isWindows ? 'gen_snapshot.exe' : 'gen_snapshot');
  String get platform => p.join(sdk, 'lib', '_internal', 'vm_platform_product.dill');

  /// The toolchain of the SDK [dart] belongs to, or null when [dart] is not
  /// an SDK's `dart` with all four tools beside it.
  ///
  /// [dart] as a bare name is the `dart` this process runs on: the CLI runs
  /// under the SDK the project resolved its packages with.
  static DVAotToolchain? find(String dart) {
    final String executable = p.isAbsolute(dart) ? dart : Platform.resolvedExecutable;
    String resolved = executable;
    try {
      resolved = File(executable).resolveSymbolicLinksSync();
    } on FileSystemException {
      return null;
    }
    final DVAotToolchain toolchain = DVAotToolchain._(p.dirname(p.dirname(resolved)));
    for (final String tool in <String>[
      toolchain.runtime,
      toolchain.genKernel,
      toolchain.genSnapshot,
      toolchain.platform,
    ]) {
      if (!File(tool).existsSync()) return null;
    }
    return toolchain;
  }
}

/// What compiling made.
final class DVCompiledServer {
  const DVCompiledServer({
    required this.ok,
    required this.lines,
    this.executable,
    this.units = const <int, Uint8List>{},
  });

  final bool ok;
  final List<String> lines;

  /// The executable: the runtime, the root unit and the trailer.
  final Uint8List? executable;

  /// Every other unit, by id, as the ELF gen_snapshot wrote.
  final Map<int, Uint8List> units;
}

/// Compiles [entry] of the project at [root]; in loading units when [units]
/// is true and the host and SDK can, as one otherwise. [defines] go to the
/// compiler as `-D` declarations.
Future<DVCompiledServer> dvCompileServer({
  required String root,
  required String entry,
  required DVServerBinaryRun run,
  String dart = 'dart',
  bool units = true,
  Map<String, String> defines = const <String, String>{},
  bool incremental = true,
  Future<DVRustTypeFlowChoice> Function(DVAotToolchain toolchain)? rustTypeFlow,
}) async {
  final DVAotToolchain? toolchain = units && Platform.isLinux ? DVAotToolchain.find(dart) : null;
  final Directory work = Directory(p.join(root, '.dart_tool', 'dartvel', 'server_compile'))
    ..createSync(recursive: true);
  final List<String> declared = <String>[
    for (final MapEntry<String, String> d in defines.entries) '-D${d.key}=${d.value}',
  ];

  if (toolchain == null) {
    final String out = p.join(work.path, 'server.exe');
    final ProcessResult result = await run(
      dart,
      <String>['compile', 'exe', ...declared, entry, '-o', out],
      workingDirectory: root,
    );
    if (result.exitCode != 0) return _failed('dart compile exe', result);
    final File compiled = File(out);
    final Uint8List bytes = compiled.readAsBytesSync();
    compiled.deleteSync();
    return DVCompiledServer(ok: true, lines: const <String>[], executable: bytes);
  }

  final String dill = p.join(work.path, 'server.dill');
  final String elf = p.join(work.path, 'server.aot');
  final String manifest = p.join(work.path, 'units.json');
  for (final FileSystemEntity old in work.listSync()) {
    old.deleteSync(recursive: true);
  }
  // What `dart compile exe` runs, in the same order, with the same flags:
  // an AOT kernel of the product platform, then the snapshot.
  // The front end, incrementally from the last build's kernel where it can
  // be (server_kernel.dart); then only the global AOT transformations run
  // from that kernel. Without a closure, or when the incremental compile
  // fails, gen_kernel compiles from source exactly as before.
  DVPlainKernel? plain;
  String? fallback;
  if (incremental) {
    final List<DVLocalPackage>? packages = dvLocalPackages(root, dvPathDependencies(root));
    final DVSourceClosure? closure =
        packages == null ? null : dvSourceClosure(entries: <String>[entry], packages: packages);
    if (closure != null) {
      String read(String path) {
        final File file = File(path);
        return file.existsSync() ? sha256.convert(file.readAsBytesSync()).toString() : '<missing>';
      }

      final String base = <String>[
        toolchain.sdk,
        read(p.join(toolchain.sdk, 'version')),
        read(toolchain.platform),
        read(p.join(root, '.dart_tool', 'package_config.json')),
        read(p.join(root, 'pubspec.lock')),
        ...declared,
      ].join('\n');
      final String variant = sha256.convert(utf8.encode(declared.join('\n'))).toString().substring(0, 16);
      plain = await dvPlainServerKernel(
        sdk: toolchain.sdk,
        root: root,
        entry: entry,
        files: closure.files,
        base: base,
        state: Directory(p.join(root, '.dart_tool', 'dartvel', 'server_kernel', variant)),
        defines: defines,
        onFallback: (String reason) => fallback = reason,
      );
    } else {
      fallback = 'a file''s directives could not be read';
    }
  }
  // The type-flow stage in Rust where this CLI carries it (rust_type_flow.dart):
  // the driver runs where gen_kernel would, with the same arguments, and
  // anything short of it saying the Rust stage ran means gen_kernel compiles.
  final DVRustTypeFlowChoice rustChoice = await (rustTypeFlow ??
      (DVAotToolchain toolchain) => dvRustTypeFlowOfThisCli(sdkVersion: toolchain.version))(toolchain);
  String typeFlow = "Type-flow stage: the SDK's gen_kernel (${rustChoice.why}).";
  Future<ProcessResult> genKernel(String program, {String? fromDill}) => run(
        toolchain.runtime,
        <String>[
          program,
          '--platform',
          toolchain.platform,
          '--aot',
          '--target-os=linux',
          '--packages',
          p.join(root, '.dart_tool', 'package_config.json'),
          '-Ddart.vm.product=true',
          ...declared,
          if (fromDill != null) ...<String>['--from-dill', fromDill],
          '-o',
          dill,
          entry,
        ],
        workingDirectory: root,
      );
  bool rustRefused = false;
  Future<ProcessResult> aotKernel({String? fromDill}) async {
    final DVRustTypeFlow? rust = rustChoice.stage;
    if (rust != null && !rustRefused) {
      final ProcessResult driven = await genKernel(rust.driver, fromDill: fromDill);
      if (driven.exitCode == 0 && '${driven.stdout}'.contains(dvRustTypeFlowRan)) {
        typeFlow = 'Type-flow stage: Rust (dartvel_tfa).';
        return driven;
      }
      rustRefused = true;
      final String said = '${driven.stderr}'.trim().split('\n').last.replaceFirst('dartvel_tfa declined: ', '');
      typeFlow = "Type-flow stage: the SDK's gen_kernel (the Rust stage "
          '${driven.exitCode == dvRustTypeFlowDeclined ? 'declined: $said' : driven.exitCode == 0 ? 'did not run' : 'exited ${driven.exitCode}'}).';
    }
    return genKernel(toolchain.genKernel, fromDill: fromDill);
  }

  // frontend_server's incremental kernel leaves the platform out (it
  // links it only in batch mode); gen_kernel reads concatenated kernel
  // components, so the platform goes in front, as a linked kernel has it.
  String? linked;
  if (plain != null) {
    linked = p.join(work.path, 'linked.dill');
    final RandomAccessFile out = File(linked).openSync(mode: FileMode.write);
    try {
      out
        ..writeFromSync(File(toolchain.platform).readAsBytesSync())
        ..writeFromSync(File(plain.dill).readAsBytesSync());
    } finally {
      out.closeSync();
    }
  }
  ProcessResult kernel = await aotKernel(fromDill: linked);
  if (kernel.exitCode != 0 && plain != null) {
    plain = null;
    fallback = 'gen_kernel --from-dill exited ${kernel.exitCode}: '
        '${'${kernel.stderr}${kernel.stdout}'.trim().split('\n').take(3).join(' | ')}';
    kernel = await aotKernel();
  }
  if (kernel.exitCode != 0) return _failed('gen_kernel', kernel);
  final ProcessResult snapshot = await run(
    toolchain.genSnapshot,
    <String>[
      '--snapshot_kind=app-aot-elf',
      '--elf=$elf',
      '--strip',
      '--loading_unit_manifest=$manifest',
      dill,
    ],
    workingDirectory: root,
  );
  if (snapshot.exitCode != 0) return _failed('gen_snapshot', snapshot);

  final Object? listed = jsonDecode(File(manifest).readAsStringSync());
  final Map<int, Uint8List> parts = <int, Uint8List>{};
  Uint8List? rootUnit;
  for (final Object? unit in (listed as Map)['loadingUnits'] as List) {
    final Map<Object?, Object?> u = unit! as Map;
    final int id = u['id']! as int;
    // The manifest names each unit's file relative to where gen_snapshot
    // ran, or absolutely.
    final String named = '${u['path']}';
    final File file = File(p.isAbsolute(named) ? named : p.join(root, named));
    final Uint8List bytes = (file.existsSync() ? file : File(p.join(work.path, p.basename(named))))
        .readAsBytesSync();
    if (id == 1) {
      rootUnit = bytes;
    } else {
      parts[id] = bytes;
    }
  }
  if (rootUnit == null) {
    return const DVCompiledServer(ok: false, lines: <String>['gen_snapshot wrote no root unit.']);
  }

  // The runtime, the root unit on the next 64 KiB boundary, and the trailer
  // naming where it starts: byte for byte what `dart compile exe` writes.
  final Uint8List runtime = File(toolchain.runtime).readAsBytesSync();
  final int at = ((runtime.length + _alignment - 1) ~/ _alignment) * _alignment;
  final ByteData trailer = ByteData(16)
    ..setUint64(0, at, Endian.little)
    ..setUint64(8, _snapshotMagic, Endian.little);
  final Uint8List executable = (BytesBuilder(copy: false)
        ..add(runtime)
        ..add(Uint8List(at - runtime.length))
        ..add(rootUnit)
        ..add(trailer.buffer.asUint8List()))
      .takeBytes();
  for (final FileSystemEntity old in work.listSync()) {
    old.deleteSync(recursive: true);
  }
  return DVCompiledServer(
    ok: true,
    lines: <String>[
      typeFlow,
      if (plain == null && fallback != null) 'Front end: compiled from source ($fallback).',
      if (plain != null)
        switch (plain.reuse) {
          DVKernelReuse.unchanged => 'Front end: every file as last build, kernel kept.',
          DVKernelReuse.incremental =>
            'Front end: incremental, ${plain.recompiled.length} file(s) recompiled (${plain.recompiled.map(p.basename).take(5).join(', ')}).',
          DVKernelReuse.full => 'Front end: compiled in full, kept for the next build.',
        },
      if (parts.isNotEmpty)
        'Compiled in ${parts.length + 1} loading units; ${parts.length} load when first used.',
    ],
    executable: executable,
    units: parts,
  );
}

DVCompiledServer _failed(String step, ProcessResult result) => DVCompiledServer(
      ok: false,
      lines: <String>[
        '$step exited ${result.exitCode}:',
        ...'${result.stdout}\n${result.stderr}'.split('\n').where((String l) => l.trim().isNotEmpty),
      ],
    );

/// The build-cache key of the backend compile in [root]: everything the
/// compiled program can depend on, and nothing it cannot.
///
/// The program is the generated server entry and the generated backend
/// (every `.dart` file at the top of `.dart_tool`), the Dart of the
/// application and its path dependencies they reach (see
/// [dvAddCompiledSources]; a path dependency's lock entry does not change
/// when its code does), the lock and package configuration for the rest, the
/// defines, whether it is split into loading units, and the Dart SDK that
/// compiles it. The web output is not among them: the web files are packed
/// in beside the program afterwards, so a page edit keeps the compile.
String dvServerCompileKey({
  required String root,
  required Map<String, String> defines,
  required bool units,
  required String dartVersion,
}) => dvServerCompileInputs(root: root, defines: defines, units: units, dartVersion: dartVersion).digest;

/// The inputs [dvServerCompileKey] is the digest of, each by name.
DVContentHash dvServerCompileInputs({
  required String root,
  required Map<String, String> defines,
  required bool units,
  required String dartVersion,
}) {
  final DVContentHash hash = DVContentHash()
    ..addText('stage', 'server-compile')
    ..addText('dart', dartVersion)
    ..addText('units', '$units')
    ..addText('entry', dvServerBinaryEntrypoint)
    ..addText('defines', (defines.entries.map((MapEntry<String, String> d) => '${d.key}=${d.value}').toList()..sort()).join('\u0001'))
    ..addFile('pubspec.yaml', File(p.join(root, 'pubspec.yaml')))
    ..addFile('pubspec.lock', File(p.join(root, 'pubspec.lock')))
    ..addFile('package_config', File(p.join(root, '.dart_tool', 'package_config.json')));
  final Directory tool = Directory(p.join(root, '.dart_tool'));
  final List<String> entries = <String>[];
  if (tool.existsSync()) {
    final List<File> generated = <File>[
      for (final FileSystemEntity entity in tool.listSync())
        // The entry is written by the compile itself; its text is constant.
        if (entity is File &&
            entity.path.endsWith('.dart') &&
            p.basename(entity.path) != 'dartvel_server_binary.dart')
          entity,
    ]..sort((File a, File b) => a.path.compareTo(b.path));
    entries.addAll(generated.map((File file) => p.normalize(p.absolute(file.path))));
  }
  // The program is the entry and what it reaches: the generated backend and
  // the application's Dart it imports (data models, the server barrel),
  // never the pages, which the web build compiles. Every generated file in
  // .dart_tool is an entry too, read or not, as before.
  final String entry = p.normalize(p.absolute(p.join(root, '.dart_tool', 'dartvel_server_binary.dart')));
  dvAddCompiledSources(hash, root, <String>[entry, ...entries],
      virtual: <String, String>{entry: dvServerBinaryEntrypoint});
  for (final ({String name, String root}) package in dvPathDependencies(root)) {
    hash.addFile('package:${package.name}/pubspec.yaml', File(p.join(package.root, 'pubspec.yaml')));
  }
  return hash;
}

/// Keeps [compiled] in [directory]: the executable and each loading unit, one
/// file each, for the build cache.
void dvWriteCompiledServer(DVCompiledServer compiled, Directory directory) {
  if (directory.existsSync()) directory.deleteSync(recursive: true);
  directory.createSync(recursive: true);
  File(p.join(directory.path, 'server.exe')).writeAsBytesSync(compiled.executable!);
  for (final MapEntry<int, Uint8List> unit in compiled.units.entries) {
    File(p.join(directory.path, 'unit.${unit.key}')).writeAsBytesSync(unit.value);
  }
}

/// The compiled backend [dvWriteCompiledServer] kept in [directory], or null
/// when there is none.
DVCompiledServer? dvReadCompiledServer(Directory directory) {
  final File executable = File(p.join(directory.path, 'server.exe'));
  if (!executable.existsSync()) return null;
  final Map<int, Uint8List> units = <int, Uint8List>{};
  for (final FileSystemEntity entity in directory.listSync()) {
    final RegExpMatch? unit = RegExp(r'^unit\.(\d+)$').firstMatch(p.basename(entity.path));
    if (entity is File && unit != null) units[int.parse(unit.group(1)!)] = entity.readAsBytesSync();
  }
  return DVCompiledServer(ok: true, lines: const <String>[], executable: executable.readAsBytesSync(), units: units);
}
