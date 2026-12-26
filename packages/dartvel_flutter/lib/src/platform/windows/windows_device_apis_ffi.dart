/// The battery (GetSystemPowerStatus) and keep awake
/// (SetThreadExecutionState) on Windows, through kernel32.
library dartvel_flutter.platform.windows.device_apis;

import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'windows_device_apis_shapes.dart';

final class _SystemPowerStatus extends Struct {
  @Uint8()
  external int acLineStatus;
  @Uint8()
  external int batteryFlag;
  @Uint8()
  external int batteryLifePercent;
  @Uint8()
  external int systemStatusFlag;
  @Uint32()
  external int batteryLifeTime;
  @Uint32()
  external int batteryFullLifeTime;
}

class DVWindowsDeviceApis {
  const DVWindowsDeviceApis._();

  static void register(
    void Function(String, FutureOr<Object?> Function(Object?)) register, {
    required DynamicLibrary kernel32,
  }) {
    final int Function(Pointer<_SystemPowerStatus>) status = kernel32
        .lookupFunction<
          Int32 Function(Pointer<_SystemPowerStatus>),
          int Function(Pointer<_SystemPowerStatus>)
        >('GetSystemPowerStatus');
    final int Function(int) execution = kernel32
        .lookupFunction<Uint32 Function(Uint32), int Function(int)>(
          'SetThreadExecutionState',
        );

    register('battery.read', (Object? _) {
      final Pointer<_SystemPowerStatus> info = calloc<_SystemPowerStatus>();
      try {
        if (status(info) == 0)
          return const <String, Object?>{'state': 'unknown'};
        return dvWindowsBatteryReading(
          acLine: info.ref.acLineStatus,
          flag: info.ref.batteryFlag,
          percent: info.ref.batteryLifePercent,
        );
      } finally {
        calloc.free(info);
      }
    });
    // Per thread, and Flutter's Dart runs on the platform thread on Windows,
    // so the state holds for the app's main thread until it is cleared.
    register(
      'screen.keepAwake',
      (Object? arguments) =>
          execution(
            dvWindowsExecutionState(
              !(arguments is Map && arguments['on'] == false),
            ),
          ) !=
          0,
    );
  }
}
