// `dartvel build web` end to end with Flutter faked: a project that says
// nothing builds WebAssembly (--wasm), `dartvel.web.wasm: false` does not, and
// a value the build cannot read stops it before anything is generated.
import 'dart:async';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_cli/src/commands/build_command.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// A project whose `dartvel.web.wasm` is [wasm], or that has none.
Directory _project(String? wasm, {String extraWeb = ''}) {
  final Directory temp = Directory.systemTemp.createTempSync('dv_web_renderer_');
  File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: renderer_app
environment:
  sdk: '>=3.13.0 <4.0.0'
dependencies:
  flutter:
    sdk: flutter
dartvel:
  org: com.example
${wasm == null && extraWeb.isEmpty ? '' : '  web:\n${wasm == null ? '' : '    wasm: $wasm\n'}$extraWeb'}''');
  Directory(p.join(temp.path, 'lib')).createSync(recursive: true);
  File(p.join(temp.path, 'lib', 'main.dart')).writeAsStringSync('void main() {}');
  Directory(p.join(temp.path, 'web')).createSync();
  File(p.join(temp.path, 'web', 'index.html')).writeAsStringSync(
      '<!DOCTYPE html><html><head><meta charset="UTF-8"></head>'
      '<body><script src="flutter_bootstrap.js" async></script></body></html>');
  return temp;
}

final List<String> _ran = <String>[];
int _exit = 0;

Future<List<List<String>>> _build(Directory root, {List<String> extra = const <String>[], String platform = 'web'}) async {
  final List<List<String>> started = <List<String>>[];
  _ran.clear();
  final BuildCommand command = BuildCommand(
    root: root.path,
    preflight: (String platform, {bool? autoInstall}) async => true,
    hasBuildRunner: (String root) => false,
    processRun: (String executable, List<String> arguments,
            {String? workingDirectory, bool runInShell = false}) async {
      _ran.add('$executable ${arguments.join(' ')}');
      return ProcessResult(0, 0, '', '');
    },
    processStart: (String executable, List<String> arguments,
        {String? workingDirectory,
        Map<String, String>? environment,
        bool runInShell = false}) async {
      if (executable == 'flutter') started.add(arguments);
      // Flutter "fails", so nothing after the compile runs: only what it
      // was asked to do is under test.
      return _FakeProcess();
    },
  );
  final int previous = exitCode;
  try {
    await (CommandRunner<void>('dartvel', 'test')..addCommand(command))
        .run(<String>['build', platform, '--no-cache', ...extra]);
    _exit = exitCode;
  } finally {
    exitCode = previous;
  }
  return started;
}

void main() {
  test('a project that says nothing builds with --wasm', () async {
    final Directory root = _project(null);
    addTearDown(() => root.deleteSync(recursive: true));
    final List<List<String>> started = await _build(root);
    final List<String> build = started.singleWhere(
        (List<String> args) => args.take(2).join(' ') == 'build web');
    expect(build, contains('--wasm'));
  });

  test('dartvel.web.wasm: false builds without it', () async {
    final Directory root = _project('false');
    addTearDown(() => root.deleteSync(recursive: true));
    final List<List<String>> started = await _build(root);
    final List<String> build = started.singleWhere(
        (List<String> args) => args.take(2).join(' ') == 'build web');
    expect(build, isNot(contains('--wasm')));
  });

  // Flutter 3.50 splits the wasm app itself (--enable-wasm-deferred-loading),
  // so its module is the one shipped: it keeps Flutter's release
  // optimisation, and dart2js keeps its own level.
  test('a WebAssembly release build keeps Flutter\'s optimisation levels',
      () async {
    final Directory root = _project(null);
    addTearDown(() => root.deleteSync(recursive: true));
    final List<List<String>> started = await _build(root);
    final List<String> build = started.singleWhere(
        (List<String> args) => args.take(2).join(' ') == 'build web');
    expect(build, contains('--enable-wasm-deferred-loading'));
    expect(build.where((String a) => a.contains('optimization')), isEmpty);
  });

  test('a JavaScript-only build skips the WebAssembly dry run and keeps its '
      'optimisation levels', () async {
    final Directory root = _project('false');
    addTearDown(() => root.deleteSync(recursive: true));
    final List<List<String>> started = await _build(root);
    final List<String> build = started.singleWhere(
        (List<String> args) => args.take(2).join(' ') == 'build web');
    expect(build, contains('--no-wasm-dry-run'));
    expect(build.where((String a) => a.contains('optimization')), isEmpty);
  });

  test('dart2js refuses the deprecated JS interop libraries by default',
      () async {
    final Directory root = _project(null);
    addTearDown(() => root.deleteSync(recursive: true));
    final List<String> build = (await _build(root)).singleWhere(
        (List<String> args) => args.take(2).join(' ') == 'build web');
    expect(build, contains('--no-deprecated-js-interop'));
  });

  test('dartvel.web.deprecatedJsInterop: true leaves them allowed', () async {
    final Directory root =
        _project(null, extraWeb: '    deprecatedJsInterop: true\n');
    addTearDown(() => root.deleteSync(recursive: true));
    final List<String> build = (await _build(root)).singleWhere(
        (List<String> args) => args.take(2).join(' ') == 'build web');
    expect(build.where((String a) => a.contains('deprecated-js-interop')),
        isEmpty);
  });

  test('a deprecatedJsInterop it cannot read is refused before generation',
      () async {
    final Directory root =
        _project(null, extraWeb: '    deprecatedJsInterop: "yes"\n');
    addTearDown(() => root.deleteSync(recursive: true));
    final List<List<String>> started = await _build(root);
    expect(started, isEmpty);
    expect(_exit, 1);
    expect(_ran.where((String run) => run.contains('routes')), isEmpty);
  });

  // dartvel deploy --dev: a development web-server build is the JavaScript
  // app alone, never the WebAssembly one, whatever the project says about
  // WebAssembly for its release. dart2js at its release setting: Flutter's
  // debug mode (-O1, asserts, unminified) measured slower on a dartvel
  // create app, 186 and 229 s against 133 s (docs/build-performance.md).
  test('a development web-server build compiles JavaScript alone, at dart2js\'s release setting', () async {
    final Directory root = _project(null);
    addTearDown(() => root.deleteSync(recursive: true));
    final List<String> build = (await _build(root, platform: 'web-server', extra: <String>['--profile', 'development']))
        .singleWhere((List<String> args) => args.take(2).join(' ') == 'build web');
    expect(build, contains('--release'));
    expect(build, isNot(contains('--debug')));
    expect(build, isNot(contains('--wasm')));
    expect(build, isNot(contains('--enable-wasm-deferred-loading')));
    expect(build, contains('--no-wasm-dry-run'));
  });

  test('a value it cannot read is refused before anything is generated', () async {
    final Directory root = _project('"off"');
    addTearDown(() => root.deleteSync(recursive: true));
    final List<List<String>> started = await _build(root);
    expect(started, isEmpty);
    expect(_exit, 1);
    expect(_ran.where((String run) => run.contains('routes')), isEmpty);
  });
}

class _FakeProcess implements Process {
  @override
  Stream<List<int>> get stdout => const Stream<List<int>>.empty();
  @override
  Stream<List<int>> get stderr => const Stream<List<int>>.empty();
  @override
  IOSink get stdin => IOSink(_FakeStreamConsumer());
  @override
  Future<int> get exitCode => Future<int>.value(1);
  @override
  int get pid => 1234;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) => true;
}

class _FakeStreamConsumer implements StreamConsumer<List<int>> {
  @override
  Future<void> addStream(Stream<List<int>> stream) async {}
  @override
  Future<void> close() async {}
}
