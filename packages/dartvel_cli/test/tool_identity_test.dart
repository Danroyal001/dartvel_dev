// The name of the code the build is running, for caches whose values that
// code computes. A version number does not name it: a checkout of Dartvel
// changes the code under one version all day.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:dartvel_cli/src/build/tool_identity.dart';
import 'package:test/test.dart';

void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('tool_identity'));
  tearDown(() => directory.deleteSync(recursive: true));

  test('a compiled CLI (a dart run snapshot or an executable) is named by its bytes', () {
    final File snapshot = File('${directory.path}/dartvel.dart-3.13.4.snapshot')..writeAsBytesSync(<int>[1, 2, 3]);
    final String? first = dvToolIdentityOf(script: snapshot.uri);
    expect(first, sha256.convert(<int>[1, 2, 3]).toString());

    snapshot.writeAsBytesSync(<int>[1, 2, 4]);
    expect(dvToolIdentityOf(script: snapshot.uri), isNot(first),
        reason: 'recompiled code is other code');

    final File exe = File('${directory.path}/dartvel')..writeAsBytesSync(<int>[9, 9]);
    expect(dvToolIdentityOf(script: exe.uri), sha256.convert(<int>[9, 9]).toString());
  });

  test('code run from its sources has no name: its caches are off', () {
    final File source = File('${directory.path}/dartvel.dart')..writeAsStringSync('void main() {}');
    expect(dvToolIdentityOf(script: source.uri), isNull);
    expect(dvToolIdentityOf(script: Uri.parse('data:application/dart;base64,AA==')), isNull);
    expect(dvToolIdentityOf(script: Uri.file('${directory.path}/gone.snapshot')), isNull);
  });

  // `dart run` rewrites its snapshot on the next run after a source change,
  // and the rewrite is not the same bytes as the first compile: a cache keyed
  // on the snapshot missed on every second build of dartvel.dev. The sources
  // the CLI is compiled from name it steadily: every package it depends on,
  // by content where it is a path dependency (it changes under one version)
  // and by its pinned root where it is hosted.
  group('from the package graph', () {
    late File config;
    late Directory cli;
    late Directory core;
    late Directory app;
    setUp(() {
      cli = Directory('${directory.path}/packages/dartvel_cli/lib')..createSync(recursive: true);
      core = Directory('${directory.path}/packages/dartvel_core/lib')..createSync(recursive: true);
      app = Directory('${directory.path}/app/lib')..createSync(recursive: true);
      File('${cli.path}/cli.dart').writeAsStringSync('// cli');
      File('${core.path}/core.dart').writeAsStringSync('// core');
      File('${app.path}/main.dart').writeAsStringSync('// app');
      final Directory tool = Directory('${directory.path}/app/.dart_tool')..createSync(recursive: true);
      config = File('${tool.path}/package_config.json')
        ..writeAsStringSync(jsonEncode(<String, Object?>{
          'configVersion': 2,
          'packages': <Object?>[
            <String, Object?>{'name': 'app', 'rootUri': '../'},
            <String, Object?>{'name': 'dartvel_cli', 'rootUri': '../../packages/dartvel_cli'},
            <String, Object?>{'name': 'dartvel_core', 'rootUri': '../../packages/dartvel_core'},
            <String, Object?>{'name': 'yaml', 'rootUri': 'file:///home/someone/.pub-cache/hosted/pub.dev/yaml-3.1.2'},
          ],
        }));
      File('${tool.path}/package_graph.json').writeAsStringSync(jsonEncode(<String, Object?>{
        'roots': <String>['app'],
        'packages': <Object?>[
          <String, Object?>{'name': 'app', 'dependencies': <String>['dartvel_core'], 'devDependencies': <String>['dartvel_cli']},
          <String, Object?>{'name': 'dartvel_cli', 'dependencies': <String>['dartvel_core', 'yaml']},
          <String, Object?>{'name': 'dartvel_core', 'dependencies': <String>[]},
          <String, Object?>{'name': 'yaml', 'dependencies': <String>[]},
        ],
      }));
    });

    String? identity() =>
        dvToolIdentityOf(script: Uri.file('${directory.path}/gone.snapshot'), packageConfig: config.uri.toString());

    test('is the same for the same sources, whatever the snapshot', () {
      final String? first = identity();
      expect(first, isNotNull);
      expect(identity(), first);
      final File snapshot = File('${directory.path}/dartvel.snapshot')..writeAsBytesSync(<int>[1]);
      expect(dvToolIdentityOf(script: snapshot.uri, packageConfig: config.uri.toString()), first);
    });

    test('changes with the code of the CLI or of a path package it depends on, not with the app', () {
      final String? first = identity();
      File('${app.path}/main.dart').writeAsStringSync('// app, edited');
      expect(identity(), first, reason: "the app's own code is not the CLI's");
      File('${core.path}/core.dart').writeAsStringSync('// core, edited');
      final String? second = identity();
      expect(second, isNot(first));
      File('${cli.path}/new.dart').writeAsStringSync('// a new file');
      expect(identity(), isNot(second));
    });

    test('changes with the version of a hosted package', () {
      final String? first = identity();
      config.writeAsStringSync(config.readAsStringSync().replaceFirst('yaml-3.1.2', 'yaml-3.1.3'));
      expect(identity(), isNot(first));
    });
  });
}
