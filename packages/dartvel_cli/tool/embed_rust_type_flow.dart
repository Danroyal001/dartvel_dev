// Puts the Rust type-flow stage inside the CLI, before a release binary is
// compiled.
//
//   cd packages/dartvel_cli
//   dart run tool/embed_rust_type_flow.dart --dart <dart of the SDK> \
//       --sdk-source <dart-lang/sdk checkout at that version>
//   dart build cli --target bin/dartvel.dart
//
// Two files go in, as the syntax helper does (embed_syntax_helper.dart):
//
//   the driver   rust/dartvel_tfa/driver, gen_kernel from the SDK's own
//                pkg/vm sources with its type-flow stage in Rust, compiled
//                to an AOT snapshot by the `dart` given. A snapshot runs only
//                on the runtime of the Dart that compiled it, so that is the
//                Dart applications are built with (Flutter's), and the CLI
//                runs the driver only on an SDK of that version.
//   the library  rust/dartvel_tfa, built by cargo: the port the driver loads.
//
// Only Linux compiles a server through gen_kernel (server_compile.dart), so
// elsewhere the tool writes the empty file and the CLI carries nothing.
//
// Options:
//   --dart <file>           the `dart` of the SDK applications are built with
//   --sdk-source <dir>      a checkout of dart-lang/sdk at the commit that
//                           SDK names in its `revision` file (only its pkg/
//                           directory is read)
//   --driver <file>         embed this snapshot instead of compiling one
//   --library <file>        embed this library instead of building one
//   --target-arch <arch>    compile the driver for another architecture
//                           (arm64 on an x86-64 machine), as `dart build cli
//                           --target-arch` does
//   --rust-target <triple>  build the library for it (aarch64-unknown-linux-gnu)
//   --clear                 put the repository's empty file back
//
// The output replaces a tracked file. Never commit it: rust_type_flow_test
// fails on a repository that carries a stage.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

const String _carriedFile = 'lib/src/build/tfa_carried.g.dart';

/// The packages of the SDK's pkg/ directory the driver imports, directly or
/// through them.
const List<String> _sdkPackages = <String>[
  '_fe_analyzer_shared',
  'build_integration',
  'front_end',
  'kernel',
  'meta',
  'vm',
];

/// The pub packages they import. Their versions do not reach the kernel the
/// driver writes (they parse arguments, hash and read package configs).
const Map<String, String> _pubPackages = <String, String>{
  'args': '^2.7.0',
  'collection': '^1.19.1',
  'crypto': '^3.0.6',
  'package_config': '^2.2.0',
  'path': '^1.9.1',
  'pub_semver': '^2.2.0',
  'record_use': '^1.1.1',
  'source_span': '^1.10.1',
  'string_scanner': '^1.4.1',
  'term_glyph': '^1.2.2',
  'typed_data': '^1.4.0',
  'yaml': '^3.1.3',
};

String _lines(String name, List<int>? bytes) {
  if (bytes == null) return 'const String? $name = null;\n';
  final String encoded = base64.encode(gzip.encode(bytes));
  final StringBuffer out = StringBuffer('const String? $name =\n');
  for (int start = 0; start < encoded.length; start += 100) {
    final int end = start + 100 < encoded.length ? start + 100 : encoded.length;
    out.writeln("    '${encoded.substring(start, end)}'${end == encoded.length ? ';' : ''}");
  }
  return out.toString();
}

