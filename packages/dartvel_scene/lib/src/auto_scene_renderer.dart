import 'dart:ui' as ui;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/src/observability/observability.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart'
    show DVSceneCanvasRenderer;
import 'package:flutter/foundation.dart';

import 'flutter_scene_renderer.dart';
import 'software_scene_renderer.dart';

/// Chooses a renderer per viewport before assets are uploaded.
final class DVAutoSceneRenderer extends ChangeNotifier
    implements DVSceneCanvasRenderer {
  DVAutoSceneRenderer({DVSceneCanvasRenderer Function()? gpuFactory})
    : _gpuFactory = gpuFactory ?? DVFlutterSceneRenderer.new;
  final DVSceneCanvasRenderer Function() _gpuFactory;
  DVSceneCanvasRenderer? _active;
  bool _disposed = false;
  @override
  String get name => _active?.name ?? 'auto';
  @override
  Future<DV3DDegradation> initialize() async {
    DVSceneCanvasRenderer? gpu;
    try {
      gpu = _gpuFactory();
      if (await gpu.initialize() == .none) {
        if (_disposed) {
          gpu.dispose();
          return .disabledByConfig;
        }
        _active = gpu;
        if (gpu is Listenable) (gpu as Listenable).addListener(notifyListeners);
        return .none;
      }
    } catch (_) {
      // Construction and initialization both fail on unsupported embedders.
    }
    gpu?.dispose();
    if (_disposed) return .disabledByConfig;
    _active = DVSoftwareSceneRenderer();
    DVObservability.log(
      'Flutter GPU unavailable; using software scene renderer.',
      level: DVLogLevel.info,
      code: 'DV-3D-SOFTWARE',
    );
    return await _active!.initialize();
  }

  @override
  DVSceneResource upload(
    String key,
    DVSceneAsset asset,
    DVSceneAssetState state,
  ) => _active!.upload(key, asset, state);
  @override
  void release(DVSceneResource resource) => _active?.release(resource);
  @override
  void render(DVSceneFrame frame) => _active?.render(frame);
  @override
  void paint(ui.Canvas canvas, ui.Size size, DVSceneFrame frame) =>
      _active?.paint(canvas, size, frame);
  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final active = _active;
    if (active is Listenable) {
      (active as Listenable).removeListener(notifyListeners);
    }
    active?.dispose();
    super.dispose();
  }
}
