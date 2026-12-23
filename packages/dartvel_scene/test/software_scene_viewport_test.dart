import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_scene/dartvel_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(DVScene3D.reset);
  testWidgets('unchanged parent rebuild does not repaint a scene', (
    tester,
  ) async {
    final renderer = CountingSoftware();
    DVScene3D.configure(renderer: () => renderer);
    final rebuild = ValueNotifier(0);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ValueListenableBuilder<int>(
            valueListenable: rebuild,
            builder: (context, value, child) => SizedBox(
              width: 400,
              height: 225,
              child: DVBox.scene(
                DVScene(
                  nodes: [
                    DVMesh.box(const DVVec3(1, 1, 1)),
                    DVSceneCamera.orbit(distance: 5, controls: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final paints = renderer.paints;
    expect(paints, greaterThan(0));
    rebuild.value++;
    await tester.pumpAndSettle();
    expect(renderer.paints, paints);
    await tester.drag(find.byType(DVSceneViewport), const Offset(80, 0));
    await tester.pumpAndSettle();
    expect(renderer.paints, greaterThan(paints));
    await tester.pumpWidget(const SizedBox());
    rebuild.dispose();
  });
  testWidgets('software viewport keeps its label and repaints on drag orbit', (
    tester,
  ) async {
    DVFlutterScene.install(renderer: 'software');
    final controller = DVSceneController();
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Center(
            child: SizedBox(
              width: 400,
              height: 225,
              child: DVBox.scene(
                DVScene(
                  label: 'Street scene',
                  nodes: [
                    DVMesh.box(const DVVec3(1, 1, 1)),
                    DVSceneCamera.orbit(distance: 5, controls: true),
                  ],
                ),
                controller: controller,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.isRendering, isTrue);
    expect(find.bySemanticsLabel('Street scene'), findsOneWidget);
    final yaw = controller.view!.yaw;
    await tester.drag(find.byType(DVSceneViewport), const Offset(80, 0));
    await tester.pump();
    expect(controller.view!.yaw, isNot(yaw));
    expect(controller.isRendering, isTrue);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    semantics.dispose();
  });
}

final class CountingSoftware implements DVSceneCanvasRenderer {
  final software = DVSoftwareSceneRenderer();
  int paints = 0;
  @override
  String get name => software.name;
  @override
  DV3DDegradation initialize() => software.initialize();
  @override
  void dispose() => software.dispose();
  @override
  void release(DVSceneResource resource) => software.release(resource);
  @override
  void render(DVSceneFrame frame) => software.render(frame);
  @override
  DVSceneResource upload(
    String key,
    DVSceneAsset asset,
    DVSceneAssetState state,
  ) => software.upload(key, asset, state);
  @override
  void paint(Canvas canvas, Size size, DVSceneFrame frame) {
    paints++;
    software.paint(canvas, size, frame);
  }
}
