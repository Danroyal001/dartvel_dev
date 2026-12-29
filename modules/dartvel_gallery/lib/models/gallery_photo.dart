import 'package:dartvel_core/dartvel.dart';

/// A photo in an album. `image` is the picture's address: Studio's Media
/// library fills it with the uploaded file's (`/_dartvel/media/<key>`), or
/// paste any https address. `alt` says what the picture shows, for screen
/// readers and search; with none the caption names it, else its place in the
/// album. `width` and `height` are the picture's size in pixels, so the page
/// keeps its space and nothing jumps while it loads. `position` orders the
/// album (lowest first): drag the rows in Studio's Data table to set it. Each photo has its own page,
/// `<mount>/albums/<album slug>/<id>`.
@DVModel(generatePages: false)
@pragma('vm:entry-point')
class const _GalleryPhoto({
  required final String id,
  required final String galleryAlbumId,
  required final String image,
  // What Studio calls a photo: its description, not its file or album.
  @DVModel.pageTitle() required final String alt,
  final String caption = '',
  @DVModel.sortOrder() final int position = 0,
  final int? width,
  final int? height,
});
