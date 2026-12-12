/// Tab right after typing must not leave the typed text behind.
///
/// Found with Media-Bits' test rig (tool/sim/scenario-typing.sh): 21 characters
/// typed at 40 ms a key with Tab straight after kept the first 10 in the field,
/// and the other 11 were not in the next field either. On Linux the engine
/// hands a key to the framework first and only turns it into text (through the
/// input method) once the framework answers that it did not use it, so the
/// text of a printable key reaches the framework a round trip after the key.
/// Tab is used by the framework at once, and when the machine is slow enough
/// that the keys queue up, Tab is acted on before the text of the keys before
/// it has arrived: the field has closed its connection by then and the engine's
/// late text is for a client that is gone.
///
/// The page shell answers Tab with [DVLazyNextFocusAction]; before the focus
/// leaves a field somebody has just typed into, it waits for the text that is
/// still on its way. A field that nobody typed into moves at once, and a field
/// whose text has already arrived waits only for a short quiet.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

abstract final class DVTypedText {
  /// How long after a typed key Tab is treated as "right after typing".
  static const Duration recently = Duration(milliseconds: 500);

  /// One look at the field is this long.
  static const Duration tick = Duration(milliseconds: 10);

  /// Quiet looks (no key, no change to the field) that end the wait.
  static const int quietTicks = 6;

  /// Most looks the wait takes, so a field that keeps changing cannot hold Tab.
  static const int mostTicks = 40;

  static DateTime? _lastTyped;

  /// Keys and changes seen so far; the wait is over when it stops moving.
  static int _activity = 0;

  /// What time it is. Replaceable, for tests.
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  /// Starts watching the keyboard for printable keys. Safe to call again: the
  /// handler is put back each time rather than remembered, because a keyboard
  /// that was reset (a test's, a hot restart's) forgets its handlers.
  static void ensureTracking() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  static bool _onKey(KeyEvent event) {
    if (event is KeyUpEvent) return false;
    final String? text = event.character;
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    if (text != null &&
        text.isNotEmpty &&
        text.codeUnitAt(0) >= 0x20 &&
        text.codeUnitAt(0) != 0x7f &&
        !keyboard.isControlPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isAltPressed) {
      _lastTyped = now();
      _activity++;
    }
    return false;
  }

  /// Whether a printable key was pressed within [recently].
  static bool get typedRecently {
    final DateTime? at = _lastTyped;
    return at != null && now().difference(at) < recently;
  }

  /// Whether leaving [field] should wait for text still on its way: it is a
  /// text field that somebody has just typed into, on a target where the
  /// engine turns keys into text after the framework has seen them. In a
  /// browser the text is the page's own and arrives with the key.
  static bool waitsFor(FocusNode field) =>
      !kIsWeb && typedRecently && field.context?.findAncestorStateOfType<EditableTextState>() != null;

  /// Completes once the text of the keys typed into [field] has had time to
  /// arrive: when nothing has pressed a key or changed the field for
  /// [quietTicks] looks, or after [mostTicks].
  static Future<void> settle(FocusNode? field) async {
    final TextEditingController? controller = field?.context?.findAncestorStateOfType<EditableTextState>()?.widget.controller;
    void changed() => _activity++;
    controller?.addListener(changed);
    try {
      int last = _activity;
      int quiet = 0;
      for (int look = 0; look < mostTicks && quiet < quietTicks; look++) {
        await Future<void>.delayed(tick);
        quiet = _activity == last ? quiet + 1 : 0;
        last = _activity;
      }
    } finally {
      controller?.removeListener(changed);
    }
  }
}
