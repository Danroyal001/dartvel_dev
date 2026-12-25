// The backend's plain kernel, compiled incrementally between builds: an
// edit recompiles the changed file only, and the kernel is the one a fresh
// compile of the edited sources writes, byte for byte.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/server_kernel.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  // The SDK this test runs on: the one the build would use.
  final String sdk = p.dirname(p.dirname(File(Platform.resolvedExecutable).resolveSymbolicLinksSync()));
  late Directory root;
  late String entry;
  late List<String> files;

  void write(String relative, String content) => File(p.join(root.path, relative))
    ..createSync(recursive: true)
    ..writeAsStringSync(content);

  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_server_kernel_');
    addTearDown(() => root.deleteSync(recursive: true));
    write('.dart_tool/package_config.json', jsonEncode(<String, Object?>{
      'configVersion': 2,
      'packages': <Object?>[
        <String, Object?>{'name': 'app', 'rootUri': '../', 'packageUri': 'lib/'},
      ],
    }));
    write('bin/server.dart', "import 'package:app/fn.dart';\nimport 'package:app/other.dart';\nvoid main() => print('\${answer()} \$other');\n");
    write('lib/fn.dart', "String answer() => 'one';\n");
    write('lib/other.dart', "const String other = 'kept';\n");
    entry = p.join(root.path, 'bin', 'server.dart');
    files = <String>[entry, p.join(root.path, 'lib', 'fn.dart'), p.join(root.path, 'lib', 'other.dart')];
  });

  Future<DVPlainKernel?> compile({String base = 'b1', Directory? state}) => dvPlainServerKernel(
        sdk: sdk,
        root: root.path,
        entry: entry,
        files: files,
        base: base,
        state: state ?? Directory(p.join(root.path, 'state')),
      );

  test('an edit recompiles only the changed file, and the kernel equals a fresh one', () async {
    final DVPlainKernel? first = await compile();
    expect(first, isNotNull);
    expect(first!.reuse, DVKernelReuse.full);

    final DVPlainKernel? same = await compile();
    expect(same!.reuse, DVKernelReuse.unchanged, reason: 'nothing changed: the kept kernel as it is');

    write('lib/fn.dart', "String answer() => 'two';\n");
    final DVPlainKernel? edited = await compile();
    expect(edited!.reuse, DVKernelReuse.incremental);
    expect(edited.recompiled, <String>[p.join(root.path, 'lib', 'fn.dart')]);
    final List<int> incremental = File(edited.dill).readAsBytesSync();

    final DVPlainKernel? fresh = await compile(state: Directory(p.join(root.path, 'fresh')));
    expect(fresh!.reuse, DVKernelReuse.full);
    expect(incremental, File(fresh.dill).readAsBytesSync(), reason: 'byte for byte');

    // And it runs the edited program.
    final ProcessResult ran = await Process.run(Platform.resolvedExecutable, <String>[edited.dill]);
    expect('${ran.stdout}'.trim(), 'two kept');
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('a process that compiled incrementally exits when it is done', () async {
    // The stdout iterator was once left paused, and its pipe kept the whole
    // build alive after "Build complete" (dartvel.dev, 25 Dec 2026).
    final File script = File(p.join(root.path, 'run.dart'))
      ..writeAsStringSync('''
import 'dart:io';
import 'package:dartvel_cli/src/build/server_kernel.dart';
Future<void> main() async {
  for (final String answer in <String>['one', 'two']) {
    File(${jsonEncode(p.join(root.path, 'lib', 'fn.dart'))}).writeAsStringSync("String answer() => '\$answer';\\n");
    final DVPlainKernel? kernel = await dvPlainServerKernel(
      sdk: ${jsonEncode(sdk)},
      root: ${jsonEncode(root.path)},
      entry: ${jsonEncode(entry)},
      files: ${jsonEncode(files)},
      base: 'b1',
      state: Directory(${jsonEncode(p.join(root.path, 'state'))}),
    );
    print(kernel?.reuse);
  }
}
''');
    final String packages = p.join(Directory.current.path, '.dart_tool', 'package_config.json');
    final Process process =
        await Process.start(Platform.resolvedExecutable, <String>['--packages=$packages', script.path]);
    final Future<String> out = process.stdout.transform(utf8.decoder).join();
    process.stderr.drain<void>();
    final int code = await process.exitCode.timeout(const Duration(minutes: 3), onTimeout: () {
      process.kill();
      return -1;
    });
    expect(code, 0, reason: 'the process must end on its own');
    expect(await out, 'DVKernelReuse.full\nDVKernelReuse.incremental\n');
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('a different base (SDK, defines, packages) compiles from nothing', () async {
    await compile();
    write('lib/fn.dart', "String answer() => 'two';\n");
    expect((await compile(base: 'b2'))!.reuse, DVKernelReuse.full);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('a compile error gives no kernel, and the kept one stays', () async {
    final DVPlainKernel? first = await compile();
    final List<int> before = File(first!.dill).readAsBytesSync();
    write('lib/fn.dart', 'String answer( => ;\n');
    expect(await compile(), isNull);
    expect(File(first.dill).readAsBytesSync(), before);
    write('lib/fn.dart', "String answer() => 'three';\n");
    final DVPlainKernel? fixed = await compile();
    expect(fixed!.reuse, DVKernelReuse.incremental, reason: 'still from the last good kernel');
    final ProcessResult ran = await Process.run(Platform.resolvedExecutable, <String>[fixed.dill]);
    expect('${ran.stdout}'.trim(), 'three kept');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
