// The .dv language server against the real Dart analysis server: an editor's
// requests about .dv positions are answered through the source map, and the
// analysis server's diagnostics on the generated Dart land on .dv lines.
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:io';

import 'package:dartvel_cli/src/dv/lsp_bridge.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _main = '''
import 'greeting.dart'

data class User(String name)

void main() {
  final user = User('Ada')
  print(greet(user.name))
  int broken = 'x'
}
''';

void main() {
  late Directory root;
  late Process server;
  late DvLspBridge bridge;
  final fromBridge = StreamController<LspMessage>.broadcast();
  final seen = <LspMessage>[];
  var nextId = 1;

  Future<LspMessage> request(String method, Map<String, Object?> params) {
    final id = nextId++;
    final answer = fromBridge.stream.firstWhere((m) => m['id'] == id);
    bridge.fromClient({
      'jsonrpc': '2.0',
      'id': id,
      'method': method,
      'params': params,
    });
    return answer.timeout(const Duration(seconds: 60));
  }

  void notify(String method, Map<String, Object?> params) =>
      bridge.fromClient({'jsonrpc': '2.0', 'method': method, 'params': params});

  String uriOf(String relative) =>
      Uri.file(p.join(root.path, relative)).toString();

  Map<String, Object?> at(int line, int character) => {
    'textDocument': {'uri': uriOf('lib/main.dv')},
    'position': {'line': line, 'character': character},
  };

  setUpAll(() async {
    root = Directory.systemTemp.createTempSync('dv_lsp_');
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
      "name: dv_lsp\nenvironment:\n  sdk: '>=3.14.0 <4.0.0'\n",
    );
    File(p.join(root.path, 'lib', 'greeting.dart'))
      ..createSync(recursive: true)
      ..writeAsStringSync(
        "// Greetings.\nString greet(String name) => 'Hi \$name';\n",
      );
    final get = await Process.run(Platform.resolvedExecutable, [
      'pub',
      'get',
      '--offline',
    ], workingDirectory: root.path);
    expect(get.exitCode, 0, reason: '${get.stderr}');

    server = await Process.start(Platform.resolvedExecutable, [
      'language-server',
      '--protocol=lsp',
    ]);
    bridge = DvLspBridge(
      toClient: (message) {
        seen.add(message);
        fromBridge.add(message);
      },
      toServer: (message) => writeLspMessage(server.stdin, message),
    );
    readLspMessages(server.stdout).listen(bridge.fromServer);

    final init = await request('initialize', {
      'processId': pid,
      'rootUri': Uri.directory(root.path).toString(),
      'capabilities': <String, Object?>{},
    });
    expect(init['result'], isA<Map<String, Object?>>());
    notify('initialized', {});
    notify('textDocument/didOpen', {
      'textDocument': {
        'uri': uriOf('lib/main.dv'),
        'languageId': 'dv',
        'version': 1,
        'text': _main,
      },
    });
  });

  tearDownAll(() async {
    server.kill();
    await fromBridge.close();
    root.deleteSync(recursive: true);
  });

  test('a type error in the Dart is reported on its .dv line', () async {
    Map<String, Object?>? error;
    bool hasError(LspMessage m) {
      if (m['method'] != 'textDocument/publishDiagnostics') return false;
      final params = m['params']! as Map;
      if (params['uri'] != uriOf('lib/main.dv')) return false;
      for (final d in params['diagnostics']! as List) {
        if ((d as Map)['severity'] == 1) {
          error = d.cast<String, Object?>();
          return true;
        }
      }
      return false;
    }

    if (!seen.any(hasError)) {
      await fromBridge.stream
          .firstWhere(hasError)
          .timeout(const Duration(seconds: 60));
    }
    final range = error!['range']! as Map;
    expect((range['start']! as Map)['line'], 7);
    expect((range['start']! as Map)['character'], 15);
    // Never the generated .dart file itself.
    expect(
      seen.where(
        (m) =>
            m['method'] == 'textDocument/publishDiagnostics' &&
            ((m['params']! as Map)['uri'] as String).endsWith('main.dart'),
      ),
      isEmpty,
    );
  });

  test('hover on a .dv position shows the Dart declaration', () async {
    final hover = await request('textDocument/hover', at(6, 9));
    expect('${hover['result']}', contains('greet(String name)'));
    final range = (hover['result']! as Map)['range']! as Map;
    expect((range['start']! as Map)['line'], 6);
  });

  test('go to definition of a hand-written Dart function', () async {
    final answer = await request('textDocument/definition', at(6, 9));
    final location = (answer['result']! as List).single as Map;
    final uri = (location['targetUri'] ?? location['uri'])! as String;
    expect(uri, endsWith('greeting.dart'));
  });

  test('go to definition of a .dv declaration lands in the .dv file', () async {
    final answer = await request('textDocument/definition', at(5, 16));
    final location = (answer['result']! as List).single as Map;
    final uri = (location['targetUri'] ?? location['uri'])! as String;
    expect(uri, uriOf('lib/main.dv'));
    final range =
        (location['targetSelectionRange'] ?? location['range'])! as Map;
    expect((range['start']! as Map)['line'], 2);
  });

  test('completion after a dot offers the data class members', () async {
    final answer = await request('textDocument/completion', at(6, 19));
    final result = answer['result'];
    final items = (result is Map ? result['items'] : result)! as List;
    final labels = [for (final item in items) (item as Map)['label']];
    expect(labels, contains('name'));
    expect(labels.any((l) => '$l'.startsWith('copyWith')), isTrue);
  });
}
