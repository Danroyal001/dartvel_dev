import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';
import '../src/gallery.dart';
import '../src/widgets.dart';

/// The gallery's home: every published album.
@DVPage(title: 'Gallery', description: 'Photo albums.')
@pragma('vm:entry-point')
Widget _galleryIndexPage(BuildContext context) {
  final DVSignal<GalleryLoaded<GalleryAlbumList>> loaded = galleryLoad<GalleryAlbumList>(
    context,
    'albums',
    () => galleryAlbums(fromJson: (Object? json) => GalleryAlbumList.fromJson((json as Map).cast<String, Object?>())),
  );
  final GalleryAlbumList? list = loaded.value.value;
  final DVModule? module = DV.Modules.maybeGet('gallery');
  final String title = module?.settings.get<String>('title') ?? 'Gallery';
  if (list == null) return galleryFrame(context, <Widget>[galleryHeading(context, title), galleryNote(context, loaded.value.error)]);
  return galleryAlbumsView(context, list.albums,
      title: title.isEmpty ? 'Gallery' : title, description: module?.settings.get<String>('description') ?? '');
}
