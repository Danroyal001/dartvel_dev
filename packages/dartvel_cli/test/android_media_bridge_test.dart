// What `dartvel build android` adds for media: ExoPlayer, the media session
// and its foreground service, picture-in-picture and CameraX -- only for an
// application whose code uses them.
//
// The silent failures: a torch application shipping two megabytes of video
// player because the framework could; a second build adding a second copy
// of the service, which Android refuses to install; a player that streams a
// URL from an application whose release manifest has no INTERNET line and so
// fails only in release; and a camera box whose permission request is
// refused without a dialog because nothing declared CAMERA.
import 'package:dartvel_cli/src/build/android_media_bridge.dart';
import 'package:test/test.dart';

const String _manifest = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application
        android:label="example"
        android:name="\${applicationName}">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop">
        </activity>
    </application>
</manifest>
''';

const String _gradleKts = '''
plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.app"
}

flutter {
    source = "../.."
}
''';

void main() {
  test('adaptive playback includes the protocol decoders', () {
    final gradle = dvAndroidMediaGradle(
      _gradleKts,
      const DVAndroidMediaUsage(player: true),
      kotlin: true,
    );
    expect(gradle, contains('media3-exoplayer-hls:'));
    expect(gradle, contains('media3-exoplayer-dash:'));
  });
  test('camera selects a physical id and closes only its own use cases', () {
    final String camera = dvAndroidMediaSources(
      const DVAndroidMediaUsage(camera: true),
    )[dvAndroidCameraPath]!;
    expect(camera, contains('String devices()'));
    expect(camera, contains('String lens, String device'));
    expect(camera, contains('Camera2CameraInfo.from(info).getCameraId()'));
    expect(camera, isNot(contains('unbindAll()')));
  });
  group('what the code uses', () {
    test('a page with no media uses nothing', () {
      final DVAndroidMediaUsage usage = dvAndroidMediaUsage(<String>[
        "DVBox.list([DVText('hello'), DVBox.image(DVAsset.logo)])",
      ]);
      expect(usage.player, isFalse);
      expect(usage.camera, isFalse);
      expect(usage.any, isFalse);
    });

    test('every way into the player counts', () {
      for (final String source in <String>[
        'DVBox.video(DVMediaSource.url(u))',
        'DVBox.audio(src)',
        'const DVBackgroundVideo(source: s)',
        'DVModifier().backgroundVideo(DVAsset.clip)',
        'await DV.Platform.media.precache(source)',
      ]) {
        expect(
          dvAndroidMediaUsage(<String>[source]).player,
          isTrue,
          reason: source,
        );
      }
    });

    test('the camera box and video recording count as camera', () {
      expect(dvAndroidMediaUsage(<String>['DVBox.camera()']).camera, isTrue);
      expect(
        dvAndroidMediaUsage(<String>['DV.Platform.media.recordVideo()']).camera,
        isTrue,
      );
      expect(dvAndroidMediaUsage(<String>['DVBox.camera()']).player, isFalse);
    });

    // The microphone is asked for only when the code can record video: a QR
    // scanner or a photo box with no record button must not ship
    // RECORD_AUDIO, which Google Play asks about and the Data safety form
    // would have to declare (the Authenticator's 1.0.2 APK had it).
    test('the microphone comes with recording, not with every camera', () {
      List<String> asked(String source) =>
          dvAndroidMediaPermissions(dvAndroidMediaUsage(<String>[source]));
      expect(
        asked(
          'viewfinder.value = DVBox<DVCameraController>.camera(controls: DVCameraControls.none);',
        ),
        <String>['camera'],
      );
      expect(
        asked('DVBox.camera(controls: .none, lens: DVCameraLens.back)'),
        <String>['camera'],
      );
      // The standard controls have a record button.
      expect(asked('DVBox.camera()'), <String>['camera', 'microphone']);
      expect(asked('DVBox.camera(lens: DVCameraLens.front)'), <String>[
        'camera',
        'microphone',
      ]);
      expect(
        asked('DVBox.camera(controls: DVCameraControls.standard)'),
        <String>['camera', 'microphone'],
      );
      // Recording called directly, with or without a box.
      expect(asked('final s = controller.recordVideo(quality: q);'), <String>[
        'camera',
        'microphone',
      ]);
      expect(
        asked(
          'DVBox.camera(controls: DVCameraControls.none); controller.recordVideo();',
        ),
        <String>['camera', 'microphone'],
      );
      // A comment naming recordVideo records nothing.
      expect(
        asked('DVBox.camera(controls: .none) // no recordVideo() here'),
        <String>['camera'],
      );
    });

    test('a camera box named by its own type counts', () {
      // DVCameraBox is the type an application gives a camera box it keeps,
      // so the box is written `DVCameraBox.camera(...)`; missing it would
      // ship an APK with no camera, as the type argument once did.
      expect(
        dvAndroidMediaUsage(<String>[
          'viewfinder.value = DVCameraBox.camera(controls: DVCameraControls.none);',
        ]).camera,
        isTrue,
      );
      expect(
        dvAndroidMediaUsage(<String>['final DVCameraBox? box = null;']).camera,
        isFalse,
      );
    });

    test('a box written with its type argument still counts', () {
      // The Authenticator's scanner keeps the box in a signal, so it writes
      // `DVBox<Object?>.camera(...)`; the APK built from it had no camera
      // bridge and its scanner said "this target has no camera" on a phone.
      expect(
        dvAndroidMediaUsage(<String>[
          'viewfinder.value = DVBox<Object?>.camera(controls: DVCameraControls.none);',
        ]).camera,
        isTrue,
      );
      expect(
        dvAndroidMediaUsage(<String>[
          'DVBox<Widget>.video(DVMediaSource.url(u))',
        ]).player,
        isTrue,
      );
      expect(
        dvAndroidMediaUsage(<String>[
          'DVBox< Map<String, Object?> >.audio(src)',
        ]).player,
        isTrue,
      );
    });

    test('a comment is not a call site', () {
      expect(
        dvAndroidMediaUsage(<String>[
          '// DVBox.video is how you would show a film\n'
              '/// See [DVBox.camera].\nvoid main() {}',
        ]).any,
        isFalse,
      );
    });
  });

  group('Java', () {
    test('the classes a used feature needs, in the bridge package', () {
      final Map<String, String> both = dvAndroidMediaSources(
        const DVAndroidMediaUsage(player: true, camera: true),
      );
      expect(
        both.keys,
        containsAll(<String>[
          dvAndroidMediaPlayerPath,
          dvAndroidMediaSessionPath,
          dvAndroidMediaServicePath,
          dvAndroidAudioFocusPath,
          dvAndroidCameraPath,
        ]),
      );
      for (final String source in both.values) {
        expect(source, startsWith('package dev.dartvel.jni;'));
        expect(source, contains('GENERATED by dartvel build'));
      }
      final Map<String, String> player = dvAndroidMediaSources(
        const DVAndroidMediaUsage(player: true, camera: false),
      );
      expect(player.keys, isNot(contains(dvAndroidCameraPath)));
      expect(dvAndroidMediaSources(const DVAndroidMediaUsage()), isEmpty);
    });

    test('the player draws into a Flutter texture and is polled, not called '
        'back', () {
      final String source = dvAndroidMediaSources(
        const DVAndroidMediaUsage(player: true),
      )[dvAndroidMediaPlayerPath]!;
      expect(source, contains('FlutterEngine.engineForId'));
      expect(source, contains('createSurfaceProducer'));
      expect(source, contains('public static String poll(long handle)'));
      expect(source, isNot(contains('MethodChannel')));
    });

    test(
      'every static method the Dart side calls exists with its signature',
      () {
        final Map<String, String> sources = dvAndroidMediaSources(
          const DVAndroidMediaUsage(player: true, camera: true),
        );
        // Whitespace-normalised: a declaration wrapped over two lines is
        // still the declaration.
        final String all = sources.values
            .join(' ')
            .replaceAll(RegExp(r'\s+'), ' ');
        for (final String method in dvAndroidMediaJavaMethods) {
          expect(all, contains('public static $method'), reason: method);
        }
      },
    );
  });

  group('Gradle', () {
    test('dependencies are added in one marked block, once', () {
      final String once = dvAndroidMediaGradle(
        _gradleKts,
        const DVAndroidMediaUsage(player: true, camera: true),
        kotlin: true,
      );
      expect(
        once,
        contains('implementation("androidx.media3:media3-exoplayer:'),
      );
      expect(once, contains('implementation("androidx.media3:media3-session:'));
      expect(once, contains('implementation("androidx.camera:camera-camera2:'));
      expect(once, contains('implementation("androidx.camera:camera-video:'));
      final String twice = dvAndroidMediaGradle(
        once,
        const DVAndroidMediaUsage(player: true, camera: true),
        kotlin: true,
      );
      expect(twice, once);
    });

    test('an application that stops using media loses the dependencies', () {
      final String added = dvAndroidMediaGradle(
        _gradleKts,
        const DVAndroidMediaUsage(player: true),
        kotlin: true,
      );
      expect(
        dvAndroidMediaGradle(added, const DVAndroidMediaUsage(), kotlin: true),
        _gradleKts,
      );
    });

    test('Groovy gets Groovy', () {
      final String groovy = dvAndroidMediaGradle(
        "android {\n}\n",
        const DVAndroidMediaUsage(camera: true),
        kotlin: false,
      );
      expect(
        groovy,
        contains("implementation 'androidx.camera:camera-lifecycle:"),
      );
      expect(groovy, isNot(contains('media3')));
    });
  });

  group('manifest', () {
    // The service and its permissions are for a player that opts into
    // background playback (3.50.11). Before, every DVBox.audio got them, and
    // ChopDesk's kitchen bell had to justify a media-playback foreground
    // service to Google Play.
    test('a background player gets INTERNET, the service and '
        'picture-in-picture', () {
      final String out = dvAndroidMediaManifest(
        _manifest,
        const DVAndroidMediaUsage(player: true, background: true),
      );
      expect(out, contains('android.permission.INTERNET'));
      expect(out, contains('android.permission.FOREGROUND_SERVICE"'));
      expect(out, contains('FOREGROUND_SERVICE_MEDIA_PLAYBACK'));
      expect(out, contains('dev.dartvel.jni.DartvelMediaService'));
      expect(out, contains('android:foregroundServiceType="mediaPlayback"'));
      expect(out, contains('androidx.media3.session.MediaSessionService'));
      expect(out, contains('android:supportsPictureInPicture="true"'));
      // The service sits inside <application>, the permissions outside it.
      expect(
        out.indexOf('DartvelMediaService'),
        greaterThan(out.indexOf('<application')),
      );
      expect(
        out.indexOf('FOREGROUND_SERVICE"'),
        lessThan(out.indexOf('<application')),
      );
    });

    test('a foreground player gets INTERNET and no service', () {
      final String out = dvAndroidMediaManifest(
        _manifest,
        const DVAndroidMediaUsage(player: true),
      );
      expect(out, contains('android.permission.INTERNET'));
      expect(out, isNot(contains('FOREGROUND_SERVICE')));
      // ExoPlayer's library manifest declares WAKE_LOCK; a foreground
      // player removes it rather than declaring it.
      expect(
        out,
        contains('android:name="android.permission.WAKE_LOCK"\n'
            '        tools:node="remove"/>'),
      );
      expect(out, isNot(contains('DartvelMediaService')));
    });

    test('is idempotent and reversible', () {
      const DVAndroidMediaUsage usage =
          DVAndroidMediaUsage(player: true, background: true);
      final String once = dvAndroidMediaManifest(_manifest, usage);
      expect(dvAndroidMediaManifest(once, usage), once);
      expect(
        dvAndroidMediaManifest(once, const DVAndroidMediaUsage()),
        _manifest,
      );
    });

    test('INTERNET is not declared twice', () {
      final String declared = _manifest.replaceFirst(
        '<application',
        '<uses-permission android:name="android.permission.INTERNET"/>\n    <application',
      );
      final String out = dvAndroidMediaManifest(
        declared,
        const DVAndroidMediaUsage(player: true),
      );
      expect('android.permission.INTERNET'.allMatches(out), hasLength(1));
    });

    test('the camera alone adds no service', () {
      final String out = dvAndroidMediaManifest(
        _manifest,
        const DVAndroidMediaUsage(camera: true),
      );
      expect(out, isNot(contains('DartvelMediaService')));
      expect(out, isNot(contains('supportsPictureInPicture')));
    });

    test('the permissions the camera box needs are asked for', () {
      expect(
        dvAndroidMediaPermissions(
          const DVAndroidMediaUsage(camera: true, recording: true),
        ),
        <String>['camera', 'microphone'],
      );
      // A camera that cannot record (a scanner, a photo box) has no microphone.
      expect(
        dvAndroidMediaPermissions(const DVAndroidMediaUsage(camera: true)),
        <String>['camera'],
      );
      expect(
        dvAndroidMediaPermissions(const DVAndroidMediaUsage(player: true)),
        isEmpty,
      );
    });
  });
}
