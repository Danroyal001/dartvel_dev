// What a module declares about its own life reaches the running registry:
// the modules it depends on, whether the application cannot do without it,
// its install/enable/disable/uninstall/upgrade hooks, its settings, and the
// data it owns (emptied when it is uninstalled). The mount can start it
// switched off. Its pages carry their owner, so the router and the server
// answer 404 for a module that is switched off.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/doctor/module_check.dart';
import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:dartvel_cli/src/generators/routes_generator.dart' as routes;
import 'package:dartvel_cli/src/graph/module_mounts.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

const String _page = '''
import 'package:flutter/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';

@DVPage(title: 'A page')
Widget _aPage(BuildContext context) => const DVText('hi');
''';

const String _modulePubspec = '''
name: acme_reports
dartvel:
  module:
    id: reports
    name: Reports
    description: Sales and stock reports.
    version: 1.2.0
    dependsOn: [invoicing]
    hooks:
      install: installReports
      uninstall: uninstallReports
      upgrade: upgradeReports
    settings:
      pageSize: {type: int, default: 50, label: Rows per page}
      currency: {type: choice, options: [NGN, USD], default: NGN}
''';

Directory workspace({
  String modulePubspec = _modulePubspec,
  String mount = '',
  bool moduleTables = true,
}) {
  final Directory root =
      Directory.systemTemp.createTempSync('dartvel_module_lifecycle_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, '.dart_tool')).createSync();
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'pages', 'index.page.dart'))
    ..createSync(recursive: true)
    ..writeAsStringSync(_page);
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('''
name: shopfront
dartvel:
  modules:
    reports:
      source: { path: modules/acme_reports }
      mount: /reports
$mount''');
  final String module = p.join(root.path, 'modules', 'acme_reports');
  File(p.join(module, 'pubspec.yaml'))
    ..createSync(recursive: true)
    ..writeAsStringSync(modulePubspec);
  File(p.join(module, 'lib', 'pages', 'sales.page.dart'))
    ..createSync(recursive: true)
    ..writeAsStringSync(_page);
  if (moduleTables) {
    File(p.join(module, '.dart_tool', 'dartvel_schema.g.json'))
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(<String, Object?>{
        'moduleTables': <Object?>[
          <String, Object?>{
            'table': 'saved_reports',
            'model': 'SavedReport',
            'module': 'reports',
            'columns': <String>['id', 'title'],
          },
        ],
      }));
  }
  return root;
}

