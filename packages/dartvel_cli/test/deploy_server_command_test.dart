// `dartvel deploy --dev` and `dartvel deploy --provider server`: the build
// each one asks for, the target each one deploys to, and the combinations
// refused before anything is built.
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_cli/src/build/build_changes.dart';
import 'package:dartvel_cli/src/commands/deploy_command.dart';
import 'package:dartvel_cli/src/deploy/server_deploy.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  late List<List<String>> builds;
  late List<({DVServerDeployTarget target, String binary, DVBuildChangesReport? changes})> deploys;
  late int buildExit;
  late bool deployOk;
  late List<({DVServerDeployTarget target, String? to})> rollbacks;

  setUp(() {
    exitCode = 0;
    root = Directory.systemTemp.createTempSync('dv_deploy_server_');
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('''
name: shop
dartvel:
  deploy:
    server:
      root: /srv/shop
      url: https://shop.example
''');
    builds = <List<String>>[];
    deploys = <({DVServerDeployTarget target, String binary, DVBuildChangesReport? changes})>[];
    buildExit = 0;
    deployOk = true;
    rollbacks = <({DVServerDeployTarget target, String? to})>[];
    addTearDown(() {
      exitCode = 0;
      root.deleteSync(recursive: true);
    });
  });

  Future<void> run(List<String> args) => (CommandRunner<void>('dartvel', 'test')
        ..addCommand(DeployCommand(
          root: root.path,
          out: (_) {},
          buildRun: (List<String> arguments) async {
            builds.add(arguments);
            if (buildExit == 0) {
              final bool dev = arguments.contains('development');
              dvWriteBuildChanges(File(p.join(root.path, 'build', dvBuildChangesFile)),
                  stages: const <String, DVStageReport>{},
                  routes: const DVRouteChanges(changed: <String>['/'], unchanged: 0, all: false),
                  profile: dev ? 'development' : 'release');
              File(p.join(root.path, 'build', 'server')).writeAsStringSync(dev ? 'dev binary' : 'release binary');
            }
            return buildExit;
          },
          serverDeploy: (DVServerDeployTarget target, File binary, DVBuildChangesReport? changes) async {
            deploys.add((target: target, binary: binary.path, changes: changes));
            return DVServerDeployResult(ok: deployOk, problem: deployOk ? null : 'down');
          },
          serverRollback: (DVServerDeployTarget target, String? to) async {
            rollbacks.add((target: target, to: to));
            return DVServerDeployResult(ok: deployOk, rolledBack: deployOk, problem: deployOk ? null : 'refused');
          },
        )))
      .run(args);

  test('--dev makes a development web-server build and deploys it to the development server', () async {
    await run(<String>['deploy', '--dev']);
    expect(exitCode, 0);
    expect(builds, <List<String>>[
      <String>['build', 'web-server', '--profile', 'development'],
    ]);
    expect(deploys, hasLength(1));
    expect(deploys.single.target.name, 'dev');
    expect(deploys.single.target.root, p.join(root.path, '.dartvel', 'dev-deploy'));
    expect(deploys.single.binary, p.join(root.path, 'build', 'server'));
    expect(deploys.single.changes!.profile, 'development');
  });

  test('--provider server makes a release build and deploys it to dartvel.deploy.server', () async {
    await run(<String>['deploy', '--provider', 'server']);
    expect(exitCode, 0);
    expect(builds.single, <String>['build', 'web-server']);
    expect(deploys.single.target.root, '/srv/shop');
    expect(deploys.single.changes!.routes!.changed, <String>['/']);
  });

  test('--no-build deploys the binary already built', () async {
    Directory(p.join(root.path, 'build')).createSync();
    File(p.join(root.path, 'build', 'server')).writeAsStringSync('built earlier');
    await run(<String>['deploy', '--dev', '--no-build']);
    expect(builds, isEmpty);
    expect(deploys, hasLength(1));
  });

  test('a failed build deploys nothing; a failed deploy fails the command', () async {
    buildExit = 3;
    await run(<String>['deploy', '--dev']);
    expect(exitCode, 3);
    expect(deploys, isEmpty);
    buildExit = 0;
    deployOk = false;
    exitCode = 0;
    await run(<String>['deploy', '--dev']);
    expect(exitCode, 1);
  });

  test('a configuration it cannot read stops it before the build', () async {
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('name: shop\n');
    await run(<String>['deploy', '--provider', 'server']);
    expect(exitCode, 64);
    expect(builds, isEmpty, reason: 'dartvel.deploy.server.root is missing');
  });

  for (final List<String> args in <List<String>>[
    <String>['deploy', '--dev', '--provider', 'vercel'],
    <String>['deploy', '--dev', '--target', 'web'],
    <String>['deploy', '--dev', '--store', 'play'],
    <String>['deploy', '--dev', '--functions'],
    <String>['deploy', '--dev', '--preview'],
    <String>['deploy', '--watch'],
    <String>['deploy', '--watch', '--provider', 'vercel'],
    <String>['deploy', '--provider', 'server', '--target', 'web'],
  ]) {
    test('refuses ${args.skip(1).join(' ')}', () async {
      await expectLater(run(args), throwsA(isA<UsageException>()));
      expect(builds, isEmpty);
      expect(deploys, isEmpty);
    });
  }

  group('--rollback', () {
    test('switches the server back to the previous release, building nothing', () async {
      await run(<String>['deploy', '--provider', 'server', '--rollback']);
      expect(exitCode, 0);
      expect(builds, isEmpty, reason: 'a rollback restores a release already on the host');
      expect(deploys, isEmpty);
      expect(rollbacks.single.target.root, '/srv/shop');
      expect(rollbacks.single.to, isNull);
    });

    test('--to names the release to go back to', () async {
      await run(<String>['deploy', '--provider', 'server', '--rollback', '--to', '20261228090000000']);
      expect(exitCode, 0);
      expect(rollbacks.single.to, '20261228090000000');
    });

    test('a refused rollback fails the command', () async {
      deployOk = false;
      await run(<String>['deploy', '--provider', 'server', '--rollback']);
      expect(exitCode, 1);
    });

    test('is refused without a server to roll back, and --to is refused without --rollback', () async {
      await expectLater(run(<String>['deploy', '--rollback']), throwsA(isA<UsageException>()));
      await expectLater(
          run(<String>['deploy', '--provider', 'server', '--to', 'x']), throwsA(isA<UsageException>()));
      await expectLater(
          run(<String>['deploy', '--provider', 'server', '--rollback', '--watch']), throwsA(isA<UsageException>()));
      expect(rollbacks, isEmpty);
    });
  });
}