/// The source of the carried file: [driver] and [library] gzipped and
/// base64-encoded, or the empty file of the repository when they are null.
String carriedSource({List<int>? driver, List<int>? library, String dartVersion = ''}) => '''
// The Rust type-flow stage this CLI carries, written by
// `dart tool/embed_rust_type_flow.dart` when a release binary is built.
//
// In the repository, and so in the package on pub.dev, it carries none: a
// CLI run from source compiles with the SDK's own gen_kernel. Never commit
// the output of the tool.

/// The driver (gen_kernel with its type-flow stage in Rust) as an AOT
/// snapshot, gzipped and base64-encoded, or null when this CLI carries none.
${_lines('dvCarriedTfaDriver', driver)}
/// The SHA-256 of the driver snapshot, in hexadecimal.
const String dvCarriedTfaDriverSha256 = '${driver == null ? '' : sha256.convert(driver)}';

/// The Rust library the driver loads (libdartvel_tfa.so), gzipped and
/// base64-encoded, or null.
${_lines('dvCarriedTfaLibrary', library)}
/// The SHA-256 of the library, in hexadecimal.
const String dvCarriedTfaLibrarySha256 = '${library == null ? '' : sha256.convert(library)}';

/// The Dart SDK version the driver snapshot was compiled with; an AOT
/// snapshot runs only on that version's runtime.
const String dvCarriedTfaDartVersion = '$dartVersion';
''';

Never _fail(String message) {
  stderr.writeln('embed_rust_type_flow: $message');
  exit(1);
}

String? _option(List<String> arguments, String name) {
  final int at = arguments.indexOf(name);
  if (at < 0) return null;
  if (at + 1 >= arguments.length) _fail('$name needs a value');
  return arguments[at + 1];
}

Future<void> _run(String executable, List<String> arguments, {String? workingDirectory}) async {
  final Process process = await Process.start(executable, arguments,
      workingDirectory: workingDirectory, mode: ProcessStartMode.inheritStdio);
  if (await process.exitCode != 0) _fail('$executable ${arguments.join(' ')} failed');
}

/// A package config naming the SDK's own packages in [sdkSource] and the
/// pub packages they need, resolved by `dart pub get` in [work].
Future<String> _packageConfig(String dart, String sdkSource, Directory work) async {
  File(p.join(work.path, 'pubspec.yaml')).writeAsStringSync(<String>[
    'name: dartvel_tfa_driver_deps',
    'publish_to: none',
    'environment:',
    '  sdk: ^3.14.0',
    'dependencies:',
    for (final MapEntry<String, String> package in _pubPackages.entries) '  ${package.key}: ${package.value}',
  ].join('\n'));
  await _run(dart, <String>['pub', 'get'], workingDirectory: work.path);
  final Map<String, Object?> resolved =
      jsonDecode(File(p.join(work.path, '.dart_tool', 'package_config.json')).readAsStringSync())
          as Map<String, Object?>;
  final Uri resolvedAt = p.toUri(p.join(work.path, '.dart_tool', 'package_config.json'));
  final List<Map<String, Object?>> packages = <Map<String, Object?>>[
    for (final String name in _sdkPackages)
      <String, Object?>{
        'name': name,
        'rootUri': p.toUri(p.join(sdkSource, 'pkg', name)).toString() + '/',
        'packageUri': 'lib/',
      },
    for (final Object? entry in resolved['packages']! as List<Object?>)
      if (_pubPackages.containsKey((entry! as Map<String, Object?>)['name']))
        <String, Object?>{
          ...entry as Map<String, Object?>,
          'rootUri': resolvedAt.resolve(entry['rootUri']! as String).toString(),
        },
  ];
  final File config = File(p.join(work.path, 'driver_package_config.json'))
    ..writeAsStringSync(jsonEncode(<String, Object?>{'configVersion': 2, 'packages': packages}));
  return config.path;
}

