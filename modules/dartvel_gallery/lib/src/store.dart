/// The gallery's albums and photos, read on the server through the data
/// models' queries: the database filters (published, the album), orders and
/// limits. Imports no Flutter: the backend functions and page-data resolvers
/// compile into the server.
library;

import 'package:dartvel_core/dartvel.dart';

import '../dartvel_client/models_server.g.dart';
import 'gallery.dart';
import 'views.dart';

/// The most albums the list shows.
const int galleryAlbumLimit = 500;

/// The most photos one album shows.
const int galleryPhotoLimit = 1000;

DVModule? _module() => dvModuleRegistry.maybeGet('gallery');

String gallerySetting(String key, String fallback) {
  final String? value = _module()?.settings.get<String>(key);
  return value == null || value.trim().isEmpty ? fallback : value.trim();
}

GalleryAlbumView _album(GalleryAlbum album) => GalleryAlbumView.fromJson(album.toJson());
GalleryPhotoView _photo(GalleryPhoto photo) => GalleryPhotoView.fromJson(photo.toJson());

DVQuery<GalleryPhoto> _photosOf(String albumId) => GalleryPhoto.where((DVRow<GalleryPhoto> row) => row.galleryAlbumId.equals(albumId))
    .orderBy((DVRow<GalleryPhoto> row) => <DVOrder<GalleryPhoto>>[row.position.asc, row.id.asc]);

Future<List<GalleryAlbum>> _publishedAlbums() => GalleryAlbum.where((DVRow<GalleryAlbum> row) => row.published.isTrue)
      .orderBy((DVRow<GalleryAlbum> row) => <DVOrder<GalleryAlbum>>[row.position.asc, row.title.asc])
      .limit(galleryAlbumLimit)
      .all();

/// Every published album in order, each with its photo count and first photo.
Future<List<GalleryAlbumCard>> galleryCards() async {
  final List<GalleryAlbum> albums = await _publishedAlbums();
  return Future.wait(<Future<GalleryAlbumCard>>[
    for (final GalleryAlbum album in albums)
      () async {
        final DVQuery<GalleryPhoto> photos = _photosOf(album.id);
        final (int count, GalleryPhoto? first) = await (photos.count(), photos.limit(1).firstOrNull()).wait;
        return galleryAlbumCard(_album(album), photoCount: count, first: first == null ? null : _photo(first));
      }(),
  ]);
}

/// The published album at [slug] with its photos, or null.
Future<GalleryAlbumPage?> galleryAlbum(String slug) async {
  if (slug.isEmpty) return null;
  final GalleryAlbum? album = await GalleryAlbum.where(
          (DVRow<GalleryAlbum> row) => row.slug.equals(slug) & row.published.isTrue)
      .firstOrNull();
  if (album == null) return null;
  return _pageOf(album);
}

Future<GalleryAlbumPage> _pageOf(GalleryAlbum album) async {
  final GalleryAlbumView view = _album(album);
  final List<GalleryPhoto> photos = await _photosOf(album.id).limit(galleryPhotoLimit).all();
  return GalleryAlbumPage(album: view, photos: galleryPhotosOf(view, photos.map(_photo)));
}

/// The gallery's entries in the site's sitemap: the list, every published
/// album and every one of its photo pages.
Future<List<DVSitemapUrl>> gallerySitemap() async {
  final List<GalleryAlbumPage> pages = await Future.wait(<Future<GalleryAlbumPage>>[
    for (final GalleryAlbum album in await _publishedAlbums()) _pageOf(album),
  ]);
  return gallerySitemapEntries(pages);
}
