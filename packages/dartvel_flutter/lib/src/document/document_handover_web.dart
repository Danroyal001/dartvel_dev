/// The browser half of the handover: when Flutter is showing the route the
/// server-rendered document describes, ask the document for the reader's
/// place, let it fade, and carry the place into the application
/// (`document_handover.dart`).
///
/// The document's own script (`dvDocumentHandoverScript` in dartvel_core)
/// keeps the page usable until then and does the fading; this decides when.
/// Not on Flutter's first frame: a route's first frame is often its loading
/// state, and a document replaced by a spinner is the flash this exists to
/// remove. Instead, once frames have settled, when Flutter has drawn most of
/// what the document says -- or four seconds after the first page shell was
/// built, for a page whose words legitimately changed since the build.
library;

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:dartvel_core/dartvel.dart' show dvFindAnchorAttribute;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../find/find_in_page.dart';
import 'document_capture.dart';
import 'document_handover.dart';

bool _installed = false;
bool _handedOver = false;

/// The browser timers: housekeeping for the document, so they never hold a
/// widget test open the way a pending Dart timer would.
int? _settle;
int? _cap;

/// How long the page has to stop drawing before it is compared with the
/// document.
const int _settleMs = 150;

/// The longest the document stays once a page shell is up.
const int _capMs = 4000;

/// The share of the document's paragraphs Flutter has to have drawn.
const double _enough = 0.5;

/// Whether Flutter is the page: the document was handed over, or there was
/// none to hand over.
bool get dvDocumentHandedOver =>
    _handedOver ||
    (web.document.documentElement?.classList.contains('dv-app') ?? true);

/// Called by every page shell as it is built; does its work once.
void dvDocumentHandoverInstall() {
  if (_installed) return;
  _installed = true;
  if (_script == null) {
    // A page served with no document, or by a build from before it had one:
    // nothing to hand over, and the find runtime may have the block now.
    _markApp();
    return;
  }
  _cap = web.window.setTimeout((() => _handOver()).toJS, _capMs.toJS);
  SchedulerBinding.instance.addPersistentFrameCallback((Duration _) {
    if (_handedOver) return;
    final int? pending = _settle;
    if (pending != null) web.window.clearTimeout(pending);
    _settle = web.window.setTimeout((() {
      _settle = null;
      _check();
    }).toJS, _settleMs.toJS);
  });
}

JSFunction? get _script =>
    globalContext.getProperty<JSFunction?>('__dvHandover'.toJS);

void _markApp() {
  _handedOver = true;
  web.document.documentElement?.classList.add('dv-app');
}

/// The text of each paragraph of the document, in order.
List<String> _documentTexts() {
  final web.NodeList sections = web.document
      .querySelectorAll('.dv-fallback [$dvFindAnchorAttribute]');
  return <String>[
    for (int i = 0; i < sections.length && i < 60; i++)
      (sections.item(i) as web.Element?)?.textContent ?? '',
  ];
}

void _check() {
  if (_handedOver) return;
  globalContext.setProperty('__dvCheckDebug'.toJS, 'active=${DVFindInPage.active != null}'.toJS); // DEBUG-REMOVE
  if (DVFindInPage.active == null) return;
  final List<String> drawn = <String>[
    for (final DVFoundParagraph paragraph
        in DVFindInPage.paragraphs(evenIfNotFindable: true))
      paragraph.block.text,
  ];
  final double coverage = dvHandoverCoverage(_documentTexts(), drawn);
  globalContext.setProperty('__dvCoverageDebug'.toJS, '$coverage ${drawn.length} ${_documentTexts().length}'.toJS); // DEBUG-REMOVE
  if (coverage >= _enough) _handOver();
}

void _handOver() {
  if (_handedOver) return;
  _handedOver = true;
  final int? cap = _cap;
  if (cap != null) web.window.clearTimeout(cap);
  final int? settle = _settle;
  if (settle != null) web.window.clearTimeout(settle);
  final JSFunction? script = _script;
  if (script == null) {
    _markApp();
    return;
  }
  script.callAsFunction(
    null,
    ((JSString state) {
      dvRestoreHandover(DVHandoverState.fromJson(state.toDart));
      // The fade is the document's; once it is clipped the find runtime
      // owns the block, and the page has to draw again for it to look.
      SchedulerBinding.instance.scheduleFrame();
    }).toJS,
  );
}

bool _captureInstalled = false;

/// Lets the build's capture read how the page looks (`document_capture.dart`):
/// `globalThis.__dartvelPaint()` answers the theme, every paragraph's style
/// and place, and the filled boxes, as JSON. Only when the capture asked for
/// it before the application started (`globalThis.__dartvelCapture`).
void dvDocumentCaptureInstall() {
  if (_captureInstalled) return;
  _captureInstalled = true;
  final JSAny? asked = globalContext.getProperty<JSAny?>('__dartvelCapture'.toJS);
  if (asked == null || asked.dartify() != true) return;
  globalContext.setProperty(
    '__dartvelPaint'.toJS,
    (() {
      final BuildContext? root = DVFindInPage.active?.findRoot;
      final Element? app = WidgetsBinding.instance.rootElement;
      if (root == null || !root.mounted || app == null) return '{}'.toJS;
      return jsonEncode(<String, Object?>{
        'theme': dvCaptureTheme(root),
        'paragraphs': dvCaptureParagraphs(app),
        'boxes': dvCaptureBoxes(app),
      }).toJS;
    }).toJS,
  );
}