Future<void> main(List<String> arguments) async {
  final File carried = File(_carriedFile);
  if (!carried.existsSync()) _fail('run this from packages/dartvel_cli');

  if (arguments.contains('--clear') || !Platform.isLinux) {
    carried.writeAsStringSync(carriedSource());
    stdout.writeln('embed_rust_type_flow: this CLI carries no Rust stage'
        '${Platform.isLinux ? '' : ' (only Linux compiles a server through gen_kernel)'}.');
    return;
  }

  final String dart = _option(arguments, '--dart') ?? _fail('--dart is required');
  final String sdk = p.dirname(p.dirname(File(dart).resolveSymbolicLinksSync()));
  final String dartVersion = File(p.join(sdk, 'version')).readAsStringSync().trim();
  final String repository = p.normalize(p.join(Directory.current.path, '..', '..'));
  final String? targetArch = _option(arguments, '--target-arch');
  final String? rustTarget = _option(arguments, '--rust-target');
  if ((targetArch == null) != (rustTarget == null)) _fail('--target-arch and --rust-target go together');
  final Directory work = Directory.systemTemp.createTempSync('dv_embed_tfa_');
  try {
    String? driverPath = _option(arguments, '--driver');
    if (driverPath == null) {
      final String sdkSource = _option(arguments, '--sdk-source') ?? _fail('--sdk-source is required');
      // The SDK keeps the dart-lang/sdk commit it was built from in its
      // `revision` file; the driver is compiled from that commit's sources.
      final String revision = File(p.join(sdk, 'revision')).readAsStringSync().trim();
      final String checkedOut =
          Process.runSync('git', <String>['rev-parse', 'HEAD'], workingDirectory: sdkSource).stdout.toString().trim();
      if (checkedOut != revision) {
        _fail('$sdkSource is at "$checkedOut", but Dart $dartVersion ($dart) was built from $revision: '
            'the driver must be compiled from the sources of the Dart that runs it');
      }
      final String packages = await _packageConfig(dart, sdkSource, work);
      // The SDK hash gen_kernel writes into every kernel it makes. The SDK's
      // build sets it with -Dsdk_hash to the first ten characters of that
      // commit.
      final String sdkHash = revision.substring(0, 10);
      driverPath = p.join(work.path, 'gen_kernel_tfa.aot');
      await _run(dart, <String>[
        'compile',
        'aot-snapshot',
        '-Dsdk_hash=$sdkHash',
        if (targetArch != null) ...<String>['--target-os=linux', '--target-arch=$targetArch'],
        '--packages=$packages',
        p.join(repository, 'rust', 'dartvel_tfa', 'driver', 'bin', 'gen_kernel_tfa.dart'),
        '-o',
        driverPath,
      ]);
    }
    String? libraryPath = _option(arguments, '--library');
    if (libraryPath == null) {
      final String workspace = p.join(repository, 'rust');
      await _run('cargo', <String>[
        'build',
        '--release',
        '--locked',
        '-p',
        'dartvel_tfa',
        if (rustTarget != null) ...<String>['--target', rustTarget],
      ], workingDirectory: workspace);
      libraryPath = p.joinAll(<String>[
        Platform.environment['CARGO_TARGET_DIR'] ?? p.join(workspace, 'target'),
        if (rustTarget != null) rustTarget,
        'release',
        'libdartvel_tfa.so',
      ]);
    }
    final List<int> driver = File(driverPath).readAsBytesSync();
    final List<int> library = File(libraryPath).readAsBytesSync();
    if (driver.isEmpty || library.isEmpty) _fail('an empty driver or library');

    // A driver for this machine must run on this SDK and answer its usage
    // before it ships. One built for another architecture cannot run here.
    final ProcessResult? usage = targetArch != null
        ? null
        : Process.runSync(p.join(sdk, 'bin', 'dartaotruntime'), <String>[driverPath, '--help']);
    if (usage != null &&
        (usage.exitCode != 0 || !'${usage.stdout}'.contains('Compiles Dart sources to a kernel binary'))) {
      _fail('$driverPath did not run on Dart $dartVersion: ${usage.stdout}${usage.stderr}');
    }

    final String source = carriedSource(driver: driver, library: library, dartVersion: dartVersion);
    carried.writeAsStringSync(source);
    stdout.writeln('embed_rust_type_flow: carrying the driver (${driver.length} bytes) and '
        '${p.basename(libraryPath)} (${library.length} bytes) for Dart $dartVersion, '
        '${source.length} bytes in the source.');
  } finally {
    work.deleteSync(recursive: true);
  }
}
