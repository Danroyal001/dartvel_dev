// The Rust type-flow stage in the server compile: which stage runs, what the
// build says about it, and that anything short of the Rust stage answering
// means the SDK's own gen_kernel compiles the program.
//
// The processes are stand-ins: they record what they were asked to run and
// answer as the driver, gen_kernel and gen_snapshot answer. The driver itself
// is proven against upstream by the transformer oracle (rust/README.md).
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dartvel_cli/src/build/rust_type_flow.dart';
import 'package:dartvel_cli/src/build/server_compile.dart';
import 'package:dartvel_cli/src/build/tfa_carried.g.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  final List<Directory> made = <Directory>[];
  Directory temporary() {
    final Directory directory = Directory.systemTemp.createTempSync('dv_rust_tfa_');
    made.add(directory);
    return directory;
  }

  tearDownAll(() {
    for (final Directory directory in made) {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    }
  });

  group('installing what the CLI carries', () {
    final List<int> driver = utf8.encode('driver snapshot bytes');
    final List<int> library = utf8.encode('library bytes');
    String carry(List<int> bytes) => base64.encode(gzip.encode(bytes));
    String digest(List<int> bytes) => sha256.convert(bytes).toString();

    test('the repository carries none: it is put in when a release binary is built', () {
      expect(dvCarriedTfaDriver, isNull);
      expect(dvCarriedTfaLibrary, isNull);
      expect(dvCarriedTfaDartVersion, isEmpty);
    });

    test('a CLI that carries none has none', () async {
      final DVRustTypeFlowChoice choice = await dvInstallRustTypeFlow(
        carriedDriver: null,
        driverSha256: '',
        carriedLibrary: null,
        librarySha256: '',
        dartVersion: '',
        cacheDirectory: temporary(),
      );
      expect(choice.stage, isNull);
      expect(choice.why, contains('carries no Rust stage'));
    });

    test('both files are written into one directory, the library beside the driver', () async {
      final Directory cache = temporary();
      final DVRustTypeFlowChoice choice = await dvInstallRustTypeFlow(
        carriedDriver: carry(driver),
        driverSha256: digest(driver),
        carriedLibrary: carry(library),
        librarySha256: digest(library),
        dartVersion: '3.14.2',
        cacheDirectory: cache,
      );
      final DVRustTypeFlow stage = choice.stage!;
      expect(File(stage.driver).readAsBytesSync(), driver);
      expect(File(p.join(p.dirname(stage.driver), 'libdartvel_tfa.so')).readAsBytesSync(), library);
      expect(stage.dartVersion, '3.14.2');

      // Found again, not written again; a tampered file is replaced.
      File(stage.driver).writeAsStringSync('tampered');
      final DVRustTypeFlowChoice again = await dvInstallRustTypeFlow(
        carriedDriver: carry(driver),
        driverSha256: digest(driver),
        carriedLibrary: carry(library),
        librarySha256: digest(library),
        dartVersion: '3.14.2',
        cacheDirectory: cache,
      );
      expect(again.stage!.driver, stage.driver);
      expect(File(again.stage!.driver).readAsBytesSync(), driver);
      expect(cache.listSync(), hasLength(1), reason: 'one directory, no partial files');
    });

    test('carried bytes that do not match their digest are refused', () async {
      final DVRustTypeFlowChoice choice = await dvInstallRustTypeFlow(
        carriedDriver: carry(driver),
        driverSha256: digest(driver),
        carriedLibrary: carry(library),
        librarySha256: '0' * 64,
        dartVersion: '3.14.2',
        cacheDirectory: temporary(),
      );
      expect(choice.stage, isNull);
    });
  });

  group('the server compile', () {
    final DVAotToolchain? toolchain = DVAotToolchain.find(Platform.resolvedExecutable);
    final Object skip = !Platform.isLinux
        ? 'the type-flow stage is chosen on the Linux compile path'
        : toolchain == null
            ? 'this SDK has no gen_snapshot'
            : false;

    /// Runs [dvCompileServer] with stand-in processes; [driverAnswers] is
    /// what the Rust driver does when asked.
    Future<({DVCompiledServer compiled, List<String> kernels})> compile({
      required DVRustTypeFlowChoice choice,
      required ProcessResult Function() driverAnswers,
    }) async {
      final Directory root = temporary();
      File(p.join(root.path, '.dart_tool', 'package_config.json'))
        ..createSync(recursive: true)
        ..writeAsStringSync('{"configVersion": 2, "packages": []}');
      final String entry = p.join(root.path, 'bin', 'main.dart');
      File(entry)
        ..createSync(recursive: true)
        ..writeAsStringSync('void main() {}');
      final List<String> kernels = <String>[];
      final DVCompiledServer compiled = await dvCompileServer(
        root: root.path,
        entry: entry,
        dart: Platform.resolvedExecutable,
        incremental: false,
        rustTypeFlow: (DVAotToolchain _) async => choice,
        run: (String executable, List<String> arguments, {String? workingDirectory}) async {
          if (executable == toolchain!.runtime) {
            kernels.add(arguments.first);
            if (arguments.first == choice.stage?.driver) return driverAnswers();
            return ProcessResult(1, 0, '', '');
          }
          if (executable == toolchain.genSnapshot) {
            final String elf = arguments.firstWhere((String a) => a.startsWith('--elf=')).substring(6);
            final String manifest =
                arguments.firstWhere((String a) => a.startsWith('--loading_unit_manifest=')).split('=').last;
            File(elf).writeAsBytesSync(<int>[1, 2, 3]);
            File(manifest).writeAsStringSync(jsonEncode(<String, Object>{
              'loadingUnits': <Object>[
                <String, Object>{'id': 1, 'path': elf},
              ],
            }));
            return ProcessResult(2, 0, '', '');
          }
          fail('unexpected process $executable');
        },
      );
      return (compiled: compiled, kernels: kernels);
    }

    const DVRustTypeFlowChoice carried = DVRustTypeFlowChoice(
      stage: DVRustTypeFlow(driver: '/cache/dartvel_tfa/gen_kernel_tfa.aot', dartVersion: '3.14.2'),
      why: '',
    );

    test('the Rust stage answering is the whole kernel compile, and the build says so', () async {
      final result = await compile(
        choice: carried,
        driverAnswers: () => ProcessResult(3, 0, 'dartvel_tfa: rust\n', ''),
      );
      expect(result.compiled.ok, isTrue);
      expect(result.kernels, <String>[carried.stage!.driver]);
      expect(result.compiled.lines, contains('Type-flow stage: Rust (dartvel_tfa).'));
    }, skip: skip);

    test('a declined Rust stage means the SDK gen_kernel compiles the program', () async {
      final result = await compile(
        choice: carried,
        driverAnswers: () => ProcessResult(3, 75, '', 'dartvel_tfa declined: no library at /x\n'),
      );
      expect(result.compiled.ok, isTrue);
      expect(result.kernels, <String>[carried.stage!.driver, toolchain!.genKernel]);
      expect(
        result.compiled.lines,
        contains("Type-flow stage: the SDK's gen_kernel (the Rust stage declined: no library at /x)."),
      );
    }, skip: skip);

    test('a driver that crashes, or answers without running the Rust stage, is not believed', () async {
      for (final ProcessResult answer in <ProcessResult>[
        ProcessResult(3, -11, '', ''),
        ProcessResult(3, 0, '', ''),
      ]) {
        final result = await compile(choice: carried, driverAnswers: () => answer);
        expect(result.compiled.ok, isTrue);
        expect(result.kernels, <String>[carried.stage!.driver, toolchain!.genKernel]);
        expect(result.compiled.lines.where((String l) => l.startsWith("Type-flow stage: the SDK's gen_kernel")),
            hasLength(1));
      }
    }, skip: skip);

    test('without a Rust stage the SDK gen_kernel runs once, and the build says why', () async {
      final result = await compile(
        choice: const DVRustTypeFlowChoice(stage: null, why: 'DARTVEL_TFA=dart'),
        driverAnswers: () => fail('no driver to run'),
      );
      expect(result.compiled.ok, isTrue);
      expect(result.kernels, <String>[toolchain!.genKernel]);
      expect(result.compiled.lines, contains("Type-flow stage: the SDK's gen_kernel (DARTVEL_TFA=dart)."));
    }, skip: skip);
  });

  group('choosing the stage', () {
    // Off by default: on the dartvel.dev server and crm-dv (29 Dec 2026) the
    // Rust stage gave the same AOT snapshot but took longer and more memory
    // than the SDK's, and its kernel was not byte-identical (rust/README.md).
    test('the Rust stage is off unless DARTVEL_TFA=rust', () async {
      for (final Map<String, String> environment in <Map<String, String>>[
        const <String, String>{},
        const <String, String>{'DARTVEL_TFA': 'dart'},
        const <String, String>{'DARTVEL_TFA_DRIVER': '/bin/sh'},
      ]) {
        final DVRustTypeFlowChoice choice =
            await dvRustTypeFlowOfThisCli(sdkVersion: '3.14.2', environment: environment);
        expect(choice.stage, isNull, reason: '$environment');
        expect(choice.why, 'off; DARTVEL_TFA=rust turns it on', reason: '$environment');
      }
    });

    test('DARTVEL_TFA=rust runs a driver named by DARTVEL_TFA_DRIVER', () async {
      final DVRustTypeFlowChoice choice = await dvRustTypeFlowOfThisCli(
        sdkVersion: '3.14.2',
        environment: const <String, String>{'DARTVEL_TFA': 'rust', 'DARTVEL_TFA_DRIVER': '/bin/sh'},
      );
      expect(choice.stage?.driver, '/bin/sh');
      expect(choice.stage?.dartVersion, '3.14.2');
    });

    test('a driver built for another Dart is not run', () async {
      final DVRustTypeFlowChoice choice = dvRustTypeFlowForSdk(
        const DVRustTypeFlowChoice(
          stage: DVRustTypeFlow(driver: '/d/gen_kernel_tfa.aot', dartVersion: '3.14.2'),
          why: '',
        ),
        sdkVersion: '3.15.0',
      );
      expect(choice.stage, isNull);
      expect(choice.why, 'the Rust stage is built for Dart 3.14.2, this SDK is 3.15.0');
    });
  });
}
