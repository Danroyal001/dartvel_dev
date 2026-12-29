// `dartvel build android --arch <arch>` packs native libraries for that ABI
// alone. Flutter compiles libflutter.so and libapp.so for the ABI it is
// given, but every plugin's prebuilt .so (libdartjni.so first) used to be
// packed for every ABI, so an arm APK claimed arm64-v8a too and a 64-bit
// phone installed it as arm64 and crashed with no libflutter.so.
import 'dart:async';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_cli/src/build/android_abi_filter.dart';
import 'package:dartvel_cli/src/commands/build_command.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _kotlinScript =
    'plugins {\n'
    '    id("com.android.application")\n'
    '}\n'
    '\n'
    'android {\n'
    '    namespace = "dev.dartvel.abitest"\n'
    '}\n';

Directory _project({bool kotlinScript = true}) {
  final Directory temp = Directory.systemTemp.createTempSync('dv_android_abi_');
  File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync('''
name: abi_app
environment:
  sdk: ">=3.13.0 <4.0.0"
dependencies:
  flutter:
    sdk: flutter
dartvel:
  org: dev.dartvel.abitest
''');
  Directory(p.join(temp.path, 'lib')).createSync(recursive: true);
  File(p.join(temp.path, 'lib', 'main.dart'))
      .writeAsStringSync('void main() {}');
  final Directory main = Directory(
    p.join(temp.path, 'android', 'app', 'src', 'main'),
  )..createSync(recursive: true);
  File(p.join(main.path, 'AndroidManifest.xml')).writeAsStringSync(
    '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <application android:label="abi_app"></application>\n'
    '</manifest>\n',
  );
  File(
    p.join(
      temp.path,
      'android',
      'app',
      kotlinScript ? 'build.gradle.kts' : 'build.gradle',
    ),
  ).writeAsStringSync(_kotlinScript);
  return temp;
}

Future<void> _build(Directory root, List<String> arguments) async {
  final BuildCommand command = BuildCommand(
    root: root.path,
    preflight: (String platform, {bool? autoInstall}) async => true,
    hasBuildRunner: (String root) => false,
    processRun: (
      String executable,
      List<String> arguments, {
      String? workingDirectory,
      bool runInShell = false,
    }) async => ProcessResult(0, 0, '', ''),
    processStart: (
      String executable,
      List<String> arguments, {
      String? workingDirectory,
      Map<String, String>? environment,
      bool runInShell = false,
    }) async => _FakeProcess(),
  );
  final int previous = exitCode;
  try {
    await (CommandRunner<void>(
      'dartvel',
      'test',
    )..addCommand(command)).run(<String>['build', ...arguments]);
  } finally {
    exitCode = previous;
  }
}

String _gradle(Directory root) {
  for (final String name in <String>['build.gradle.kts', 'build.gradle']) {
    final File file = File(p.join(root.path, 'android', 'app', name));
    if (file.existsSync()) return file.readAsStringSync();
  }
  throw StateError('no build script');
}

void main() {
  group('dvAndroidGradleWithAbi', () {
    test('arm keeps armeabi-v7a and excludes every other ABI', () {
      final String out = dvAndroidGradleWithAbi(
        _kotlinScript,
        arch: 'arm',
        kotlinScript: true,
      );
      expect(out, startsWith(_kotlinScript));
      expect(out, contains('packaging {'));
      for (final String abi in <String>['arm64-v8a', 'x86_64', 'x86']) {
        expect(out, contains('"**/$abi/*.so"'));
      }
      expect(out, isNot(contains('armeabi-v7a/')));
    });

    test('arm64 and x64 keep their own ABI', () {
      final String arm64 = dvAndroidGradleWithAbi(
        _kotlinScript,
        arch: 'arm64',
        kotlinScript: true,
      );
      expect(arm64, isNot(contains('arm64-v8a/')));
      expect(arm64, contains('"**/armeabi-v7a/*.so"'));
      final String x64 = dvAndroidGradleWithAbi(
        _kotlinScript,
        arch: 'x64',
        kotlinScript: true,
      );
      expect(x64, isNot(contains('x86_64/')));
      expect(x64, contains('"**/x86/*.so"'));
    });

    test('Groovy scripts get the Groovy form', () {
      final String out = dvAndroidGradleWithAbi(
        _kotlinScript,
        arch: 'arm',
        kotlinScript: false,
      );
      expect(out, contains("'**/arm64-v8a/*.so'"));
      expect(out, contains('packagingOptions {'));
    });

    test('rewriting replaces the block; no arch removes it', () {
      final String arm = dvAndroidGradleWithAbi(
        _kotlinScript,
        arch: 'arm',
        kotlinScript: true,
      );
      final String arm64 = dvAndroidGradleWithAbi(
        arm,
        arch: 'arm64',
        kotlinScript: true,
      );
      expect('dartvel.abi: start'.allMatches(arm64), hasLength(1));
      expect(arm64, contains('"**/armeabi-v7a/*.so"'));
      expect(
        dvAndroidGradleWithAbi(arm64, arch: null, kotlinScript: true),
        _kotlinScript,
      );
    });
  });

  group('dartvel build android', () {
    test('--arch arm packs native libraries for armeabi-v7a only', () async {
      final Directory root = _project();
      addTearDown(() => root.deleteSync(recursive: true));
      await _build(root, <String>[
        'android',
        '--profile',
        'profile',
        '--arch',
        'arm',
      ]);
      final String gradle = _gradle(root);
      for (final String abi in <String>['arm64-v8a', 'x86_64', 'x86']) {
        expect(
          gradle,
          contains('**/$abi/*.so'),
          reason: 'a plugin .so for $abi would make the APK claim $abi',
        );
      }
      expect(gradle, isNot(contains('armeabi-v7a/')));
    });

    test('--arch arm64 in a Groovy project packs arm64-v8a only', () async {
      final Directory root = _project(kotlinScript: false);
      addTearDown(() => root.deleteSync(recursive: true));
      await _build(root, <String>[
        'android',
        '--profile',
        'profile',
        '--arch',
        'arm64',
      ]);
      final String gradle = _gradle(root);
      expect(gradle, contains("'**/armeabi-v7a/*.so'"));
      expect(gradle, isNot(contains('arm64-v8a/')));
    });

    test('without --arch every ABI is packed again', () async {
      final Directory root = _project();
      addTearDown(() => root.deleteSync(recursive: true));
      await _build(root, <String>[
        'android',
        '--profile',
        'profile',
        '--arch',
        'arm',
      ]);
      await _build(root, <String>['android', '--profile', 'profile']);
      expect(_gradle(root), isNot(contains('dartvel.abi: start')));
    });
  });
}

class _FakeProcess implements Process {
  @override
  final Stream<List<int>> stdout = const Stream<List<int>>.empty();
  @override
  final Stream<List<int>> stderr = const Stream<List<int>>.empty();
  @override
  final Future<int> exitCode = Future<int>.value(0);
  @override
  int get pid => 0;
  @override
  IOSink get stdin => IOSink(_FakeStreamConsumer());
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) => true;
}

class _FakeStreamConsumer implements StreamConsumer<List<int>> {
  @override
  Future<void> addStream(Stream<List<int>> stream) async {}
  @override
  Future<void> close() async {}
}
