/// The `.dv` language server: Dart's own analysis server, seen through the
/// source maps.
///
/// An editor talks to this bridge about `.dv` files. For each open `.dv`
/// file the bridge lowers the text in memory and hands the Dart to the
/// analysis server as an unsaved file in place of the generated `.dart` file.
/// Requests about a `.dv` position (hover, go to definition, completion,
/// references, signature help, highlights) are moved to the Dart position,
/// answered by the analysis server, and moved back. Diagnostics on the Dart
/// come back as diagnostics on the `.dv` lines, together with the `.dv`
/// compiler's own. It is the approach Vue's and Svelte's editor tools take
/// over TypeScript.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'lowering.dart';
import 'project.dart';
import 'source_map.dart';
import 'union_check.dart';

typedef LspMessage = Map<String, Object?>;

/// Line starts of a text, for LSP positions (UTF-16 code units, which is
/// what Dart strings index by).
final class _Lines {
  _Lines(String text) : starts = [0] {
    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) == 0x0A) starts.add(i + 1);
    }
    length = text.length;
  }
  final List<int> starts;
  late final int length;

  int offset(Object? position) {
    final map = position! as Map;
    final line = (map['line']! as num).toInt();
    final character = (map['character']! as num).toInt();
    if (line >= starts.length) return length;
    return (starts[line] + character).clamp(0, length);
  }

  Map<String, int> position(int offset) {
    var low = 0;
    var high = starts.length - 1;
    while (low < high) {
      final middle = (low + high + 1) >> 1;
      if (starts[middle] <= offset) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return {'line': low, 'character': offset - starts[low]};
  }
}

/// One `.dv` file as the bridge knows it: its text and its lowering.
final class _Document {
  _Document(this.dvPath, this.text, this.map, this.dart, this.diagnostics)
    : dvLines = _Lines(text),
      dartLines = _Lines(dart);
  final String dvPath;
  final String text;
  final DvSourceMap map;
  final String dart;
  final List<DvDiagnostic> diagnostics;
  final _Lines dvLines;
  final _Lines dartLines;
  var version = 0;

  /// The analysis server's latest diagnostics on the Dart, already mapped.
  List<Object?> mappedServerDiagnostics = const [];

  Map<String, Object?> toDartPosition(Object? dvPosition) {
    final offset = dvLines.offset(dvPosition);
    final out = map.toOutput(offset) ?? _nearestOutput(offset);
    return dartLines.position(out);
  }

  int _nearestOutput(int dvOffset) {
    for (var probe = dvOffset; probe >= 0; probe--) {
      final out = map.toOutput(probe);
      if (out != null) return out;
    }
    return 0;
  }

  Map<String, Object?> toDvRange(Object? dartRange) {
    final range = dartRange! as Map;
    final start = map.toSource(dartLines.offset(range['start']));
    var end = map.toSource(dartLines.offset(range['end']));
    if (end < start) end = start;
    return {'start': dvLines.position(start), 'end': dvLines.position(end)};
  }

  bool rangeIsGenerated(Object? dartRange) {
    final range = dartRange! as Map;
    return !map.isCopied(dartLines.offset(range['start']));
  }
}

String _uriToPath(String uri) => Uri.parse(uri).toFilePath();
String _pathToUri(String path) => Uri.file(path).toString();

/// The bridge, at the level of messages: tests drive it directly.
final class DvLspBridge {
  DvLspBridge({
    required this.toClient,
    required this.toServer,
    this.checkUnions = true,
  });

  final void Function(LspMessage message) toClient;
  final void Function(LspMessage message) toServer;

  /// Whether to run the union checker (it resolves the project, so tests of
  /// the plumbing can switch it off).
  final bool checkUnions;

  String? _root;
  final _documents = <String, _Document>{}; // by .dv path
  final _pending = <Object, void Function(LspMessage response)>{};
  final _timers = <String, Timer>{};

  // -- from the editor -----------------------------------------------------

