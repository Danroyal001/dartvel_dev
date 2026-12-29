// `dartvel infra provision` end to end, on a fresh Debian or Ubuntu with
// systemd, in a throwaway container: nothing here touches the machine the
// test runs on.
//
// Proves what the unit tests can only assume: the scripts run on a real
// host, the database server is installed and the application logs in to it
// with the password from DATABASE_URL, the backend unit receives its
// credentials and reaches the database, the firewall is loaded and drops
// what the manifest did not open, and a second provision does nothing.
//
// Slow (it installs packages), so it runs only when asked:
//
//   DARTVEL_INFRA_E2E=1 dart test test/infra_provision_container_test.dart
//
// DARTVEL_INFRA_E2E_IMAGE picks the base (default debian:12; ubuntu:24.04
// works the same). It needs docker, and an ssh client for the ssh case.
@Tags(<String>['e2e'])
@Timeout(Duration(minutes: 30))
library;

import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/commands/infra_command.dart';
import 'package:dartvel_cli/src/infra/ssh_host.dart';
import 'package:test/test.dart';

final bool enabled = Platform.environment['DARTVEL_INFRA_E2E'] == '1';
final String baseImage = Platform.environment['DARTVEL_INFRA_E2E_IMAGE'] ?? 'debian:12';
const String password = r"e2e-pa'ss\word-$(id)";

String dockerfile(String base) => '''
FROM $base
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update -q && apt-get install -y -q --no-install-recommends \\
      systemd systemd-sysv openssh-server ca-certificates openssl iproute2 \\
 # A server, not a build image: services start when their packages install.
 && rm -f /usr/sbin/policy-rc.d \\
 && rm -f /etc/ssh/ssh_host_* && ssh-keygen -A \\
 && mkdir -p /root/.ssh && chmod 700 /root/.ssh \\
 && systemctl enable ssh \\
 && rm -rf /var/lib/apt/lists/*
COPY id.pub /root/.ssh/authorized_keys
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
''';

String must(String executable, List<String> args) {
  final ProcessResult r = Process.runSync(executable, args);
  if (r.exitCode != 0) {
    throw StateError('$executable ${args.join(' ')}: ${r.stdout}${r.stderr}');
  }
  return r.stdout as String;
}

String inside(String container, String script) =>
    must('docker', <String>['exec', container, 'sh', '-c', script]);

/// Builds the host image once: a fresh base with systemd and sshd, the
/// test's key authorised for root.
void buildImage(Directory image, String tag) {
  must('ssh-keygen', <String>['-q', '-t', 'ed25519', '-N', '', '-f', '${image.path}/id']);
  File('${image.path}/Dockerfile').writeAsStringSync(dockerfile(baseImage));
  must('docker', <String>['build', '-q', '-t', tag, image.path]);
}

/// Starts a systemd container with sshd on a loopback port. Returns its name
/// and the port.
Future<(String, int)> startHost(String tag) async {
  final String name = 'dv-infra-e2e-$pid-${DateTime.now().millisecondsSinceEpoch}';
  final ServerSocket probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final int port = probe.port;
  await probe.close();
  // Privileged so systemd and nftables run inside: the container's own
  // network namespace and cgroup, never the host's.
  must('docker', <String>[
    'run', '-d', '--name', name, '--privileged', '--cgroupns=private',
    '--tmpfs', '/run', '--tmpfs', '/run/lock',
    // The same port on both sides: the manifest's ssh port is the one the
    // firewall opens inside, so sshd must listen there, not on 22 behind a
    // published port the firewall knows nothing about.
    '-p', '127.0.0.1:$port:$port', tag,
  ]);
  for (int i = 0; i < 60; i++) {
    final ProcessResult ready = Process.runSync('docker', <String>[
      'exec', name, 'systemctl', 'is-system-running', '--wait',
    ]);
    final String state = (ready.stdout as String).trim();
    if (state == 'running' || state == 'degraded') break;
    sleep(const Duration(seconds: 1));
  }
  // A booted host's systemd shares / with every mount namespace, so the
  // credential store a unit's (sd-mkdcreds) child mounts is moved into the
  // host's /run/credentials. Docker makes the container's / private, and
  // the service user then meets an empty root-only directory where its
  // credentials should be. Shared, as on the hosts this provisions.
  inside(name, 'mount --make-rshared /');
  inside(name, "sed -i 's/^#\\?Port .*/Port $port/' /etc/ssh/sshd_config && "
      "grep -q '^Port $port\$' /etc/ssh/sshd_config && systemctl restart ssh");
  return (name, port);
}

