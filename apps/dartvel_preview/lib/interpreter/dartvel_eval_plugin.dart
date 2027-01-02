/// The Dartvel half of what a release build of Preview can run: dart_eval
/// wrappers for Dartvel's primitives, and the few eval-side sources that
/// stand in for the generated client in Preview.
///
/// `dartvel dev` compiles a project against exactly these declarations (they
/// are exported to the CLI by `tool/export_preview_bindings.dart`), so a
/// project that reaches for anything else is refused on the developer's
/// machine, with the missing piece named, rather than failing on the device.
library;

import 'package:dart_eval/dart_eval_bridge.dart';

import 'bridges/primitives.dart';
import 'bridges/signals.dart';

/// The library a project's generated barrel becomes in Preview.
/// The library a project's generated barrel becomes in Preview, as a package
/// path (`dartvel_flutter/preview.dart`).
const String dvPreviewLibraryName = 'dartvel_flutter/preview.dart';
const String dvPreviewLibrary = 'package:$dvPreviewLibraryName';

/// What `dartvel_client.dart` gives a page in Preview, in eval-side Dart.
///
/// `DV.run()` is the project's `main` asking to start. Preview is the shell
/// that starts it, so here it records the request and Preview opens the
/// project's pages; a `main` that never calls it is reported, not guessed at.
const String _previewSource = r'''
import 'package:flutter/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart' as dartvel;
export 'package:dartvel_flutter/dartvel_flutter.dart';

class DV {
  static bool started = false;
  static void run() {
    started = true;
  }
}

extension DVSignalContextX on BuildContext {
  dartvel.DVSignal<T> signal<T>(T initialValue) => dartvel.signal<T>(this, initialValue);
}
''';

/// The Material library a Dartvel page imports, which is Flutter's Material
/// in Preview.
const String _materialUiSource = r'''
export 'package:flutter/material.dart';
''';

class DartvelPreviewPlugin implements EvalPlugin {
  const DartvelPreviewPlugin();

  @override
  String get identifier => 'package:dartvel_flutter';

  @override
  void configureForCompile(BridgeDeclarationRegistry registry) {
    $DVAlign.configureForCompile(registry);
    $DVCrossAlign.configureForCompile(registry);
    $DVModifier.configureForCompile(registry);
    $DVText.configureForCompile(registry);
    $DVBox.configureForCompile(registry);
    $DVReadableSignal.configureForCompile(registry);
    $DVSignal.configureForCompile(registry);
    registry.defineBridgeTopLevelFunction($signalFn.$declaration);
    registry.addSource(DartSource(dvPreviewLibrary, _previewSource));
    registry.addSource(
      DartSource('package:material_ui/material_ui.dart', _materialUiSource),
    );
  }

  @override
  void configureForRuntime(Runtime runtime) {
    $DVAlign.configureForRuntime(runtime);
    $DVCrossAlign.configureForRuntime(runtime);
    $DVModifier.configureForRuntime(runtime);
    $DVText.configureForRuntime(runtime);
    $DVBox.configureForRuntime(runtime);
    $DVReadableSignal.configureForRuntime(runtime);
    $DVSignal.configureForRuntime(runtime);
    $signalFn.configureForRuntime(runtime);
  }
}
