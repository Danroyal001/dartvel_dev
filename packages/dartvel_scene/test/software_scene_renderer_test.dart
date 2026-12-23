import 'dart:ui' as ui;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/src/observability/observability.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart'
    show DVSceneCanvasRenderer;
import 'package:dartvel_scene/dartvel_scene.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<int>> pixels(
  DVSceneCanvasRenderer renderer,
  DVSceneFrame frame,
) async {
  final recorder = ui.PictureRecorder();
  renderer.render(frame);
  renderer.paint(ui.Canvas(recorder), const ui.Size(100, 100), frame);
  final picture = recorder.endRecording();
  final image = await picture.toImage(100, 100);
  final bytes = (await image.toByteData())!.buffer.asUint8List().toList();
  image.dispose();
  picture.dispose();
  return bytes;
}

DVSceneFrame sphere({
  double yaw = 0,
  List<DVSceneLightDraw> lights = const [],
}) => DVSceneFrame(
  view: DVSceneView.orbit(distance: 5, yaw: yaw),
  width: 100,
  height: 100,
  lights: lights,
  draws: [
    DVSceneDraw(
      nodeId: 'sphere',
      world: DVMat4.translation(const DVVec3(0.6, 0, 0)),
      primitive: DVScenePrimitive.sphere(0.7),
    ),
  ],
);
void main() {
  test('reflected box retains outward faces and lighting', () async {
    final renderer = DVSoftwareSceneRenderer();
    DVSceneFrame box(DVMat4 world, {bool mirrored = false}) => DVSceneFrame(
      view: DVSceneView.orbit(distance: 5, yaw: 0.4, pitch: 0.3),
      width: 100,
      height: 100,
      mirrored: mirrored,
      draws: [
        DVSceneDraw(
          nodeId: 'box',
          world: world,
          primitive: const DVScenePrimitive.box(DVVec3(1, 1, 1)),
        ),
      ],
      lights: [
        DVSceneLightDraw(
          nodeId: 'sun',
          world: DVMat4.identity(),
          light: const DVSceneLight.directional(direction: DVVec3(-1, -2, -3)),
        ),
      ],
    );
    final original = await pixels(renderer, box(DVMat4.identity()));
    expect(
      await pixels(renderer, box(DVMat4.scaling(const DVVec3(-1, 1, 1)))),
      original,
    );
    expect(
      await pixels(
        renderer,
        box(DVMat4.scaling(const DVVec3(1, 1, -1)), mirrored: true),
      ),
      original,
    );
    renderer.dispose();
  });
  test('large software viewport paints at full size', () async {
    final renderer = DVSoftwareSceneRenderer();
    final frame = DVSceneFrame(
      view: DVSceneView.orbit(distance: 5),
      width: 800,
      height: 450,
      draws: [
        DVSceneDraw(
          nodeId: 'box',
          world: DVMat4.identity(),
          primitive: const DVScenePrimitive.box(DVVec3(1, 1, 1)),
        ),
      ],
    );
    final recorder = ui.PictureRecorder();
    renderer.paint(ui.Canvas(recorder), const ui.Size(800, 450), frame);
    final picture = recorder.endRecording();
    final image = await picture.toImage(800, 450);
    final bytes = (await image.toByteData())!;
    expect(bytes.getUint8((225 * 800 + 400) * 4 + 3), 255);
    image.dispose();
    picture.dispose();
    renderer.dispose();
  });

  test(
    'triangle depth sorting keeps near red box over later far blue box',
    () async {
      final renderer = DVSoftwareSceneRenderer();
      const asset = DVSceneAsset(
        kind: .material,
        source: .bundled,
        reference: 'paint.json',
      );
      final red = renderer.upload(
        'red',
        asset,
        DVSceneAssetState.debugReady('{"baseColor":"#FF0000"}'.codeUnits),
      );
      final blue = renderer.upload(
        'blue',
        asset,
        DVSceneAssetState.debugReady('{"baseColor":"#0000FF"}'.codeUnits),
      );
      final frame = DVSceneFrame(
        view: DVSceneView.orbit(distance: 5),
        width: 100,
        height: 100,
        draws: [
          DVSceneDraw(
            nodeId: 'near',
            world: DVMat4.translation(const DVVec3(0, 0, 1)),
            primitive: const DVScenePrimitive.box(DVVec3(1, 1, 1)),
            material: red,
          ),
          DVSceneDraw(
            nodeId: 'far',
            world: DVMat4.identity(),
            primitive: const DVScenePrimitive.box(DVVec3(1, 1, 1)),
            material: blue,
          ),
        ],
      );
      final image = await pixels(renderer, frame);
      final index = (50 * 100 + 50) * 4;
      expect(image[index], greaterThan(0));
      expect(image[index + 2], 0);
      renderer.release(red);
      renderer.release(blue);
      renderer.dispose();
    },
  );
  test('emissive colour remains visible with no lights', () async {
    final renderer = DVSoftwareSceneRenderer();
    const asset = DVSceneAsset(
      kind: .material,
      source: .bundled,
      reference: 'paint.json',
    );
    final material = renderer.upload(
      'glow',
      asset,
      DVSceneAssetState.debugReady(
        '{"baseColor":"#000000","emissive":"#00FF00"}'.codeUnits,
      ),
    );
    final frame = DVSceneFrame(
      view: DVSceneView.orbit(distance: 5),
      width: 100,
      height: 100,
      draws: [
        DVSceneDraw(
          nodeId: 'glow',
          world: DVMat4.identity(),
          primitive: const DVScenePrimitive.box(DVVec3(1, 1, 1)),
          material: material,
        ),
      ],
    );
    final image = await pixels(renderer, frame);
    final index = (50 * 100 + 50) * 4;
    expect(image.sublist(index, index + 4), [0, 255, 0, 255]);
    renderer.release(material);
    renderer.dispose();
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  test('lit sphere and box software raster golden', () async {
    final renderer = DVSoftwareSceneRenderer();
    final frame = DVSceneFrame(
      view: DVSceneView.orbit(distance: 6, yaw: 0.4, pitch: 0.3),
      width: 100,
      height: 100,
      draws: [
        DVSceneDraw(
          nodeId: 'box',
          world: DVMat4.translation(const DVVec3(-0.8, 0, 0)),
          primitive: const DVScenePrimitive.box(DVVec3(1, 1, 1)),
        ),
        DVSceneDraw(
          nodeId: 'sphere',
          world: DVMat4.translation(const DVVec3(0.8, 0, 0)),
          primitive: DVScenePrimitive.sphere(0.6),
        ),
      ],
      lights: [
        DVSceneLightDraw(
          nodeId: 'sun',
          world: DVMat4.identity(),
          light: const DVSceneLight.directional(direction: DVVec3(-1, -2, -3)),
        ),
      ],
    );
    final recorder = ui.PictureRecorder();
    renderer.paint(ui.Canvas(recorder), const ui.Size(100, 100), frame);
    final picture = recorder.endRecording();
    final image = await picture.toImage(100, 100);
    await expectLater(
      image,
      matchesGoldenFile('goldens/software_primitives.png'),
    );
    image.dispose();
    picture.dispose();
    renderer.dispose();
  });

  test('80 mixed primitives paint within a 30fps CPU budget at 800x450', () {
    final renderer = DVSoftwareSceneRenderer();
    final frame = DVSceneFrame(
      view: DVSceneView.orbit(distance: 24, yaw: 0.3, pitch: 0.5),
      width: 800,
      height: 450,
      draws: [
        for (int i = 0; i < 80; i++)
          DVSceneDraw(
            nodeId: 'mesh$i',
            world: DVMat4.translation(
              DVVec3((i % 10) * 2.0 - 10, 0, (i ~/ 10) * 2.0 - 8),
            ),
            primitive: i % 3 == 0
                ? DVScenePrimitive.sphere(0.6)
                : const DVScenePrimitive.box(DVVec3(1, 2, 1)),
          ),
      ],
    );
    final watch = Stopwatch();
    for (int i = 0; i < 130; i++) {
      final recorder = ui.PictureRecorder();
      if (i == 10) watch.start();
      renderer.paint(ui.Canvas(recorder), const ui.Size(800, 450), frame);
      recorder.endRecording().dispose();
    }
    watch.stop();
    final milliseconds = watch.elapsedMicroseconds / 1000 / 120;
    print(
      'CPU 80 meshes: $milliseconds ms/frame (Canvas recording; raster/compositor excluded)',
    );
    expect(milliseconds, lessThan(1000 / 30));
    renderer.dispose();
  });

  test('sphere remains visible and moves when orbit changes', () async {
    final renderer = DVSoftwareSceneRenderer();
    final first = await pixels(renderer, sphere());
    final turned = await pixels(renderer, sphere(yaw: 1.2));
    expect(first.where((v) => v != 0).length, greaterThan(100));
    expect(turned, isNot(first));
    renderer.dispose();
  });
  test('directional lighting changes sphere pixels', () async {
    final renderer = DVSoftwareSceneRenderer();
    final dark = await pixels(renderer, sphere());
    final lit = await pixels(
      renderer,
      sphere(
        lights: [
          DVSceneLightDraw(
            nodeId: 'sun',
            light: const DVSceneLight.directional(direction: DVVec3(0, 0, -1)),
            world: DVMat4.identity(),
          ),
        ],
      ),
    );
    expect(
      lit.fold<int>(0, (s, v) => s + v),
      greaterThan(dark.fold<int>(0, (s, v) => s + v)),
    );
    renderer.dispose();
  });

  test("automatic selection survives thrown GPU initialization", () async {
    DVObservability.resetLogging();
    final gpu = FailingGpu();
    final renderer = DVAutoSceneRenderer(gpuFactory: () => gpu);
    expect(await renderer.initialize(), DV3DDegradation.none);
    expect(renderer.name, "software");
    expect(gpu.disposed, isTrue);
    final image = await pixels(renderer, sphere());
    expect(image.where((v) => v != 0).length, greaterThan(100));
    expect(
      DVObservability.recentLogs.where((r) => r.code == 'DV-3D-SOFTWARE'),
      hasLength(1),
    );
    renderer.dispose();
  });
  test('software paints an opaque box without GPU', () async {
    final renderer = DVSoftwareSceneRenderer();
    expect(await renderer.initialize(), DV3DDegradation.none);
    final frame = DVSceneFrame(
      view: DVSceneView.orbit(distance: 5),
      width: 100,
      height: 100,
      draws: [
        DVSceneDraw(
          nodeId: 'box',
          world: DVMat4.identity(),
          primitive: const DVScenePrimitive.box(DVVec3(1, 1, 1)),
        ),
      ],
    );
    final recorder = ui.PictureRecorder();
    renderer.paint(ui.Canvas(recorder), const ui.Size(100, 100), frame);
    final picture = recorder.endRecording();
    final image = await picture.toImage(100, 100);
    final bytes = (await image.toByteData())!;
    expect(bytes.getUint8((50 * 100 + 50) * 4 + 3), 255);
    image.dispose();
    picture.dispose();
    renderer.dispose();
  });
}

final class FailingGpu implements DVSceneCanvasRenderer {
  bool disposed = false;
  @override
  String get name => 'failing';
  @override
  DV3DDegradation initialize() => throw StateError('no GPU');
  @override
  void dispose() {
    disposed = true;
  }

  @override
  void paint(ui.Canvas c, ui.Size s, DVSceneFrame f) =>
      throw StateError('paint GPU');
  @override
  void render(DVSceneFrame f) => throw StateError('render GPU');
  @override
  DVSceneResource upload(String k, DVSceneAsset a, DVSceneAssetState s) =>
      throw StateError('upload GPU');
  @override
  void release(DVSceneResource r) => throw StateError('release GPU');
}
