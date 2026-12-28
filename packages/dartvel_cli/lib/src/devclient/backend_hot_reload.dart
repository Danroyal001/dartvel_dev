/// Hot reload for the backend `dartvel dev` runs.
///
/// The backend is a separate Dart process, and restarting it meant `dart
/// run` compiling the whole generated backend and the framework again: tens
/// of seconds per save. It runs on the JIT VM, which can reload changed
/// libraries in place through its service protocol (`reloadSources`): the
/// VM's own incremental compiler recompiles only what changed, and the next
/// request runs the new code, in the same process on the same port.
///
/// What a reload cannot do is run startup again, and the generated route
/// table is built at startup. So a change reloads only when the route table,
/// the boot and the set of backend functions are unchanged -- a function
/// body, or a helper it imports. Anything else, and any reload the VM
/// refuses, restarts the backend as before.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// The `dart run` flags that start the backend with its service protocol on
/// loopback, on a free port, so it can be reloaded.
const List<String> dvBackendVmServiceFlags = <String>[
  '--enable-vm-service=0/127.0.0.1',
  '--no-serve-devtools',
];

/// The service's WebSocket address in a line a Dart process prints when its
/// service starts, or null when [line] is not that line.
Uri? dvVmServiceWebSocket(String line) {
  final RegExpMatch? match =
      RegExp(r'Dart VM service is listening on (http://[^\s]+)').firstMatch(line);
  if (match == null) return null;
  final Uri http = Uri.parse(match.group(1)!);
  final String path = http.path.endsWith('/') ? http.path : '${http.path}/';
  return http.replace(scheme: 'ws', path: '${path}ws');
}

/// The content digest of each generated backend file in [root]'s
/// `.dart_tool` (`dartvel_backend*.g.dart`, the server entries), by name.
Map<String, String> dvGeneratedBackendDigests(String root) {
  final Directory tool = Directory(p.join(root, '.dart_tool'));
  if (!tool.existsSync()) return const <String, String>{};
  return <String, String>{
    for (final FileSystemEntity entity in tool.listSync())
      if (entity is File &&
          entity.path.endsWith('.dart') &&
          p.basename(entity.path).startsWith('dartvel_'))
        p.basename(entity.path): sha256.convert(entity.readAsBytesSync()).toString(),
  };
}

/// Whether going from the generated backend [before] to [after] can be hot
/// reloaded: the same files, and only backend function bodies
/// (`dartvel_backend_fn<n>.g.dart`) differ.
bool dvBackendChangeReloads(Map<String, String> before, Map<String, String> after) {
  if (before.length != after.length) return false;
  final RegExp function = RegExp(r'^dartvel_backend_fn\d+\.g\.dart$');
  for (final MapEntry<String, String> file in after.entries) {
    final String? old = before[file.key];
    if (old == null) return false;
    if (old != file.value && !function.hasMatch(file.key)) return false;
  }
  return true;
}

/// What a reload did.
final class DVBackendReload {
  const DVBackendReload(this.ok, this.message);

  final bool ok;
  final String message;
}

/// Reloads every isolate of the Dart process whose service is at [ws].
Future<DVBackendReload> dvHotReloadBackend(Uri ws, {Duration timeout = const Duration(seconds: 60)}) async {
  final WebSocket socket;
  try {
    socket = await WebSocket.connect(ws.toString()).timeout(timeout);
  } on Object catch (error) {
    return DVBackendReload(false, 'the backend\'s VM service did not answer ($error)');
  }
  int next = 0;
  final Map<String, Completer<Map<String, Object?>>> waiting = <String, Completer<Map<String, Object?>>>{};
  final StreamSubscription<Object?> listening = socket.listen((Object? message) {
    final Object? decoded = message is String ? jsonDecode(message) : null;
    if (decoded is! Map) return;
    final Completer<Map<String, Object?>>? reply = waiting.remove('${decoded['id']}');
    reply?.complete(decoded.cast<String, Object?>());
  });
  Future<Map<String, Object?>> call(String method, [Map<String, Object?> params = const <String, Object?>{}]) {
    final String id = '${next++}';
    final Completer<Map<String, Object?>> reply = waiting[id] = Completer<Map<String, Object?>>();
    socket.add(jsonEncode(<String, Object?>{'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params}));
    return reply.future.timeout(timeout);
  }

  try {
    final Map<String, Object?> vm = await call('getVM');
    final Object? isolates = (vm['result'] as Map?)?['isolates'];
    if (isolates is! List || isolates.isEmpty) return const DVBackendReload(false, 'the backend has no isolates');
    for (final Object? isolate in isolates) {
      final Object? id = isolate is Map ? isolate['id'] : null;
      if (id is! String) continue;
      final Map<String, Object?> reply = await call('reloadSources', <String, Object?>{'isolateId': id});
      final Object? result = reply['result'];
      if (result is! Map || result['success'] != true) {
        final Object? notices = result is Map ? result['notices'] : reply['error'];
        return DVBackendReload(false, 'the VM refused the reload: ${jsonEncode(notices)}');
      }
    }
    return const DVBackendReload(true, 'reloaded');
  } on Object catch (error) {
    return DVBackendReload(false, 'the reload did not finish ($error)');
  } finally {
    await listening.cancel();
    await socket.close();
  }
}
