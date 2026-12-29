import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_gallery/src/gallery.dart';
import 'package:dartvel_gallery/src/store.dart';

/// A published album and its photos. A draft album and one that is not there
/// answer the same 404.
@DVBackendFunction()
Future<GalleryAlbumPage> _galleryAlbum(String slug) async {
  final GalleryAlbumPage? page = await galleryAlbum(slug);
  if (page == null) throw const DVRefusal('There is no album at this address.', status: 404);
  return page;
}