/// A project whose backend is a stand-in binary: it reads DATABASE_URL from
/// the credentials systemd hands the unit, logs in with it, and writes what
/// the server answered into its state directory.
Directory project(Directory work, {required String adapter, required int port, required String url}) {
  final Directory root = Directory('${work.path}/shop')..createSync();
  File('${root.path}/pubspec.yaml').writeAsStringSync('''
name: shop
dartvel:
  secrets:
    DATABASE_URL:
      scope: backend
      required: [production]
  infra:
    production:
      hosts: [127.0.0.1]
      ssh: { user: root, port: $port, knownHosts: infra/known_hosts }
      proxy: { adapter: caddy }
      database: { adapter: $adapter }
''');
  File('${root.path}/.env').writeAsStringSync('DATABASE_URL=$url\n');
  Directory('${root.path}/infra').createSync();
  return root;
}

const String fakeServer = r'''#!/bin/sh
# Stands in for the built backend: proves the unit gets its credential and
# that the credential logs in to the database installed for it.
url=$(cat "$CREDENTIALS_DIRECTORY/DATABASE_URL")
case "$url" in
  postgres*) answer=$(psql "$url" -tAc 'select current_user || chr(64) || current_database()' 2>&1) ;;
esac
printf '%s\n' "$answer" > "$STATE_DIRECTORY/login"
exec sleep infinity
''';