  Future<void> fromClient(LspMessage message) async {
    final method = message['method'] as String?;
    final params = message['params'] as Map<String, Object?>?;
    final id = message['id'];

    if (method == null) {
      toServer(message); // a response to a server request
      return;
    }
    switch (method) {
      case 'initialize':
        final rootUri = params?['rootUri'] as String?;
        if (rootUri != null) _root = _uriToPath(rootUri);
        final folders = params?['workspaceFolders'] as List?;
        if (_root == null && folders != null && folders.isNotEmpty) {
          _root = _uriToPath((folders.first as Map)['uri'] as String);
        }
        _pending[id!] = (response) {
          final result = response['result'] as Map<String, Object?>?;
          final capabilities = result?['capabilities'] as Map<String, Object?>?;
          if (capabilities != null) {
            // The bridge takes whole documents from the editor.
            capabilities['textDocumentSync'] = {
              'openClose': true,
              'change': 1,
              'save': {'includeText': false},
            };
            // What the bridge does not map is not offered.
            for (final unsupported in const [
              'renameProvider',
              'documentFormattingProvider',
              'documentRangeFormattingProvider',
              'documentOnTypeFormattingProvider',
              'codeActionProvider',
              'semanticTokensProvider',
              'foldingRangeProvider',
              'inlayHintProvider',
              'codeLensProvider',
              'callHierarchyProvider',
              'typeHierarchyProvider',
              'selectionRangeProvider',
              'documentLinkProvider',
              'colorProvider',
              'documentSymbolProvider',
              'workspaceSymbolProvider',
              'executeCommandProvider',
            ]) {
              capabilities.remove(unsupported);
            }
          }
          toClient(response);
        };
        toServer(message);
      case 'textDocument/didOpen':
        final document = params!['textDocument']! as Map;
        final uri = document['uri']! as String;
        if (!uri.endsWith('.dv')) return;
        await _update(_uriToPath(uri), document['text']! as String, open: true);
      case 'textDocument/didChange':
        final uri = (params!['textDocument']! as Map)['uri']! as String;
        if (!uri.endsWith('.dv')) return;
        final changes = params['contentChanges']! as List;
        if (changes.isEmpty) return;
        final text = (changes.last as Map)['text']! as String;
        await _update(_uriToPath(uri), text, open: false);
      case 'textDocument/didClose':
        final uri = (params!['textDocument']! as Map)['uri']! as String;
        if (!uri.endsWith('.dv')) return;
        final path = _uriToPath(uri);
        _documents.remove(path);
        _timers.remove(path)?.cancel();
        toServer({
          'jsonrpc': '2.0',
          'method': 'textDocument/didClose',
          'params': {
            'textDocument': {'uri': _pathToUri(dvDartPathFor(path))},
          },
        });
        toClient(_publish(uri, const []));
      case 'textDocument/didSave':
        final root = _root;
        if (root != null) {
          final result = await buildDvProject(root);
          _publishProjectErrors(result);
        }
      case 'textDocument/hover' ||
          'textDocument/definition' ||
          'textDocument/typeDefinition' ||
          'textDocument/implementation' ||
          'textDocument/declaration' ||
          'textDocument/references' ||
          'textDocument/completion' ||
          'textDocument/signatureHelp' ||
          'textDocument/documentHighlight':
        _forwardPositioned(message, method, params!);
      default:
        final uri = (params?['textDocument'] as Map?)?['uri'] as String?;
        if (uri != null && uri.endsWith('.dv')) {
          if (id != null) {
            toClient({'jsonrpc': '2.0', 'id': id, 'result': null});
          }
          return;
        }
        toServer(message);
    }
  }

  Future<void> _update(String path, String text, {required bool open}) async {
    final lowered = lowerDv(text, path: path, unions: _projectUnions(path));
    final previous = _documents[path];
    final document = _Document(
      path,
      text,
      lowered.map,
      lowered.dart,
      lowered.diagnostics,
    )..version = (previous?.version ?? 0) + 1;
    _documents[path] = document;
    final needsCheck =
        checkUnions &&
        _root != null &&
        (lowered.unions.isNotEmpty || _projectUnions(path).isNotEmpty);
    if (!needsCheck) {
      _send(document, open: previous == null);
      _publishFor(document);
      return;
    }
    // Unions: the checker adds the `_` arms Dart needs, so the server sees
    // the checked Dart, a moment after typing stops.
    if (previous == null) _send(document, open: true);
    _timers.remove(path)?.cancel();
    _timers[path] = Timer(
      Duration(milliseconds: previous == null ? 0 : 400),
      () => _check(path),
    );
  }

