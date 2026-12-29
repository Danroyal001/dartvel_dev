// The generated backend opens the model data API to other sites and apps
// only when the project turned it on in pubspec.yaml, with the configuration
// the build read: the same handler at /_dartvel/data and at the alias.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:dartvel_core/dartvel.dart' show DVDataApiConfig, DVDataApiModelConfig;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<Directory> _project(String dartvel) async {
  final Directory root = await Directory.systemTemp.createTemp('dartvel_data_api_');
  Directory(p.join(root.path, '.dart_tool')).createSync();
  Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'backend', 'functions')).createSync(recursive: true);
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n$dartvel');
  File(p.join(root.path, 'lib', 'models', 'article.dart'))
    ..createSync(recursive: true)
    ..writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
@pragma('vm:entry-point')
class _Article {
  final String id;
  final String title;
  const _Article({required this.id, required this.title});
}
''');
  return root;
}

Future<String> _routes(Directory root) async {
  await ModelGenerator.generate(root: root.path, pkgName: 'shop', buildId: 'b');
  await BackendGenerator.generate(
    root: root.path,
    backendDir: 'lib/backend',
    pkgName: 'shop',
    buildId: 'b',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    apiBasePath: '/api',
  );
  return File(p.join(root.path, '.dart_tool', 'dartvel_backend_routes.g.dart'))
      .readAsStringSync();
}

void main() {
  test('a project that did not turn it on gets the data API it always had, '
      'and none of outside access', () async {
    final Directory root = await _project('');
    addTearDown(() => root.deleteSync(recursive: true));
    final String routes = await _routes(root);
    expect(routes, isNot(contains('DVDataApiConfig.fromPubspec')));
    expect(routes, contains('dataHandler = handler;'));
    // Studio's models, at /_dartvel/data, behind Studio as before.
    expect(routes,
        contains('core.DVModelDataApi(database: () => const core.DVDatabase().configuredAdapter ?? dartvelDatabase);'));
    expect(routes, contains('await modelData.respond(request) ?? await interfaceText?.respond(request) ?? await withAdmin(request)'));
  });

  test('a project that turned it on serves it ahead of its routes, with the '
      'configuration the build read', () async {
    final Directory root = await _project('''
dartvel:
  dataApi:
    enabled: true
    publicRateLimit: 100/minute
    models:
      Article: { public: true }
''');
    addTearDown(() => root.deleteSync(recursive: true));
    final String routes = await _routes(root);
    // One model data API, not a second one beside it: the same handler
    // answers /_dartvel/data and the alias, asked once per request.
    expect('core.DVModelDataApi('.allMatches(routes).length, 1);
    expect('modelData.respond('.allMatches(routes).length, 1);
    expect(routes, contains('models: dartvelStudioModels, config: core.DVDataApiConfig.fromPubspec('));
    expect(routes,
        contains('await modelData.respond(request) ?? await handler(request)'));
    expect(routes, contains('? dataHandler'));
    final RegExpMatch? embedded = RegExp(
      r'core\.DVDataApiConfig\.fromPubspec\(conv\.jsonDecode\(("(?:[^"\\]|\\.)*")\)\)',
    ).firstMatch(routes);
    expect(embedded, isNotNull);
    final Object? declared = jsonDecode(jsonDecode(embedded!.group(1)!) as String);
    expect(
      DVDataApiConfig.fromPubspec(declared),
      const DVDataApiConfig(
        enabled: true,
        publicRateLimit: '100/minute',
        models: <String, DVDataApiModelConfig>{
          'Article': DVDataApiModelConfig(public: true),
        },
      ),
    );
  });

  test('a setting the server could not honour stops the build', () async {
    final Directory root = await _project('''
dartvel:
  dataApi:
    enabled: true
    publicRateLimit: lots
''');
    addTearDown(() => root.deleteSync(recursive: true));
    expect(_routes(root), throwsA(isA<StateError>()));
  });
}
