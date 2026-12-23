/// Zero-downtime handover for a web-server deployment: `dartvel.server.handover`
/// and the systemd units `dartvel build web-server` writes beside the binary.
///
/// Why systemd socket activation, and not SO_REUSEPORT. Both let an old and a
/// new process serve the same port at once. With SO_REUSEPORT each process
/// binds its own socket and the kernel keeps one accept queue per socket: when
/// the old process closes its socket, the connections still waiting in that
/// queue are reset (Linux migrates them only with net.ipv4.tcp_migrate_req,
/// off by default), and while a crashed process restarts its port is simply
/// closed. With socket activation systemd opens the socket once and passes it
/// to every process it starts; the kernel keeps one queue for it, every
/// process accepts from that same queue, and the queue outlives them all. A
/// connection that arrives while nobody is accepting waits in the queue, so
/// neither a release switch nor a crash refuses anybody.
///
/// The units:
///
///  * `<app>.socket` holds `ListenStream=` for as long as it is enabled.
///  * `<app>@.service` is the binary. Every instance inherits the socket
///    (`Sockets=`), reports `READY=1` only after it has answered its readiness
///    path through the whole application (`Type=notify`), and on SIGTERM stops
///    accepting, answers what it already took and exits (`KillMode=mixed`, a
///    stop timeout past the drain). `<app>@main` is the one that always runs.
///  * `<app>-switch.sh` moves to the release `current` points at: it starts
///    `<app>@handover` on it and waits until it is ready, restarts `main` onto
///    it while `handover` serves, then stops `handover`. At every moment at
///    least one ready process is accepting from the socket.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

/// `dartvel.server.handover`, as the generated server and the units read it.
class DVHandoverSettings {
  const DVHandoverSettings({
    this.enabled = true,
    this.drainTimeout = const Duration(seconds: 30),
    this.readinessPath = '/',
    this.unit,
    this.root,
    this.listen,
    this.user,
    this.environmentFile,
  });

  /// The systemd unit name; the package's name, with `-` for `_`, when null.
  final String? unit;

  /// The deployment directory on the host; `/srv/<unit>` when null.
  final String? root;

  /// What the socket listens on; the backend's host and port when null.
  final String? listen;

  /// The account the server runs as; the unit's default when null.
  final String? user;

  /// An `EnvironmentFile=` with the deployment's secrets.
  final String? environmentFile;

  /// The units for this deployment of the package [packageName], whose
  /// backend is configured at [host]:[port].
  DVHandoverUnits unitsFor({required String packageName, required String host, required int port}) {
    final String name = unit ?? packageName.replaceAll('_', '-');
    final String address = host == '0.0.0.0' || host.isEmpty ? '127.0.0.1' : host;
    return DVHandoverUnits(
      appName: name,
      root: root ?? '/srv/$name',
      listen: listen ?? (address.contains(':') ? '[$address]:$port' : '$address:$port'),
      user: user,
      environmentFile: environmentFile,
      drainTimeout: drainTimeout,
    );
  }

  /// Whether the server serves from the socket its supervisor passes, tells
  /// the supervisor when it is ready and drains on SIGTERM. On by default:
  /// a deploy that refuses connections is the failure, not the opt-in.
  final bool enabled;

  /// How long a stopping server lets accepted requests finish.
  final Duration drainTimeout;

  /// What the server answers through the whole application before it
  /// accepts anything; null probes nothing.
  final String? readinessPath;

  static const Set<String> _keys = <String>{'enabled', 'drainTimeout', 'readinessPath', 'unit', 'root', 'listen', 'user', 'environmentFile'};

  /// Reads the value of `dartvel.server.handover`: absent, true, false, or a
  /// map of the keys above. Throws a [FormatException] naming the key.
  static DVHandoverSettings parse(Object? node) {
    if (node == null || node == true) return const DVHandoverSettings();
    if (node == false) return const DVHandoverSettings(enabled: false);
    if (node is! Map) {
      throw FormatException(
        'dartvel.server.handover must be true, false or a map with enabled, '
        'drainTimeout and readinessPath, not "$node".',
      );
    }
    for (final Object? key in node.keys) {
      if (!_keys.contains(key)) {
        throw FormatException(
          'dartvel.server.handover.$key is not a setting. It takes '
          '${_keys.join(', ')}.',
        );
      }
    }
    final Object? enabled = node['enabled'];
    if (enabled != null && enabled is! bool) {
      throw FormatException('dartvel.server.handover.enabled must be true or false, not "$enabled".');
    }
    return DVHandoverSettings(
      enabled: enabled is bool ? enabled : true,
      drainTimeout: _duration(node['drainTimeout']),
      readinessPath: _path(node['readinessPath']),
      unit: _text(node, 'unit'),
      root: _text(node, 'root'),
      listen: _text(node, 'listen'),
      user: _text(node, 'user'),
      environmentFile: _text(node, 'environmentFile'),
    );
  }

