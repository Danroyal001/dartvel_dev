// dartvel.smsCode reaches the generated server, so a texted code is written
// the way the project asked: bound to its site or not, with its Android app
// hash or without.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<String> _serverFor(String dartvel) async {
  final Directory root = Directory.systemTemp.createTempSync('dv_sms_code_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, '.dart_tool')).createSync();
  File(p.join(root.path, '.dart_tool', 'package_config.json'))
      .writeAsStringSync(jsonEncode(<String, Object?>{'configVersion': 2, 'packages': <Object?>[]}));
  File(p.join(root.path, 'pubspec.yaml'))
      .writeAsStringSync('name: app\nenvironment:\n  sdk: ^3.14.0\n$dartvel');
  Directory(p.join(root.path, 'lib', 'backend', 'functions')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  await BackendGenerator.generate(
    root: root.path,
    backendDir: 'lib/backend',
    pkgName: 'app',
    buildId: 'test-build',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    apiBasePath: '/api',
  );
  return Directory(p.join(root.path, '.dart_tool'))
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => f.path.endsWith('.dart'))
      .map((File f) => f.readAsStringSync())
      .join('\n');
}

void main() {
  test('the generated server configures DVSmsCode from dartvel.smsCode', () async {
    final String source = await _serverFor(
        'dartvel:\n  smsCode:\n    bindToSite: false\n    androidAppHash: FA+9qCX9VSu\n');
    final RegExpMatch? line =
        RegExp(r'core\.DVSmsCode\.configure\(core\.DVSmsCodeConfig\.read\(conv\.jsonDecode\((.+)\)\)\);')
            .firstMatch(source);
    expect(line, isNotNull);
    // The embedded declaration is the project's, as the parser reads it.
    final Object? declared = jsonDecode(jsonDecode(line!.group(1)!) as String);
    expect(declared, <String, Object?>{'bindToSite': false, 'androidAppHash': 'FA+9qCX9VSu'});
  });

  test('with no block the server still configures the defaults', () async {
    final String source = await _serverFor('');
    expect(source, contains("core.DVSmsCode.configure(core.DVSmsCodeConfig.read(conv.jsonDecode(\"{}\")));"));
  });

  test('a block Dartvel cannot honour stops the build', () async {
    await expectLater(_serverFor('dartvel:\n  smsCode:\n    androidAppHash: short\n'),
        throwsA(isA<StateError>().having((StateError e) => e.message, 'message', contains('androidAppHash'))));
  });
}
