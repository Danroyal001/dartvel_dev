/// GPU and Canvas software renderers behind `DVBox.scene`.
///
/// Call [DVFlutterScene.install] once at startup (the generated runtime does
/// it for a project with `dartvel.scene3d.enabled: true`). Every scene after
/// that tries Flutter GPU (WebGL2 in a browser), falling back to software
/// primitive rendering when GPU initialization fails.
library dartvel_scene;

export 'src/auto_scene_renderer.dart';
export 'src/flutter_scene_renderer.dart';
export 'src/scene_material.dart';
export 'src/software_gltf.dart';
export 'src/software_scene_renderer.dart';
