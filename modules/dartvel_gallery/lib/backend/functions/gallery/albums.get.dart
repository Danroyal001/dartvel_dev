import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_gallery/src/gallery.dart';
import 'package:dartvel_gallery/src/store.dart';

/// Every published album, in order, with its photo count and cover.
@DVBackendFunction()
Future<GalleryAlbumList> _galleryAlbums() async => GalleryAlbumList(albums: await galleryCards());
