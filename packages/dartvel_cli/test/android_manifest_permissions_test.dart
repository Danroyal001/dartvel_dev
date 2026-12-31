// The exact permission set `dartvel build android` writes for a sample
// application, from its code under lib/ and its pubspec.
//
// Google Play reads every uses-permission line, asks about the sensitive ones
// and flags components guarded by permissions only the system holds. Each one
// here was in ChopDesk's 3.50.10 App Bundle without ChopDesk asking:
//
//   * RECORD_AUDIO, because its photo boxes kept the standard camera controls
//     and those have a record button;
//   * USE_BIOMETRIC, written into every build whether the code used
//     biometrics or not;
//   * FOREGROUND_SERVICE, FOREGROUND_SERVICE_MEDIA_PLAYBACK and WAKE_LOCK,
//     because a kitchen bell played with DVBox.audio was treated like a
//     podcast that keeps playing with the screen off;
//   * BLUETOOTH_PRIVILEGED and DUMP, as guards on components merged in from
//     androidx (media3's BluetoothValidationActivity and profileinstaller's
//     ProfileInstallReceiver).
//
// The set is asserted exactly, not with contains(): one permission too many
// is the bug, and a contains() check is satisfied by it.
import 'package:dartvel_cli/src/build/android_capture_bridge.dart';
import 'package:dartvel_cli/src/build/android_media_bridge.dart';
import 'package:dartvel_cli/src/build/android_release_hardening.dart';
import 'package:test/test.dart';

/// Flutter's release template, as `dartvel build` generates it.
const String _template = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application
        android:label="sample"
        android:name="\${applicationName}">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop">
        </activity>
    </application>
