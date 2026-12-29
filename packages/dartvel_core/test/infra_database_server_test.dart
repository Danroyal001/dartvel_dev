// One command on a fresh host also installs the database server.
//
// The quiet failures: a manifest that names a remote database and gets a
// second, empty server installed beside the app; a server installed and the
// application's role never created, so the first request fails at login; a
// database port opened in the firewall; a password that changed in .env and
// was never set on the server; a re-run that recreates what is there; and a
// password that reaches a plan, a unit or a file.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const String password = "pa'ss\\word-correct-horse";
const String localUrl = 'postgres://shop:pa%27ss%5Cword-correct-horse@localhost:5432/shop';
const String mariaUrl = 'mysql://shop:pa%27ss%5Cword-correct-horse@127.0.0.1/shop';
const String remoteUrl = 'postgres://shop:secret@db.internal/shop';

Map<Object?, Object?> config(Map<Object?, Object?> database) => <Object?, Object?>{
  'production': <Object?, Object?>{
    'hosts': <Object?>['app-1.example.com'],
    'proxy': <Object?, Object?>{'adapter': 'caddy'},
    'database': database,
  },
};

DVInfraManifest manifest(Map<Object?, Object?> database) =>
    DVInfraManifest.fromConfig(config(database))['production']!;

DVInfraDesiredState desired(
  Map<Object?, Object?> database, {
  String? databaseUrl = localUrl,
  Set<String> secrets = const <String>{'DATABASE_URL'},
}) => dvInfraDesiredState(
  manifest(database),
  appName: 'shop',
  backendPort: 8080,
  secretNames: secrets,
  databaseHost: databaseUrl == null ? null : Uri.parse(databaseUrl).host,
);

/// A host in memory that keeps a database server's roles and databases.
class DbHost implements DVInfraHost {
  @override
  String get name => 'app-1.example.com';

  final Map<String, DVObservedResource> state = <String, DVObservedResource>{};
  final List<String> calls = <String>[];
  final List<String?> databaseSecrets = <String?>[];

  @override
  Future<DVInfraObservation> observe() async => DVInfraObservation(
    host: name,
    releasePresent: true,
    resources: state.values.toList(),
  );

  @override
  Future<void> apply(
    DVInfraStep step,
    DVInfraResource? resource, {
    String? secretValue,
  }) async {
    calls.add('${step.action.name} ${step.id}');
    final String key = '${step.kind.name}:${step.id}';
    final DVObservedResource? before = state[key];
    switch (step.action) {
      case DVInfraAction.install:
        state[key] = DVObservedResource(kind: step.kind, id: step.id);
      case DVInfraAction.create when step.kind == DVInfraResourceKind.database:
        databaseSecrets.add(secretValue);
        state[key] = DVObservedResource(
          kind: step.kind,
          id: step.id,
          credentialSalt: 'salt',
          credentialMac: dvInfraCredentialMac('salt', secretValue!),
        );
      case DVInfraAction.create:
        state[key] = DVObservedResource(kind: step.kind, id: step.id);
      case DVInfraAction.write:
        state[key] = DVObservedResource(
          kind: step.kind,
          id: step.id,
          sha256: resource!.contentSha256,
          mode: resource.mode,
          owner: resource.owner,
          firewall: resource.firewall,
          enabled: before?.enabled ?? false,
          active: before?.active ?? false,
        );
      case DVInfraAction.deliver:
        state[key] = DVObservedResource(
          kind: step.kind,
          id: step.id,
          credentialSalt: 's',
          credentialMac: dvInfraCredentialMac('s', secretValue!),
        );
      case DVInfraAction.enable:
      case DVInfraAction.start:
      case DVInfraAction.restart:
        state[key] = DVObservedResource(
          kind: step.kind,
          id: step.id,
          sha256: before?.sha256,
          mode: before?.mode,
          owner: before?.owner,
          enabled: step.action == DVInfraAction.enable || (before?.enabled ?? false),
          active: step.action != DVInfraAction.enable || (before?.active ?? false),
        );
      case DVInfraAction.remove:
        state.remove(key);
    }
  }
}

