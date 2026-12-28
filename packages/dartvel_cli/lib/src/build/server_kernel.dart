/// The backend's kernel, compiled incrementally between builds.
///
/// `gen_kernel --aot` does two things: the front end (parsing and checking
/// every library of the program, the framework included, into kernel) and
/// the global AOT transformations (type-flow analysis and tree shaking),
/// which read the whole program and cannot be incremental. The front end is
/// the part an edit to one file does not need to repeat, and the SDK's own
/// `frontend_server` can compile incrementally: initialised from the last
/// build's kernel, told exactly which files changed, it recompiles only
/// those libraries. Its result goes to `gen_kernel --aot --from-dill`, which
/// runs only the global transformations, then to `gen_snapshot` as before.
///
/// `frontend_server` does no invalidation of its own: a library it was not
/// told about is taken from the old kernel as it was. So the files it is
/// told about are every file of the program whose content differs from the
/// one the old kernel was compiled from (content hashes, kept beside it),
/// and anything else that could change the program (the SDK, the defines,
/// the package configuration, the lock) starts a fresh compile. A failed
/// incremental compile is never used: the caller compiles from source.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// How the plain kernel was made.
enum DVKernelReuse {
  /// Every file was as the kept kernel's: it was used as it is.
  unchanged,

  /// The kept kernel with only the changed files recompiled.
  incremental,

  /// Compiled from nothing (no kept kernel, or something every library
  /// depends on changed).
  full,
}

/// What [dvPlainServerKernel] made.
final class DVPlainKernel {
  const DVPlainKernel({required this.dill, required this.reuse, required this.recompiled});

  /// The plain (not yet AOT-transformed) kernel of the whole program.
  final String dill;
  final DVKernelReuse reuse;

  /// The files recompiled, for an incremental compile.
  final List<String> recompiled;
}

/// Runs a command with its stdin given, for tests to replace.
typedef DVKernelProcessStart = Future<Process> Function(String executable, List<String> arguments,
    {String? workingDirectory});

