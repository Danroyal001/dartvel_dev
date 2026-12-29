/// Interface text changed in Studio, brought into the running app.
///
/// The server writes one language's changes into every page it renders (a
/// JSON block, read here before the first frame, so Flutter takes over with
/// the words the page already showed) and answers them at
/// `/_dartvel/i18n/<locale>.json` with an ETag, so a language the reader
/// switches to costs one cached request, never one per string.
library;

import 'dart:async';

import 'package:dartvel_core/dartvel.dart' show dvInterfaceTextPath;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import '../../dartvel_flutter.dart' show DVAuth, DVI18n, DVPageStore;
import 'interface_text_stub.dart'
    if (dart.library.js_interop) 'interface_text_web.dart'
    if (dart.library.io) 'interface_text_io.dart' as platform;

/// Reads the changed interface text of the current language: from the page
/// first, then from the server that served it (web) or the app's backend (an
/// installed app with Studio). Rebuilds what is on screen when the text
/// changed after the first frame. Never throws: with no answer the compiled
/// catalogues serve, as they would with nothing changed.
Future<void> dvLoadInterfaceText() async {
  const DVI18n i18n = DVI18n();
  bool changed = false;
  final String? inPage = platform.dvInterfaceTextInPage();
  if (inPage != null) changed = i18n.applyServerText(inPage) || changed;
  if (kIsWeb ? DVAuth.servedByOwnServer : DVPageStore.fromBackend) {
    final String tag = i18n.currentLocale.value;
    for (final String locale in <String>{tag, tag.split(RegExp('[-_]')).first}) {
      try {
        final String? body = await platform.dvFetchInterfaceText(
            '$dvInterfaceTextPath/${Uri.encodeComponent(locale)}.json');
        if (body == null) continue;
        changed = i18n.applyServerText(body) || changed;
        break;
      } catch (_) {
        // Offline or no endpoint: the compiled text serves.
        break;
      }
    }
  }
  if (changed) _rebuildAll();
}

/// Marks every element dirty, so text drawn before the change was read is
/// drawn again with it. Nothing to do before the first frame.
void _rebuildAll() {
  final Element? root = WidgetsBinding.instance.rootElement;
  if (root == null) return;
  void mark(Element element) {
    element.markNeedsBuild();
    element.visitChildren(mark);
  }

  root.visitChildren(mark);
}
