/// Videos that live on a site with its own player: YouTube and Vimeo.
///
/// `DVBox.video(DVMediaSource.url(link))` with a YouTube or Vimeo page link
/// plays in that site's player inside the page (an embedded frame on the
/// web), because those sites serve no file a `<video>` element could play.
/// This is the part that reads the link, kept pure so a server and a test can
/// use it.
library;

import 'media_source.dart';

/// A site that serves its own video player.
enum DVVideoSite { youtube, vimeo }

/// A video on [site]: its player to embed and its own page.
final class DVHostedVideo {
  const DVHostedVideo({
    required this.site,
    required this.id,
    required this.embedUrl,
    required this.pageUrl,
  });

  final DVVideoSite site;

  /// The site's id for the video.
  final String id;

  /// The player, as an embedded frame loads it: YouTube's privacy-enhanced
  /// host (no cookies until the viewer presses Play) and Vimeo without
  /// tracking.
  final Uri embedUrl;

  /// The video's own page, for a target that cannot embed it.
  final Uri pageUrl;

  /// The site's name as a viewer reads it.
  String get siteName => switch (site) {
        DVVideoSite.youtube => 'YouTube',
        DVVideoSite.vimeo => 'Vimeo',
      };
}

final RegExp _youtubeId = RegExp(r'^[A-Za-z0-9_-]{11}$');
final RegExp _vimeoId = RegExp(r'^\d{5,12}$');

/// The hosted video [link] names, or null when it is not a YouTube or Vimeo
/// video link (a file, another site, a channel page).
DVHostedVideo? dvHostedVideoOf(String link) {
  final Uri? uri = Uri.tryParse(link.trim());
  if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http')) return null;
  final String host = uri.host.toLowerCase();
  bool isHost(String name) => host == name || host.endsWith('.$name');

  if (isHost('youtube.com') || isHost('youtube-nocookie.com') || host == 'youtu.be') {
    final List<String> path = uri.pathSegments.where((String part) => part.isNotEmpty).toList();
    String? id;
    if (host == 'youtu.be') {
      id = path.isEmpty ? null : path.first;
    } else if (path.isNotEmpty && path.first == 'watch') {
      id = uri.queryParameters['v'];
    } else if (path.length >= 2 && const <String>{'embed', 'shorts', 'live', 'v'}.contains(path.first)) {
      id = path[1];
    }
    if (id == null || !_youtubeId.hasMatch(id)) return null;
    final int? start = _seconds(uri.queryParameters['t'] ?? uri.queryParameters['start']);
    return DVHostedVideo(
      site: DVVideoSite.youtube,
      id: id,
      embedUrl: Uri.https('www.youtube-nocookie.com', '/embed/$id', <String, String>{
        'rel': '0',
        'playsinline': '1',
        if (start != null && start > 0) 'start': '$start',
      }),
      pageUrl: Uri.https('www.youtube.com', '/watch', <String, String>{'v': id}),
    );
  }

  if (isHost('vimeo.com')) {
    final List<String> path = uri.pathSegments.where((String part) => part.isNotEmpty).toList();
    final String? id = path.reversed.where((String part) => _vimeoId.hasMatch(part)).firstOrNull;
    if (id == null) return null;
    return DVHostedVideo(
      site: DVVideoSite.vimeo,
      id: id,
      embedUrl: Uri.https('player.vimeo.com', '/video/$id', <String, String>{'dnt': '1'}),
      pageUrl: Uri.https('vimeo.com', '/$id'),
    );
  }
  return null;
}

/// `90`, `90s`, `1m30s` or `1h2m3s` as seconds; null when it is none.
int? _seconds(String? value) {
  if (value == null || value.isEmpty) return null;
  final int? plain = int.tryParse(value);
  if (plain != null) return plain;
  final RegExpMatch? match = RegExp(r'^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?$').firstMatch(value);
  if (match == null || match.group(0)!.isEmpty) return null;
  int part(int index) => int.tryParse(match.group(index) ?? '') ?? 0;
  return part(1) * 3600 + part(2) * 60 + part(3);
}

/// The hosted video a source names.
extension DVMediaSourceHostedVideo on DVMediaSource {
  /// The YouTube or Vimeo video this url source is a page link to, or null.
  DVHostedVideo? get hostedVideo => kind == DVMediaSourceKind.url ? dvHostedVideoOf(reference) : null;
}