</manifest>
''';

/// What every Dartvel application's generated facade contains, used or not:
/// a getter is not a use.
const String _facade = '''
abstract final class DV {
  static DVBiometrics get Biometrics => runtime.DV.Biometrics;
  static DVHaptics get Haptics => runtime.DV.Haptics;
}
''';

/// The manifest the build writes for [sources], in the order the build
/// writes it, plus what pubspec's `dartvel.android.permissions` names.
String _manifestFor(List<String> sources, {List<String> declared = const []}) {
  final DVAndroidMediaUsage usage = dvAndroidMediaUsage(sources);
  final String withCapture = dvAndroidCaptureManifest(_template, <String>[
    ...dvAndroidMediaPermissions(usage),
    ...dvAndroidCodePermissions(sources),
    ...declared,
  ]);
  return dvAndroidMediaManifest(withCapture, usage);
}

/// The permissions the manifest declares. A line marked
/// `tools:node="remove"` takes a library's declaration away rather than
/// adding one, so it is not counted.
Set<String> _permissions(String manifest) => <String>{
  for (final RegExpMatch match in RegExp(
    r'<uses-permission\s+(?:xmlns:tools="[^"]*"\s+)?'
    r'android:name="android\.permission\.([A-Z_]+)"([^>]*)>',
  ).allMatches(manifest))
    if (!match.group(2)!.contains('tools:node="remove"')) match.group(1)!,
};

/// Permissions a library declares that the build takes away again.
Set<String> _permissionsRemoved(String manifest) => <String>{
  for (final RegExpMatch match in RegExp(
    r'<uses-permission\s+(?:xmlns:tools="[^"]*"\s+)?'
    r'android:name="android\.permission\.([A-Z_]+)"\s+tools:node="remove"',
  ).allMatches(manifest))
    match.group(1)!,
};

/// Components a library merges in that the build removes, by class name.
Set<String> _removed(String manifest) => <String>{
  for (final RegExpMatch match in RegExp(
    r'<(?:activity|receiver)\s[^>]*android:name="([^"]+)"[^>]*tools:node="remove"',
  ).allMatches(manifest))
    match.group(1)!,
};

const String _profileInstaller =
    'androidx.profileinstaller.ProfileInstallReceiver';
const String _bluetoothValidation =
    'androidx.media3.session.BluetoothValidationActivity';

void main() {
  test('a sample with no media, no biometrics and no declared permissions', () {
    final String out = _manifestFor(<String>[
      _facade,
      'DVPage home() => DVBox.list([DVText("Hello")]);',
    ]);
    expect(_permissions(out), <String>{'VIBRATE'});
    // DUMP guards a receiver only adb and benchmark tools send to.
    expect(_removed(out), contains(_profileInstaller));
  });

  group('the camera', () {
    test('a photo box gets the camera and not the microphone', () {
      final String out = _manifestFor(<String>[
        _facade,
        'DVBox(DVBox.camera(lens: .back, controls: .photo, onPhoto: keep))',
        'DVBox.camera(controls: DVCameraControls.photo)',
      ]);
      expect(_permissions(out), <String>{'CAMERA', 'VIBRATE'});
    });

    test('the standard controls record, so they get the microphone', () {
      final String out = _manifestFor(<String>[
        _facade,
        'DVBox(DVBox.camera(lens: .back, onPhoto: keep))',
      ]);
      expect(_permissions(out), <String>{'CAMERA', 'RECORD_AUDIO', 'VIBRATE'});
    });

    test('a photo box beside recordVideo still records', () {
      final String out = _manifestFor(<String>[
        'DVBox.camera(controls: .photo, controller: camera)',
        'await camera.recordVideo();',
      ]);
      expect(_permissions(out), <String>{'CAMERA', 'RECORD_AUDIO', 'VIBRATE'});
    });
  });

  group('biometrics', () {
    test('only when the code uses DV.Biometrics', () {
      final String used = _manifestFor(<String>[
        _facade,
        'if (await DV.Biometrics.canAuthenticate()) unlock();',
      ]);
      expect(_permissions(used), <String>{'USE_BIOMETRIC', 'VIBRATE'});

      final String constructed = _manifestFor(<String>[
        'final ok = await const DVBiometrics().authenticate();',
      ]);
      expect(_permissions(constructed), <String>{'USE_BIOMETRIC', 'VIBRATE'});
    });

    // DV.Biometrics is deprecated in favour of DV.Platform.biometrics, and the
    // detector only knew the old spelling: Dartvel Authenticator, which uses
    // the new one, lost USE_BIOMETRIC from 3.50.11, so canAuthenticate()
    // answered false and its fingerprint unlock disappeared.
    test('and when it uses the DV.Platform.biometrics spelling', () {
      final String used = _manifestFor(<String>[
        _facade,
        'final bool ok = await DV.Platform.biometrics.authenticate();',
      ]);
      expect(_permissions(used), <String>{'USE_BIOMETRIC', 'VIBRATE'});

      final String chained = _manifestFor(<String>[
        _facade,
        'return await DV.Platform\n        .biometrics\n        .canAuthenticate();',
      ]);
      expect(_permissions(chained), <String>{'USE_BIOMETRIC', 'VIBRATE'});
    });

    test('a comment naming it is not a use', () {
      final String out = _manifestFor(<String>[
        _facade,
        '// TODO: DV.Biometrics.authenticate() before showing the vault',
      ]);
      expect(_permissions(out), <String>{'VIBRATE'});
    });

    test('or when pubspec declares it', () {
      final String out =
          _manifestFor(<String>[_facade], declared: <String>['biometrics']);
      expect(_permissions(out), <String>{'USE_BIOMETRIC', 'VIBRATE'});
    });
  });

  group('audio and video', () {
    test('a short sound in the foreground needs no service', () {
      final String out = _manifestFor(<String>[
        _facade,
        "DVBox.audio(const DVMediaSource.asset('assets/bell.wav'), "
            'controls: .none, controller: kitchenBell)',
      ]);
      expect(_permissions(out), <String>{'INTERNET', 'VIBRATE'});
      expect(out, isNot(contains('DartvelMediaService')));
      // ExoPlayer's own manifest declares WAKE_LOCK, for setWakeMode, which
      // Dartvel calls for no player; found in ChopDesk's real App Bundle.
      // Only a background player keeps it.
      expect(_permissionsRemoved(out), <String>{'WAKE_LOCK'});
      // Bluetooth validation is for an app that lists as a media player.
      expect(_removed(out), containsAll(<String>[
        _profileInstaller,
        _bluetoothValidation,
      ]));
    });

    test('background playback opts into the foreground service', () {
      for (final String source in <String>[
        'DVBox.audio(episode, background: DVBackgroundPlayback.audio)',
        'DVBox.audio(episode, background: .audio)',
        "DVBox.audio(episode, session: DVMediaSession(title: 'Episode 4'))",
      ]) {
        final String out = _manifestFor(<String>[_facade, source]);
        expect(_permissions(out), <String>{
          'INTERNET',
          'FOREGROUND_SERVICE',
          'FOREGROUND_SERVICE_MEDIA_PLAYBACK',
          'WAKE_LOCK',
          'VIBRATE',
        }, reason: source);
        expect(out, contains('dev.dartvel.jni.DartvelMediaService'));
        expect(_permissionsRemoved(out), isEmpty);
        // A real background player keeps media3's Bluetooth listing.
        expect(_removed(out), isNot(contains(_bluetoothValidation)));
      }
    });

    test('background: .none is not an opt-in', () {
      final String out = _manifestFor(<String>[
        'DVBox.video(film, background: DVBackgroundPlayback.none)',
      ]);
      expect(_permissions(out), <String>{'INTERNET', 'VIBRATE'});
    });
  });

  test('never a system-only permission, whatever the code uses', () {
    final String out = _manifestFor(<String>[
      _facade,
      'DVBox.camera()',
      "DVBox.audio(x, session: DVMediaSession(title: 't'))",
      'DV.Biometrics.authenticate()',
    ], declared: <String>['bluetooth', 'nfc', 'location']);
    for (final String systemOnly in <String>[
      'BLUETOOTH_PRIVILEGED',
      'DUMP',
      'MODIFY_PHONE_STATE',
      'INSTALL_PACKAGES',
    ]) {
      expect(_permissions(out), isNot(contains(systemOnly)), reason: systemOnly);
    }
  });

  test('ChopDesk 3.50.11: photo boxes, a kitchen bell, the facade', () {
    final String out = _manifestFor(<String>[
      _facade,
      'if (state.camera) DVBox(DVBox.camera(lens: .back, controls: .photo, '
          'onPhoto: keepPhoto), const DVModifier().height(320))',
      'if (state.camera) DVBox(DVBox.camera(lens: .back, controls: .photo, '
          'onPhoto: keepLogo), const DVModifier().height(300))',
      "DVBox.audio(const DVMediaSource.asset('assets/bell.wav'), "
          'controls: .none, controller: kitchenBell)',
    ], declared: <String>['camera']);
    expect(_permissions(out), <String>{'CAMERA', 'INTERNET', 'VIBRATE'});
    expect(_removed(out), <String>{_profileInstaller, _bluetoothValidation});
  });

  // Found by building a real App Bundle: the release step puts
  // tools:replace on <application> and adds the tools namespace to the root
  // only when the manifest does not mention it yet. The removed components
  // declare the namespace on their own element, so the root never got it and
  // Gradle's merger refused the file ("Error parsing AndroidManifest.xml").
  test('a release build still declares the tools namespace on the root', () {
    final List<String> sources = <String>[
      _facade,
      'DVBox.audio(bell, controls: .none)',
    ];
    final DVAndroidMediaUsage usage = dvAndroidMediaUsage(sources);
    String build(String manifest) => dvAndroidHardenedManifest(
          dvAndroidMediaManifest(
            dvAndroidCaptureManifest(manifest, <String>[
              ...dvAndroidMediaPermissions(usage),
              ...dvAndroidCodePermissions(sources),
            ]),
            usage,
          ),
          const DVAndroidReleaseConfig(),
        );
    String rootTag(String manifest) =>
        manifest.substring(manifest.indexOf('<manifest'),
            manifest.indexOf('>', manifest.indexOf('<manifest')));
    final String once = build(_template);
    expect(once, contains('tools:replace='));
    expect(rootTag(once), contains('xmlns:tools="http://schemas.android.com/tools"'));
    final String twice = build(once);
    expect(twice, once);
  });

  test('the whole manifest is idempotent across builds', () {
    final List<String> sources = <String>[
      _facade,
      'DVBox.audio(bell, controls: .none)',
      'DVBox.camera(controls: .photo)',
    ];
    final DVAndroidMediaUsage usage = dvAndroidMediaUsage(sources);
    final String once = _manifestFor(sources);
    final String twice = dvAndroidMediaManifest(
      dvAndroidCaptureManifest(once, <String>[
        ...dvAndroidMediaPermissions(usage),
        ...dvAndroidCodePermissions(sources),
      ]),
      usage,
    );
    expect(twice, once);
  });
}
