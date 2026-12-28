// The desktop half of the device APIs that a desktop has: the battery from
// sysfs on Linux and GetSystemPowerStatus on Windows, and keep awake. The
// sysfs reading is tested against a fake /sys; the rest is checked on the
// machine it runs on, where there is one.
import 'dart:io';

import 'package:dartvel_flutter/src/platform/linux/linux_device_apis.dart';
import 'package:dartvel_flutter/src/platform/windows/windows_device_apis_shapes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Linux battery from sysfs', () {
    late Directory sys;
    setUp(() => sys = Directory.systemTemp.createTempSync('dv-sys-'));
    tearDown(() => sys.deleteSync(recursive: true));

    void supply(String name, Map<String, String> files) {
      final Directory dir = Directory('${sys.path}/class/power_supply/$name')
        ..createSync(recursive: true);
      for (final MapEntry<String, String> f in files.entries) {
        File('${dir.path}/${f.key}').writeAsStringSync('${f.value}\n');
      }
    }

    test('the battery, not the charger: capacity over 100 and the status', () {
      supply('AC', <String, String>{'type': 'Mains', 'online': '1'});
      supply('BAT0', <String, String>{
        'type': 'Battery',
        'capacity': '57',
        'status': 'Charging',
      });
      expect(dvLinuxBatteryReading(sys.path), <String, Object?>{
        'level': 0.57,
        'state': 'charging',
      });
    });

    test('every status sysfs writes has a state', () {
      for (final (String status, String state) in <(String, String)>[
        ('Discharging', 'discharging'),
        ('Not charging', 'notCharging'),
        ('Full', 'full'),
        ('Unknown', 'unknown'),
      ]) {
        supply('BAT0', <String, String>{
          'type': 'Battery',
          'capacity': '80',
          'status': status,
        });
        expect(dvLinuxBatteryReading(sys.path)['state'], state);
      }
    });

    test('a machine with no battery has no level: unknown, not empty', () {
      supply('AC', <String, String>{'type': 'Mains', 'online': '1'});
      expect(dvLinuxBatteryReading(sys.path), <String, Object?>{
        'state': 'unknown',
      });
      expect(dvLinuxBatteryReading('${sys.path}/missing'), <String, Object?>{
        'state': 'unknown',
      });
    });
  });

  group('Windows battery from SYSTEM_POWER_STATUS', () {
    test(
      'BatteryLifePercent and ACLineStatus/BatteryFlag become level and state',
      () {
        expect(
          dvWindowsBatteryReading(acLine: 1, flag: 8, percent: 40),
          <String, Object?>{'level': 0.4, 'state': 'charging'},
        );
        expect(
          dvWindowsBatteryReading(acLine: 0, flag: 1, percent: 90),
          <String, Object?>{'level': 0.9, 'state': 'discharging'},
        );
        expect(
          dvWindowsBatteryReading(acLine: 1, flag: 1, percent: 100),
          <String, Object?>{'level': 1.0, 'state': 'full'},
        );
        expect(
          dvWindowsBatteryReading(acLine: 1, flag: 1, percent: 80),
          <String, Object?>{'level': 0.8, 'state': 'notCharging'},
        );
      },
    );

    test(
      'no battery (flag 128) or an unknown percentage (255) has no level',
      () {
        expect(
          dvWindowsBatteryReading(acLine: 1, flag: 128, percent: 255),
          <String, Object?>{'state': 'unknown'},
        );
        expect(
          dvWindowsBatteryReading(acLine: 0, flag: 255, percent: 255),
          <String, Object?>{'state': 'unknown'},
        );
      },
    );

    test('keep awake is ES_CONTINUOUS with the display flag, and off is ES_CONTINUOUS alone', () {
      expect(
        dvWindowsExecutionState(true),
        0x80000000 | 0x00000002 | 0x00000001,
      );
      expect(dvWindowsExecutionState(false), 0x80000000);
    });
  });
}
