// A lowered body that reaches for a private symbol fails with a message.
//
// The body is moved into the generated router, where a private top-level
// symbol from the page's file is simply not visible. Emitting the reference
// anyway produced generated code that does not compile, and the error named a
// line in a file the developer never wrote:
//
//   router.g.dart:300: The getter '_shipped' isn't defined for the type
//   'FeaturesPageGeneratedPage'.
//
// Which is true, unhelpful, and points at the wrong file.
import 'dart:io';

import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Future<void> generate(String pageSource) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_private_ref_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'pages')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'pages', 'index.page.dart'))
      .writeAsStringSync(pageSource);

  await ClientGenerator.generate(
    root: root.path,
    pagesDir: 'lib/pages',
    pkgName: 'private_app',
    buildId: 'test-build',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    devBackendHost: 'http://localhost:3000',
    prodBackendHost: 'https://example.com',
    apiBasePath: '/api',
    envFiles: const <String>[],
    seoSiteName: 'app',
    seoTitle: 'app',
    seoDesc: 'app',
    seoImage: '',
    seoTwitter: '',
    defaultTransition: 'none',
    durationMs: 200,
    curve: 'linear',
    normalizeTrailing: true,
    notFoundRedirect: '/',
    plugins: const <String>[],
    ota: false,
    dv: YamlMap(),
  );
}

const String _imports = "import 'package:flutter/widgets.dart';\n"
    "import 'package:dartvel_flutter/dartvel_flutter.dart';\n";

void main() {
  test('a private helper is named, with what to do about it', () async {
    await expectLater(
      generate('$_imports'
          "@DVPage(title: 'Home')\n"
          'Widget _homePage(BuildContext context) => _section();\n'
          "Widget _section() => const DVText('hi');\n"),
      throwsA(isA<StateError>().having(
        (StateError e) => e.message,
        'message',
        allOf(
          contains('_section'),
          contains('@DVFunctionalWidget'),
        ),
      )),
    );
  });

  test('a private constant is named too', () async {
    await expectLater(
      generate('$_imports'
          "const List<String> _rows = <String>['a'];\n"
          "@DVPage(title: 'Home')\n"
          'Widget _homePage(BuildContext context) => DVText(_rows.first);\n'),
      throwsA(isA<StateError>().having(
        (StateError e) => e.message,
        'message',
        contains('_rows'),
      )),
    );
  });

  test('a public symbol is fine, because it can be reached', () async {
    await generate('$_imports'
        "const List<String> rows = <String>['a'];\n"
        "@DVPage(title: 'Home')\n"
        'Widget _homePage(BuildContext context) => DVText(rows.first);\n');
  });

  test('the page function itself is not mistaken for a reference', () async {
    // `_homePage` is private and appears in its own body's scope; flagging the
    // page for being private would refuse every page there is.
    await generate('$_imports'
        "@DVPage(title: 'Home')\n"
        "Widget _homePage(BuildContext context) => const DVText('hi');\n");
  });

  test('a private local inside the body is not a top-level reference',
      () async {
    // Locals are moved with the body and stay in scope.
    await generate('$_imports'
        "@DVPage(title: 'Home')\n"
        'Widget _homePage(BuildContext context) {\n'
        "  final String _label = 'hi';\n"
        '  return DVText(_label);\n'
        '}\n');
  });

  test('a page reading a private name in an interpolation is refused',
      () async {
    await expectLater(
      generate('$_imports'
          'int _generation = 0;\n'
          "@DVPage(title: 'Home')\n"
          "Widget _homePage(BuildContext context) => DVText('n\$_generation');\n"),
      throwsA(isA<StateError>().having(
        (StateError e) => e.message,
        'message',
        contains('_generation'),
      )),
    );
  });

  test('a widget reading a private top-level is refused at generation',
      () async {
    await expectLater(
      generateWidget('$_imports'
          'int _generation = 0;\n'
          '@DVFunctionalWidget()\n'
          'Widget _staffLabel(BuildContext context, {required String userId}) =>\n'
          '    DVText(_generation.toString());\n'),
      _refusesNaming('_generation', '_staffLabel'),
    );
  });

  test('a widget reading a private top-level in an interpolation is refused',
      () async {
    await expectLater(
      generateWidget('$_imports'
          'int _generation = 0;\n'
          '@DVFunctionalWidget()\n'
          'Widget _staffLabel(BuildContext context, {required String userId}) {\n'
          "  final String key = 'dept-links#\$_generation#\$userId';\n"
          '  return DVText(key);\n'
          '}\n'),
      _refusesNaming('_generation', '_staffLabel'),
    );
  });

  test('a dollar inside an identifier is not an interpolation', () async {
    // `a$_b` is one identifier; it does not read `_b`.
    await generateWidget('$_imports'
        'int _b = 0;\n'
        'int get b => _b;\n'
        '@DVFunctionalWidget()\n'
        'Widget _label(BuildContext context) {\n'
        r'  const int a$_b = 1;' '\n'
        r'  return DVText(a$_b.toString());' '\n'
        '}\n');
  });
}

// A functional widget is lowered into widgets.g.dart the way a page is lowered
// into the router, so it gets the same early refusal. A private top-level read
// inside a string interpolation (`'links#$_generation'`) slipped past the
// check for pages and widgets alike: the name was taken for part of a longer
// identifier because a `$` stood before it. The generated widget then failed
// only at the web compile, with "The getter '_generation' isn't defined for
// the type 'StaffDepartmentLabel'", in a file the developer never wrote.
Future<void> generateWidget(String widgetSource) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_private_widget_ref_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'pages')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'pages', 'index.page.dart')).writeAsStringSync(
    "$_imports@DVPage(title: 'Home')\n"
    "Widget _homePage(BuildContext context) => const DVText('hi');\n",
  );
  File(p.join(root.path, 'lib', 'ui', 'parts.dart'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(widgetSource);

  await ClientGenerator.generate(
    root: root.path,
    pagesDir: 'lib/pages',
    pkgName: 'private_app',
    buildId: 'test-build',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    devBackendHost: 'http://localhost:3000',
    prodBackendHost: 'https://example.com',
    apiBasePath: '/api',
    envFiles: const <String>[],
    seoSiteName: 'app',
    seoTitle: 'app',
    seoDesc: 'app',
    seoImage: '',
    seoTwitter: '',
    defaultTransition: 'none',
    durationMs: 200,
    curve: 'linear',
    normalizeTrailing: true,
    notFoundRedirect: '/',
    plugins: const <String>[],
    ota: false,
    dv: YamlMap(),
  );
}

Matcher _refusesNaming(String name, String widget) => throwsA(
      isA<StateError>().having(
        (StateError e) => e.message,
        'message',
        allOf(contains(name), contains(widget), contains('lib/ui/parts.dart')),
      ),
    );

