// The Java behind DVCameraController.lock and measure on Android: Camera2
// manual controls and a RAW (or YUV) ImageReader, written beside the CameraX
// camera for any application that uses the camera box.
//
// The silent failures: a bridge method renamed on one side only, which is a
// NoSuchMethodError on the phone and nowhere else; a box copied with the
// row stride ignored, which reads plausible numbers from the wrong pixels;
// a meter that never reaches the device because the build forgot to write
// it. The Java is compiled against the real Android platform jar, so a wrong
// Camera2 key or a missing import fails here rather than in Gradle.
@TestOn('vm')
library;

import 'dart:io';

import 'package:dartvel_cli/src/build/android_media_bridge.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

String? _javac() {
  final String? home = Platform.environment['JAVA_HOME'];
  if (home != null && File(p.join(home, 'bin', 'javac')).existsSync()) {
    return p.join(home, 'bin', 'javac');
  }
  final ProcessResult which = Process.runSync('which', <String>['javac']);
  return which.exitCode == 0 ? '${which.stdout}'.trim() : null;
}

String? _androidJar() {
  final String? sdk = Platform.environment['ANDROID_HOME'] ??
      Platform.environment['ANDROID_SDK_ROOT'];
  if (sdk == null) return null;
  final Directory platforms = Directory(p.join(sdk, 'platforms'));
  if (!platforms.existsSync()) return null;
  final List<String> jars = <String>[
    for (final FileSystemEntity entry in platforms.listSync())
      if (File(p.join(entry.path, 'android.jar')).existsSync())
        p.join(entry.path, 'android.jar'),
  ]..sort();
  return jars.isEmpty ? null : jars.last;
}

String _normalised(String source) => source.replaceAll(RegExp(r'\s+'), ' ');

void main() {
  final String? javac = _javac();
  final String? androidJar = _androidJar();

  test('the camera box writes the meter, and a build without it removes it',
      () {
    final Map<String, String> camera =
        dvAndroidMediaSources(const DVAndroidMediaUsage(camera: true));
    expect(camera.keys, contains(dvAndroidCameraMeterPath));
    expect(camera[dvAndroidCameraMeterPath],
        startsWith('package dev.dartvel.jni;'));
    expect(
        dvAndroidMediaSources(const DVAndroidMediaUsage(player: true)).keys,
        isNot(contains(dvAndroidCameraMeterPath)));
    expect(dvAndroidMediaAllPaths, contains(dvAndroidCameraMeterPath));
  });

  test('the camera exposes lock, unlock, measure and the samples to Dart', () {
    final String all = _normalised(
        dvAndroidMediaSources(const DVAndroidMediaUsage(camera: true))
            .values
            .join(' '));
    for (final String method in <String>[
      'void lockCamera(long handle, String settings)',
      'void unlockCamera(long handle)',
      'void measureCamera(long handle, long id, String request)',
      'short[] measuredSamples(long handle, long id)',
    ]) {
      expect(dvAndroidMediaJavaMethods, contains(method));
      expect(all, contains('public static $method'), reason: method);
    }
  });

  group('the meter', () {
    final String meter = dvAndroidMediaSources(
        const DVAndroidMediaUsage(camera: true))[dvAndroidCameraMeterPath]!;

    test('drives Camera2 manual controls, not CameraX guesses', () {
      for (final String key in <String>[
        'CaptureRequest.SENSOR_EXPOSURE_TIME',
        'CaptureRequest.SENSOR_SENSITIVITY',
        'CaptureRequest.LENS_FOCUS_DISTANCE',
        'CaptureRequest.CONTROL_AWB_LOCK',
        'CaptureRequest.LENS_APERTURE',
        'CameraMetadata.CONTROL_AE_MODE_OFF',
        'CameraMetadata.CONTROL_AF_MODE_OFF',
      ]) {
        expect(meter, contains(key), reason: key);
      }
    });

    test('reads RAW only where the camera says it has RAW, YUV otherwise', () {
      expect(meter, contains('REQUEST_AVAILABLE_CAPABILITIES_RAW'));
      expect(meter, contains('ImageFormat.RAW_SENSOR'));
      expect(meter, contains('ImageFormat.YUV_420_888'));
      expect(meter, contains('SENSOR_INFO_COLOR_FILTER_ARRANGEMENT'));
    });

    test('reports the sensor levels from the camera, per capture where it can',
        () {
      expect(meter, contains('SENSOR_INFO_WHITE_LEVEL'));
      expect(meter, contains('SENSOR_BLACK_LEVEL_PATTERN'));
      expect(meter, contains('SENSOR_DYNAMIC_BLACK_LEVEL'));
      expect(meter, contains('SENSOR_DYNAMIC_WHITE_LEVEL'));
      expect(meter, contains('Build.VERSION.SDK_INT >= 28'),
          reason: 'the dynamic levels are API 28; older phones read the '
              'static pattern');
    });

    test('copies the box row by row through the row stride', () {
      expect(meter, contains('getRowStride()'));
      expect(meter, contains('getPixelStride()'));
    });

    test('dates the exposure from the sensor clock it names', () {
      expect(meter, contains('CaptureResult.SENSOR_TIMESTAMP'));
      expect(meter, contains('SENSOR_INFO_TIMESTAMP_SOURCE_REALTIME'));
      expect(meter, contains('SystemClock.elapsedRealtimeNanos()'));
    });

    test('is no platform channel', () {
      expect(meter, isNot(contains('MethodChannel')));
      expect(meter, isNot(contains('io.flutter')),
          reason: 'pure Camera2, so it compiles against android.jar alone');
    });

    test('compiles against the Android platform', () async {
      final Directory work =
          Directory.systemTemp.createTempSync('dartvel_meter_java_');
      addTearDown(() => work.deleteSync(recursive: true));
      final String folder = p.join(work.path, 'src', 'dev', 'dartvel', 'jni');
      Directory(folder).createSync(recursive: true);
      final String file = p.join(folder, 'DartvelCameraMeter.java');
      File(file).writeAsStringSync(meter);
      final ProcessResult result = await Process.run(javac!, <String>[
        '--release', '8', '-Xlint:-options',
        '-cp', androidJar!,
        '-d', p.join(work.path, 'classes'),
        file,
      ]);
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    }, skip: javac == null || androidJar == null
        ? 'needs a JDK and an Android SDK (ANDROID_HOME) to compile against'
        : null);
  });
}
