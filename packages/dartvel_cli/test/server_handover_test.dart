// dartvel.server.handover and the systemd units a web-server build writes
// for it: a socket the supervisor holds across releases, a service template
// whose instances share it, and the switch that overlaps them.
import 'dart:io';

import 'package:dartvel_cli/src/build/server_handover.dart';
import 'package:dartvel_cli/src/build/server_options.dart';
import 'package:test/test.dart';

DVServerOptions _parse(Object? server) =>
    DVServerOptions.parse(<String, Object?>{if (server != null) 'server': server});

void main() {
  group('dartvel.server.handover', () {
    test('is on by default, draining for 30 seconds and probing /', () {
      for (final DVServerOptions options in <DVServerOptions>[
        const DVServerOptions(),
        _parse(null),
        _parse(<String, Object?>{'compression': true}),
      ]) {
        expect(options.handover.enabled, isTrue);
        expect(options.handover.drainTimeout, const Duration(seconds: 30));
        expect(options.handover.readinessPath, '/');
      }
    });

    test('takes false, true or a map', () {
      expect(_parse(<String, Object?>{'handover': false}).handover.enabled, isFalse);
      expect(_parse(<String, Object?>{'handover': true}).handover.enabled, isTrue);
      final DVHandoverSettings custom = _parse(<String, Object?>{
        'handover': <String, Object?>{'drainTimeout': '2m', 'readinessPath': '/healthz'},
      }).handover;
      expect(custom.enabled, isTrue);
      expect(custom.drainTimeout, const Duration(minutes: 2));
      expect(custom.readinessPath, '/healthz');
      expect(
        _parse(<String, Object?>{'handover': <String, Object?>{'readinessPath': false}}).handover.readinessPath,
        isNull,
        reason: 'readinessPath: false probes nothing',
      );
    });

    test('names where the deployment lives, for the units', () {
      final DVHandoverSettings settings = _parse(<String, Object?>{
        'handover': <String, Object?>{
          'unit': 'sigmadev',
          'root': '/srv/new.sigmadev.digital',
          'listen': '127.0.0.1:8797',
          'user': 'sigmadev',
          'environmentFile': '/srv/new.sigmadev.digital/env',
        },
      }).handover;
      final DVHandoverUnits units = settings.unitsFor(packageName: 'sigmadev_dv', host: '0.0.0.0', port: 3000);
      expect(units.appName, 'sigmadev');
      expect(units.root, '/srv/new.sigmadev.digital');
      expect(units.listen, '127.0.0.1:8797');
      expect(units.service, contains('EnvironmentFile=/srv/new.sigmadev.digital/env'));
      expect(units.service, contains('User=sigmadev'));

      // Nothing said: the package's name, /srv/<name>, the backend's own port.
      final DVHandoverUnits defaults =
          const DVHandoverSettings().unitsFor(packageName: 'my_shop', host: '127.0.0.1', port: 3000);
      expect(defaults.appName, 'my-shop');
      expect(defaults.root, '/srv/my-shop');
      expect(defaults.listen, '127.0.0.1:3000');
    });

    test('refuses what it cannot read, naming the key', () {
      for (final Object bad in <Object>[
        'yes',
        <String, Object?>{'drainTimeout': 'soon'},
        <String, Object?>{'drainTimeout': '0s'},
        <String, Object?>{'readinessPath': 'healthz'},
        <String, Object?>{'drainTimout': '5s'},
      ]) {
        expect(() => _parse(<String, Object?>{'handover': bad}),
            throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message', contains('dartvel.server.handover'))),
            reason: '$bad');
      }
    });
  });

  group('the units', () {
    const DVHandoverUnits units = DVHandoverUnits(
      appName: 'shop',
      root: '/srv/shop',
      listen: '127.0.0.1:8797',
      user: 'shop',
      drainTimeout: Duration(seconds: 30),
    );

    test('the socket is held by systemd and starts the main instance', () {
      final String socket = units.socket;
      expect(socket, contains('[Socket]'));
      expect(socket, contains('ListenStream=127.0.0.1:8797'));
      expect(socket, contains('Service=shop@main.service'));
      // One accept queue, owned by the socket: not one per process.
      expect(socket, isNot(contains('ReusePort=yes')));
      expect(socket, contains('WantedBy=sockets.target'));
    });

    test('every instance inherits the socket and reports readiness', () {
      final String service = units.service;
      expect(service, contains('Sockets=shop.socket'));
      expect(service, contains('Type=notify'));
      expect(service, contains('ExecStart=/srv/shop/current/server'));
      expect(service, contains('WorkingDirectory=/srv/shop'));
      expect(service, contains('User=shop'));
      expect(service, contains('Restart=always'));
      // SIGTERM to the server alone, then enough time to drain before systemd
      // gives up on it: a stop timeout under the drain cuts requests off.
      expect(service, contains('KillMode=mixed'));
      final RegExpMatch stop = RegExp(r'TimeoutStopSec=(\d+)s').firstMatch(service)!;
      expect(int.parse(stop.group(1)!), greaterThan(30));
      expect(service, contains('DefaultInstance=main'));
    });

    test('the switch overlaps the instances and never stops main first', () {
      final String script = units.switchScript;
      final int handoverUp = script.indexOf(r'restart "$APP@handover.service"');
      final int mainRestart = script.indexOf(r'restart "$APP@main.service"');
      final int handoverDown = script.indexOf(r'stop "$APP@handover.service"');
      expect(handoverUp, greaterThan(-1));
      expect(mainRestart, greaterThan(handoverUp), reason: 'the new release is serving before main restarts');
      expect(handoverDown, greaterThan(mainRestart), reason: 'main is serving again before the bridge goes');
      expect(script, startsWith('#!/bin/sh'));
      expect(script, contains('set -eu'));
      expect(script, contains('APP=shop'));
    });

    test('are written beside the binary', () async {
      final Directory dir = await Directory.systemTemp.createTemp('dv-handover-units-');
      addTearDown(() => dir.delete(recursive: true));
      final List<String> written = dvWriteHandoverUnits(dir.path, units);
      expect(written.map((String path) => path.split(Platform.pathSeparator).last),
          containsAll(<String>['shop.socket', 'shop@.service', 'shop-switch.sh']));
      final File script = File('${dir.path}/shop-switch.sh');
      expect(script.statSync().mode & 0x40, isNonZero, reason: 'the switch is executable');
    });
  });
}
