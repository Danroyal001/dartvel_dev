import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

// Audio and video, 3D scenes and spatial (XR) presentation. Most of each is a
// platform-independent runtime waiting on native backends, and the status
// boxes say which targets have none. Source: docs/spec-status.json.
@DVPage(
  title: 'Dartvel media, 3D and XR: players, scenes and spatial windows',
  description:
      'Players, recorders, 3D scenes and spatial windows in Dartvel, '
      'and which targets have a native player, renderer or headset '
      'binding today.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsMedia3dPage(BuildContext context) => const DocsArticle(
  page: DVRoutes.docsmedia3d,
  lead: <String>[
    'Players, recorders, 3D scenes and spatial windows share one rule: '
        'their state moves only when the device confirms it.',
    'Add dartvel_scene and enable scene3d to render scenes through '
        'Flutter Scene. Browser rendering is verified; native rendering '
        'depends on Flutter GPU support. Most targets have no native player '
        'or headset binding yet, and each section says which.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'media',
      title: 'Play audio and video, and record',
      children: <Widget>[
        Bullets(<String>[
          'DVBox.video and DVBox.audio own their player while they are on '
              'screen, and release it when the page closes.',
          'A player is not playing until the device says so, and a '
              'recording cut short by the app going to the background ends '
              'as interrupted, with the partial file kept.',
          'A YouTube or Vimeo link plays in that site\'s own player inside '
              'the page, loaded only when the reader presses Play; off the '
              'web the press opens the video\'s page.',
          'DVBox.chart(DVChart.bars(...)) draws a bar chart from data, and '
              'a screen reader reads every bar as its label and value.',
          'Protected content with no DRM adapter is refused up front, '
              'never played broken.',
          'Captions are WebVTT or SubRip files, shown as real text over '
              'the picture, so a screen reader reads them and Ctrl+F finds '
              'them.',
          'The built-in controls are labelled buttons in Tab order; a '
              'focused player answers k or space, j, l, m and c.',
          'A session puts the player on the lock screen, and its buttons '
              'drive the same player. On Linux that is MPRIS, so GNOME and '
              'KDE media controls, playerctl and headset buttons drive it.',
          'Remote files are read through a disk cache, and precache fetches '
              'the start of a video before anyone presses play.',
          'loop: true starts a video or song again from the beginning when it '
              'ends, for a background that plays all through a service.',
        ]),
        DocsCode('media3d-video'),
        DocsCode('media3d-precache'),
        DocsStatus(
          'Media Playback and Capture',
          missing: <String>[
            'Linux plays through GStreamer and draws video frames by copying '
                'each one, with no hardware path yet, so very large video is '
                'heavy on the processor. Linux has no lock-screen controls '
                'yet.',
            'The browser player and camera are written but not yet checked '
                'in a real browser.',
            'Android has generated Media3/CameraX bridges and JNI adapters, '
                'with unit-tested controller contracts. Playback, physical '
                'cameras and lock-screen controls need a device run. No '
                'Android screen capture or widget encoder yet.',
            'Apple event decoding is unit-tested, but iOS/macOS have no '
                'AVPlayer/AVFoundation backend or verified Apple build. '
                'No native player or camera backend for Windows or TVs.',
            'No casting.',
          ],
        ),
      ],
    ),
    DocsSection(
      id: 'camera',
      title: 'Show the camera, take photos and record',
      children: <Widget>[
        Bullets(<String>[
          'DVBox.camera opens the camera while it is on screen, closes it '
              'when the page closes or the app goes to the background, and '
              'opens it again when the app comes back.',
          'It is not ready until the device says so; a refused permission '
              'is a typed error, never an empty picture.',
          'Photos and clips are written where only your app can read them, '
              'and a clip is the same recording session recordVideo gives.',
          'A box that only takes pictures uses controls: .photo, which '
              'keeps the shutter, lens and flash and has no record button. '
              'On Android it then needs only the camera, not the microphone.',
          'A camera box you keep, in a signal or a field, is a DVCameraBox: '
              'write DVSignal<DVCameraBox?> and DVCameraBox.camera(...), and '
              'read its camera as box.camera.',
        ]),
        DocsCode('media3d-camera'),
        DocsText('With more than one camera, list them and open the one you '
            'want. The screen is opened the same way, as a lens.'),
        DocsCode('media3d-camera-device'),
        DocsStatus(
          'Media Playback and Capture',
          missing: <String>[
            'Linux cameras are webcams and capture cards (V4L2). The screen '
                'can be shared on X11 and in a browser. Wayland is not '
                'supported yet.',
            'The Linux camera was checked with a test picture source; no '
                'physical webcam was on the test machine.',
          ],
        ),
      ],
    ),
    DocsSection(
      id: 'record-screen',
      title: 'Record or stream part of the screen',
      children: <Widget>[
        Bullets(<String>[
          'DVBox.recorded marks what to record. Nothing changes on screen.',
          'start() records to a private MP4; start(streamTo:) sends it live '
              'to the RTMP address a streaming service gives you.',
          'Frames are what the box draws, at a fixed size. When the device '
              'falls behind, a frame is skipped so the recording stays in '
              'time.',
          'DV.Platform.media.recordingCapabilities says what this device can '
              'do; start() refuses with DVRecordingUnavailable where it '
              'cannot.',
        ]),
        DocsCode('media3d-recorder'),
        DocsStatus(
          'Media Playback and Capture',
          missing: <String>[
            'Recording and streaming work on Linux only so far.',
            'Streaming has been checked against an RTMP server on the same '
                'computer. It has not yet been tried with YouTube or Facebook.',
          ],
        ),
      ],
    ),
    DocsSection(
      id: 'scenes',
      title: 'Describe a 3D scene',
      children: <Widget>[
        DocsShell(<String>[
          'flutter pub add dartvel_scene',
          'dartvel build web',
        ]),
        DocsShell(<String>[
          '# pubspec.yaml',
          'dartvel:',
          '  scene3d:',
          '    enabled: true',
        ]),
        DocsText(
          'Enable scene3d before building. Dartvel installs the '
          'renderer and switches Flutter GPU on for native builds automatically.',
        ),
        Bullets(<String>[
          'A scene is a document of nodes, cameras and glTF assets with '
              'stated units and axes, and it round-trips exactly.',
          'Tapping picks the node under the finger by its real shape.',
          'Assets must come from your own storage or listed hosts, with a '
              'digest that is checked before use.',
          'Set dartvel.scene3d.enabled: true and add dartvel_scene: scenes '
              'then render through Flutter Scene, on Flutter GPU natively and '
              'WebGL2 in the browser, and the build switches Flutter GPU on '
              'for each platform for you.',
          'Boxes, spheres and planes take small JSON materials (base colour, '
              'metal, roughness, glow); glTF models load as they are.',
          'Where a device has no GPU support, the scene shows its poster and '
              'says why. It never shows a hole.',
        ]),
        DocsCode('media3d-scene'),
        DocsStatus(
          '3D Scenes',
          missing: <String>[
            'Environment maps, textures and .fmat shader materials are planned.',
            'No animation, physics or build-time asset import.',
            'Checked in a browser; Linux, Android, iOS, macOS and Windows '
                'are not yet checked on a device.',
          ],
        ),
      ],
    ),
    DocsSection(
      id: 'xr',
      title: 'Open a window in space',
      children: <Widget>[
        Bullets(<String>[
          'A window can be a volume or an immersive space, with comfort '
              'settings, on a headset or glasses.',
          'Passthrough asks for the camera first, and a world anchor is '
              'kept only with consent.',
        ]),
        DocsStatus(
          'XR: Spatial Presentation',
          missing: <String>[
            'No native XR binding on any target yet, so spatial windows are '
                'not available on a device.',
            'No `dartvel build` target for Android XR. Meta Horizon and '
                'visionOS build as 2D panels with a Dartvel Cloud plan.',
          ],
        ),
      ],
    ),
  ],
);
