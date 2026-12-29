/// The Rust type-flow stage of the server compile.
///
/// `gen_kernel --aot` compiles the program to kernel, runs the global
/// transformations, and the type-flow stage among them
/// (pkg/vm/lib/transformations/type_flow). A release binary of this CLI
/// carries a driver -- gen_kernel itself, from the SDK's own sources, with
/// that one stage handed to the Rust port in `rust/dartvel_tfa` -- and the
/// library it loads. The server compile runs the driver where gen_kernel
/// would run when `DARTVEL_TFA=rust` asks for it, and anything short of the
/// driver saying the Rust stage ran (not asked for, no carried driver, an SDK
/// of another version, a declined component, a crash) means the SDK's own
/// gen_kernel compiles the program, as it did before. It is off by default:
/// measured on real projects it gives the same AOT snapshot but is slower
/// and needs more memory than the SDK's stage (`rust/README.md`, "The
/// type-flow stage").
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'tfa_carried.g.dart';

/// The installed driver; the library is beside it.
final class DVRustTypeFlow {
  const DVRustTypeFlow({required this.driver, required this.dartVersion});

  /// The driver's AOT snapshot, run by the SDK's `dartaotruntime`.
  final String driver;

  /// The Dart version the driver was compiled with.
  final String dartVersion;
}

/// The Rust stage to run, or none and why.
final class DVRustTypeFlowChoice {
  const DVRustTypeFlowChoice({required this.stage, required this.why});

  final DVRustTypeFlow? stage;

  /// Why there is no stage; empty when there is one.
  final String why;
}

/// The file name of the library beside the driver, as the driver looks for
/// it (rust/dartvel_tfa/driver/lib/rust_type_flow.dart).
const String dvRustTypeFlowLibraryName = 'libdartvel_tfa.so';

/// What the driver prints when the Rust stage ran.
const String dvRustTypeFlowRan = 'dartvel_tfa: rust';

/// The exit code of a driver whose Rust stage declined.
const int dvRustTypeFlowDeclined = 75;

/// Writes the carried driver and library into one directory under
/// [cacheDirectory] (once) and returns them. Each file is checked against
/// its SHA-256 before every use, so a file somebody else put there is
/// replaced, never run. Never throws.
Future<DVRustTypeFlowChoice> dvInstallRustTypeFlow({
  required String? carriedDriver,
  required String driverSha256,
  required String? carriedLibrary,
  required String librarySha256,
  required String dartVersion,
  Directory? cacheDirectory,
}) async {
  if (carriedDriver == null || carriedLibrary == null || dartVersion.isEmpty) {
    return const DVRustTypeFlowChoice(stage: null, why: 'this CLI carries no Rust stage');
  }
  try {
    final List<int> driver = gzip.decode(base64.decode(carriedDriver));
    final List<int> library = gzip.decode(base64.decode(carriedLibrary));
    if (sha256.convert(driver).toString() != driverSha256 || sha256.convert(library).toString() != librarySha256) {
      return const DVRustTypeFlowChoice(stage: null, why: 'the carried Rust stage does not match its digest');
    }
    final Directory parent = cacheDirectory ?? _defaultDirectory();
    final String name =
        'dartvel_tfa-${sha256.convert(utf8.encode('$driverSha256 $librarySha256')).toString().substring(0, 16)}';
    final Directory directory = Directory(p.join(parent.path, name))..createSync(recursive: true);
    for (final (String file, List<int> bytes, String digest) in <(String, List<int>, String)>[
      ('gen_kernel_tfa.aot', driver, driverSha256),
      (dvRustTypeFlowLibraryName, library, librarySha256),
    ]) {
      final File installed = File(p.join(directory.path, file));
      if (installed.existsSync() && sha256.convert(installed.readAsBytesSync()).toString() == digest) continue;
      // Written beside its final name and renamed, so another `dartvel`
      // starting now sees the whole file or none of it.
      final File partial = File(p.join(directory.path, '.$file.$pid.partial'))
        ..writeAsBytesSync(bytes, flush: true);
      partial.renameSync(installed.path);
    }
    return DVRustTypeFlowChoice(
      stage: DVRustTypeFlow(driver: p.join(directory.path, 'gen_kernel_tfa.aot'), dartVersion: dartVersion),
      why: '',
    );
    // Anything at all -- no home, a read-only disk, bytes that are not
    // gzip -- means the SDK's gen_kernel compiles.
    // ignore: avoid_catches_without_on_clauses
  } catch (error) {
    return DVRustTypeFlowChoice(stage: null, why: 'the Rust stage could not be installed ($error)');
  }
}

/// [choice], unless its driver was compiled for another Dart than the SDK
/// at [sdkVersion]: an AOT snapshot runs only on its own version's runtime.
DVRustTypeFlowChoice dvRustTypeFlowForSdk(DVRustTypeFlowChoice choice, {required String sdkVersion}) {
  final DVRustTypeFlow? stage = choice.stage;
  if (stage == null || stage.dartVersion == sdkVersion) return choice;
  return DVRustTypeFlowChoice(
    stage: null,
    why: 'the Rust stage is built for Dart ${stage.dartVersion}, this SDK is $sdkVersion',
  );
}

Future<DVRustTypeFlowChoice>? _installedOfThisCli;

/// The Rust stage this CLI carries, for an SDK at [sdkVersion].
///
/// Off unless `DARTVEL_TFA=rust` is in the environment; with it,
/// `DARTVEL_TFA_DRIVER` names a driver to use instead of the carried one.
Future<DVRustTypeFlowChoice> dvRustTypeFlowOfThisCli({
  required String sdkVersion,
  Map<String, String>? environment,
}) async {
  if ((environment ?? Platform.environment)['DARTVEL_TFA'] != 'rust') {
    return const DVRustTypeFlowChoice(stage: null, why: 'off; DARTVEL_TFA=rust turns it on');
  }
  // A driver built by hand (with its library beside it), for a CLI run from
  // source: what embed_rust_type_flow.dart would carry.
  final String? named = (environment ?? Platform.environment)['DARTVEL_TFA_DRIVER'];
  if (named != null && named.isNotEmpty) {
    return File(named).existsSync()
        ? DVRustTypeFlowChoice(stage: DVRustTypeFlow(driver: named, dartVersion: sdkVersion), why: '')
        : const DVRustTypeFlowChoice(stage: null, why: 'DARTVEL_TFA_DRIVER names no file');
  }
  final DVRustTypeFlowChoice installed = await (_installedOfThisCli ??= dvInstallRustTypeFlow(
    carriedDriver: dvCarriedTfaDriver,
    driverSha256: dvCarriedTfaDriverSha256,
    carriedLibrary: dvCarriedTfaLibrary,
    librarySha256: dvCarriedTfaLibrarySha256,
    dartVersion: dvCarriedTfaDartVersion,
  ));
  return dvRustTypeFlowForSdk(installed, sdkVersion: sdkVersion);
}

/// `~/.dartvel/native`, beside the syntax helper.
Directory _defaultDirectory() {
  final String? home = Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  if (home == null || home.isEmpty) throw StateError('no home directory');
  return Directory(p.join(home, '.dartvel', 'native'));
}
