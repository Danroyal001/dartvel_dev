// WebMCP from @DVAITool: in a browser that offers agents a page's tools
// (document.modelContext, a W3C Web Machine Learning Community Group draft),
// a Dartvel web app registers each backend function marked as an AI tool.
//
// The tool calls the same generated client function the app's own code
// calls, so the function's route -- its policy, CSRF and rate limits -- is
// the only way in, exactly as for a person pressing a button. Nothing new is
// exposed: a hidden function stays hidden, a function that is not a tool is
// not registered.
import 'dart:io';

import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:yaml/yaml.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<String> _webMcpFor(String functions) async {
  final Directory root = await Directory.systemTemp.createTemp('dartvel_web_mcp_');
  addTearDown(() => root.deleteSync(recursive: true));
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('name: web_mcp_app\n');
  Directory(p.join(root.path, '.dart_tool')).createSync();
  Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'backend', 'functions')).createSync(recursive: true);
  File(p.join(root.path, 'lib', 'backend', 'functions', 'catalog.dart')).writeAsStringSync(functions);
  await BackendGenerator.generate(
    root: root.path,
    backendDir: 'lib/backend',
    pkgName: 'web_mcp_app',
    buildId: 'test',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    apiBasePath: '/api',
  );
  final File file = File(p.join(root.path, 'lib', 'dartvel_client', 'web_mcp.g.dart'));
  expect(file.existsSync(), isTrue, reason: 'written for every project, empty or not');
  return file.readAsStringSync();
}

void main() {
  test('each AI-tool backend function is a WebMCP tool calling its client function', () async {
    final String out = await _webMcpFor('''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction(aiTool: DVAITool(description: 'Find products by name'))
Future<List<String>> _findProducts(String searchText, int limit) async => <String>[];

@DVAIHidden()
@DVBackendFunction(aiTool: DVAITool(description: 'Hidden'))
Future<String> _rotateSecret() async => 'hidden';

@DVBackendFunction()
Future<String> _notATool() async => 'plain';
''');
    expect(out, contains("import 'functions.g.dart' as client;"));
    expect(out, contains('void registerDartvelWebMcpTools()'));
    expect(out, contains("name: 'findProducts'"));
    expect(out, contains("description: 'Find products by name'"));
    expect(out, contains("'searchText': <String, Object?>{'type': 'string'}"));
    expect(out, contains("'limit': <String, Object?>{'type': 'integer'}"));
    expect(out, contains("'required': <String>['searchText', 'limit']"));
    // The client function the app calls, with named arguments as it takes them.
    expect(out, contains("client.findProducts(searchText: _dvWebToolArg(input, 'searchText', 'String') as String, "
        "limit: _dvWebToolArg(input, 'limit', 'int') as int)"));
    expect(out, isNot(contains('rotateSecret')), reason: '@DVAIHidden wins');
    expect(out, isNot(contains('notATool')), reason: 'not an AI tool');
  });

  // The server passes its own request, so the client function has no
  // `request` parameter, and a tool that handed one over called a parameter
  // that does not exist.
  test('a tool does not pass the client what the server injects', () async {
    final String out = await _webMcpFor('''
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_shelf/dartvel_shelf.dart';

@DVBackendFunction(aiTool: DVAITool(description: 'Look a room up'))
Future<int> _lookUp(DVContext context, Request request, String room) async => room.length;
''');
    expect(out, contains("name: 'lookUp'"));
    expect(out, contains("room: _dvWebToolArg(input, 'room', 'String') as String"));
    expect(out, isNot(contains('request')));
  });

  test('a project with no AI tools registers none, and says so', () async {
    final String out = await _webMcpFor('''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> _hello() async => 'hi';
''');
    expect(out, contains('void registerDartvelWebMcpTools() {}'));
    expect(out, isNot(contains('DVWebMcpTool(')));
  });

  test('the web runtime registers them as it registers the browser bindings', () async {
    final Directory root = await Directory.systemTemp.createTemp('dartvel_web_mcp_runtime_');
    addTearDown(() => root.deleteSync(recursive: true));
    Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'pages')).createSync(recursive: true);
    File(p.join(root.path, 'lib', 'pages', 'index.dart')).writeAsStringSync('''
import 'package:flutter/widgets.dart';
import '../dartvel_client/dartvel_client.dart';
@DVPage()
Widget _indexPage(BuildContext context) => const DVText('Home');
''');
    await ClientGenerator.generate(
      root: root.path, pagesDir: 'lib/pages', pkgName: 'web_mcp_app', buildId: 'test',
      backendHost: '127.0.0.1', backendPort: 3000, devBackendHost: 'http://localhost:3000',
      prodBackendHost: 'https://api.example.test', apiBasePath: '/api', envFiles: const <String>[],
      seoSiteName: 'A', seoTitle: 'A', seoDesc: 'A', seoImage: '', seoTwitter: '',
      defaultTransition: 'fade', durationMs: 200, curve: 'easeInOut', normalizeTrailing: true,
      notFoundRedirect: '', plugins: const <String>[], ota: false, dv: YamlMap.wrap(<String, Object?>{}),
    );
    final String runtime =
        File(p.join(root.path, 'lib', 'dartvel_client', 'dartvel_runtime.dart')).readAsStringSync();
    expect(runtime, contains("import 'web_mcp.g.dart' show registerDartvelWebMcpTools;"));
    final int web = runtime.indexOf('DVWebBindings.register();');
    expect(web, isNot(-1));
    expect(runtime.indexOf('registerDartvelWebMcpTools();', web), greaterThan(web));
  });

  // A mounted module's functions are members of its DV.Modules.<id>Functions
  // class in the application's client, so its tools call them there: a
  // top-level name may be another module's function, or nothing at all.
  test(
    "a mounted module's tool calls its function through the module's class",
    () async {
      final Directory root = await Directory.systemTemp.createTemp(
        'dartvel_web_mcp_module_',
      );
      addTearDown(() => root.deleteSync(recursive: true));
      void write(String relative, String content) =>
          File(p.join(root.path, relative))
            ..parent.createSync(recursive: true)
            ..writeAsStringSync(content);
      write('pubspec.yaml', '''
name: web_mcp_app
dartvel:
  modules:
    rooms:
      source: { path: modules/rooms }
      mount: /
      deployment: embedded
''');
      Directory(p.join(root.path, '.dart_tool')).createSync();
      Directory(p.join(root.path, 'lib', 'dartvel_client'))
          .createSync(recursive: true);
      write('modules/rooms/pubspec.yaml', '''
name: hotel_rooms
dartvel:
  module:
    id: rooms
    version: 1.0.0
''');
      write('modules/rooms/lib/backend/functions/rooms/free.get.dart', '''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction(aiTool: DVAITool(description: 'Free rooms on a night'))
Future<int> _free(String night) async => night.length;
''');
      await BackendGenerator.generate(
        root: root.path,
        backendDir: 'lib/backend',
        pkgName: 'web_mcp_app',
        buildId: 'test',
        backendHost: '127.0.0.1',
        backendPort: 3000,
        apiBasePath: '/api',
      );
      final String out = File(
        p.join(root.path, 'lib', 'dartvel_client', 'web_mcp.g.dart'),
      ).readAsStringSync();
      expect(out, contains('const client.RoomsModuleFunctions().free('));
      final String functions = File(
        p.join(root.path, 'lib', 'dartvel_client', 'functions.g.dart'),
      ).readAsStringSync();
      expect(functions, contains('class RoomsModuleFunctions {'));
    },
  );
}
