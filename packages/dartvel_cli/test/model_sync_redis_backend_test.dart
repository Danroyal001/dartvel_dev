// `dartvel.sync: driver: redis` on a real generated server.
//
// The core tests prove the carrier against Redis. This proves what only the
// generated server decides: that the block reaches the process, that a change
// published in one generated server is delivered to a watcher in a second,
// separate one, and that a server told to share its changes and given no
// Redis does not start sharing nothing.
@Timeout(Duration(minutes: 12))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../dartvel_core/test/support/local_redis.dart';

const String _probe = r'''
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dartvel_core/framework.dart' show DVModelSync, DVModelChange, DVModelChangeKind;

import '../.dart_tool/dartvel_backend_routes.g.dart' as gen;

class Note {
  const Note(this.id);
  final String id;
}

Future<void> main(List<String> args) async {
  DVModelSync.registerCodec<Note>(
    name: 'Note',
    encode: (Note n) => <String, Object?>{'id': n.id},
    decode: (Map<String, Object?> json) => Note(json['id']! as String),
  );
  final dynamic handle;
  try {
    handle = await gen.startBackend(host: '127.0.0.1', port: 0);
  } on Object catch (error) {
    stdout.writeln('PROBE ${jsonEncode(<String, Object?>{'startError': '$error'})}');
    exit(0);
  }
  final Map<String, Object?> out = <String, Object?>{};
  try {
    if (args.first == 'watch') {
      final List<String> heard = <String>[];
      DVModelSync.changes<Note>(allTenants: true)
          .listen((DVModelChange<Note> c) => heard.add(c.model.id));
      stdout.writeln('READY');
      // Until the change it expects arrives (a publishing server takes a while
      // to start), then a moment more to catch a second delivery.
      final DateTime giveUp = DateTime.now().add(Duration(seconds: int.parse(args[1])));
      while (!heard.contains(args[2]) && DateTime.now().isBefore(giveUp)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await Future<void>.delayed(const Duration(milliseconds: 800));
      out['heard'] = heard;
    } else {
      await DVModelSync.publish<Note>(Note(args[1]), kind: DVModelChangeKind.created);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      out['published'] = args[1];
    }
  } finally {
    await handle.stop();
  }
  stdout.writeln('PROBE ${jsonEncode(out)}');
  exit(0);
}
''';

Future<String> packagesDirectory() async {
  final Uri cli = (await Isolate.resolvePackageUri(
    Uri.parse('package:dartvel_cli/src/generators/routes_generator.dart'),
  ))!;
  return p.dirname(p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))));
}

void main() {
  late Directory project;
  late LocalRedis redis;
  tearDownAll(() => redis.stop());

  Map<String, Object?> probeLine(String stdoutText, ProcessResult? result) {
    final String? line = const LineSplitter()
        .convert(stdoutText)
        .where((String l) => l.startsWith('PROBE '))
        .firstOrNull;
    if (line == null) fail('the probe did not run:\n$stdoutText\n${result?.stderr}');
    return jsonDecode(line.substring('PROBE '.length)) as Map<String, Object?>;
  }

  setUpAll(() async {
    redis = (await LocalRedis.start())!;
    final String packages = await packagesDirectory();
    project = Directory.systemTemp.createTempSync('dv_sync_redis_');
    addTearDown(() => project.deleteSync(recursive: true));
    void write(String relative, String content) {
      File(p.join(project.path, relative))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(content);
    }

    write('pubspec.yaml', '''
name: sync_probe
publish_to: none
environment:
  sdk: ^3.13.0
dependencies:
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
  dartvel_shelf:
    path: ${p.join(packages, 'dartvel_shelf')}
dartvel:
  backendHost: 127.0.0.1
  seo:
    siteName: Probe
  sync:
    driver: redis
    url: \${REDIS_URL}
    prefix: "probe:"
''');
    write('pubspec_overrides.yaml', '''
dependency_overrides:
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
  dartvel_shelf:
    path: ${p.join(packages, 'dartvel_shelf')}
''');
    write('lib/backend/functions/ping.get.dart', '''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> _ping() async => 'pong';
''');
    write('bin/probe.dart', _probe);
    final String cliPackage = p.join(packages, 'dartvel_cli');
    final ProcessResult generated = await Process.run(
      Platform.resolvedExecutable,
      <String>[
        '--packages=${p.join(cliPackage, '.dart_tool', 'package_config.json')}',
        p.join(cliPackage, 'bin', 'routes.dart'),
      ],
      workingDirectory: project.path,
    );
    if (generated.exitCode != 0) {
      throw StateError('dartvel routes failed:\n${generated.stdout}\n${generated.stderr}');
    }
    final ProcessResult resolved = await Process.run(
        Platform.resolvedExecutable, <String>['pub', 'get'],
        workingDirectory: project.path);
    if (resolved.exitCode != 0) throw StateError('dart pub get failed:\n${resolved.stderr}');
  });

  test('a change published in one generated server reaches a watcher in another',
      () async {
    final Map<String, String> environment = <String, String>{'REDIS_URL': redis.url};
    final Process watcher = await Process.start(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart', 'watch', '400', 'n42'],
      workingDirectory: project.path,
      environment: environment,
    );
    final Completer<void> ready = Completer<void>();
    final StringBuffer watcherOut = StringBuffer();
    watcher.stdout.transform(utf8.decoder).listen((String chunk) {
      watcherOut.write(chunk);
      if (chunk.contains('READY') && !ready.isCompleted) ready.complete();
    });
    watcher.stderr.drain<void>();
    await ready.future.timeout(const Duration(minutes: 4));

    final ProcessResult publisher = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart', 'publish', 'n42'],
      workingDirectory: project.path,
      environment: environment,
    ).timeout(const Duration(minutes: 4));
    expect(probeLine('${publisher.stdout}', publisher)['published'], 'n42');

    await watcher.exitCode.timeout(const Duration(minutes: 2));
    expect(probeLine('$watcherOut', null)['heard'], <Object?>['n42'],
        reason: 'once: not missed, and not twice');
  });

  test('told to share changes and given no Redis, the process does not start',
      () async {
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart', 'watch', '1', 'none'],
      workingDirectory: project.path,
    ).timeout(const Duration(minutes: 4));
    expect(probeLine('${result.stdout}', result)['startError'],
        allOf(contains('DV-SYNC-004'), contains('REDIS_URL')));
  });
}
