// The server-rendered document of each gallery page, written from the same
// values the Flutter page draws: what a reader gets before the app takes
// over, what a crawler reads, what Ctrl+F finds in the first frame.
import 'package:dartvel_core/dartvel.dart';

import '../../src/gallery.dart';
import '../../src/store.dart';

/// The mount the request came in under: its pattern less the module's own.
String _mountOf(DVPageRequest request, String own) {
  if (own == '/') return request.pattern;
  final String pattern = request.pattern;
  if (!pattern.endsWith(own)) return '/';
  return pattern.length == own.length ? '/' : pattern.substring(0, pattern.length - own.length);
}

const DVPageData _missing = DVPageData(title: 'Not found', visibility: DVPageVisibility.hidden);

final Map<String, DVPageDataResolver> dartvelRoutePageData = <String, DVPageDataResolver>{
  '/': (DVPageRequest request) async {
    final List<GalleryAlbumCard> cards = await galleryCards();
    final String description = gallerySetting('description', '');
    return DVPageData(
      title: gallerySetting('title', 'Gallery'),
      description: description.isEmpty ? null : description,
      image: cards.isEmpty || cards.first.cover.isEmpty ? null : cards.first.cover,
      document: galleryAlbumsDocument(cards, mount: _mountOf(request, '/'), description: description),
    );
  },
  '/albums/:slug': (DVPageRequest request) async {
    final GalleryAlbumPage? page = await galleryAlbum(request.params['slug'] ?? '');
    if (page == null) return _missing;
    return DVPageData(
      title: page.album.title,
      description: page.album.description.isEmpty ? null : page.album.description,
      image: page.photos.isEmpty ? null : page.photos.first.image,
      document: galleryAlbumDocument(page, mount: _mountOf(request, '/albums/:slug')),
      structuredData: <String, Object?>{
        '@context': 'https://schema.org',
        '@type': 'ImageGallery',
        'name': page.album.title,
        if (page.album.description.isNotEmpty) 'description': page.album.description,
        'numberOfItems': page.photos.length,
      },
    );
  },
  '/albums/:slug/:photo': (DVPageRequest request) async {
    final GalleryAlbumPage? album = await galleryAlbum(request.params['slug'] ?? '');
    final GalleryPhotoPage? page = album == null ? null : galleryPhotoIn(album, request.params['photo'] ?? '');
    if (page == null) return _missing;
    return DVPageData(
      title: page.heading,
      description: page.photo.caption.isEmpty ? page.alt : '${page.photo.caption} · ${page.album.title}',
      image: page.photo.image,
      document: galleryPhotoDocument(page, mount: _mountOf(request, '/albums/:slug/:photo')),
      structuredData: <String, Object?>{
        '@context': 'https://schema.org',
        '@type': 'ImageObject',
        'name': page.alt,
        'contentUrl': page.photo.image,
        if (page.photo.caption.isNotEmpty) 'caption': page.photo.caption,
        if (page.photo.width != null) 'width': page.photo.width,
        if (page.photo.height != null) 'height': page.photo.height,
      },
    );
  },
};

/// The gallery's pages in the site's own /sitemap.xml, read on each request
/// so a new album is listed without a rebuild. The server puts them under the
/// mount, and lists none while the module is off.
Future<List<DVSitemapUrl>> dartvelSitemapEntries() => gallerySitemap();
