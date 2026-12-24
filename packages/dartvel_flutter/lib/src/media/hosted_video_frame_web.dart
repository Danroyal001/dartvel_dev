/// The site's player in an embedded frame, as a platform view.
library;

import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

const bool dvCanEmbedHostedVideo = true;

int _nextFrame = 0;
final Map<String, String> _views = <String, String>{};

Widget dvHostedVideoFrame(Uri embedUrl, String title) {
  final String key = '$embedUrl|$title';
  final String viewType = _views.putIfAbsent(key, () {
    final String type = 'dartvel-hosted-video-${_nextFrame++}';
    ui_web.platformViewRegistry.registerViewFactory(type, (int _) {
      final web.HTMLIFrameElement element = web.document.createElement('iframe') as web.HTMLIFrameElement;
      element
        ..src = embedUrl.toString()
        ..title = title
        ..allow = 'autoplay; encrypted-media; picture-in-picture; fullscreen'
        ..allowFullscreen = true
        ..referrerPolicy = 'strict-origin-when-cross-origin';
      // A cross-origin isolated page (COEP credentialless) refuses another
      // site's frame unless the frame loads without credentials.
      element.setAttribute('credentialless', '');
      element.style
        ..border = '0'
        ..width = '100%'
        ..height = '100%';
      return element;
    });
    return type;
  });
  return HtmlElementView(viewType: viewType);
}
