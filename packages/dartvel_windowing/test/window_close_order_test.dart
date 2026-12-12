// Closing a window must not destroy its native window in the turn the window left the list.
//
// Found on a virtual three-display Linux machine (Media-Bits tool/sim, docs/testing/displays.md): closing the
// projector window repeatedly ended the process with
// `g_mutex_clear() called on uninitialised or locked mutex`. Flutter's Linux embedder clears the view
// renderer's frame mutex when GTK disposes the view (gtk_widget_destroy runs dispose at once), while the raster
// thread can still be presenting a frame of that view under the same mutex (flutter/flutter#196679, fixed on
// Flutter main in December 2026 and in no stable release yet). The embedder cannot be patched from here, so the
// window layer stops giving it the chance: the surface's content leaves the widget tree first, the engine
// rasters one more frame, and only then is the native window destroyed.
import 'dart:async';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_windowing/dartvel_windowing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Factory implements DVWindowSurfaceFactory {
  final List<String> destroyed = <String>[];

  @override
  DVWindowSurface create(DVWindow window, Widget content) => _Surface(window, content, destroyed);
}

class _Surface implements DVWindowSurface {
  _Surface(this.window, this.content, this._destroyed);
  @override
  final DVWindow window;
  @override
  final Widget content;
  final List<String> _destroyed;

  @override
  bool setFullscreen(bool fullscreen, {DVDisplay? on}) => true;

  @override
  void destroy() => _destroyed.add(window.route.path);
}

DVWindow _window(String path) => DVWindow(
      route: DVRouteTarget(path),
      kind: DVWindowKind.regular,
      presentation: DVWindowPresentation.window,
      degradation: DVWindowDegradation.none,
    );

void main() {
  test('a window that left the list is not destroyed in the same turn', () {
    final factory = _Factory();
    final surfaces = DVWindowSurfaces(
      factory: factory,
      contentFor: (DVWindow w) => Text(w.route.path, textDirection: TextDirection.ltr),
    );
    surfaces.markFirstFrame();
    final operator = _window('/operator');
    final projector = _window('/projector');
    surfaces.sync(<DVWindow>[operator, projector]);

    surfaces.sync(<DVWindow>[operator]);

    expect(surfaces.live.map((s) => s.window.route.path), <String>['/operator'],
        reason: 'the closed window\'s content must leave the widget tree at once');
    expect(factory.destroyed, isEmpty,
        reason: 'destroying in the same turn races the raster thread presenting the last frame');
  });
  DVWindowSurfaces build(_Factory factory, Future<void> Function() fence, {Duration? timeout}) {
    final surfaces = DVWindowSurfaces(
      factory: factory,
      contentFor: (DVWindow w) => Text(w.route.path, textDirection: TextDirection.ltr),
      rasterFence: fence,
      closeTimeout: timeout ?? const Duration(seconds: 5),
    );
    surfaces.markFirstFrame();
    return surfaces;
  }

  test('the native window is destroyed once the frame after the removal has been rastered', () async {
    final factory = _Factory();
    final frame = Completer<void>();
    final surfaces = build(factory, () => frame.future);
    final operator = _window('/operator');
    surfaces.sync(<DVWindow>[operator, _window('/projector')]);

    surfaces.sync(<DVWindow>[operator]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(factory.destroyed, isEmpty, reason: 'the frame has not been rastered yet');

    frame.complete();
    await surfaces.settled;
    expect(factory.destroyed, <String>['/projector']);
  });

  test('a window that waits for a frame that never comes is still destroyed', () async {
    final factory = _Factory();
    final surfaces = build(factory, () => Completer<void>().future, timeout: const Duration(milliseconds: 30));
    final operator = _window('/operator');
    surfaces.sync(<DVWindow>[operator, _window('/projector')]);

    surfaces.sync(<DVWindow>[operator]);
    await surfaces.settled;

    expect(factory.destroyed, <String>['/projector']);
  });

  test('a fence that fails does not keep the native window open', () async {
    final factory = _Factory();
    final surfaces = build(factory, () => Future<void>.error(StateError('no binding')));
    final operator = _window('/operator');
    surfaces.sync(<DVWindow>[operator, _window('/projector')]);

    surfaces.sync(<DVWindow>[operator]);
    await surfaces.settled;

    expect(factory.destroyed, <String>['/projector']);
  });

  test('every closed window is destroyed exactly once', () async {
    final factory = _Factory();
    final surfaces = build(factory, () async {});
    final operator = _window('/operator');
    final projector = _window('/projector');
    final stage = _window('/stage');
    surfaces.sync(<DVWindow>[operator, projector, stage]);

    surfaces.sync(<DVWindow>[operator]);
    surfaces.sync(<DVWindow>[operator]);
    await surfaces.settled;

    expect(factory.destroyed..sort(), <String>['/projector', '/stage']);
  });

  test('closing the app destroys what was waiting at once', () {
    final factory = _Factory();
    final surfaces = build(factory, () => Completer<void>().future);
    final operator = _window('/operator');
    surfaces.sync(<DVWindow>[operator, _window('/projector')]);
    surfaces.sync(<DVWindow>[operator]);

    surfaces.dispose();

    expect(factory.destroyed, <String>['/operator', '/projector']);
  });
}
