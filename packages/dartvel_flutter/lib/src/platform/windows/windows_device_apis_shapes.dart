/// What the Windows power calls mean, as plain values so they are tested
/// anywhere. The FFI is in `windows_device_apis_ffi.dart`.
library dartvel_flutter.platform.windows.device_apis_shapes;

/// `SYSTEM_POWER_STATUS` as `{level, state}`. [percent] 255 is unknown;
/// [flag] 128 is no battery and 255 unknown; bit 8 is charging.
Map<String, Object?> dvWindowsBatteryReading({required int acLine, required int flag, required int percent}) {
  if (flag == 128 || flag == 255) return const <String, Object?>{'state': 'unknown'};
  final bool known = percent >= 0 && percent <= 100;
  final String state = flag & 8 != 0
      ? 'charging'
      : acLine == 1
          ? (percent == 100 ? 'full' : 'notCharging')
          : acLine == 0
              ? 'discharging'
              : 'unknown';
  return <String, Object?>{if (known) 'level': percent / 100, 'state': state};
}

/// `SetThreadExecutionState` flags: ES_CONTINUOUS, plus ES_DISPLAY_REQUIRED
/// and ES_SYSTEM_REQUIRED while kept awake.
int dvWindowsExecutionState(bool on) => on ? 0x80000000 | 0x00000002 | 0x00000001 : 0x80000000;
