/// A window pinned to a display: sent there full screen, kept there, taken off
/// it when the display goes and sent back when it returns.
///
/// This is what a projector output is. The person running the service plugs
/// the projector in after the program has started, unplugs it between services
/// and plugs it back in, and in all of that the operator's own window must stay
/// where they are working and the output must never end up in front of the
/// room on the wrong screen. Nothing in Windows or X11 does that by itself, so
/// the framework does, for every application and every platform that can place
/// a window on a display.
///
/// The decisions are in [DVPinPlanner], which is pure; [DVDisplayPin] runs them
/// on a timer against whatever the window can do.
library dartvel.windowing.display_pin;

import 'dart:async';

import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import 'displays.dart';

/// What a pin asks of its window.
abstract interface class DVPinTarget {
  /// Full screen on [displayId] (moving there first), or out of full screen
  /// when [on] is false. False when the platform refused.
  Future<bool> fullscreen(bool on, {String? displayId});

  /// Moves the window onto [displayId], leaving it as large as it was.
  Future<bool> moveTo(String displayId);
}

/// A pin target that can say where its window really is.
///
/// "Yes" from the platform is not the window being there. On Windows a window
/// sent to a monitor with another scale is resized by the scale change, a
/// window asked for before it exists is placed when it is created, and the
/// first frame shows it; any of that can leave the output on the operator's
/// screen while the pin believes it placed it. A target that implements this
/// is checked against its display at every check and placed again when it is
/// not there.
abstract interface class DVPinVerifiable {
  /// The window's rectangle on the desktop in physical pixels, or null when
  /// it cannot be read (yet).
  Future<Rect?> placedRect();
}

/// Where a pinned window was put, remembered so a display that changes under
/// it (another resolution, another position) is noticed and the window is put
/// again, and one that did not change is left alone.
@immutable
final class DVPinPlacement {
  const DVPinPlacement(this.displayId, this.key);

  factory DVPinPlacement.of(DVDisplay display) => DVPinPlacement(
        display.id,
        '${display.id}|${display.bounds.left},${display.bounds.top},'
            '${display.bounds.width},${display.bounds.height}|${display.devicePixelRatio}',
      );

  final String displayId;
  final String key;

  @override
  bool operator ==(Object other) => other is DVPinPlacement && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// What to do next about a pinned window.
sealed class DVPinPlan {
  const DVPinPlan();
}

/// Go full screen on [display].
final class DVPinPlace extends DVPinPlan {
  const DVPinPlace(this.display);
  final DVDisplay display;
}

/// The display is gone: leave full screen and sit on [fallback] (the primary
/// display), or nowhere in particular when there is none.
final class DVPinRelease extends DVPinPlan {
  const DVPinRelease(this.fallback);
  final DVDisplay? fallback;
}

final class DVPinStay extends DVPinPlan {
  const DVPinStay();
}

abstract final class DVPinPlanner {
  /// Whether a window at [windowRect] fills [display], to the pixel or two
  /// that rounding a scale leaves.
  static bool covers(Rect windowRect, DVDisplay display) {
    final Rect wanted = display.physicalBounds;
    const double slack = 2;
    return (windowRect.left - wanted.left).abs() <= slack &&
        (windowRect.top - wanted.top).abs() <= slack &&
        (windowRect.right - wanted.right).abs() <= slack &&
        (windowRect.bottom - wanted.bottom).abs() <= slack;
  }

  /// [windowRect] is where the window really is (physical pixels) when the
  /// target can say; a window believed placed that does not cover its display
  /// is placed again.
  static DVPinPlan plan({
    required DVDisplayHint hint,
    required List<DVDisplay> displays,
    required DVPinPlacement? placedOn,
    Rect? windowRect,
  }) {
    final DVDisplay? target = DVDisplays.resolve(displays, hint).display;
    if (target != null) {
      if (DVPinPlacement.of(target) != placedOn) return DVPinPlace(target);
      if (windowRect != null && !covers(windowRect, target)) return DVPinPlace(target);
      return const DVPinStay();
    }
    if (placedOn == null) return const DVPinStay();
    DVDisplay? primary;
    for (final DVDisplay display in displays) {
      if (display.isPrimary) primary = display;
    }
    return DVPinRelease(primary);
  }
}

enum DVPinStatus {
  /// The display is not there (yet, or any more); the window is where it was
  /// put instead.
  waiting,