Future<void> generate(Directory root) => ClientGenerator.generate(
      root: root.path,
      pagesDir: 'lib/pages',
      pkgName: 'shopfront',
      buildId: 'b',
      modules: dvDiscoverModuleMounts(root.path),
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

Future<String> registration(Directory root) async {
  await generate(root);
  return File(p.join(root.path, 'lib', 'dartvel_client', 'modules_data.g.dart'))
      .readAsStringSync();
}

void main() {
  group('discovery', () {
    test('reads dependencies, hooks, settings and description', () {
      final DVModuleMount mount = dvDiscoverModuleMounts(workspace().path).single;
      expect(mount.problems, isEmpty);
      expect(mount.dependsOn, <String>['invoicing']);
      expect(mount.isRequired, isFalse);
      expect(mount.description, 'Sales and stock reports.');
      expect(mount.hooks, <String, String>{
        'install': 'installReports',
        'uninstall': 'uninstallReports',
        'upgrade': 'upgradeReports',
      });
      expect(mount.settings.keys, <String>['pageSize', 'currency']);
      expect(mount.enabledByDefault, isTrue);
    });

    test('the mount can start a module switched off', () {
      final DVModuleMount mount = dvDiscoverModuleMounts(
              workspace(mount: '      enabled: false\n').path)
          .single;
      expect(mount.enabledByDefault, isFalse);
    });

    test('a hook for an event that does not exist is a problem', () {
      final DVModuleMount mount = dvDiscoverModuleMounts(workspace(
        modulePubspec: '''
name: acme_reports
dartvel:
  module:
    id: reports
    hooks:
      activate: start
''',
      ).path).single;
      expect(mount.hooks, isEmpty);
      expect(mount.problems.join('\n'),
          allOf(contains('activate'), contains('install')));
    });

    test('a hook that is not a function name is a problem', () {
      final DVModuleMount mount = dvDiscoverModuleMounts(workspace(
        modulePubspec: '''
name: acme_reports
dartvel:
  module:
    id: reports
    hooks:
      install: "print('x')"
''',
      ).path).single;
      expect(mount.hooks, isEmpty);
      expect(mount.problems.join('\n'), contains('hooks.install'));
    });

    test('a module that depends on one the application does not mount is '
        'a problem', () {
      // invoicing is not mounted in the workspace.
      final List<String> problems =
          dvModuleDependencyProblems(dvDiscoverModuleMounts(workspace().path));
      expect(problems.join('\n'),
          allOf(contains('reports'), contains('invoicing')));
    });
  });

  test('doctor refuses a module whose dependency is not mounted', () {
    final DVModuleCheck check = DVModuleCheck.run(workspace().path);
    expect(check.ok, isFalse);
    expect(check.lines.join('\n'), contains('invoicing'));
  });

  group('registration', () {
    test('carries dependencies, description and settings', () async {
      final String source = await registration(workspace());
      expect(source, contains("'dependsOn': <String>['invoicing'],"));
      expect(source, contains("'description': 'Sales and stock reports.',"));
      expect(source, contains("'settings': <String, Object?>{"));
      expect(source, contains("'pageSize': <String, Object?>{"));
      expect(source, isNot(contains("'enabled': false")));
    });

    test('says a module starts switched off when the mount says so', () async {
      final String source =
          await registration(workspace(mount: '      enabled: false\n'));
      expect(source, contains("'enabled': false,"));
    });

    test('hands the module its hooks from its main library', () async {
      final String source = await registration(workspace());
      final RegExpMatch? import = RegExp(
              r"import 'package:acme_reports/acme_reports.dart' as (\w+) show ([^;]+);")
          .firstMatch(source);
      expect(import, isNotNull, reason: source);
      final String prefix = import!.group(1)!;
      expect(import.group(2)!.split(',').map((String s) => s.trim()),
          containsAll(<String>['installReports', 'uninstallReports', 'upgradeReports']));
      expect(source, contains('hooks: DVModuleHooks('));
      expect(source, contains('install: $prefix.installReports,'));
      expect(source, contains('uninstall: $prefix.uninstallReports,'));
      expect(source, contains('upgrade: $prefix.upgradeReports,'));
    });

    test('names the data each of its data models owns, to empty on uninstall',
        () async {
      final String source = await registration(workspace());
      expect(
          source,
          contains("..ownsData('SavedReport', () => "
              "dvPurgeModuleTable('reports', 'saved_reports', column: 'id'))"));
    });

    test('a module with no data models owns nothing', () async {
      final String source = await registration(workspace(moduleTables: false));
      expect(source, isNot(contains('ownsData')));
    });

    test('lists which module owns each mounted page', () async {
      final String source = await registration(workspace());
      expect(source, contains('const Map<String, String> dartvelModuleRouteOwners'));
      expect(source, contains("'/reports/sales': 'reports',"));
    });

    test('an application with no modules still has an empty owner map',
        () async {
      final Directory root = workspace();
      File(p.join(root.path, 'pubspec.yaml'))
          .writeAsStringSync('name: shopfront\ndartvel: {}\n');
      final String source = await registration(root);
      expect(source,
          contains('const Map<String, String> dartvelModuleRouteOwners = <String, String>{};'));
    });
  });

  group('the router', () {
    test("sends a switched-off module's pages to not found", () async {
      final Directory root = workspace();
      await generate(root);
      final String router =
          File(p.join(root.path, 'lib', 'dartvel_client', 'router.g.dart'))
              .readAsStringSync();
      expect(router,
          contains('dvModuleRegistry.disabledOwnerOf(path, dartvelModuleRouteOwners)'));
    });
  });

  group('the server', () {
    Future<String> serverSources(Directory root) async {
      final String module = p.join(root.path, 'modules', 'acme_reports');
      File(p.join(module, 'lib', 'backend', 'functions', 'sales_total.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
            "import 'package:dartvel_core/dartvel.dart';\n\n"
            '@DVBackendFunction()\n'
            'Future<int> _salesTotal() async => 1;\n');
      // The dependency, mounted, so the build accepts the declaration.
      File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
          'name: shopfront\n'
          'dartvel:\n'
          '  modules:\n'
          '    reports:\n'
          '      source: { path: modules/acme_reports }\n'
          '      mount: /reports\n'
          '    invoicing:\n'
          '      source: { path: modules/invoicing }\n'
          '      mount: /invoicing\n');
      File(p.join(root.path, 'modules', 'invoicing', 'pubspec.yaml'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
            'name: invoicing\ndartvel:\n  module:\n    id: invoicing\n');
      await BackendGenerator.generate(
        root: root.path,
        backendDir: 'lib/backend',
        pkgName: 'shopfront',
        buildId: 'test-build',
        backendHost: '127.0.0.1',
        backendPort: 3000,
        apiBasePath: '/api',
      );
      final StringBuffer all = StringBuffer();
      for (final FileSystemEntity e
          in Directory(p.join(root.path, '.dart_tool')).listSync()) {
        if (e is File && e.path.endsWith('.dart')) {
          all.writeln(e.readAsStringSync());
        }
      }
      return all.toString();
    }

    test('restores module state from the framework database before serving',
        () async {
      final String source = await serverSources(workspace());
      expect(source,
          contains('await core.dvModuleRegistry.boot(core.DVModuleStateStore.forServer('));
      expect(source.indexOf('registerDartvelModules();'),
          lessThan(source.indexOf('core.dvModuleRegistry.boot(')));
    });

    test("answers a switched-off module's functions with not found",
        () async {
      final String source = await serverSources(workspace());
      expect(source, contains("_dvModuleOn('reports', "));
      expect(source, contains('Future<dv.Response> _dvModuleOn('));
    });

    test('tells a client which modules are on', () async {
      final String source = await serverSources(workspace());
      expect(source, contains('core.dvModuleStatePath'));
    });
  });

  group('the client', () {
    test('mirrors the server once it starts, and on request', () async {
      final Directory root = workspace();
      await BackendGenerator.generate(
        root: root.path,
        backendDir: 'lib/backend',
        pkgName: 'shopfront',
        buildId: 'test-build',
        backendHost: '127.0.0.1',
        backendPort: 3000,
        apiBasePath: '/api',
      );
      final String functions =
          File(p.join(root.path, 'lib', 'dartvel_client', 'functions.g.dart'))
              .readAsStringSync();
      expect(functions, contains('Future<void> dvModuleStateRefresh() async {'));
      expect(functions, contains('DartvelRuntime.api(dvModuleStatePath)'));
      expect(functions, contains('dvModuleRegistry.adoptPublic('));

      await generate(root);
      final String runtime =
          File(p.join(root.path, 'lib', 'dartvel_client', 'dartvel_runtime.dart'))
              .readAsStringSync();
      expect(runtime, contains('dvModuleRegistry.refreshFromServer = dvModuleStateRefresh;'));
      expect(runtime, contains('unawaited(dvModuleRegistry.refresh());'));
    });
  });

  group("a module's UI contributions", () {
    const String withUi = '''
name: acme_reports
dartvel:
  module:
    id: reports
    ui: contributeReports
''';

    test('are read from dartvel.module.ui', () {
      final DVModuleMount mount =
          dvDiscoverModuleMounts(workspace(modulePubspec: withUi).path).single;
      expect(mount.problems, isEmpty);
      expect(mount.ui, 'contributeReports');
    });

    test('a ui that is not a function name is a problem', () {
      final DVModuleMount mount = dvDiscoverModuleMounts(workspace(
        modulePubspec: withUi.replaceFirst('contributeReports', '"x y"'),
      ).path).single;
      expect(mount.ui, isNull);
      expect(mount.problems.join('\n'), contains('dartvel.module.ui'));
    });

    test('run in the client only, from the module\'s ui library', () async {
      final Directory root = workspace(modulePubspec: withUi);
      await generate(root);
      final String client =
          File(p.join(root.path, 'lib', 'dartvel_client', 'modules.g.dart'))
              .readAsStringSync();
      final RegExpMatch? import = RegExp(
              r"import 'package:acme_reports/ui.dart' as (\w+) show contributeReports;")
          .firstMatch(client);
      expect(import, isNotNull, reason: client);
      expect(client, contains('void startDartvelModuleUi() {'));
      expect(client,
          contains("${import!.group(1)}.contributeReports(dvModuleRegistry('reports'));"));
      // Never in the registration the server runs.
      final String server =
          File(p.join(root.path, 'lib', 'dartvel_client', 'modules_data.g.dart'))
              .readAsStringSync();
      expect(server, isNot(contains('ui.dart')));
      final String runtime =
          File(p.join(root.path, 'lib', 'dartvel_client', 'dartvel_runtime.dart'))
              .readAsStringSync();
      expect(runtime.indexOf('startDartvelModuleUi();'),
          greaterThan(runtime.indexOf('registerDartvelModules();')));
    });
  });

  test("a fresh build names the module's data, generated in the same run",
      () async {
    // No schema written yet: the module's generator writes it during this
    // build, before the parent's registration is written.
    final Directory root = workspace(moduleTables: false);
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
        'name: shopfront\n'
        'dartvel:\n'
        '  modules:\n'
        '    reports:\n'
        '      source: { path: modules/acme_reports }\n'
        '      mount: /reports\n'
        '    invoicing:\n'
        '      source: { path: modules/invoicing }\n'
        '      mount: /invoicing\n');
    File(p.join(root.path, 'modules', 'invoicing', 'pubspec.yaml'))
      ..createSync(recursive: true)
      ..writeAsStringSync(
          'name: invoicing\ndartvel:\n  module:\n    id: invoicing\n');
    File(p.join(root.path, 'modules', 'acme_reports', 'lib', 'models',
        'saved_report.dart'))
      ..createSync(recursive: true)
      ..writeAsStringSync("import 'package:dartvel_core/dartvel.dart';\n\n"
          '@DVModel()\n'
          'class const _SavedReport({required final String id, '
          'required final String title});\n');
    await routes.generate(root_: root.path);
    final String source =
        File(p.join(root.path, 'lib', 'dartvel_client', 'modules_data.g.dart'))
            .readAsStringSync();
    expect(source, contains("..ownsData('SavedReport', "));
  });
}
