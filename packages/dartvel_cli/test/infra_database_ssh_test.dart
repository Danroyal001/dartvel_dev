// The database server on a provisioned host, and provisioning the machine
// the command runs on.
//
// The quiet failures: the role's password placed on a command line (which
// `ps` shows) or in a script; a script that is not valid shell and so fails
// only on a real host; a role created and never reported, so every run
// recreates it; a local provision that still demands ssh and a known_hosts
// file; and a DATABASE_URL on this host that installs nothing.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/commands/infra_command.dart';
import 'package:dartvel_cli/src/infra/ssh_host.dart';
import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:test/test.dart';

const String password = r"it's-a-\secret-$(reboot)-`id`";
final String pgUrl =
    'postgres://shop:${Uri.encodeComponent(password)}@localhost/shop';
final String mariaUrl =
    'mysql://shop:${Uri.encodeComponent(password)}@127.0.0.1/shop';
const String hostKey =
    'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ3w6s0R7p0mYtq2i6bqH6pX1bq9sQyZ4l8m2m6yJ0a1';

DVInfraDesiredState desired(String adapter, {String user = 'root'}) =>
    dvInfraDesiredState(
      DVInfraManifest.fromConfig(<Object?, Object?>{
        'production': <Object?, Object?>{
          'hosts': <Object?>['app-1.example.com'],
          'ssh': <Object?, Object?>{'user': user},
          'proxy': <Object?, Object?>{'adapter': 'caddy'},
          'database': <Object?, Object?>{'adapter': adapter, 'server': 'install'},
        },
      })['production']!,
      appName: 'shop',
      backendPort: 8080,
      secretNames: const <String>{'DATABASE_URL'},
      databaseHost: 'localhost',
    );

class Call {
  Call(this.executable, this.arguments, this.stdin);
  final String executable;
  final List<String> arguments;
  final List<int>? stdin;
  String get stdinText => stdin == null ? '' : utf8.decode(stdin!);
}

class Runner {
  final List<Call> calls = <Call>[];
  DVSshOutput Function(Call call) answer = (Call c) => const DVSshOutput(0, '', '');

  Future<DVSshOutput> call(
    String executable,
    List<String> arguments, {
    List<int>? stdin,
  }) async {
    final Call c = Call(executable, arguments, stdin);
    calls.add(c);
    return answer(c);
  }
}

DVSshInfraHost sshHost(Runner runner, DVInfraDesiredState state) => DVSshInfraHost(
  host: 'app-1.example.com',
  desired: state,
  knownHostsPath: '/project/infra/known_hosts',
  knownHostsText: 'app-1.example.com $hostKey\n',
  run: runner.call,
  salt: () => 'aabbccddeeff00112233445566778899',
);

DVInfraStep createStep(String engine) => DVInfraStep(
  action: DVInfraAction.create,
  kind: DVInfraResourceKind.database,
  id: engine,
  reason: 'test',
);