/// The plain kernel of the program at [entry], from the one kept in [state]
/// when the program's [files] (absolute paths of every Dart file it reads:
/// source_closure.dart) changed only in content. [base] is everything else
/// the kernel depends on (SDK, defines, package configuration, lock), as
/// text; a different [base] compiles from nothing. Null when the compile
/// failed: the caller then compiles from source the way it always has.
Future<DVPlainKernel?> dvPlainServerKernel({
  required String sdk,
  required String root,
  required String entry,
  required List<String> files,
  required String base,
  required Directory state,
  Map<String, String> defines = const <String, String>{},
  DVKernelProcessStart start = _start,
  void Function(String reason)? onFallback,
}) async {
  final File kept = File(p.join(state.path, 'plain.dill'));
  final File keptInputs = File(p.join(state.path, 'inputs.json'));
  final Map<String, String> now = <String, String>{
    for (final String file in files) file: _digest(File(file)),
  };
  final String baseDigest = sha256.convert(utf8.encode(base)).toString();

  Map<String, Object?>? before;
  if (kept.existsSync() && keptInputs.existsSync()) {
    try {
      final Object? decoded = jsonDecode(keptInputs.readAsStringSync());
      if (decoded is Map<String, Object?> && decoded['base'] == baseDigest) before = decoded;
    } on FormatException {
      before = null;
    }
  }
  final Map<String, Object?>? oldFiles = before?['files'] as Map<String, Object?>?;
  final List<String> changed = <String>[
    if (oldFiles != null)
      for (final MapEntry<String, String> file in now.entries)
        if (oldFiles[file.key] != file.value) file.key,
    // A file the old program read and this one does not: its importer
    // changed (and is listed); telling the compiler about it too lets it
    // drop the library.
    if (oldFiles != null)
      for (final String file in oldFiles.keys)
        if (!now.containsKey(file)) file,
  ]..sort();

  if (oldFiles != null && changed.isEmpty) {
    return DVPlainKernel(dill: kept.path, reuse: DVKernelReuse.unchanged, recompiled: const <String>[]);
  }

  state.createSync(recursive: true);
  final String output = p.join(state.path, 'plain.next.dill');
  final File outputFile = File(output);
  if (outputFile.existsSync()) outputFile.deleteSync();
  final bool incremental = oldFiles != null;
  final List<String> arguments = <String>[
    p.join(sdk, 'bin', 'snapshots', 'frontend_server_aot.dart.snapshot'),
    '--sdk-root',
    '${p.join(sdk, 'lib', '_internal')}${Platform.pathSeparator}',
    '--platform',
    p.join(sdk, 'lib', '_internal', 'vm_platform_product.dill'),
    '--target',
    'vm',
    '--incremental',
    '--no-support-mirrors',
    '--no-print-incremental-dependencies',
    '--packages',
    p.join(root, '.dart_tool', 'package_config.json'),
    '-Ddart.vm.product=true',
    for (final MapEntry<String, String> define in defines.entries) '-D${define.key}=${define.value}',
    if (incremental) ...<String>['--initialize-from-dill', kept.path],
    '--output-dill',
    output,
  ];
  final Process process = await start(p.join(sdk, 'bin', 'dartaotruntime'), arguments, workingDirectory: root);
  final String entryUri = Uri.file(entry).toString();
  // The protocol (frontend_server's stdin), one request at a time, each
  // answered before the next is sent: compile, then, from a kept kernel,
  // recompile the changed files, accept, reset (so the next output is the
  // whole program rather than a delta) and recompile once more.
  final StreamIterator<String> lines =
      StreamIterator<String>(process.stdout.transform(utf8.decoder).transform(const LineSplitter()));
  final Future<String> err = process.stderr.transform(utf8.decoder).join();
  final List<String> said = <String>[];
  // The errors a request reported, or null when its answer never came.
  Future<int?> request(String command) async {
    process.stdin.write(command);
    await process.stdin.flush();
    String? boundary;
    while (await lines.moveNext()) {
      final String line = lines.current;
      said.add(line);
      if (boundary == null) {
        if (line.startsWith('result ')) boundary = line.substring('result '.length);
        continue;
      }
      if (line.startsWith('$boundary ')) {
        final List<String> parts = line.split(' ');
        return int.tryParse(parts.last);
      }
    }
    return null;
  }

  bool ok;
  try {
    ok = await request('compile $entryUri\n') == 0;
    if (ok && incremental) {
      final String changedUris = changed.map((String file) => Uri.file(file).toString()).join('\n');
      ok = await request('recompile $entryUri dvk1\n$changedUris\ndvk1\n') == 0;
      if (ok) {
        process.stdin.write('accept\nreset\n');
        ok = await request('recompile $entryUri dvk2\n${Uri.file(changed.first)}\ndvk2\n') == 0;
      }
    }
    process.stdin.write('quit\n');
    await process.stdin.close();
  } on Object {
    ok = false;
  }
  final int code = await process.exitCode.timeout(const Duration(minutes: 2), onTimeout: () {
    process.kill();
    return -1;
  });
  // Cancelled, or the paused subscription keeps the pipe, and with it the
  // whole build process, alive after it is done.
  await lines.cancel();
  final String errors = await err;
  // Any error, or a missing kernel, and the incremental compile is not used.
  if (code != 0 || !ok || !outputFile.existsSync()) {
    final List<String> told = <String>[...said, ...const LineSplitter().convert(errors)]
        .where((String line) => line.trim().isNotEmpty)
        .toList();
    onFallback?.call('frontend_server exited $code: ${told.skip(told.length > 6 ? told.length - 6 : 0).join(' | ')}');
    return null;
  }

  outputFile.renameSync(kept.path);
  keptInputs.writeAsStringSync(jsonEncode(<String, Object?>{'base': baseDigest, 'files': now}));
  return DVPlainKernel(
    dill: kept.path,
    reuse: incremental ? DVKernelReuse.incremental : DVKernelReuse.full,
    recompiled: incremental ? changed : const <String>[],
  );
}

String _digest(File file) => file.existsSync() ? sha256.convert(file.readAsBytesSync()).toString() : '<missing>';

Future<Process> _start(String executable, List<String> arguments, {String? workingDirectory}) =>
    Process.start(executable, arguments, workingDirectory: workingDirectory);
