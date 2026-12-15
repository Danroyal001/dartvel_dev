import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';

/// Builds `dartvel_media_windows.dll` (Rust, `native/windows_media`) for a
/// Windows build and ships it beside the program, where the Windows media player
/// looks for it. Every other target does nothing here.
///
/// Rust is optional, as in `dartvel_core`'s hook: a machine with no `cargo`
/// builds the app without the library, the app says why when a video is opened
/// (`DVWindowsMediaLibrary.loadError`), and nothing else about the app changes.
/// A build that needs Windows media must have Rust installed; `rustup` installs
/// it in a minute and `cargo` is on the path afterwards.
Future<void> main(List<String> args) async {
  await build(args, (BuildInput input, BuildOutputBuilder output) async {
    if (!input.config.buildCodeAssets) return;
    final CodeConfig code = input.config.code;
    if (code.targetOS != OS.windows) return;

    final String? triple = switch (code.targetArchitecture) {
      Architecture.x64 => 'x86_64-pc-windows-msvc',
      Architecture.arm64 => 'aarch64-pc-windows-msvc',
      _ => null,
    };
    if (triple == null) {
      _say('dartvel_flutter hook: no Windows media library for ${code.targetArchitecture}; skipping.');
      return;
    }

    final Directory crate = Directory.fromUri(input.packageRoot.resolve('native/windows_media/'));
    if (!crate.existsSync()) {
      _say('dartvel_flutter hook: ${crate.path} is missing; skipping the Windows media library.');
      return;
    }
    final ProcessResult? version = await _run('cargo', const <String>['--version'], const Duration(minutes: 1));
    if (version == null || version.exitCode != 0) {
      _say('dartvel_flutter hook: cargo not found, so the Windows media library '
          '(video, audio, cameras) is not built into this app. Install Rust (https://rustup.rs) and build again.');
      return;
    }

    // One target folder for every build of this crate on this machine, so the
    // second build is seconds and not minutes. Under the hook's own output
    // folder when there is no home to put it in.
    final String? home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    final Directory target = home == null
        ? Directory.fromUri(input.outputDirectory.resolve('cargo-target/'))
        : Directory('$home${Platform.pathSeparator}.dartvel${Platform.pathSeparator}cache${Platform.pathSeparator}windows-media-target');
    target.createSync(recursive: true);

    final ProcessResult? built = await _run(
      'cargo',
      <String>['build', '--release', '--locked', '--target', triple],
      const Duration(minutes: 30),
      workingDirectory: crate.path,
      environment: <String, String>{'CARGO_TARGET_DIR': target.path},
      stream: true,
    );
    if (built == null || built.exitCode != 0) {
      throw StateError('cargo build of the Windows media library failed (exit ${built?.exitCode ?? 'timed out'})');
    }
    final File dll = File('${target.path}${Platform.pathSeparator}$triple${Platform.pathSeparator}release${Platform.pathSeparator}dartvel_media_windows.dll');
    if (!dll.existsSync()) {
      throw StateError('the Windows media library was not produced: ${dll.path}');
    }
    final Uri copy = input.outputDirectory.resolve('dartvel_media_windows.dll');
    await dll.copy(copy.toFilePath());
    output.assets.code.add(CodeAsset(
      package: input.packageName,
      name: 'dartvel_media_windows.dart',
      file: copy,
      linkMode: DynamicLoadingBundled(),
    ));
    output.dependencies.add(crate.uri.resolve('src/'));
    output.dependencies.add(crate.uri.resolve('Cargo.toml'));
    output.dependencies.add(crate.uri.resolve('Cargo.lock'));
  });
}

Future<ProcessResult?> _run(
  String executable,
  List<String> arguments,
  Duration timeout, {
  String? workingDirectory,
  Map<String, String>? environment,
  bool stream = false,
}) async {
  try {
    final Process process = await Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: environment,
      runInShell: Platform.isWindows,
    );
    final Future<String> out = stream ? stdout.addStream(process.stdout).then((_) => '') : process.stdout.transform(const SystemEncoding().decoder).join();
    final Future<String> err = stream ? stderr.addStream(process.stderr).then((_) => '') : process.stderr.transform(const SystemEncoding().decoder).join();
    final int code = await process.exitCode.timeout(timeout, onTimeout: () {
      process.kill();
      return -1;
    });
    return ProcessResult(process.pid, code, await out, await err);
  } on Object {
    return null;
  }
}

void _say(String message) {
  try {
    stdout.writeln(message);
  } on Object {
    // A diagnostic, not a result.
  }
}