  static String? _text(Map<Object?, Object?> node, String key) {
    final Object? value = node[key];
    if (value == null) return null;
    final String text = '$value'.trim();
    if (text.isEmpty || RegExp(r'\s').hasMatch(text)) {
      throw FormatException('dartvel.server.handover.$key must be one word with no spaces, not "$value".');
    }
    return text;
  }

  static Duration _duration(Object? node) {
    if (node == null) return const Duration(seconds: 30);
    final RegExpMatch? match = RegExp(r'^(\d+)\s*(ms|s|m)?$').firstMatch('$node'.trim());
    final int value = match == null ? 0 : int.parse(match.group(1)!);
    if (match == null || value <= 0) {
      throw FormatException(
        'dartvel.server.handover.drainTimeout must be a positive duration '
        'such as 30s or 2m, not "$node". It is how long a stopping server '
        'lets requests it already accepted finish.',
      );
    }
    return switch (match.group(2)) {
      'ms' => Duration(milliseconds: value),
      'm' => Duration(minutes: value),
      _ => Duration(seconds: value),
    };
  }

  static String? _path(Object? node) {
    if (node == null) return '/';
    if (node == false) return null;
    if (node is! String || !node.startsWith('/')) {
      throw FormatException(
        'dartvel.server.handover.readinessPath must be a path starting with '
        '/, or false to probe nothing, not "$node".',
      );
    }
    return node;
  }

  /// The `Duration(...)` literal for the generated backend.
  String get drainTimeoutSource => 'Duration(milliseconds: ${drainTimeout.inMilliseconds})';

  /// The readiness path literal for the generated backend.
  String get readinessPathSource {
    final String? path = readinessPath;
    return path == null ? 'null' : "'${path.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'";
  }
}

/// The units for one deployment of a web-server binary.
class DVHandoverUnits {
  const DVHandoverUnits({
    required this.appName,
    required this.root,
    required this.listen,
    this.user,
    this.environmentFile,
    this.drainTimeout = const Duration(seconds: 30),
    this.extraService = const <String>[],
  });

  /// The unit name: `<appName>.socket`, `<appName>@.service`.
  final String appName;

  /// The deployment directory: releases under it, `current` pointing at
  /// the live one, `data/` kept across releases.
  final String root;

  /// What the socket listens on, as systemd reads `ListenStream=`:
  /// `127.0.0.1:8080`, `[::1]:8080`, `8080`.
  final String listen;

  /// The account the binary runs as; null runs it as the unit's default.
  final String? user;

  /// An `EnvironmentFile=` for secrets kept beside the deployment.
  final String? environmentFile;

  /// The server's drain; the stop timeout is set past it.
  final Duration drainTimeout;

  /// Further `[Service]` lines, verbatim (hardening a host already uses).
  final List<String> extraService;

  String get _header =>
      '# Generated by dartvel build web-server: zero-downtime handover.\n'
      '# See https://dartvel.dev/docs/deploying#zero-downtime\n';

  /// `<app>.socket`.
  String get socket => '$_header'
      '[Unit]\n'
      'Description=$appName listening socket (held across releases)\n'
      '\n'
      '[Socket]\n'
      'ListenStream=$listen\n'
      '# Traffic that arrives while nothing serves starts the main instance.\n'
      'Service=$appName@main.service\n'
      '# One accept queue, owned by this socket and shared by every instance.\n'
      'ReusePort=no\n'
      'Backlog=4096\n'
      'NoDelay=yes\n'
      '\n'
      '[Install]\n'
      'WantedBy=sockets.target\n';

