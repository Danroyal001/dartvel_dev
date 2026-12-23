import 'dart:io';
import 'dart:convert';

import 'package:dartvel_cli/src/upgrade/project_upgrade.dart';
import 'package:dartvel_cli/src/upgrade/release_metadata.dart';
import 'package:dartvel_cli/src/upgrade/upgrade_plan.dart';
import 'package:dartvel_cli/src/commands/upgrade_command.dart';
import 'package:dartvel_cli/src/update/self_update.dart';
import 'package:dartvel_core/dartvel.dart' show DVTransactionRunner;
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  const release = DVProjectRelease(
    version: '0.12.0',
    generator: '1.4.6',
    dart: '3.13.0',
    flutter: '3.47.0',
  );
  const original = '''# keep this comment
name: shop
environment:
  sdk: ">=3.10.0 <4.0.0" # keep floor comment
  flutter: '>=3.30.0'
dependencies:
  flutter:
    sdk: flutter
  dartvel_core: ^0.11.1 # keep dependency comment
  dartvel_flutter:
    version: ^0.11.1
  dartvel_shelf:
    git: https://example.test/repo
dev_dependencies:
  dartvel_cli: ^0.11.1
  dartvel_dev: any
  dartvel_generator: ^1.4.4
dependency_overrides:
  dartvel_core:
    path: ../core
''';
  setUp(() {
    root = Directory.systemTemp.createTempSync('dv-project-upgrade-');
    File('${root.path}/pubspec.yaml').writeAsStringSync(original);
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('plans caret constraints and floors, preserves source overrides and comments', () {
    final plan = dvProjectUpgradePlan(root.path, release);
    expect(
      plan.pubspec,
      contains('dartvel_core: ^0.12.0 # keep dependency comment'),
    );
    expect(plan.pubspec, contains('version: ^0.12.0'));
    expect(plan.pubspec, contains('dartvel_dev: ^0.12.0'));
    expect(plan.pubspec, contains('dartvel_generator: ^1.4.6'));
    expect(plan.pubspec, contains('">=3.13.0 <4.0.0" # keep floor comment'));
    expect(plan.pubspec, contains('git: https://example.test/repo'));
    expect(plan.pubspec, contains('path: ../core'));
    expect(plan.reports.join('\n'), contains('override'));
    expect(File('${root.path}/pubspec.yaml').readAsStringSync(), original);
  });

  test('discovers parents and skips unrelated projects', () {
    final child = Directory('${root.path}/lib/pages')
      ..createSync(recursive: true);
    expect(dvFindUpgradeProject(child.path), root.path);
    File('${root.path}/pubspec.yaml').writeAsStringSync('name: plain\n');
    expect(dvFindUpgradeProject(child.path), isNull);
    File('${root.path}/pubspec.yaml')
        .writeAsStringSync('name: configured\ndartvel: {}\n');
    expect(dvFindUpgradeProject(child.path), root.path);
  });

  for (final failure in ['pub', 'routes']) {
    test(
      '$failure failure restores project and CLI in one transaction',
      () async {
        File('${root.path}/pubspec.lock').writeAsStringSync('old lock');
        Directory('${root.path}/lib/dartvel_client')
            .createSync(recursive: true);
        File('${root.path}/lib/dartvel_client/client.dart')
            .writeAsStringSync('old client');
        final cli = File(
          '${root.path}/${Platform.isWindows ? 'dartvel.exe' : 'dartvel'}',
        )..writeAsStringSync('old CLI');
        const bytes = [1, 2, 3];
        await expectLater(
          dvUpgradeExecutable(
            current: cli,
            runningVersion: '0.11.1',
            os: Platform.operatingSystem,
            arch: 'x64',
            currentPath: root.path,
            home: root.path,
            fetchManifest: () async => {
              'version': '0.12.0',
              'assets': {
                dvAssetName(os: Platform.operatingSystem, arch: 'x64'): {
                  'url': 'test',
                  'sha256': sha256.convert(bytes).toString(),
                },
              },
            },
            download: (_) async => bytes,
            projectUpgrade: (context, installed, version) =>
                dvApplyProjectUpgrade(
                  context,
                  root.path,
                  release,
                  executable: installed.path,
                  out: (_) {},
                  run: (exe, args, at) async {
                    File('$at/pubspec.lock').writeAsStringSync('new lock');
                    File('$at/lib/dartvel_client/client.dart')
                        .writeAsStringSync('new client');
                    File('$at/lib/dartvel_client/new.dart')
                        .writeAsStringSync('new');
                    if (args.first == (failure == 'pub' ? 'pub' : 'routes')) {
                      return 1;
                    }
                    return 0;
                  },
                ),
          ),
          throwsStateError,
        );
        expect(cli.readAsStringSync(), 'old CLI');
        expect(File('${root.path}/pubspec.yaml').readAsStringSync(), original);
        expect(
          File('${root.path}/pubspec.lock').readAsStringSync(),
          'old lock',
        );
        expect(
          File('${root.path}/lib/dartvel_client/client.dart')
              .readAsStringSync(),
          'old client',
        );
        expect(
          File('${root.path}/lib/dartvel_client/new.dart').existsSync(),
          isFalse,
        );
      },
    );
  }

  test(
    'success uses Flutter pub get then the installed CLI for routes',
    () async {
      final calls = <String>[];
      await DVTransactionRunner().call<void>(
        (context) => dvApplyProjectUpgrade(
          context,
          root.path,
          release,
          executable: '/new/dartvel',
          out: (_) {},
          run: (exe, args, at) async {
            calls.add('$exe ${args.join(' ')}');
            return 0;
          },
        ),
        isolated: true,
      );
      expect(calls, ['flutter pub get', '/new/dartvel routes']);
    },
  );
  test(
    'a newer project constraint is blocked rather than silently downgraded',
    () {
      File('${root.path}/pubspec.yaml').writeAsStringSync(
        'name: shop\ndependencies:\n  dartvel_core: ^0.13.0\n',
      );
      expect(() => dvProjectUpgradePlan(root.path, release), throwsStateError);
    },
  );

  test('caret SDK keeps its upper bound while raising the minimum', () {
    File('${root.path}/pubspec.yaml').writeAsStringSync(
      'name: shop\nenvironment:\n  sdk: ^3.10.0\ndartvel: {}\n',
    );
    expect(
      dvProjectUpgradePlan(root.path, release).pubspec,
      contains('>=3.13.0 <4.0.0'),
    );
  });

  test(
    'legacy manifest reads generator and floors from the release tag',
    () async {
      final urls = <String>[];
      final metadata = await dvReadProjectRelease(
        {'version': '0.12.0'},
        fetch: (url) async {
          urls.add(url);
          if (url.endsWith('sdk_floor.dart')) {
            return "const String dvFlutterFloor = '3.48.0';";
          }
          if (url.contains('dartvel_generator')) return 'version: 1.5.0\n';
          if (url.contains('dartvel_flutter')) {
            return 'version: 0.12.0\nenvironment:\n  sdk: ">=3.14.0 <4.0.0"\n';
          }
          return 'version: 0.12.0\nenvironment:\n  sdk: ">=3.14.0 <4.0.0"\n';
        },
      );
      expect(metadata.generator, '1.5.0');
      expect(metadata.dart, '3.14.0');
      expect(metadata.flutter, '3.48.0');
      expect(urls.every((url) => url.contains('/v0.12.0/')), isTrue);
    },
  );

  test(
    'latest-release plan reports precisely the write planner edits',
    () async {
      final output = <String>[];
      final before = File('${root.path}/pubspec.yaml').readAsStringSync();
      final code = await dvRunUpgrade(
        root.path,
        plan: true,
        release: release,
        out: output.add,
        probe: () async =>
            const DVToolchainVersions(dart: '3.13.0', flutter: '3.47.0'),
      );
      expect(code, 0);
      for (final report in dvProjectUpgradePlan(root.path, release).reports) {
        expect(output.join('\n'), contains(report));
      }
      expect(output.join('\n'), contains('0.12.0'));
      expect(File('${root.path}/pubspec.yaml').readAsStringSync(), before);
    },
  );

  test('outside a project CLI upgrade produces no project output', () async {
    File('${root.path}/pubspec.yaml').deleteSync();
    var called = false;
    final output = <String>[];
    expect(
      await dvRunUpgrade(
        root.path,
        plan: false,
        out: output.add,
        selfUpgrade: () async {
          called = true;
        },
      ),
      0,
    );
    expect(called, isTrue);
    expect(output, isEmpty);
  });
  test(
    'release manifest carries the actual generator version and SDK floors',
    () async {
      var repository = Directory.current.absolute;
      while (!File('${repository.path}/tool/ci/release_manifest.dart')
          .existsSync()) {
        if (repository.parent.path == repository.path) {
          throw StateError('Could not locate the release manifest tool.');
        }
        repository = repository.parent;
      }
      final script = '${repository.path}/tool/ci/release_manifest.dart';
      void write(String name, String text) {
        final file = File('${root.path}/$name');
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(text);
      }

      write('dist/SHA256SUMS', '${'a' * 64}  dartvel-linux-amd64\n');
      write(
        'packages/dartvel_cli/pubspec.yaml',
        'version: 0.12.0\nenvironment:\n  sdk: ">=3.14.0 <4.0.0"\n',
      );
      write('packages/dartvel_generator/pubspec.yaml', 'version: 1.5.0\n');
      write(
        'packages/dartvel_cli/lib/src/build/sdk_floor.dart',
        "const String dvFlutterFloor = '3.48.0';\n",
      );
      final result = await Process.run(Platform.resolvedExecutable, [
        script,
        '0.12.0',
      ], workingDirectory: root.path);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final manifest =
          jsonDecode(result.stdout as String) as Map<String, dynamic>;
      expect(manifest['project'], {
        'version': '0.12.0',
        'generator': '1.5.0',
        'dart': '3.14.0',
        'flutter': '3.48.0',
      });
    },
  );
  test(
    'new-release SDK errors name the selected release, not the old CLI',
    () async {
      final plan = await dvPlanUpgrade(
        root.path,
        release: const DVProjectRelease(
          version: '0.12.0',
          generator: '1.4.6',
          dart: '3.14.0',
          flutter: '3.48.0',
        ),
        probe: () async =>
            const DVToolchainVersions(dart: '3.13.0', flutter: '3.47.0'),
      );
      expect(plan.blocked, isTrue);
      expect(plan.render(), contains('3.14.0 Dartvel 0.12.0'));
      expect(plan.render(), contains('3.48.0 Dartvel 0.12.0'));
    },
  );
}