  Map<String, List<String>> _projectUnions(String path) {
    final root = _root;
    if (root == null) return const {};
    final unions = <String, List<String>>{};
    for (final file in findDvFiles(root)) {
      if (file == path) continue;
      final open = _documents[file];
      try {
        unions.addAll(
          declaredUnions(open?.text ?? File(file).readAsStringSync()),
        );
      } on FileSystemException {
        continue;
      }
    }
    return unions;
  }

  Future<void> _check(String path) async {
    final root = _root;
    final current = _documents[path];
    if (root == null || current == null) return;
    final result = await lowerDvProject(
      root,
      overrides: {path: current.text},
      only: [path],
    );
    if (!identical(_documents[path], current)) return; // typed again
    final file = result.files.where((f) => f.dvPath == path).firstOrNull;
    if (file == null) return;
    final checked = _Document(path, current.text, file.map, file.dart, [
      for (final d in result.diagnostics.where((d) => d.path == path))
        DvDiagnostic(
          code: d.code,
          message: d.message,
          offset: d.offset,
          length: d.length,
          line: d.line,
          column: d.column,
          severity: d.severity,
        ),
    ])..version = current.version;
    _documents[path] = checked;
    _send(checked, open: false);
    _publishFor(checked);
  }

  void _send(_Document document, {required bool open}) {
    final uri = _pathToUri(dvDartPathFor(document.dvPath));
    if (open) {
      toServer({
        'jsonrpc': '2.0',
        'method': 'textDocument/didOpen',
        'params': {
          'textDocument': {
            'uri': uri,
            'languageId': 'dart',
            'version': document.version,
            'text': document.dart,
          },
        },
      });
    } else {
      toServer({
        'jsonrpc': '2.0',
        'method': 'textDocument/didChange',
        'params': {
          'textDocument': {'uri': uri, 'version': document.version},
          'contentChanges': [
            {'text': document.dart},
          ],
        },
      });
    }
  }

  void _forwardPositioned(
    LspMessage message,
    String method,
    Map<String, Object?> params,
  ) {
    final uri = (params['textDocument']! as Map)['uri']! as String;
    final id = message['id'];
    if (!uri.endsWith('.dv')) {
      toServer(message);
      return;
    }
    final document = _documents[_uriToPath(uri)];
    if (document == null) {
      if (id != null) toClient({'jsonrpc': '2.0', 'id': id, 'result': null});
      return;
    }
    final forwarded = {
      ...message,
      'params': {
        ...params,
        'textDocument': {'uri': _pathToUri(dvDartPathFor(document.dvPath))},
        'position': document.toDartPosition(params['position']),
      },
    };
    if (id != null) {
      _pending[id] = (response) {
        toClient({
          ...response,
          'result': _mapResult(method, response['result'], document),
        });
      };
    }
    toServer(forwarded);
  }

  // -- from the analysis server --------------------------------------------

  void fromServer(LspMessage message) {
    final method = message['method'] as String?;
    if (method == null) {
      final handler = _pending.remove(message['id']);
      if (handler != null) {
        handler(message);
      } else {
        toClient(message);
      }
      return;
    }
    if (method == 'textDocument/publishDiagnostics') {
      final params = message['params']! as Map<String, Object?>;
      final uri = params['uri']! as String;
      final path = _uriToPath(uri);
      final document = _documents[p.setExtension(path, '.dv')];
      // Only the generated files of open .dv documents: the editor's Dart
      // extension reports every other Dart file already.
      if (document == null || !path.endsWith('.dart')) return;
      document.mappedServerDiagnostics = [
        for (final diagnostic in params['diagnostics']! as List)
          ?_mapDiagnostic(diagnostic as Map<String, Object?>, document),
      ];
      _publishFor(document);
      return;
    }
    toClient(message);
  }

