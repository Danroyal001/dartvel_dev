import 'package:flutter/widgets.dart';

import '../../../dartvel_client/dartvel_client.dart';
import '../../../src/gallery.dart';
import '../../../src/widgets.dart';

/// One photo, at its own address, with the previous and next ones.
@DVPage(title: 'Photo')
@pragma('vm:entry-point')
Widget _galleryPhotoPage(BuildContext context) {
  final String slug = context.dvParams['slug'] ?? '';
  final DVSignal<GalleryLoaded<GalleryAlbumPage>> loaded = galleryLoadAlbum(context, slug);
  final GalleryAlbumPage? album = loaded.value.value;
  final GalleryPhotoPage? page = album == null ? null : galleryPhotoIn(album, context.dvParams['photo'] ?? '');
  if (page == null) {
    if (album == null) return galleryWaiting(context, heading: 'Photo', error: loaded.value.error, back: 'All albums');
    return galleryFrame(context, <Widget>[
      galleryLink(context, 'Back to ${album.album.title}', galleryAlbumPath(album.album.slug)),
      galleryHeading(context, 'Photo not found'),
      galleryMuted(context, 'There is no such photo in this album.'),
    ]);
  }
  return galleryPhotoView(context, page);
}
