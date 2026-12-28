/// Tab right after typing must not leave the typed text behind.
///
/// Found with Media-Bits' test rig (tool/sim/scenario-typing.sh): 21 characters
/// typed at 40 ms a key with Tab straight after kept the first 10 in the field,
/// and the other 11 were not in the next field either. On Linux the engine
/// hands a key to the framework first and only turns it into text (through the
/// input method) once the framework answers that it did not use it, so the
/// text of a printable key reaches the framework one round trip after the key,
/// where a pointer or Tab is acted on at once. When the machine is slow enough
/// that the keys queue up, Tab is acted on before the text of the keys before
/// it has arrived: the field has closed its connection by then and the
/// engine's late text is for a client that is gone.
///
/// The page shell answers Tab with [DVLazyNextFocusAction]; before the focus
/// leaves a text field somebody has just typed into, it waits until the text
/// of every key pressed there has arrived. The count is exact for plain typing
/// (one change of the field per key) and is bounded for anything else (a key
/// the field refused, an input method that composes): the wait ends after
/// [mostTicks] looks whatever the count says. A field nobody typed into, and a
/// field whose text has all arrived, move at once. Keys typed after Tab are not
/// waited for: their text arrives after the earlier text and goes to the
/// field the focus moved to.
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

  /// Most looks the wait takes, so a key whose text never comes cannot hold Tab.
  static const int mostTicks = 40;

  static DateTime? _lastTyped;

  /// Keys pressed in the focused text field whose text has not arrived yet.
  static int _pending = 0;

  static TextEditingController? _watched;
  static String _watchedText = '';

  /// What time it is. Replaceable, for tests.
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  /// Keys whose text has not arrived, for tests.
  @visibleForTesting
  static int get pending => _pending;

  /// Starts watching the keyboard and the focus. Safe to call again: the
  /// handlers are put back each time rather than remembered, because a
  /// keyboard that was reset (a test's, a hot restart's) forgets its handlers.
  static void ensureTracking() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    HardwareKeyboard.instance.addHandler(_onKey);
    FocusManager.instance.removeListener(_onFocus);
    FocusManager.instance.addListener(_onFocus);
    _onFocus();
  }

  /// The controller of the text field [node] belongs to. A node whose widget
  /// is being taken out of the tree (a page replaced while its field had the
  /// focus) has no field any more: looking up from a deactivated element is
  /// refused in a debug build and finds nothing in a release one.
  static TextEditingController? _controllerOf(FocusNode? node) {
    final BuildContext? context = node?.context;
    if (context is! Element || !context.mounted) return null;
    bool active = true;
    assert(() {
      active = context.debugIsActive;
      return true;
    }());
    if (!active) return null;
    return context.findAncestorStateOfType<EditableTextState>()?.widget.controller;
  }

  static void _onFocus() {
    final TextEditingController? controller = _controllerOf(FocusManager.instance.primaryFocus);
    if (identical(controller, _watched)) return;
    _watched?.removeListener(_onText);
    _watched = controller;
    _watchedText = controller?.text ?? '';
    _pending = 0;
    controller?.addListener(_onText);
  }

  static void _onText() {
    final String text = _watched?.text ?? '';
    if (text == _watchedText) return;
    _watchedText = text;
    if (_pending > 0) _pending--;
  }

  static bool _onKey(KeyEvent event) {
    if (event is KeyUpEvent || _watched == null) return false;
    final String? text = event.character;
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isMetaPressed || keyboard.isAltPressed) return false;
    final bool printable = text != null && text.isNotEmpty && text.codeUnitAt(0) >= 0x20 && text.codeUnitAt(0) != 0x7f;
    final bool deletes = event.logicalKey == LogicalKeyboardKey.backspace || event.logicalKey == LogicalKeyboardKey.delete;
    if (printable || deletes) {
      _lastTyped = now();
      _pending++;
    }
    return false;
  }

  /// Whether a key was typed within [recently].
  static bool get typedRecently {
    final DateTime? at = _lastTyped;
    return at != null && now().difference(at) < recently;
  }

  /// Whether leaving [field] should wait for text still on its way: it is a
  /// text field that somebody has just typed into and some of the text has not
  /// arrived, on a target where the engine turns keys into text after the
  /// framework has seen them. In a browser the text is the page's own and
  /// arrives with the key.
  static bool waitsFor(FocusNode field) =>
      !kIsWeb && _pending > 0 && typedRecently && identical(_controllerOf(field), _watched);

  /// Completes once the text of every key typed into the focused field has
  /// arrived, or after [mostTicks] looks.
  static Future<void> settle() async {
    for (int look = 0; look < mostTicks && _pending > 0; look++) {
      await Future<void>.delayed(tick);
    }
    _pending = 0;
  }
}