Future<DVInfraApplyResult> provision(
  DbHost host,
  DVInfraDesiredState state,
  Map<String, String> secrets,
) async {
  final DVInfraPlan plan = dvInfraPlan(
    state,
    await host.observe(),
    secret: (String n) => secrets[n],
  );
  return dvApplyInfraPlan(
    approved: plan,
    desired: state,
    host: host,
    secret: (String n) => secrets[n],
  );
}

void main() {
  group('reading database.server and the adapters', () {
    test('postgres, mysql, mariadb and sqlite are adapters', () {
      expect(manifest(<Object?, Object?>{'adapter': 'postgres'}).database!.adapter, 'postgres');
      expect(manifest(<Object?, Object?>{'adapter': 'mysql'}).database!.adapter, 'mysql');
      expect(manifest(<Object?, Object?>{'adapter': 'mariadb'}).database!.adapter, 'mariadb');
      expect(manifest(<Object?, Object?>{'adapter': 'sqlite'}).database!.adapter, 'sqlite');
    });

    test('the adapter defaults to postgres', () {
      expect(manifest(<Object?, Object?>{}).database!.adapter, 'postgres');
    });

    test('an adapter nobody builds is refused', () {
      expect(
        () => manifest(<Object?, Object?>{'adapter': 'oracle'}),
        throwsA(isA<FormatException>().having(
          (FormatException e) => e.message,
          'message',
          contains('database.adapter'),
        )),
      );
    });

    test('server is install or external, and anything else is refused', () {
      expect(
        manifest(<Object?, Object?>{'server': 'install'}).database!.server,
        DVInfraDatabaseServer.install,
      );
      expect(
        manifest(<Object?, Object?>{'server': 'external'}).database!.server,
        DVInfraDatabaseServer.external,
      );
      expect(manifest(<Object?, Object?>{}).database!.server, isNull);
      expect(
        () => manifest(<Object?, Object?>{'server': 'yes'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('sqlite has no server to install', () {
      expect(
        () => manifest(<Object?, Object?>{'adapter': 'sqlite', 'server': 'install'}),
        throwsA(isA<FormatException>().having(
          (FormatException e) => e.message,
          'message',
          contains('sqlite'),
        )),
      );
    });

    test('a backup of mysql is read, not refused: the application dumps it', () {
      // The backups are the application's own engine (dartvel.backup), which
      // dumps MySQL and MariaDB with mysqldump as it dumps PostgreSQL with
      // pg_dump; the old refusal was for a pg_dump-only timer that is gone.
      final DVInfraManifest m = manifest(<Object?, Object?>{
        'adapter': 'mysql',
        'backup': <Object?, Object?>{'verifiedRestoreWithin': '7d'},
      });
      expect(m.database!.backup!.verifiedRestoreWithin, const Duration(days: 7));
    });
  });

  group('the desired state installs the server the manifest needs', () {
    test('a DATABASE_URL on this host installs postgres, starts it, and '
        'creates the application role', () {
      final DVInfraDesiredState state = desired(<Object?, Object?>{'adapter': 'postgres'});
      expect(state.unsupported, isEmpty);
      expect(state.byId('postgresql')?.kind, DVInfraResourceKind.package);
      final DVInfraResource unit = state.byId('postgresql.service')!;
      expect(unit.kind, DVInfraResourceKind.unit);
      expect(unit.enabled, isTrue);
      expect(unit.active, isTrue);
      expect(unit.content, isNull, reason: 'the package ships the unit');
      final DVInfraResource db = state.byId('postgres')!;
      expect(db.kind, DVInfraResourceKind.database);
      expect(db.credentials, <String>['DATABASE_URL']);
    });

    test('mysql and mariadb both install MariaDB, the server Debian and '
        'Ubuntu ship', () {
      for (final String adapter in <String>['mysql', 'mariadb']) {
        final DVInfraDesiredState state = desired(
          <Object?, Object?>{'adapter': adapter},
          databaseUrl: mariaUrl,
        );
        expect(state.unsupported, isEmpty, reason: adapter);
        expect(state.byId('mariadb-server')?.kind, DVInfraResourceKind.package);
        expect(state.byId('mariadb.service')?.active, isTrue);
        expect(state.byId('mariadb')?.kind, DVInfraResourceKind.database);
        expect(state.byId('postgresql'), isNull);
      }
    });

    test('a DATABASE_URL on another host installs no server', () {
      final DVInfraDesiredState state = desired(
        <Object?, Object?>{'adapter': 'postgres'},
        databaseUrl: remoteUrl,
      );
      expect(state.unsupported, isEmpty);
      expect(state.byId('postgresql'), isNull);
      expect(
        state.resources.where((DVInfraResource r) => r.kind == DVInfraResourceKind.database),
        isEmpty,
      );
    });

    test('server: external never installs one, even for localhost', () {
      final DVInfraDesiredState state = desired(
        <Object?, Object?>{'adapter': 'postgres', 'server': 'external'},
      );
      expect(state.byId('postgresql'), isNull);
    });

    test('server: install with a DATABASE_URL elsewhere is refused: the app '
        'would never reach the server installed for it', () {
      final DVInfraDesiredState state = desired(
        <Object?, Object?>{'adapter': 'postgres', 'server': 'install'},
        databaseUrl: remoteUrl,
      );
      expect(state.unsupported.join('\n'), contains('db.internal'));
    });

    test('installing a server without DATABASE_URL declared is refused', () {
      final DVInfraDesiredState state = desired(
        <Object?, Object?>{'adapter': 'postgres', 'server': 'install'},
        databaseUrl: null,
        secrets: const <String>{},
      );
      expect(state.unsupported.join('\n'), contains('DATABASE_URL'));
    });

    test('sqlite installs nothing and says where the file lives', () {
      final DVInfraDesiredState state = desired(
        <Object?, Object?>{'adapter': 'sqlite'},
        databaseUrl: null,
        secrets: const <String>{},
      );
      expect(state.unsupported, isEmpty);
      expect(
        state.resources.where((DVInfraResource r) =>
            r.kind == DVInfraResourceKind.database ||
            r.id.contains('postgres') ||
            r.id.contains('mariadb')),
        isEmpty,
      );
      expect(state.notes.join('\n'), contains('/var/lib/shop'));
    });

    test('the database port is never opened: the server listens on this '
        'host only and the firewall keeps it so', () {
      for (final (String adapter, String url) in <(String, String)>[
        ('postgres', localUrl),
        ('mariadb', mariaUrl),
      ]) {
        final DVInfraDesiredState state = desired(
          <Object?, Object?>{'adapter': adapter},
          databaseUrl: url,
        );
        final DVInfraFirewallRules rules = state.resources
            .firstWhere((DVInfraResource r) => r.kind == DVInfraResourceKind.firewall)
            .firewall!;
        expect(rules.policy, 'drop');
        expect(rules.tcpPorts, isNot(contains(5432)));
        expect(rules.tcpPorts, isNot(contains(3306)));
        expect(rules.tcpPorts, containsAll(<int>[22, 80, 443]));
      }
    });

    test('the backend starts after the database server it uses', () {
      final DVInfraDesiredState state = desired(<Object?, Object?>{'adapter': 'postgres'});
      final String unit = state.byId('shop-backend-1.service')!.content!;
      expect(unit, contains('After=network-online.target postgresql.service'));
      expect(unit, contains('Wants=network-online.target postgresql.service'));
      final String remote = desired(
        <Object?, Object?>{'adapter': 'postgres'},
        databaseUrl: remoteUrl,
      ).byId('shop-backend-1.service')!.content!;
      expect(remote, isNot(contains('postgresql.service')));
    });

    test('the database server is installed before the role is created, and '
        'the role before the backend starts', () {
      final List<DVInfraResourceKind> order = DVInfraResourceKind.values;
      expect(order.indexOf(DVInfraResourceKind.package),
          lessThan(order.indexOf(DVInfraResourceKind.database)));
      expect(order.indexOf(DVInfraResourceKind.credential),
          lessThan(order.indexOf(DVInfraResourceKind.database)));
      expect(order.indexOf(DVInfraResourceKind.database),
          lessThan(order.indexOf(DVInfraResourceKind.unit)));
    });
  });

  group('planning and applying the database', () {
    test('a fresh host plans the role and database, and a second provision '
        'does nothing', () async {
      final DVInfraDesiredState state = desired(<Object?, Object?>{'adapter': 'postgres'});
      final DbHost host = DbHost();
      final Map<String, String> secrets = <String, String>{'DATABASE_URL': localUrl};
      final DVInfraPlan plan = dvInfraPlan(state, await host.observe(), secret: (String n) => secrets[n]);
      expect(plan.unsupported, isEmpty);
      final List<String> steps = plan.steps.map((DVInfraStep s) => '${s.action.name} ${s.id}').toList();
      expect(steps, containsAllInOrder(<String>[
        'install postgresql',
        'deliver DATABASE_URL',
        'create postgres',
        'start postgresql.service',
        'start shop-backend-1.service',
      ]));

      final DVInfraApplyResult first = await provision(host, state, secrets);
      expect(first.status, DVInfraApplyStatus.applied, reason: first.message);
      expect(host.databaseSecrets, <String?>[localUrl],
          reason: 'the create step is handed the URL it sets the password from');

      host.calls.clear();
      final DVInfraApplyResult second = await provision(host, state, secrets);
      expect(second.status, DVInfraApplyStatus.applied);
      expect(host.calls, isEmpty);
      expect(second.message, contains('already matches'));
    });

    test('a changed password is set on the server again', () async {
      final DVInfraDesiredState state = desired(<Object?, Object?>{'adapter': 'postgres'});
      final DbHost host = DbHost();
      await provision(host, state, <String, String>{'DATABASE_URL': localUrl});
      const String rotated = 'postgres://shop:a-new-password-entirely@localhost/shop';
      final DVInfraPlan plan = dvInfraPlan(
        state,
        await host.observe(),
        secret: (String n) => n == 'DATABASE_URL' ? rotated : null,
      );
      final DVInfraStep create = plan.steps.firstWhere(
        (DVInfraStep s) => s.kind == DVInfraResourceKind.database,
      );
      expect(create.action, DVInfraAction.create);
      expect(create.reason, contains('changed'));
    });

    test('the plan names the database, never the password', () async {
      final DVInfraDesiredState state = desired(<Object?, Object?>{'adapter': 'postgres'});
      final DVInfraPlan plan = dvInfraPlan(
        state,
        await DbHost().observe(),
        secret: (String n) => n == 'DATABASE_URL' ? localUrl : null,
      );
      final String json = plan.toJsonString();
      expect(json, isNot(contains('correct-horse')));
      for (final DVInfraResource r in state.resources) {
        expect(r.content ?? '', isNot(contains('correct-horse')));
      }
    });

    test('a DATABASE_URL that cannot name a role or a database is refused '
        'before anything runs', () async {
      final DVInfraDesiredState state = desired(<Object?, Object?>{'adapter': 'postgres'});
      for (final String bad in <String>[
        'postgres://shop@localhost/shop', // no password
        'postgres://sh;op:pw@localhost/shop', // a name SQL would read
        'postgres://shop:pw@localhost/', // no database
        'mysql://shop:pw@localhost/shop', // another engine than declared
        'postgres://shop:pw%0Aline@localhost/shop', // a newline in the password
      ]) {
        final DVInfraPlan plan = dvInfraPlan(
          state,
          await DbHost().observe(),
          secret: (String n) => n == 'DATABASE_URL' ? bad : null,
        );
        expect(plan.unsupported, isNotEmpty, reason: bad);
        expect(plan.unsupported.join('\n'), isNot(contains('pw')), reason: bad);
      }
    });

    test('a DATABASE_URL that moved to another host since the state was '
        'rendered is refused rather than set on a local server', () async {
      final DVInfraDesiredState state = desired(<Object?, Object?>{'adapter': 'postgres'});
      final DVInfraPlan plan = dvInfraPlan(
        state,
        await DbHost().observe(),
        secret: (String n) => n == 'DATABASE_URL' ? remoteUrl : null,
      );
      expect(plan.unsupported.join('\n'), contains('db.internal'));
    });
  });

  test('dvInfraDatabaseLogin reads the role, database and password', () {
    final DVInfraDatabaseLogin login = dvInfraDatabaseLogin(localUrl, engine: 'postgres');
    expect(login.user, 'shop');
    expect(login.database, 'shop');
    expect(login.password, password);
    expect(login.toString(), isNot(contains('correct-horse')));
  });
}
