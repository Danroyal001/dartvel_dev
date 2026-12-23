/// A YouTube or Vimeo video inside the page, in the site's own player.
///
/// `DVBox.video` draws this instead of a media player when its source is a
/// YouTube or Vimeo page link (`DVMediaSource.hostedVideo`): those sites
/// serve no file a player could open. On the web it is the site's player in
/// an embedded frame. The frame is `credentialless`, so a page that is
/// cross-origin isolated (the default for a wasm build) can still embed it,
/// and it is created only when the viewer presses Play, so a lesson page
/// costs no video data until then. Where no frame can be embedded the same
/// press opens the video's own page.
library;

import 'package:dartvel_core/dartvel.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons, Tooltip;

import '../routing/nav_link.dart' show DVLinkOpener;
import 'hosted_video_frame_stub.dart'
    if (dart.library.js_interop) 'hosted_video_frame_web.dart' as frame;

class DVHostedVideoView extends StatefulWidget {
  const DVHostedVideoView({super.key, required this.video, this.title, this.autoplay = false});

  final DVHostedVideo video;

  /// What the video is, for the frame's title and the Play button's name.
  final String? title;

  /// Load the player at once instead of on the first press.
  final bool autoplay;

  @override
  State<DVHostedVideoView> createState() => _DVHostedVideoViewState();
}

class _DVHostedVideoViewState extends State<DVHostedVideoView> {
  late bool _playing = widget.autoplay && frame.dvCanEmbedHostedVideo;

  String get _name => widget.title == null || widget.title!.isEmpty ? 'Video on ${widget.video.siteName}' : widget.title!;

  void _play() {
    if (frame.dvCanEmbedHostedVideo) {
      setState(() => _playing = true);
    } else {
      DVLinkOpener.open(widget.video.pageUrl.toString(), newTab: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_playing) {
      final Uri autoplayUrl = widget.video.embedUrl.replace(queryParameters: <String, String>{...widget.video.embedUrl.queryParameters, 'autoplay': '1'});
      body = Semantics(label: _name, child: frame.dvHostedVideoFrame(autoplayUrl, _name));
    } else {
      final String action = frame.dvCanEmbedHostedVideo ? 'Play: $_name' : 'Watch on ${widget.video.siteName}: $_name';
      body = Semantics(
        button: true,
        label: action,
        child: Tooltip(
          message: action,
          // The box is already named by these words; on the web a tooltip is
          // joined to the name, so the reader would hear them twice.
          excludeFromSemantics: true,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: _play,
              child: Focus(
                onKeyEvent: (FocusNode node, KeyEvent event) {
                  if (event is KeyDownEvent && (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.space)) {
                    _play();
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: ColoredBox(
                  color: const Color(0xFF000000),
                  child: Center(
                    // The box is named by its label; the glyph and the word drawn
                    // inside it would be read a second time.
                    child: ExcludeSemantics(child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                      // An icon, not the U+25B6 character: where the only font that has it
                      // is an emoji font, it is drawn as an orange emoji.
                      const Icon(Icons.play_arrow_rounded, color: Color(0xFFFFFFFF), size: 56),
                      const SizedBox(height: 8),
                      Text(frame.dvCanEmbedHostedVideo ? 'Play' : 'Watch on ${widget.video.siteName}', style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 16, fontWeight: FontWeight.w600)),
                    ])),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return AspectRatio(aspectRatio: 16 / 9, child: body);
  }
}
