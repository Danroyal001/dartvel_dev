import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_scene/dartvel_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(DVScene3D.reset);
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
