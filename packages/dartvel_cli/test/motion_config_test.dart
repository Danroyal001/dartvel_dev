// dartvel.motion read by the router generator: the app-wide motion settings
// every lift, press, tilt and reveal reads its defaults from, written into
// DVMotion.app at startup. A project without the block generates exactly what
// it did before, so nothing changes for an application that never asked.
import 'dart:io';

import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Future<String> _router(String config) async {
  final Directory root = await Directory.systemTemp.createTemp('dartvel_motion_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  await ClientGenerator.generate(
    root: root.path,
    pagesDir: 'lib/pages',
    pkgName: 'salon',
    buildId: 'test-build',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    devBackendHost: 'http://localhost:3000',
    prodBackendHost: 'https://api.example.test',
    apiBasePath: '/api',
    envFiles: const <String>[],
    seoSiteName: 'Salon',
    seoTitle: 'Salon',
    seoDesc: 'Salon',
    seoImage: '',
    seoTwitter: '',
    defaultTransition: 'fade',
    durationMs: 200,
    curve: 'easeInOut',
    normalizeTrailing: true,
    notFoundRedirect: '',
    plugins: const <String>[],
    ota: false,
    dv: loadYaml(config) as YamlMap,
  );
  return File(p.join(root.path, 'lib', 'dartvel_client', 'router.g.dart'))
      .readAsStringSync();
}

void main() {
  test('dartvel.motion becomes DVMotion.app', () async {
    final String router = await _router('''
motion:
  hoverLift: 4
  pressScale: 0.97
  tiltDegrees: 5
  perspective: 900
  durationMs: 240
  revealStepMs: 80
  focusRingColor: '#2B4FBF'
''');
    expect(router, contains('DVMotion.app = const DVMotion('));
    expect(router, contains('hoverLift: 4.0'));
    expect(router, contains('pressScale: 0.97'));
    expect(router, contains('tiltDegrees: 5.0'));
    expect(router, contains('perspective: 900.0'));
    expect(router, contains('duration: Duration(milliseconds: 240)'));
    expect(router, contains('revealStep: Duration(milliseconds: 80)'));
    expect(router, contains('focusRingColor: Color(0xFF2B4FBF)'));
  });

  test('enabled: false turns motion off for the app', () async {
    final String router = await _router('motion:\n  enabled: false\n');
    expect(router, contains('enabled: false'));
  });

  test('no block, no line: nothing changes for an app that never asked', () async {
    expect(await _router('{}'), isNot(contains('DVMotion.app')));
  });

  test('a colour it cannot read is refused, not guessed', () async {
    await expectLater(_router("motion:\n  focusRingColor: blue\n"),
        throwsA(isA<StateError>()));
  });
}
