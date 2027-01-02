// `dartvel dev` compiles a project's pages to bytecode for a release build of
// Dartvel Preview, against exactly what that build bridges, and refuses a
// project that needs more with the missing piece named.
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_eval/dart_eval.dart';
import 'package:dartvel_cli/src/devclient/preview_program.dart';
import 'package:path/path.dart' as p;

import 'package:test/test.dart';

import 'support/preview_project.dart';

void main() {
  test('a fresh project compiles to a program with its pages', () {
    final DVPreviewBuild build = dvCompilePreviewProgram(project().path);
    expect(build, isA<DVPreviewCompiled>(),
        reason: build is DVPreviewRefused ? build.message + build.missing.join('\n') : '');
    final DVPreviewCompiled program = build as DVPreviewCompiled;
    expect(program.name, 'shop');
    expect(program.library, 'package:shop/dartvel_preview_entry.dart');
    expect(program.routes.map((r) => r.path), ['/']);
    expect(program.routes.single.title, 'Dartvel');
    expect(program.routes.single.showAppBar, isTrue);
    // The project's main runs and asks to start, in the interpreter.
    final Runtime runtime = Runtime(Uint8List.fromList(program.bytecode).buffer);
    expect(runtime.executeLib(program.library, 'dvPreviewStart'), isTrue);
  });

  test('the JSON Preview reads carries the program and the sequence', () {
    final DVPreviewCompiled program =
        dvCompilePreviewProgram(project().path) as DVPreviewCompiled;
    final Map<String, Object?> json = program.toJson(sequence: 4);
    expect(json['sequence'], 4);
    expect(json['program'], isA<String>());
    expect(json['routes'], [
      {'path': '/', 'title': 'Dartvel', 'showAppBar': true},
    ]);
  });

  test('a package Preview does not carry is refused by name', () {
    final DVPreviewBuild build = dvCompilePreviewProgram(project(extra: {
      'lib/pages/photo.dart': '''
import 'package:camera/camera.dart';
import '../dartvel_client/dartvel_client.dart';

@DVPage(title: 'Photo')
Widget _photoPage(BuildContext context) => const DVText('photo');
''',
    }).path);
    expect(build, isA<DVPreviewRefused>());
    final DVPreviewRefused refused = build as DVPreviewRefused;
    expect(refused.missing.join('\n'), contains('package:camera/camera.dart'));
    expect(refused.missing.join('\n'), contains('lib/pages/photo.dart'));
    expect(refused.message, contains('development build'));
  });

  test('a Dartvel API Preview does not bridge is refused by name', () {
    final DVPreviewBuild build = dvCompilePreviewProgram(project(body: '''
Widget dvPageBody(BuildContext context) {
  return DVBox.camera(onCapture: (photo) {});
}
''').path);
    expect(build, isA<DVPreviewRefused>());
    final DVPreviewRefused refused = build as DVPreviewRefused;
    expect(refused.missing.join('\n'), contains('camera'));
    expect(refused.message, contains('development build'));
  });

  test('a project the generator has not run on is refused with what to run', () {
    final Directory root = project();
    File(p.join(root.path, 'lib/dartvel_client/dartvel_client.dart')).deleteSync();
    final DVPreviewBuild build = dvCompilePreviewProgram(root.path);
    expect(build, isA<DVPreviewRefused>());
    expect((build as DVPreviewRefused).message, contains('dartvel routes'));
  });

  test('a Preview bridging a different set is refused before compiling', () {
    final DVPreviewBuild build = dvCompilePreviewProgram(project().path,
        previewBridges: 'not-this-dartvel');
    expect(build, isA<DVPreviewRefused>());
    expect((build as DVPreviewRefused).message, contains('Update'));
  });
}