  /// `<app>@.service`.
  String get service {
    final int stopSeconds = drainTimeout.inSeconds + 15;
    final StringBuffer unit = StringBuffer(_header)
      ..writeln('[Unit]')
      ..writeln('Description=$appName (%i)')
      ..writeln('Requires=$appName.socket')
      ..writeln('After=$appName.socket network-online.target')
      ..writeln('Wants=network-online.target')
      ..writeln()
      ..writeln('[Service]')
      ..writeln('# READY=1 is sent once the readiness path has answered, so')
      ..writeln('# `systemctl start` returns only when this instance can serve.')
      ..writeln('Type=notify')
      ..writeln('NotifyAccess=main')
      ..writeln('Sockets=$appName.socket');
    if (user != null) {
      unit
        ..writeln('User=$user')
        ..writeln('Group=$user');
    }
    unit
      ..writeln('WorkingDirectory=$root')
      ..writeln('Environment=DARTVEL_DATA_DIR=$root/data');
    if (environmentFile != null) unit.writeln('EnvironmentFile=$environmentFile');
    unit
      ..writeln('# Resolved when the instance starts: a switch moves `current` first.')
      ..writeln('ExecStart=$root/current/server')
      ..writeln('Restart=always')
      ..writeln('RestartSec=1')
      ..writeln('TimeoutStartSec=120')
      ..writeln('# SIGTERM to the server alone; it stops accepting, answers what it')
      ..writeln('# took (drain ${drainTimeout.inSeconds}s) and exits before this runs out.')
      ..writeln('KillMode=mixed')
      ..writeln('KillSignal=SIGTERM')
      ..writeln('TimeoutStopSec=${stopSeconds}s');
    for (final String line in extraService) {
      unit.writeln(line);
    }
    unit
      ..writeln()
      ..writeln('[Install]')
      ..writeln('WantedBy=multi-user.target')
      ..writeln('DefaultInstance=main');
    return unit.toString();
  }

  /// `<app>-switch.sh`: moves the live service to the release `current`
  /// points at, overlapping two instances on the one socket.
  String get switchScript => '#!/bin/sh\n'
      '$_header'
      '# Moves $appName to the release $root/current points at, refusing nobody:\n'
      '#   1. $appName@handover starts on it; systemctl returns once it is ready.\n'
      '#   2. $appName@main restarts onto it while handover serves.\n'
      '#   3. handover stops: it stops accepting and drains.\n'
      '# A release that does not become ready fails step 1 and main keeps\n'
      '# serving the previous one. SYSTEMCTL overrides the command, e.g.\n'
      '# SYSTEMCTL="sudo -n systemctl" or SYSTEMCTL="systemctl --user".\n'
      'set -eu\n'
      'APP=$appName\n'
      'SYSTEMCTL="\${SYSTEMCTL:-systemctl}"\n'
      '\n'
      '# restart, not start: a handover left over from a failed switch is\n'
      '# moved onto this release too (main serves meanwhile).\n'
      'if ! \$SYSTEMCTL restart "\$APP@handover.service"; then\n'
      '  \$SYSTEMCTL stop "\$APP@handover.service" || true\n'
      '  echo "\$APP: the new release did not become ready; the previous one is still serving" >&2\n'
      '  exit 1\n'
      'fi\n'
      'if ! \$SYSTEMCTL restart "\$APP@main.service"; then\n'
      '  echo "\$APP: main did not come back on the new release; \$APP@handover is serving it" >&2\n'
      '  exit 2\n'
      'fi\n'
      '\$SYSTEMCTL stop "\$APP@handover.service"\n'
      'echo "\$APP: switched to \$(readlink -f $root/current)"\n';
}

/// Writes the units and the switch into [directory]; the paths written.
List<String> dvWriteHandoverUnits(String directory, DVHandoverUnits units) {
  Directory(directory).createSync(recursive: true);
  final String socket = p.join(directory, '${units.appName}.socket');
  final String service = p.join(directory, '${units.appName}@.service');
  final String script = p.join(directory, '${units.appName}-switch.sh');
  File(socket).writeAsStringSync(units.socket);
  File(service).writeAsStringSync(units.service);
  File(script).writeAsStringSync(units.switchScript);
  if (!Platform.isWindows) Process.runSync('chmod', <String>['755', script]);
  return <String>[socket, service, script];
}

/// Writes the units for the project at [projectRoot] into `build/systemd`,
/// from its pubspec's name and [settings]; the paths written, or none when
/// handover is off.
List<String> dvWriteProjectHandoverUnits(
  String projectRoot, {
  required DVHandoverSettings settings,
  required String host,
  required int port,
}) {
  if (!settings.enabled) return const <String>[];
  final File pubspec = File(p.join(projectRoot, 'pubspec.yaml'));
  final RegExpMatch? name = pubspec.existsSync()
      ? RegExp(r'^name:\s*([A-Za-z0-9_]+)', multiLine: true).firstMatch(pubspec.readAsStringSync())
      : null;
  final DVHandoverUnits units = settings.unitsFor(packageName: name?.group(1) ?? 'app', host: host, port: port);
  return dvWriteHandoverUnits(p.join(projectRoot, 'build', 'systemd'), units);
}
