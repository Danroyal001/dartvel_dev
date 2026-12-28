// `dartvel dev`: a backend function edit is hot reloaded into the running
// backend in about a second instead of restarting it (`dart run` compiles the
// whole backend again on every restart). A change to what the generated
// route table serves still restarts: the table is built at startup.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/devclient/backend_hot_reload.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('which backend changes reload in place', () {
    const Map<String, String> before = <String, String>{
      'dartvel_backend_routes.g.dart': 'r1',
      'dartvel_backend_boot.g.dart': 'b1',
      'dartvel_backend_fn0.g.dart': 'f0',
      'dartvel_backend_fn1.g.dart': 'f1',
    };

    test('a function body, or nothing generated (a helper it imports)', () {
      expect(dvBackendChangeReloads(before, <String, String>{...before, 'dartvel_backend_fn1.g.dart': 'f1b'}), isTrue);
      expect(dvBackendChangeReloads(before, before), isTrue);
    });

    test('not the route table, the boot, a function added or removed', () {
      expect(dvBackendChangeReloads(before, <String, String>{...before, 'dartvel_backend_routes.g.dart': 'r2'}), isFalse);
      expect(dvBackendChangeReloads(before, <String, String>{...before, 'dartvel_backend_boot.g.dart': 'b2'}), isFalse);
      expect(dvBackendChangeReloads(before, <String, String>{...before, 'dartvel_backend_fn2.g.dart': 'f2'}), isFalse);
      expect(dvBackendChangeReloads(before, Map<String, String>.of(before)..remove('dartvel_backend_fn1.g.dart')),
          isFalse);
    });

    test('the generated backend files of a project, by content', () {
      final Directory root = Directory.systemTemp.createTempSync('dv_reload_files_');
      addTearDown(() => root.deleteSync(recursive: true));
      File(p.join(root.path, '.dart_tool', 'dartvel_backend_fn0.g.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync('a');
      File(p.join(root.path, '.dart_tool', 'dartvel_server.dart')).writeAsStringSync('s');
      File(p.join(root.path, '.dart_tool', 'other.txt')).writeAsStringSync('x');
      expect(dvGeneratedBackendDigests(root.path).keys, unorderedEquals(<String>['dartvel_backend_fn0.g.dart', 'dartvel_server.dart']));
    });
  });

  test('reads the VM service address a dart process prints', () {
    expect(dvVmServiceWebSocket('The Dart VM service is listening on http://127.0.0.1:41235/xYz12_ab=/'),
        Uri.parse('ws://127.0.0.1:41235/xYz12_ab=/ws'));
    expect(dvVmServiceWebSocket('[backend] The Dart VM service is listening on http://127.0.0.1:8181/'),
        Uri.parse('ws://127.0.0.1:8181/ws'));
    expect(dvVmServiceWebSocket('listening on port 8080'), isNull);
  });

  test('a running Dart server answers with the edited function after a reload, without restarting', () async {
    final Directory root = Directory.systemTemp.createTempSync('dv_reload_live_');
    addTearDown(() => root.deleteSync(recursive: true));
    final File function = File(p.join(root.path, 'fn.dart'))..writeAsStringSync("String answer() => 'one';\n");
    final File server = File(p.join(root.path, 'server.dart'))
      ..writeAsStringSync('''
import 'dart:io';
import 'fn.dart';
Future<void> main() async {
  final HttpServer http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  print('PORT \${http.port} PID \$pid');
  await for (final HttpRequest request in http) {
    request.response
      ..write(answer())
      ..close();
  }
}
''');
    final Process process = await Process.start(
        Platform.resolvedExecutable, <String>[...dvBackendVmServiceFlags, server.path],
        workingDirectory: root.path);
    addTearDown(process.kill);
    final Completer<Uri> service = Completer<Uri>();
    final Completer<int> port = Completer<int>();
    void read(String line) {
      final Uri? ws = dvVmServiceWebSocket(line);
      if (ws != null && !service.isCompleted) service.complete(ws);
      final RegExpMatch? match = RegExp(r'^PORT (\d+)').firstMatch(line);
      if (match != null && !port.isCompleted) port.complete(int.parse(match.group(1)!));
    }

    process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen(read);
    process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen(read);
    final Uri ws = await service.future.timeout(const Duration(seconds: 60));
    final int at = await port.future.timeout(const Duration(seconds: 60));
    Future<String> ask() async {
      final HttpClient client = HttpClient();
      try {
        final HttpClientResponse response = await (await client.get('127.0.0.1', at, '/')).close();
        return await response.transform(utf8.decoder).join();
      } finally {
        client.close();
      }
    }

    expect(await ask(), 'one');
    function.writeAsStringSync("String answer() => 'two';\n");
    final DVBackendReload result = await dvHotReloadBackend(ws);
    expect(result.ok, isTrue, reason: result.message);
    expect(await ask(), 'two', reason: 'the same process, same port, new code');

    // A reload the VM refuses is reported, so dev restarts instead.
    function.writeAsStringSync('String answer( => ;\n');
    final DVBackendReload broken = await dvHotReloadBackend(ws);
    expect(broken.ok, isFalse);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
