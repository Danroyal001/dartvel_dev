import 'package:flutter/widgets.dart';

import '../../dartvel_client/dartvel_client.dart';
import '../../src/gallery.dart';
import '../../src/widgets.dart';

/// One album, by its slug. A draft album is not found.
@DVPage(title: 'Album')
@pragma('vm:entry-point')
Widget _galleryAlbumPage(BuildContext context) {
  final DVSignal<GalleryLoaded<GalleryAlbumPage>> loaded = galleryLoadAlbum(context, context.dvParams['slug'] ?? '');
  final GalleryAlbumPage? page = loaded.value.value;
  if (page == null) {
    return galleryFrame(context, <Widget>[galleryLink(context, 'All albums', '/'), galleryNote(context, loaded.value.error, what: 'album')]);
  }
  return galleryAlbumView(context, page);
}