void main() {
  group('creating the role and database', () {
    for (final (String adapter, String engine) in <(String, String)>[
      ('postgres', 'postgres'),
      ('mariadb', 'mariadb'),
    ]) {
      test('$engine: the password travels on stdin only, and the script is '
          'valid shell', () async {
        final DVInfraDesiredState state = desired(adapter);
        final Runner runner = Runner();
        final DVSshInfraHost host = sshHost(runner, state);
        await host.apply(
          createStep(engine),
          state.byId(engine),
          secretValue: engine == 'postgres' ? pgUrl : mariaUrl,
        );
        final Call call = runner.calls.single;
        expect(call.arguments.join(' '), isNot(contains('secret')));
        expect(call.stdinText.trimRight(), password);
        final String script = dvSshScriptOf(call.arguments.last);
        expect(script, isNot(contains('secret')));
        final ProcessResult syntax = await Process.run('sh', <String>['-n', '-c', script]);
        expect(syntax.exitCode, 0, reason: '${syntax.stderr}\n$script');
        // It records what it set, salted, so the next run plans nothing.
        expect(script, contains('/var/lib/dartvel-infra/shop/database.dvmac'));
        expect(script, contains(dvInfraCredentialMac(
          'aabbccddeeff00112233445566778899',
          engine == 'postgres' ? pgUrl : mariaUrl,
        )));
      });
    }

    test('a database step with no URL is refused before anything is sent', () async {
      final DVInfraDesiredState state = desired('postgres');
      final Runner runner = Runner();
      await expectLater(
        sshHost(runner, state).apply(createStep('postgres'), state.byId('postgres')),
        throwsStateError,
      );
      expect(runner.calls, isEmpty);
    });

    test('a failure does not quote the password', () async {
      final DVInfraDesiredState state = desired('postgres');
      final Runner runner = Runner()
        ..answer = (Call c) => const DVSshOutput(1, '', 'ERROR: near "$password"');
      final DVInfraApplyResult result = await dvApplyInfraPlan(
        approved: dvInfraPlan(
          state,
          const DVInfraObservation(host: 'app-1.example.com', resources: <DVObservedResource>[]),
          secret: (String n) => n == 'DATABASE_URL' ? pgUrl : null,
        ),
        desired: state,
        host: _Fixed(sshHost(runner, state)),
        secret: (String n) => n == 'DATABASE_URL' ? pgUrl : null,
      );
      expect(result.status, DVInfraApplyStatus.failed);
      expect(result.message, isNot(contains(password)));
    });
  });

  group('observing the database', () {
    test('the observer asks the server for the recorded role and database', () {
      final String script = dvInfraObserveScript(desired('postgres'));
      expect(script, contains('database.dvmac'));
      expect(script, contains('pg_roles'));
      final ProcessResult syntax = Process.runSync('sh', <String>['-n', '-c', script]);
      expect(syntax.exitCode, 0, reason: '${syntax.stderr}');
      final String maria = dvInfraObserveScript(desired('mariadb'));
      expect(maria, contains('mysql.user'));
    });

    test('a database line becomes an observed database', () {
      final DVInfraObservation o = dvParseInfraObservation(
        'h',
        'release no\ndatabase postgres 00ff 1234abcd\n',
      );
      final DVObservedResource db = o.find(DVInfraResourceKind.database, 'postgres')!;
      expect(db.credentialSalt, '00ff');
      expect(db.credentialMac, '1234abcd');
    });
  });

  group('provisioning this machine', () {
    test('a local host runs the scripts here, without ssh', () async {
      final Runner runner = Runner();
      final DVSshInfraHost host = DVSshInfraHost.local(
        desired: desired('postgres'),
        run: runner.call,
        asRoot: true,
      );
      expect(host.name, 'localhost');
      await host.observe().catchError((Object _) =>
          const DVInfraObservation(host: 'x', resources: <DVObservedResource>[]));
      final Call call = runner.calls.single;
      expect(call.executable, 'sh');
      expect(call.arguments.first, '-c');
    });

    test('not as root, a local host goes through sudo -n, which never prompts',
        () async {
      final Runner runner = Runner();
      final DVSshInfraHost host = DVSshInfraHost.local(
        desired: desired('postgres'),
        run: runner.call,
        asRoot: false,
      );
      await host.observe().catchError((Object _) =>
          const DVInfraObservation(host: 'x', resources: <DVObservedResource>[]));
      expect(runner.calls.single.executable, 'sudo');
      expect(runner.calls.single.arguments.take(3), <String>['-n', 'sh', '-c']);
    });

    test('dartvel infra provision --local needs no ssh and no known_hosts, and '
        'a DATABASE_URL on this host installs the server', () async {
      final Directory root = Directory.systemTemp.createTempSync('dv_infra_local_');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/pubspec.yaml').writeAsStringSync('''
name: shop
dartvel:
  secrets:
    DATABASE_URL:
      scope: backend
      required: [production]
  infra:
    production:
      hosts: [app-1.example.com]
      proxy: { adapter: caddy }
      database: { adapter: postgres }
''');
      final List<String> out = <String>[];
      final Runner runner = Runner();
      final int code = await DVInfraCli(
        root: root.path,
        onPath: (String executable) => false,
        secretLookup: (String n) => n == 'DATABASE_URL' ? pgUrl : null,
        sshRun: runner.call,
        out: out.add,
        environment: const <String, String>{},
      ).plan('production', local: true);
      expect(code, 0, reason: out.join('\n'));
      final String printed = out.join('\n');
      expect(printed, contains('localhost'));
      expect(printed, contains('install postgresql'));
      expect(printed, contains('create postgres'));
      expect(printed, isNot(contains(password)));
      expect(runner.calls.every((Call c) => c.executable != 'ssh'), isTrue);
    });
  });
}

/// Hands every call to [inner]; observe reports an empty host so the plan
/// approved above is still the plan.
class _Fixed implements DVInfraHost {
  _Fixed(this.inner);
  final DVSshInfraHost inner;

  @override
  String get name => inner.name;

  @override
  Future<DVInfraObservation> observe() async =>
      DVInfraObservation(host: name, resources: const <DVObservedResource>[]);

  @override
  Future<void> apply(DVInfraStep step, DVInfraResource? resource, {String? secretValue}) =>
      inner.apply(step, resource, secretValue: secretValue);
}
