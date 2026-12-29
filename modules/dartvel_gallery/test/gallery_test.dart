import 'package:dartvel_core/dartvel.dart' show DVDocumentBlock, DVSitemapUrl;
import 'package:dartvel_gallery/src/gallery.dart';
import 'package:dartvel_gallery/src/views.dart';
import 'package:test/test.dart';

GalleryAlbumView album(String slug, {bool published = true, int position = 0, String cover = ''}) =>
    GalleryAlbumView(id: 'a-$slug', slug: slug, title: 'Album $slug', description: 'About $slug', cover: cover, published: published, position: position);

GalleryPhotoView photo(String id, String albumId, {int position = 0, String alt = '', String caption = '', String image = ''}) =>
    GalleryPhotoView(
      id: id,
      galleryAlbumId: albumId,
      image: image.isEmpty ? '/_dartvel/media/$id.jpg' : image,
      alt: alt.isEmpty ? 'Alt $id' : alt,
      caption: caption,
      position: position,
      width: 1200,
      height: 800,
    );

void main() {
  final List<GalleryAlbumView> albums = <GalleryAlbumView>[
    album('trip', position: 2),
    album('wedding', position: 1),
    album('hidden', published: false),
    album('empty', position: 3, cover: 'https://cdn.example.com/c.jpg'),
  ];
  final List<GalleryPhotoView> photos = <GalleryPhotoView>[
    photo('p2', 'a-trip', position: 2),
    photo('p1', 'a-trip', position: 1, caption: 'The beach'),
    photo('p3', 'a-trip', position: 3),
    photo('w1', 'a-wedding'),
    photo('h1', 'a-hidden'),
  ];

  group('the album list', () {
    test('shows published albums in their order, each with its photo count and cover', () {
      final List<GalleryAlbumCard> cards = galleryAlbumCards(albums, photos);
      expect(cards.map((GalleryAlbumCard c) => c.album.slug), <String>['wedding', 'trip', 'empty']);
      final GalleryAlbumCard trip = cards[1];
      expect(trip.photoCount, 3);
      // No cover of its own: the first photo in order stands in for it.
      expect(trip.cover, '/_dartvel/media/p1.jpg');
      expect(trip.coverAlt, 'Alt p1');
      expect(cards[2].cover, 'https://cdn.example.com/c.jpg');
      expect(cards[2].photoCount, 0);
    });
  });

  test('a first photo with an unsafe address is no cover', () {
    final GalleryAlbumCard card = galleryAlbumCard(album('x'), photoCount: 1, first: photo('bad', 'a-x', image: 'javascript:alert(1)'));
    expect(card.cover, isEmpty);
    expect(card.photoCount, 1);
  });

  group('one album', () {
    test('its photos in order; a draft album is not found', () {
      final GalleryAlbumPage? page = galleryAlbumPage('trip', albums, photos);
      expect(page!.photos.map((GalleryPhotoView p) => p.id), <String>['p1', 'p2', 'p3']);
      expect(galleryAlbumPage('hidden', albums, photos), isNull);
      expect(galleryAlbumPage('nope', albums, photos), isNull);
    });
  });

  group('one photo', () {
    test('has its neighbours for previous and next, and its place in the album', () {
      final GalleryPhotoPage middle = galleryPhotoPage('trip', 'p2', albums, photos)!;
      expect(middle.previous!.id, 'p1');
      expect(middle.next!.id, 'p3');
      expect(middle.position, 2);
      expect(middle.count, 3);
      final GalleryPhotoPage first = galleryPhotoPage('trip', 'p1', albums, photos)!;
      expect(first.previous, isNull);
      expect(galleryPhotoPage('trip', 'w1', albums, photos), isNull, reason: 'a photo of another album is not this one');
      expect(galleryPhotoPage('hidden', 'h1', albums, photos), isNull);
    });
  });

  test('a photo page is headed by its caption, else its alt text, else its place', () {
    expect(galleryPhotoPage('trip', 'p1', albums, photos)!.heading, 'The beach');
    expect(galleryPhotoPage('trip', 'p2', albums, photos)!.heading, 'Alt p2');
  });

  test('a photo document repeats no caption that is already its heading', () {
    final List<DVDocumentBlock> blocks = galleryPhotoDocument(galleryPhotoPage('trip', 'p1', albums, photos)!, mount: '/');
    expect(blocks.where((DVDocumentBlock b) => b.text == 'The beach'), isEmpty);
  });

  group('addresses and safety', () {
    test('only a relative, http or https image address is shown', () {
      expect(gallerySafeImage('/_dartvel/media/a.jpg'), isTrue);
      expect(gallerySafeImage('https://cdn.example.com/a.jpg'), isTrue);
      expect(gallerySafeImage('javascript:alert(1)'), isFalse);
      expect(gallerySafeImage('//evil.example/a.jpg'), isFalse);
      expect(gallerySafeImage(''), isFalse);
    });

    test('a photo with no alt text is named by its caption, else by its place', () {
      final GalleryPhotoView bare = const GalleryPhotoView(id: 'x', galleryAlbumId: 'a-trip', image: '/a.jpg', alt: '', caption: '');
      expect(galleryAltOf(bare, albumTitle: 'Trip', position: 4), 'Photo 4 of Trip');
      expect(galleryAltOf(const GalleryPhotoView(id: 'x', galleryAlbumId: 'a', image: '/a.jpg', alt: '', caption: 'Sunset'), albumTitle: 'Trip', position: 1), 'Sunset');
    });

    test('columns: one on a phone, two or three on a tablet, four on a desktop', () {
      expect(galleryColumns(390), 1);
      expect(galleryColumns(700), 2);
      expect(galleryColumns(1024), 3);
      expect(galleryColumns(1366), 4);
    });
  });

  test('the sitemap has the list, every published album and every photo page, nothing of a draft', () {
    final List<GalleryAlbumPage> pages = <GalleryAlbumPage>[
      for (final String slug in <String>['wedding', 'trip', 'hidden'])
        if (galleryAlbumPage(slug, albums, photos) case final GalleryAlbumPage page) page,
    ];
    final List<String> paths = gallerySitemapEntries(pages).map((DVSitemapUrl url) => url.path).toList();
    expect(paths, <String>['/', '/albums/wedding', '/albums/wedding/w1', '/albums/trip', '/albums/trip/p1', '/albums/trip/p2', '/albums/trip/p3']);
  });

  group('documents', () {
    test('the album list links every album and shows its cover', () {
      final List<DVDocumentBlock> blocks = galleryAlbumsDocument(galleryAlbumCards(albums, photos), mount: '/gallery');
      final DVDocumentBlock link = blocks.firstWhere((DVDocumentBlock b) => b.kind == 'link');
      expect(link.text, 'Album wedding');
      expect(link.href, '/gallery/albums/wedding');
      expect(blocks.where((DVDocumentBlock b) => b.kind == 'image').first.src, '/_dartvel/media/w1.jpg');
    });

    test("an album's document has every photo, sized, each linking to its own page", () {
      final List<DVDocumentBlock> blocks = galleryAlbumDocument(galleryAlbumPage('trip', albums, photos)!, mount: '/');
      final List<DVDocumentBlock> images = blocks.where((DVDocumentBlock b) => b.kind == 'image').toList();
      expect(images.map((DVDocumentBlock b) => b.text), <String>['Alt p1', 'Alt p2', 'Alt p3']);
      expect(images.first.width, 1200);
      expect(blocks.where((DVDocumentBlock b) => b.kind == 'link').map((DVDocumentBlock b) => b.href), contains('/albums/trip/p1'));
      expect(blocks.map((DVDocumentBlock b) => b.text), contains('The beach'));
    });

    test("a photo's document is the picture, its caption and the way back and on", () {
      final List<DVDocumentBlock> blocks = galleryPhotoDocument(galleryPhotoPage('trip', 'p2', albums, photos)!, mount: '/gallery');
      expect(blocks.first.kind, 'image');
      expect(blocks.map((DVDocumentBlock b) => b.href), containsAll(<String>['/gallery/albums/trip/p1', '/gallery/albums/trip/p3', '/gallery/albums/trip']));
      expect(blocks.map((DVDocumentBlock b) => b.text), contains('Photo 2 of 3'));
    });

    test('every picture says how wide it is drawn, so a phone fetches a copy its screen needs', () {
      // One column on a phone, two or three on a tablet, four on a desktop
      // in the 1040 column: what galleryColumns lays out.
      const String grid = '(max-width: 599px) calc(100vw - 32px), (max-width: 899px) calc(50vw - 24px), (max-width: 1071px) calc(33vw - 22px), (max-width: 1199px) 336px, 248px';
      final List<DVDocumentBlock> album = galleryAlbumDocument(galleryAlbumPage('trip', albums, photos)!, mount: '/');
      expect(album.where((DVDocumentBlock b) => b.kind == 'image').map((DVDocumentBlock b) => b.sizes).toSet(), <String?>{grid});
      final List<DVDocumentBlock> list = galleryAlbumsDocument(galleryAlbumCards(albums, photos), mount: '/');
      expect(list.where((DVDocumentBlock b) => b.kind == 'image').map((DVDocumentBlock b) => b.sizes).toSet(), <String?>{grid});
      final List<DVDocumentBlock> one = galleryPhotoDocument(galleryPhotoPage('trip', 'p2', albums, photos)!, mount: '/');
      expect(one.first.sizes, '(max-width: 1032px) calc(100vw - 32px), 1000px');
    });
  });
}
