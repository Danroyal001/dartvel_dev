/// An image's right-click menu: open it in a new tab, save it, copy its
/// address, the way a browser's own menu does (owner, 1 Dec 2026: "images
/// should have a proper image context menu, not the generic one").
///
/// It works the way a link's menu does (link_menu.dart): the image records
/// that it was right-clicked, and the page's selection menu, which opens over
/// it, asks here and puts the image items above its own. An image with no
/// page menu above it opens the menu itself.
library;

import 'dart:async';
import 'dart:ui' show Offset;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/services.dart';

import '../routing/nav_link.dart' show DVLinkOpener;
import '../widgets/browser_menu.dart' show DVBrowserMenu;
import 'image_save_stub.dart' if (dart.library.js_interop) 'image_save_web.dart' as platform;

/// What an image right-clicked at a point was, for the menu that opens there.
abstract final class DVPressedImageTarget {
  static String? _url;
  static Offset? _where;
  static const double _slack = 4;

  /// Records that the image at [url] was right-clicked at [where].
  static void press(String url, Offset where) {
    _url = url;
    _where = where;
  }

  /// The address of the image a menu opening at [anchor] was clicked on, or
  /// null when that click was not on an image.
  static String? at(Offset anchor) {
    final Offset? where = _where;
    if (where == null) return null;
    return (where - anchor).distance <= _slack ? _url : null;
  }

  static void clear() {
    _url = null;
    _where = null;
  }
}

/// Saves an image file: the browser's download on the web; an app installs
/// its own where it has somewhere to put one.
abstract final class DVImageSaver {
  static void Function(String url, String name)? _saver;

  /// Uses [saver] to save images, instead of the platform's way.
  static void install(void Function(String url, String name) saver) => _saver = saver;

  static void reset() => _saver = null;

  /// Whether "Save image" can be offered here.
  static bool get canSave => _saver != null || platform.dvPlatformCanSaveImage();

  /// Saves the image at [url] as [name].
  static void save(String url, String name) {
    final void Function(String url, String name)? saver = _saver;
    if (saver != null) {
      saver(url, name);
    } else {
      platform.dvPlatformSaveImage(url, name);
    }
  }
}

/// The file name an image saves under: the last part of its address.
String dvImageFileName(String url) {
  final List<String> parts = (Uri.tryParse(url)?.pathSegments ?? const <String>[]).where((String part) => part.isNotEmpty).toList();
  return parts.isEmpty ? 'image' : parts.last;
}

/// The image's address as a reader would open it: absolute, against this
/// page on the web.
String dvImageAddress(String served) {
  final Uri? uri = Uri.tryParse(served);
  if (uri == null || uri.hasScheme) return served;
  return DVBrowserMenu.isWeb ? Uri.base.resolve(served).toString() : served;
}

/// What a right-click on the image at [url] offers, the same in every menu.
List<ContextMenuButtonItem> dvImageMenuItems(String url, {required VoidCallback close}) => <ContextMenuButtonItem>[
      ContextMenuButtonItem(
        label: 'Open image in a new tab',
        onPressed: () {
          close();
          DVPressedImageTarget.clear();
          DVLinkOpener.open(url, newTab: true);
        },
      ),
      if (DVImageSaver.canSave)
        ContextMenuButtonItem(
          label: 'Save image',
          onPressed: () {
            close();
            DVPressedImageTarget.clear();
            DVImageSaver.save(url, dvImageFileName(url));
          },
        ),
      ContextMenuButtonItem(
        label: 'Copy image address',
        onPressed: () {
          close();
          DVPressedImageTarget.clear();
          unawaited(Clipboard.setData(ClipboardData(text: url)));
        },
      ),
    ];

final ContextMenuController _controller = ContextMenuController();

/// Shows the image menu for [url] at [at], where no page menu will.
void dvShowImageMenu(BuildContext context, String url, Offset at) {
  final BuildContext? hintContext = Overlay.maybeOf(context, rootOverlay: true)?.context;
  _controller.show(
    context: context,
    contextMenuBuilder: (BuildContext menuContext) => TapRegion(
      onTapOutside: (PointerDownEvent event) => _controller.remove(),
      child: ExcludeFocus(
        child: AdaptiveTextSelectionToolbar.buttonItems(
          anchors: TextSelectionToolbarAnchors(primaryAnchor: at),
          buttonItems: <ContextMenuButtonItem>[
            ...dvImageMenuItems(url, close: _controller.remove),
            if (DVBrowserMenu.isWeb)
              ContextMenuButtonItem(
                label: 'More',
                onPressed: () {
                  _controller.remove();
                  DVBrowserMenu.openNextNative();
                  if (hintContext != null && hintContext.mounted) DVBrowserMenu.showHint(hintContext, at);
                },
              ),
          ],
        ),
      ),
    ),
  );
}

/// Records a right-click on the image at [served] and opens the image menu.
Widget dvImageMenuTarget(BuildContext context, String served, Widget child) => Listener(
      // The whole box: a picture still loading, or one that failed, is drawn
      // as an empty box, which would otherwise let the click through.
      behavior: HitTestBehavior.opaque,
      onPointerDown: (PointerDownEvent event) {
        if (event.buttons != kSecondaryMouseButton) return;
        final String url = dvImageAddress(served);
        DVPressedImageTarget.press(url, event.position);
        // The page's selection menu opens only over text, so a picture opens
        // its own: over a page or not, a right-click on it shows this menu.
        dvShowImageMenu(context, url, event.position);
      },
      child: child,
    );
