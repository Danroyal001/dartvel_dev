import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';

// docs:start media3d-video
// Playback is a mode of the box, so the box keeps its size, modifiers,
// gestures and semantics, and the source says what is played.
// The box's element owns the player, so leaving the page releases the
// decoder and the audio focus with it.
Widget trailer() => DVBox.video(
      const DVMediaSource.url('https://cdn.example.com/trailer.mp4'),
      captions: DVCaptions.track(
        'en',
        const DVMediaSource.url('https://cdn.example.com/trailer.en.vtt'),
      ),
      session: const DVMediaSession(title: 'Launch trailer'),
    ).modifier(const DVModifier().width(640));
// docs:end

// docs:start media3d-precache
// The first megabyte is on disk before the page that plays it opens.
Future<bool> warmTrailer() => DV.Platform.media.precache(
      const DVMediaSource.url('https://cdn.example.com/trailer.mp4'),
      bytes: 1024 * 1024,
    );
// docs:end

// docs:start media3d-camera
Widget scanner(void Function(DVFile photo) keep) =>
    DVBox.camera(lens: .back, onPhoto: keep);
// docs:end

// docs:start media3d-camera-device
// Two webcams, a capture card and the screen, by the names the system
// gives them. The id is what the box opens.
Future<List<DVCameraDevice>> sources() => DV.Platform.media.cameras();

Widget stageCamera(DVCameraDevice device) =>
    DVBox.camera(lens: device.lens, device: device.id, controls: .none);

// The display, previewed and recorded like a camera.
Widget sharedScreen() => DVBox.camera(lens: .screen, controls: .none);
// docs:end

// docs:start media3d-camera-meter
// The phone camera as a light meter: settings held still, and the light in
// the middle tenth of the frame read from the sensor's RAW photosites.
final DVCameraController meter = dvMakeCameraController(lens: .back);

Widget meterView() => DVBox.camera(controller: meter, controls: .none);

Future<DVCameraMeasurement?> readPatch() async {
  final DVCameraCapabilities can = meter.capabilities;
  if (!can.regionStatistics || !can.manualExposure) return null;
  await meter.lock(DVCameraManualSettings(
    sensitivity: .lowest,
    focus: can.manualFocus ? DVCameraFocus.closest : null,
    lockWhiteBalance: can.whiteBalanceLock,
  ));
  final DVCameraMeasurement reading = await meter.measure(
    const DVCameraMeasureRequest(
      region: 0.1,
      exposureTime: Duration(milliseconds: 4),
      raw: .preferred,
    ),
  );
  // Clipped: too much light for this exposure. Measure again, shorter.
  return reading.clipped ? null : reading;
}
// docs:end

// docs:start media3d-recorder
// Whatever the box draws -- a video, a camera, a lyric slide -- is what is
// recorded, at 720 lines.
final DVWidgetRecorder program = DVWidgetRecorder(quality: .hd720);

Widget programOut(Widget live) => DVBox.recorded(recorder: program, child: live);

// A private MP4 when it stops.
Future<void> record() => program.start();
Future<DVFile?> finish() => program.stop();

// Or live, to the RTMP URL and key a streaming service gives you.
Future<void> goLive(Uri ingest) => program.start(streamTo: ingest);
// docs:end

// docs:start media3d-scene
// A scene is a list of nodes, so what is in it is data a page builds rather
// than a sequence of calls into a renderer. The viewport reports how it had
// to degrade instead of quietly drawing less.
Widget mug(DVSceneAsset model) => DVBox.scene(
      DVScene(
        label: 'A stoneware mug, turning',
        nodes: <DVSceneNode>[
          DVModel3D(model).id('mug'),
          DVSceneCamera.orbit(distance: 2.5, controls: true),
          DVLight.directional(direction: const DVVec3(-1, -2, -1)).shadows(),
        ],
      ),
    );
// docs:end
