// The application's generated client for backend functions, mounted modules
// included, compiled rather than read.
//
// Each of these failed only at the end of a web build, twenty minutes in,
// inside a generated file the developer never wrote:
//
//  * a function taking the request the server injects (`Request request`)
//    generated a client function that asked the caller for it and sent it;
//  * a type reached through a server-only library's `export` was named in
//    the client and imported from nowhere: "'Done' isn't a type";
//  * two mounted modules each with a `_list` function generated two
//    top-level `list` functions in one file: "'list' is already declared".
//
// So the generated project is resolved and analysed, and a caller written
// against the generated API has to compile.
@Timeout(Duration(minutes: 10))
library;

import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<String> packagesDirectory() async {
  final Uri cli = (await Isolate.resolvePackageUri(
    Uri.parse('package:dartvel_cli/src/generators/routes_generator.dart'),
  ))!;
  return p.dirname(
    p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))),
  );
}

/// A module of the application: its package name, its id and its files
/// under `lib/`, by path.
typedef ProbeModule = ({String package, String id, Map<String, String> lib});

/// Writes an application named `probe_app` mounting [modules] at `/`, with
/// [lib] as its own files under `lib/`.
Directory writeProject(
  String packages, {
  Map<String, String> lib = const <String, String>{},
  List<ProbeModule> modules = const <ProbeModule>[],
  Map<String, Map<String, String>> plainPackages =
      const <String, Map<String, String>>{},
}) {
  final Directory project = Directory.systemTemp.createTempSync(
    'dv_module_client_',
  );
  void write(String relative, String content) {
    File(p.join(project.path, relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  String dependencies(Iterable<String> names, String prefix) =>
      names.map((String name) => '  $name:\n    path: $prefix$name\n').join();
  final String overrides =
      '''
dependency_overrides:
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
  dartvel_shelf:
    path: ${p.join(packages, 'dartvel_shelf')}
''';

  write(
    'pubspec.yaml',
    '''
name: probe_app
publish_to: none
environment:
  sdk: ^3.13.0
dependencies:
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
  dartvel_shelf:
    path: ${p.join(packages, 'dartvel_shelf')}
${dependencies(modules.map((ProbeModule m) => m.package), 'modules/')}${dependencies(plainPackages.keys, 'packages/')}dartvel:
  backendHost: 127.0.0.1
${modules.isEmpty ? '' : '  modules:\n'}${modules.map((ProbeModule m) => '    ${m.id}:\n      source: { path: modules/${m.package} }\n      mount: /\n      deployment: embedded\n').join()}''',
  );
  write('pubspec_overrides.yaml', overrides);
  lib.forEach((String path, String source) => write('lib/$path', source));
  for (final ProbeModule module in modules) {
    write('modules/${module.package}/pubspec.yaml', '''
name: ${module.package}
publish_to: none
environment:
  sdk: ^3.13.0
dependencies:
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
${dependencies(plainPackages.keys, '../../packages/')}dartvel:
  module:
    id: ${module.id}
    version: 1.0.0
''');
    module.lib.forEach(
      (String path, String source) =>
          write('modules/${module.package}/lib/$path', source),
    );
  }
  plainPackages.forEach((String name, Map<String, String> files) {
    write('packages/$name/pubspec.yaml', '''
name: $name
publish_to: none
environment:
  sdk: ^3.13.0
''');
    files.forEach(
      (String path, String source) => write('packages/$name/lib/$path', source),
    );
  });
  return project;
}

/// Resolves [project], generates its client and backend, and analyses the
/// generated functions.g.dart together with [check], a library that calls
/// the generated API. Returns the analyser's report; empty when clean.
Future<String> analyseClient(Directory project, String check) async {
  final ProcessResult resolved = await Process.run(
    Platform.resolvedExecutable,
    <String>['pub', 'get'],
    workingDirectory: project.path,
  );
  if (resolved.exitCode != 0) {
    throw StateError('dart pub get failed:\n${resolved.stderr}');
  }
  // The whole generator, as `dartvel routes` runs it: functions.g.dart
  // imports the runtime the client generator writes.
  final String cli = p.join(await packagesDirectory(), 'dartvel_cli');
  final ProcessResult generated = await Process.run(
    Platform.resolvedExecutable,
    <String>[
      '--packages=${p.join(cli, '.dart_tool', 'package_config.json')}',
      p.join(cli, 'bin', 'routes.dart'),
    ],
    workingDirectory: project.path,
  );
  if (generated.exitCode != 0) {
    throw StateError(
      'dartvel routes failed:\n${generated.stdout}\n${generated.stderr}',
    );
  }
  File(p.join(project.path, 'lib', 'check.dart')).writeAsStringSync(check);
  final ProcessResult analysed = await Process.run(
    Platform.resolvedExecutable,
    <String>[
      'analyze',
      '--no-fatal-warnings',
      'lib/dartvel_client/functions.g.dart',
      'lib/check.dart',
    ],
    workingDirectory: project.path,
  );
  final String report = '${analysed.stdout}\n${analysed.stderr}';
  return report
      .split('\n')
      .where((String line) => line.trim().startsWith('error'))
      .join('\n');
}

String functionsOf(Directory project) =>
    File(p.join(project.path, 'lib', 'dartvel_client', 'functions.g.dart'))
        .readAsStringSync();

void main() {
  late String packages;
  final List<Directory> made = <Directory>[];

  setUpAll(() async {
    packages = await packagesDirectory();
  });

  tearDownAll(() {
    for (final Directory project in made) {
      if (project.existsSync()) project.deleteSync(recursive: true);
    }
  });

  Directory project({
    Map<String, String> lib = const <String, String>{},
    List<ProbeModule> modules = const <ProbeModule>[],
    Map<String, Map<String, String>> plainPackages =
        const <String, Map<String, String>>{},
  }) {
    final Directory written = writeProject(
      packages,
      lib: lib,
      modules: modules,
      plainPackages: plainPackages,
    );
    made.add(written);
    return written;
  }

  group('parameters the server injects', () {
    const String book = '''
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_shelf/dartvel_shelf.dart';

@DVBackendFunction()
Future<int> _book(DVContext context, Request request, Map<String, Object?> booking) async =>
    booking.length + request.url.path.length;
''';

    test('are not asked of the client, and the call compiles', () async {
      final Directory app = project(
        lib: <String, String>{'backend/functions/book.post.dart': book},
      );
      final String errors = await analyseClient(app, '''
import 'dartvel_client/functions.g.dart';

Future<int> call() => book(booking: <String, Object?>{'room': 4});
''');
      expect(errors, isEmpty);
      final String client = functionsOf(app);
      // Not sent either: the server answers with its own request, and a
      // client that sends "request" is sending a value nobody reads.
      expect(client, isNot(contains("qq['request']")));
      expect(client, isNot(contains("fb['request']")));
    });
  });

  // hotel-dv: every feature returns hotel_core's `Done`, and imports only
  // `package:hotel_core/server.dart`, which exports `shared/views.dart`.
  test('a type reached through a server library\'s export compiles in the '
      'client, imported from the file that declares it', () async {
    final Directory app = project(
      lib: <String, String>{
        'backend/functions/checkout.post.dart': '''
import 'package:dartvel_core/dartvel.dart';
import 'package:hotel_core/server.dart';

@DVBackendFunction()
Future<Done> _checkout(String room) async => serverDone(room);
''',
      },
      plainPackages: <String, Map<String, String>>{
        'hotel_core': <String, String>{
          'shared/views.dart': '''
class Done {
  const Done(this.message);
  final String message;
}
''',
          'server.dart': '''
import 'dart:io';

import 'shared/views.dart';

export 'shared/views.dart';

Done serverDone(String room) => Done('\${Platform.localHostname} \$room');
''',
        },
      },
    );
    final String errors = await analyseClient(app, '''
import 'package:hotel_core/shared/views.dart';

import 'dartvel_client/functions.g.dart';

Future<Done> call() =>
    checkout(room: '4', fromJson: (Object? json) => Done('\$json'));
''');
    expect(errors, isEmpty);
    final String client = functionsOf(app);
    expect(client, contains("import 'package:hotel_core/shared/views.dart';"));
    // Never the server library itself, which a browser cannot compile.
    expect(client, isNot(contains('package:hotel_core/server.dart')));
  });
}