  /// The window is full screen on its display.
  placed,
}

/// Keeps one window on one display. Dispose it when the window closes.
final class DVDisplayPin {
  DVDisplayPin(
    this._target,
    this._hint, {
    required Future<List<DVDisplay>> Function() read,
    Duration watch = const Duration(seconds: 2),
  }) : _read = read {
    _timer = Timer.periodic(watch, (_) => unawaited(check()));
    unawaited(check());
  }

  /// A pin that is only ever checked by hand.
  @visibleForTesting
  DVDisplayPin.forTest(
    this._target,
    this._hint, {
    required Future<List<DVDisplay>> Function() read,
  }) : _read = read;

  final DVPinTarget _target;
  final Future<List<DVDisplay>> Function() _read;
  DVDisplayHint _hint;
  Timer? _timer;
  bool _disposed = false;
  DVPinPlacement? _placed;
  Future<void>? _running;
  bool _again = false;

  final ValueNotifier<DVPinStatus> _status = ValueNotifier<DVPinStatus>(DVPinStatus.waiting);
  final ValueNotifier<DVDisplay?> _display = ValueNotifier<DVDisplay?>(null);

  ValueListenable<DVPinStatus> get status => _status;

  /// The display the window is on while [status] is placed.
  ValueListenable<DVDisplay?> get display => _display;

  /// Looks at the displays now and does what is needed. Checks never overlap:
  /// one asked for while another runs is run once more after it.
  Future<void> check() {
    if (_disposed) return Future<void>.value();
    final Future<void>? running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    final Future<void> run = _run().whenComplete(() => _running = null);
    _running = run;
    return run;
  }

  Future<void> _run() async {
    do {
      _again = false;
      List<DVDisplay> displays;
      try {
        displays = await _read();
      } on Object {
        // No list this time: keep things as they are and look again later.
        return;
      }
      if (_disposed) return;
      final Rect? where = _placed != null ? await _rect(_target) : null;
      if (_disposed) return;
      final DVPinPlan plan = DVPinPlanner.plan(hint: _hint, displays: displays, placedOn: _placed, windowRect: where);
      switch (plan) {
        case DVPinPlace(:final DVDisplay display):
          final bool done = await _target.fullscreen(true, displayId: display.id);
          if (_disposed) return;
          // Believed only once the window is seen there, where it can be seen:
          // no rectangle yet (the window is still being made) is checked again
          // at the next look.
          final Rect? landed = done ? await _rect(_target) : null;
          if (_disposed) return;
          if (done && landed != null && !DVPinPlanner.covers(landed, display)) {
            _placed = null;
            _display.value = null;
            _status.value = DVPinStatus.waiting;
          } else if (done) {
            _placed = DVPinPlacement.of(display);
            _display.value = display;
            _status.value = DVPinStatus.placed;
          } else {
            _placed = null;
            _display.value = null;
            _status.value = DVPinStatus.waiting;
          }
        case DVPinRelease(:final DVDisplay? fallback):
          await _target.fullscreen(false);
          if (fallback != null && !_disposed) await _target.moveTo(fallback.id);
          _placed = null;
          _display.value = null;
          _status.value = DVPinStatus.waiting;
        case DVPinStay():
          break;
      }
    } while (_again && !_disposed);
  }

  /// Where the window is, when [target] can say; null otherwise.
  static Future<Rect?> _rect(DVPinTarget target) async {
    if (target is! DVPinVerifiable) return null;
    try {
      return await (target as DVPinVerifiable).placedRect();
    } on Object {
      return null;
    }
  }

  /// Pins to another display from now on.
  Future<void> moveToHint(DVDisplayHint hint) {
    _hint = hint;
    _placed = null;
    return check();
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _status.dispose();
    _display.dispose();
  }
}