void main() {
  if (!enabled) {
    test('container provisioning (set DARTVEL_INFRA_E2E=1 to run)', () {
      markTestSkipped('slow: installs packages in a container');
    });
    return;
  }

  late Directory work;
  late Directory image;
  final String tag = 'dv-infra-e2e-host:$pid';
  final List<String> containers = <String>[];

  setUpAll(() {
    image = Directory.systemTemp.createTempSync('dv_infra_e2e_image_');
    buildImage(image, tag);
  });
  tearDownAll(() {
    Process.runSync('docker', <String>['rmi', '-f', tag]);
    image.deleteSync(recursive: true);
  });
  setUp(() {
    work = Directory.systemTemp.createTempSync('dv_infra_e2e_');
  });
  tearDown(() {
    for (final String c in containers) {
      Process.runSync('docker', <String>['rm', '-f', c]);
    }
    containers.clear();
    work.deleteSync(recursive: true);
  });

  test('over ssh: postgres installed, the role logs in, the backend reaches '
      'it, the firewall drops the rest, and a re-run does nothing', () async {
    final (String name, int port) = await startHost(tag);
    containers.add(name);
    final String url = 'postgres://shop:${Uri.encodeComponent(password)}@localhost/shop';
    final Directory root = project(work, adapter: 'postgres', port: port, url: url);
    File('${root.path}/infra/known_hosts').writeAsStringSync(
      must('ssh-keyscan', <String>['-p', '$port', '-t', 'ed25519', '127.0.0.1']),
    );
    // The stand-in release, as `dartvel deploy` would put it.
    final Process put = await Process.start('docker', <String>[
      'exec', '-i', name, 'sh', '-c',
      'install -d /opt/shop && cat > /opt/shop/server && chmod 755 /opt/shop/server',
    ]);
    put.stdin.write(fakeServer);
    await put.stdin.close();
    expect(await put.exitCode, 0);

    final List<String> out = <String>[];
    DVInfraCli cli() => DVInfraCli(
      root: root.path,
      out: out.add,
      interactive: false,
      sshRun: (String executable, List<String> arguments, {List<int>? stdin}) async {
        // The real ssh client, with the test key.
        final Process p = await Process.start(executable, <String>[
          '-i', '${image.path}/id', '-o', 'IdentitiesOnly=yes', ...arguments,
        ]);
        final Future<String> o = p.stdout.transform(utf8.decoder).join();
        final Future<String> e = p.stderr.transform(utf8.decoder).join();
        if (stdin != null) p.stdin.add(stdin);
        await p.stdin.close();
        return DVSshOutput(await p.exitCode, await o, await e);
      },
    );

    final int first = await cli().provision('production');
    expect(first, 0, reason: out.join('\n'));
    expect(out.join('\n'), isNot(contains(password)));

    // The server is installed, running, and the application's role logs in
    // over TCP with the password from DATABASE_URL.
    expect(inside(name, 'systemctl is-active postgresql').trim(), 'active');
    expect(
      inside(name, "PGPASSWORD='${password.replaceAll("'", r"'\''")}' psql -h 127.0.0.1 -U shop -d shop -tAc 'select current_user'").trim(),
      'shop',
    );
    // The backend unit got its credential and reached the database with it.
    String login = '';
    for (int i = 0; i < 30 && login.isEmpty; i++) {
      login = Process.runSync('docker', <String>['exec', name, 'cat', '/var/lib/shop/login']).stdout.toString().trim();
      if (login.isEmpty) sleep(const Duration(seconds: 1));
    }
    expect(login, 'shop@shop', reason: Process.runSync('docker', <String>[
      'exec', name, 'sh', '-c',
      'systemctl status --no-pager shop-backend-1.service; journalctl --no-pager -n 40 -u shop-backend-1.service; ls -la /var/lib/shop /var/lib/private 2>&1',
    ]).stdout.toString());
    // Postgres listens on loopback only, and the firewall is loaded with a
    // drop policy that opens ssh (on the port the manifest names, not 22),
    // http and https and nothing else.
    final String ruleset = inside(name, 'nft list ruleset');
    expect(ruleset, contains('policy drop'));
    expect(dvParseNftRuleset(ruleset).tcpPorts, <int>{port, 80, 443});
    expect(inside(name, 'ss -ltnH'), isNot(contains('0.0.0.0:5432')));
    expect(inside(name, 'systemctl is-active caddy shop-backend-1.service nftables').trim().split('\n'),
        everyElement('active'));

    // A second provision plans nothing and changes nothing.
    out.clear();
    final int second = await cli().provision('production');
    expect(second, 0, reason: out.join('\n'));
    expect(out.join('\n'), contains('nothing to do'));
    expect(out.join('\n'), contains('already matches'));
  });

  test('locally, as the installer runs it: mysql installs MariaDB and the '
      'role logs in; a re-run does nothing', () async {
    final (String name, int port) = await startHost(tag);
    containers.add(name);
    final String url = 'mysql://shop:${Uri.encodeComponent(password)}@127.0.0.1/shop';
    final Directory root = project(work, adapter: 'mysql', port: port, url: url);

    // `--local` runs `sh -c <script>` on the machine itself. Here that
    // machine is the container, so the same call goes through docker exec.
    Future<DVSshOutput> here(String executable, List<String> arguments, {List<int>? stdin}) async {
      expect(executable, 'sh');
      final Process p = await Process.start('docker', <String>['exec', '-i', name, 'sh', ...arguments]);
      final Future<String> o = p.stdout.transform(utf8.decoder).join();
      final Future<String> e = p.stderr.transform(utf8.decoder).join();
      if (stdin != null) p.stdin.add(stdin);
      await p.stdin.close();
      return DVSshOutput(await p.exitCode, await o, await e);
    }

    final List<String> out = <String>[];
    DVInfraCli cli() => DVInfraCli(
      root: root.path,
      out: out.add,
      interactive: false,
      asRoot: true,
      onPath: (String _) => false,
      sshRun: here,
    );
    final int first = await cli().provision('production', local: true);
    expect(first, 0, reason: out.join('\n'));
    expect(inside(name, 'systemctl is-active mariadb').trim(), 'active');
    final ProcessResult login = Process.runSync('docker', <String>[
      'exec', '-e', 'MYSQL_PWD=$password', name,
      'mysql', '-h', '127.0.0.1', '-u', 'shop', 'shop', '-N', '-B', '-e', 'select current_user()',
    ]);
    expect(login.exitCode, 0, reason: '${login.stderr}');
    expect((login.stdout as String).trim(), startsWith('shop@'));
    expect(dvParseNftRuleset(inside(name, 'nft list ruleset')).tcpPorts, isNot(contains(3306)));

    out.clear();
    expect(await cli().provision('production', local: true), 0, reason: out.join('\n'));
    expect(out.join('\n'), contains('already matches'));
  });
}
