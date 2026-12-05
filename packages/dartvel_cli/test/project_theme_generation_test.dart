// `dartvel.theme` in pubspec.yaml is the project's theme: the generated root
// paints with it, light and dark, so everything the framework draws for the
// project (pages, link preview cards, menus, Studio) is in the project's
// colours. A project that declares none keeps the framework default, and a
// misspelt or malformed colour stops the build instead of being dropped.
import 'dart:io';

import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Future<String> _applicationFor(Directory root, Map<String, Object?> dartvel) async {
  await ClientGenerator.generate(
    root: root.path,
    pagesDir: 'lib/pages',
    pkgName: 'theme_app',
    buildId: 'test-build',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    devBackendHost: 'http://localhost:3000',
    prodBackendHost: 'https://api.example.test',
    apiBasePath: '/api',
    envFiles: const <String>[],
    seoSiteName: 'A11y App',
    seoTitle: 'A11y App',
    seoDesc: 'A11y App',
    seoImage: '',
    seoTwitter: '',
    defaultTransition: 'fade',
    durationMs: 200,
    curve: 'easeInOut',
    normalizeTrailing: true,
    notFoundRedirect: '',
    plugins: const <String>[],
    ota: false,
    dv: YamlMap.wrap(dartvel),
  );
  return File(p.join(root.path, 'lib', 'dartvel_client', 'application.g.dart')).readAsStringSync();
}

Directory _project({String? appRoot}) {
  final Directory root = Directory.systemTemp.createTempSync('dartvel_project_theme_');
  Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'pages')).createSync(recursive: true);
  File(p.join(root.path, 'lib', 'pages', 'index.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';
import 'package:flutter/widgets.dart';

@DVPage() Widget _index() => DVText("Home");
''');
  if (appRoot != null) File(p.join(root.path, 'lib', 'app.dart')).writeAsStringSync(appRoot);
  return root;
}

String _createApp(String out) {
  final int start = out.indexOf('Widget createDartvelApp(');
  return out.substring(start, out.indexOf('\n}\n', start));
}

void main() {
  test('no theme declared: the framework default, as before', () async {
    final Directory root = _project();
    addTearDown(() => root.deleteSync(recursive: true));
    final String app = _createApp(await _applicationFor(root, <String, Object?>{}));
    expect(app, contains('theme: dartvelDefaultTheme(.light)'));
    expect(app, contains('darkTheme: dartvelDefaultTheme(.dark)'));
    expect(app, isNot(contains('dvProjectTheme')));
  });

  test('a declared theme is the root theme, light and dark', () async {
    final Directory root = _project();
    addTearDown(() => root.deleteSync(recursive: true));
    final String app = _createApp(await _applicationFor(root, <String, Object?>{
      'theme': <String, Object?>{
        'light': <String, Object?>{
          'background': '#F6F8FE',
          'surface': '#FFFFFF',
          'text': '#13235B',
          'primary': '#2b4fbf',
        },
        'dark': <String, Object?>{
          'background': '#0D173D',
          'surface': '#14214F',
          'text': '#F2F5FF',
        },
      },
    }));
    expect(
      app,
      contains('theme: dvProjectTheme(dartvelDefaultTheme(.light), const DVThemeColors('
          'background: Color(0xFFF6F8FE), surface: Color(0xFFFFFFFF), text: Color(0xFF13235B), '
          'primary: Color(0xFF2B4FBF)))'),
    );
    expect(
      app,
      contains('darkTheme: dvProjectTheme(dartvelDefaultTheme(.dark), const DVThemeColors('
          'background: Color(0xFF0D173D), surface: Color(0xFF14214F), text: Color(0xFFF2F5FF)))'),
    );
  });

  test('the high-contrast themes start from the project theme too', () async {
    final Directory root = _project();
    addTearDown(() => root.deleteSync(recursive: true));
    final String app = _createApp(await _applicationFor(root, <String, Object?>{
      'accessibility': <String, Object?>{'defaultControls': true},
      'theme': <String, Object?>{
        'light': <String, Object?>{'surface': '#FFFFFF'},
      },
    }));
    expect(
      app,
      contains('highContrastTheme: dvHighContrastTheme(dvProjectTheme(dartvelDefaultTheme(.light), '
          'const DVThemeColors(surface: Color(0xFFFFFFFF))))'),
    );
    // Only light was declared: dark stays the framework's.
    expect(app, contains('darkTheme: dartvelDefaultTheme(.dark)'));
  });

  test('a misspelt colour name stops the build', () async {
    final Directory root = _project();
    addTearDown(() => root.deleteSync(recursive: true));
    await expectLater(
      _applicationFor(root, <String, Object?>{
        'theme': <String, Object?>{
          'light': <String, Object?>{'backgroud': '#FFFFFF'},
        },
      }),
      throwsA(isA<StateError>().having((StateError e) => e.message, 'message',
          allOf(contains('theme.light.backgroud'), contains('background')))),
    );
  });

  test('a colour that is not #RRGGBB stops the build', () async {
    final Directory root = _project();
    addTearDown(() => root.deleteSync(recursive: true));
    await expectLater(
      _applicationFor(root, <String, Object?>{
        'theme': <String, Object?>{
          'dark': <String, Object?>{'surface': 'navy'},
        },
      }),
      throwsA(isA<StateError>().having(
          (StateError e) => e.message, 'message', contains('theme.dark.surface'))),
    );
  });
}
