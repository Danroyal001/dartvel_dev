/// The gallery's albums and photos, read on the server. Imports no Flutter:
/// the backend functions and page-data resolvers compile into the server.
library;

import 'package:dartvel_core/dartvel.dart';

import '../dartvel_client/models_server.g.dart';
import 'gallery.dart';
import 'views.dart';

DVModule? _module() => dvModuleRegistry.maybeGet('gallery');

String gallerySetting(String key, String fallback) {
  final String? value = _module()?.settings.get<String>(key);
  return value == null || value.trim().isEmpty ? fallback : value.trim();
}

/// Every album and photo, drafts included. A gallery has tens of albums and
/// hundreds of photos, so they are read whole and the rules (published,
/// order, safe addresses) are the same Dart the tests run.
Future<(List<GalleryAlbumView>, List<GalleryPhotoView>)> galleryEverything() async => (
      <GalleryAlbumView>[for (final GalleryAlbum album in await GalleryAlbum.all()) GalleryAlbumView.fromJson(album.toJson())],
      <GalleryPhotoView>[for (final GalleryPhoto photo in await GalleryPhoto.all()) GalleryPhotoView.fromJson(photo.toJson())],
    );

Future<List<GalleryAlbumCard>> galleryCards() async {
  final (List<GalleryAlbumView> albums, List<GalleryPhotoView> photos) = await galleryEverything();
  return galleryAlbumCards(albums, photos);
}

Future<GalleryAlbumPage?> galleryAlbum(String slug) async {
  final (List<GalleryAlbumView> albums, List<GalleryPhotoView> photos) = await galleryEverything();
  return galleryAlbumPage(slug, albums, photos);
}