  Map<String, Object?>? _mapDiagnostic(
    Map<String, Object?> diagnostic,
    _Document document,
  ) {
    final range = diagnostic['range'];
    final severity = (diagnostic['severity'] as num?)?.toInt() ?? 1;
    // Style hints on code the compiler wrote are noise; errors never are.
    if (severity > 1 && document.rangeIsGenerated(range)) return null;
    return {
      ...diagnostic,
      'range': document.toDvRange(range),
      'relatedInformation': null,
    };
  }

  void _publishFor(_Document document) {
    final own = [
      for (final d in document.diagnostics)
        {
          'range': {
            'start': document.dvLines.position(d.offset),
            'end': document.dvLines.position(d.offset + d.length),
          },
          'severity': d.severity == DvSeverity.error ? 1 : 2,
          'code': d.code,
          'source': 'dv',
          'message': d.message,
        },
    ];
    toClient(
      _publish(_pathToUri(document.dvPath), [
        ...own,
        ...document.mappedServerDiagnostics,
      ]),
    );
  }

  void _publishProjectErrors(DvProjectResult result) {
    for (final document in _documents.values) {
      _publishFor(document);
    }
  }

  LspMessage _publish(String uri, List<Object?> diagnostics) => {
    'jsonrpc': '2.0',
    'method': 'textDocument/publishDiagnostics',
    'params': {'uri': uri, 'diagnostics': diagnostics},
  };

  // -- mapping results back ------------------------------------------------

  Object? _mapResult(String method, Object? result, _Document document) {
    if (result == null) return null;
    switch (method) {
      case 'textDocument/hover':
        final hover = Map<String, Object?>.of(result as Map<String, Object?>);
        if (hover['range'] != null) {
          hover['range'] = document.toDvRange(hover['range']);
        }
        return hover;
      case 'textDocument/documentHighlight':
        return [
          for (final highlight in result as List)
            {
              ...highlight as Map<String, Object?>,
              'range': document.toDvRange(highlight['range']),
            },
        ];
      case 'textDocument/completion':
        final items = result is Map ? result['items'] as List : result as List;
        final mapped = [
          for (final item in items) _mapCompletion(item as Map, document),
        ];
        return result is Map
            ? {...result.cast<String, Object?>(), 'items': mapped}
            : mapped;
      case 'textDocument/signatureHelp':
        return result;
      default: // locations
        if (result is List) {
          return [for (final location in result) _mapLocation(location)];
        }
        return _mapLocation(result);
    }
  }

  Map<String, Object?> _mapCompletion(Map item, _Document document) {
    final mapped = Map<String, Object?>.of(item.cast<String, Object?>());
    final edit = mapped['textEdit'] as Map?;
    if (edit != null) {
      final copy = Map<String, Object?>.of(edit.cast<String, Object?>());
      for (final key in const ['range', 'insert', 'replace']) {
        if (copy[key] != null) copy[key] = document.toDvRange(copy[key]);
      }
      mapped['textEdit'] = copy;
    }
    final extra = mapped['additionalTextEdits'] as List?;
    if (extra != null) {
      mapped['additionalTextEdits'] = [
        for (final e in extra)
          {
            ...(e as Map).cast<String, Object?>(),
            'range': document.toDvRange(e['range']),
          },
      ];
    }
    return mapped;
  }

  /// A `Location` or `LocationLink` in a generated file moved to its `.dv`
  /// file; anything else unchanged.
  Object? _mapLocation(Object? location) {
    if (location is! Map) return location;
    final isLink = location.containsKey('targetUri');
    final uri = (isLink ? location['targetUri'] : location['uri']) as String?;
    if (uri == null || !uri.endsWith('.dart')) return location;
    final document = _documentForDart(_uriToPath(uri));
    if (document == null) return location;
    final dvUri = _pathToUri(document.dvPath);
    if (isLink) {
      return {
        ...location.cast<String, Object?>(),
        'targetUri': dvUri,
        'targetRange': document.toDvRange(location['targetRange']),
        'targetSelectionRange': document.toDvRange(
          location['targetSelectionRange'],
        ),
      };
    }
    return {
      ...location.cast<String, Object?>(),
      'uri': dvUri,
      'range': document.toDvRange(location['range']),
    };
  }

  /// The `.dv` document behind a generated `.dart` file: open in the editor,
  /// or lowered from disk.
  _Document? _documentForDart(String dartPath) {
    final dvPath = p.setExtension(dartPath, '.dv');
    final open = _documents[dvPath];
    if (open != null) return open;
    final dvFile = File(dvPath);
    final dartFile = File(dartPath);
    if (!dvFile.existsSync() || !dartFile.existsSync()) return null;
    final dart = dartFile.readAsStringSync();
    if (!dart.startsWith(dvHeader(dvPath))) return null;
    final lowered = lowerDv(dvFile.readAsStringSync(), path: dvPath);
    return _Document(
      dvPath,
      lowered.source,
      lowered.map,
      lowered.dart,
      const [],
    );
  }
}

// ---------------------------------------------------------------------------
// The wire: LSP's Content-Length framing over byte streams.

/// Splits an LSP byte stream into messages.
Stream<LspMessage> readLspMessages(Stream<List<int>> input) async* {
  final buffer = <int>[];
  await for (final chunk in input) {
    buffer.addAll(chunk);
    while (true) {
      final headerEnd = _indexOf(buffer, const [13, 10, 13, 10]);
      if (headerEnd < 0) break;
      final header = ascii.decode(buffer.sublist(0, headerEnd));
      final match = RegExp(
        r'Content-Length:\s*(\d+)',
        caseSensitive: false,
      ).firstMatch(header);
      if (match == null) {
        buffer.removeRange(0, headerEnd + 4);
        continue;
      }
      final length = int.parse(match.group(1)!);
      final start = headerEnd + 4;
      if (buffer.length < start + length) break;
      final body = utf8.decode(buffer.sublist(start, start + length));
      buffer.removeRange(0, start + length);
      yield (jsonDecode(body) as Map).cast<String, Object?>();
    }
  }
}

int _indexOf(List<int> data, List<int> pattern) {
  for (var i = 0; i + pattern.length <= data.length; i++) {
    var found = true;
    for (var j = 0; j < pattern.length; j++) {
      if (data[i + j] != pattern[j]) {
        found = false;
        break;
      }
    }
    if (found) return i;
  }
  return -1;
}

void writeLspMessage(IOSink sink, LspMessage message) {
  final body = utf8.encode(jsonEncode(message));
  sink
    ..add(ascii.encode('Content-Length: ${body.length}\r\n\r\n'))
    ..add(body);
}

/// `dartvel dv lsp`: the bridge between the editor (stdin/stdout) and a
/// `dart language-server` it starts.
Future<int> runDvLanguageServer() async {
  final sdk = dvDartSdkPath();
  final dart = sdk == null
      ? 'dart'
      : p.join(sdk, 'bin', Platform.isWindows ? 'dart.exe' : 'dart');
  final server = await Process.start(dart, [
    'language-server',
    '--protocol=lsp',
    '--client-id=dartvel.dv',
  ]);
  server.stderr.listen(stderr.add);
  late final DvLspBridge bridge;
  bridge = DvLspBridge(
    toClient: (message) => writeLspMessage(stdout, message),
    toServer: (message) => writeLspMessage(server.stdin, message),
  );
  final done = Completer<int>();
  readLspMessages(server.stdout).listen(
    bridge.fromServer,
    onDone: () {
      if (!done.isCompleted) done.complete(0);
    },
  );
  // Messages from the editor are handled one at a time, in order.
  var queue = Future<void>.value();
  readLspMessages(stdin).listen(
    (message) {
      queue = queue.then((_) => bridge.fromClient(message));
      if (message['method'] == 'exit') {
        queue.then((_) async {
          await server.stdin.flush();
          await Future<void>.delayed(const Duration(milliseconds: 200));
          server.kill();
          if (!done.isCompleted) done.complete(0);
        });
      }
    },
    onDone: () {
      server.kill();
      if (!done.isCompleted) done.complete(0);
    },
  );
  final code = await done.future;
  await stdout.flush();
  return code;
}
