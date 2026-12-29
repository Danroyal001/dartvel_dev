/// What each gallery page shows, worked out once for both renderings: the
/// Flutter page draws these, and the server-rendered document is written from
/// the same values, so the words a reader finds before the app starts are the
/// words the app then shows. Pure: no Flutter, no database.
library;

import 'package:dartvel_core/dartvel.dart' show DVDocumentBlock, DVSitemapUrl, dvSafeImageSource;

import 'views.dart';

/// Whether [address] may be shown as a picture: the framework's one rule,
/// [dvSafeImageSource].
bool gallerySafeImage(String address) => dvSafeImageSource(address);

/// How many columns the album grid has at [width] logical pixels: one on a
/// phone, two then three on a tablet, four on a desktop.
int galleryColumns(double width) => width < 600 ? 1 : (width < 900 ? 2 : (width < 1200 ? 3 : 4));

/// How wide the album list and an album are: the column `dartvel create`'s
/// site layout puts its header in, so the page starts under the site's name.
const double galleryContentWidth = 1040;

/// How wide a picture in the album grid (and on the album list) is drawn,
/// as an `<img sizes>`: the columns of [galleryColumns] in the
/// [galleryContentWidth] column with its 16-pixel margins and gaps. The
/// server-rendered `<img>` lists the picture's resized copies, and the
/// browser fetches the one this width needs.
const String galleryGridSizes =
    '(max-width: 599px) calc(100vw - 32px), (max-width: 899px) calc(50vw - 24px), '
    '(max-width: 1071px) calc(33vw - 22px), (max-width: 1199px) 336px, 248px';

/// How wide a photo on its own page is drawn: the 1000-pixel column.
const String galleryPhotoSizes = '(max-width: 1032px) calc(100vw - 32px), 1000px';

/// The words a photo is named by: its alt text, else its caption, else its
/// place in the album. A picture is never announced as nothing.
String galleryAltOf(GalleryPhotoView photo, {required String albumTitle, required int position}) {
  if (photo.alt.trim().isNotEmpty) return photo.alt.trim();
  if (photo.caption.trim().isNotEmpty) return photo.caption.trim();
  return 'Photo $position of $albumTitle';
}

int _byPosition(int a, int b) => a.compareTo(b);

/// [all]'s published albums, in their position then title order.
List<GalleryAlbumView> galleryPublishedAlbums(Iterable<GalleryAlbumView> all) =>
    all.where((GalleryAlbumView album) => album.published).toList()
      ..sort((GalleryAlbumView a, GalleryAlbumView b) {
        final int byPosition = _byPosition(a.position, b.position);
        return byPosition != 0 ? byPosition : a.title.compareTo(b.title);
      });

/// [album]'s photos with a showable picture, in order.
List<GalleryPhotoView> galleryPhotosOf(GalleryAlbumView album, Iterable<GalleryPhotoView> photos) =>
    photos.where((GalleryPhotoView photo) => photo.galleryAlbumId == album.id && gallerySafeImage(photo.image)).toList()
      ..sort((GalleryPhotoView a, GalleryPhotoView b) {
        final int byPosition = _byPosition(a.position, b.position);
        return byPosition != 0 ? byPosition : a.id.compareTo(b.id);
      });

/// An album as the list shows it.
class const GalleryAlbumCard({
  required final GalleryAlbumView album,
  required final int photoCount,
  final String cover = '',
  final String coverAlt = '',
  final int? coverWidth,
  final int? coverHeight,
}) {
  factory GalleryAlbumCard.fromJson(Map<String, Object?> json) => GalleryAlbumCard(
        album: GalleryAlbumView.fromJson((json['album'] as Map? ?? const <String, Object?>{}).cast<String, Object?>()),
        photoCount: (json['photoCount'] as num?)?.toInt() ?? 0,
        cover: '${json['cover'] ?? ''}',
        coverAlt: '${json['coverAlt'] ?? ''}',
        coverWidth: (json['coverWidth'] as num?)?.toInt(),
        coverHeight: (json['coverHeight'] as num?)?.toInt(),
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'album': album.toJson(),
        'photoCount': photoCount,
        'cover': cover,
        'coverAlt': coverAlt,
        if (coverWidth != null) 'coverWidth': coverWidth,
        if (coverHeight != null) 'coverHeight': coverHeight,
      };

  String get countLabel => photoCount == 1 ? '1 photo' : '$photoCount photos';
}

/// [album] as the list shows it: [photoCount] photos, and its cover -- its
/// own, else [first], its first photo in order.
GalleryAlbumCard galleryAlbumCard(GalleryAlbumView album, {required int photoCount, GalleryPhotoView? first}) {
  final bool ownCover = gallerySafeImage(album.cover);
  final GalleryPhotoView? stand = first != null && gallerySafeImage(first.image) ? first : null;
  return GalleryAlbumCard(
    album: album,
    photoCount: photoCount,
    cover: ownCover ? album.cover : (stand?.image ?? ''),
    coverAlt: ownCover ? album.title : (stand == null ? '' : galleryAltOf(stand, albumTitle: album.title, position: 1)),
    coverWidth: ownCover ? null : stand?.width,
    coverHeight: ownCover ? null : stand?.height,
  );
}

/// The album list: every published album with its count and cover.
List<GalleryAlbumCard> galleryAlbumCards(Iterable<GalleryAlbumView> albums, Iterable<GalleryPhotoView> photos) => <GalleryAlbumCard>[
      for (final GalleryAlbumView album in galleryPublishedAlbums(albums))
        () {
          final List<GalleryPhotoView> own = galleryPhotosOf(album, photos);
          return galleryAlbumCard(album, photoCount: own.length, first: own.isEmpty ? null : own.first);
        }(),
    ];

/// One album with its photos.
class const GalleryAlbumPage({required final GalleryAlbumView album, required final List<GalleryPhotoView> photos}) {
  factory GalleryAlbumPage.fromJson(Map<String, Object?> json) => GalleryAlbumPage(
        album: GalleryAlbumView.fromJson((json['album'] as Map? ?? const <String, Object?>{}).cast<String, Object?>()),
        photos: <GalleryPhotoView>[
          for (final Object? photo in (json['photos'] as List<Object?>? ?? const <Object?>[]))
            if (photo is Map) GalleryPhotoView.fromJson(photo.cast<String, Object?>()),
        ],
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'album': album.toJson(),
        'photos': <Object?>[for (final GalleryPhotoView photo in photos) photo.toJson()],
      };

  /// The name of the photo at [index] (from 0).
  String altAt(int index) => galleryAltOf(photos[index], albumTitle: album.title, position: index + 1);
}

/// The published album at [slug], or null (a draft album is not found).
GalleryAlbumPage? galleryAlbumPage(String slug, Iterable<GalleryAlbumView> albums, Iterable<GalleryPhotoView> photos) {
  for (final GalleryAlbumView album in galleryPublishedAlbums(albums)) {
    if (album.slug == slug) return GalleryAlbumPage(album: album, photos: galleryPhotosOf(album, photos));
  }
  return null;
}

/// One photo with its neighbours.
class const GalleryPhotoPage({
  required final GalleryAlbumView album,
  required final GalleryPhotoView photo,
  required final int position,
  required final int count,
  final GalleryPhotoView? previous,
  final GalleryPhotoView? next,
}) {
  String get alt => galleryAltOf(photo, albumTitle: album.title, position: position);

  /// What the page is headed by: the caption, else what the picture shows.
  String get heading => photo.caption.trim().isNotEmpty ? photo.caption.trim() : alt;
  String get placeLabel => 'Photo $position of $count';
}

/// Photo [photoId] of the published album at [slug], or null.
GalleryPhotoPage? galleryPhotoPage(String slug, String photoId, Iterable<GalleryAlbumView> albums, Iterable<GalleryPhotoView> photos) {
  final GalleryAlbumPage? page = galleryAlbumPage(slug, albums, photos);
  if (page == null) return null;
  return galleryPhotoIn(page, photoId);
}

/// Photo [photoId] of an album already loaded, or null.
GalleryPhotoPage? galleryPhotoIn(GalleryAlbumPage page, String photoId) {
  final int index = page.photos.indexWhere((GalleryPhotoView photo) => photo.id == photoId);
  if (index < 0) return null;
  return GalleryPhotoPage(
    album: page.album,
    photo: page.photos[index],
    position: index + 1,
    count: page.photos.length,
    previous: index > 0 ? page.photos[index - 1] : null,
    next: index + 1 < page.photos.length ? page.photos[index + 1] : null,
  );
}

/// [own], a path of the gallery's (`/albums/x`), under [mount].
String galleryUnder(String mount, String own) {
  final String base = mount == '/' ? '' : mount.replaceAll(RegExp(r'/+$'), '');
  if (base.isEmpty) return own;
  return own == '/' ? base : '$base$own';
}

String galleryAlbumPath(String slug) => '/albums/$slug';
String galleryPhotoPath(String slug, String photoId) => '/albums/$slug/$photoId';

/// The server-rendered document of the album list.
List<DVDocumentBlock> galleryAlbumsDocument(List<GalleryAlbumCard> cards, {required String mount, String description = ''}) =>
    <DVDocumentBlock>[
      if (description.isNotEmpty) DVDocumentBlock.paragraph(description),
      if (cards.isEmpty) const DVDocumentBlock.paragraph('No albums yet.'),
      for (final GalleryAlbumCard card in cards) ...<DVDocumentBlock>[
        if (card.cover.isNotEmpty)
          DVDocumentBlock.image(card.coverAlt.isEmpty ? card.album.title : card.coverAlt, card.cover,
              width: card.coverWidth, height: card.coverHeight, sizes: galleryGridSizes),
        DVDocumentBlock.link(card.album.title, galleryUnder(mount, galleryAlbumPath(card.album.slug))),
        DVDocumentBlock.paragraph(card.countLabel),
        if (card.album.description.isNotEmpty) DVDocumentBlock.paragraph(card.album.description),
      ],
    ];

/// The server-rendered document of one album.
List<DVDocumentBlock> galleryAlbumDocument(GalleryAlbumPage page, {required String mount}) => <DVDocumentBlock>[
      if (page.album.description.isNotEmpty) DVDocumentBlock.paragraph(page.album.description),
      DVDocumentBlock.paragraph(page.photos.length == 1 ? '1 photo' : '${page.photos.length} photos'),
      for (int i = 0; i < page.photos.length; i++) ...<DVDocumentBlock>[
        DVDocumentBlock.image(page.altAt(i), page.photos[i].image,
            width: page.photos[i].width, height: page.photos[i].height, sizes: galleryGridSizes),
        if (page.photos[i].caption.isNotEmpty) DVDocumentBlock.paragraph(page.photos[i].caption),
        DVDocumentBlock.link('Open ${page.altAt(i)}', galleryUnder(mount, galleryPhotoPath(page.album.slug, page.photos[i].id))),
      ],
      DVDocumentBlock.link('All albums', galleryUnder(mount, '/')),
    ];

/// The server-rendered document of one photo.
List<DVDocumentBlock> galleryPhotoDocument(GalleryPhotoPage page, {required String mount}) => <DVDocumentBlock>[
      DVDocumentBlock.image(page.alt, page.photo.image,
          width: page.photo.width, height: page.photo.height, sizes: galleryPhotoSizes),
      DVDocumentBlock.paragraph(page.placeLabel),
      if (page.previous != null) DVDocumentBlock.link('Previous photo', galleryUnder(mount, galleryPhotoPath(page.album.slug, page.previous!.id))),
      if (page.next != null) DVDocumentBlock.link('Next photo', galleryUnder(mount, galleryPhotoPath(page.album.slug, page.next!.id))),
      DVDocumentBlock.link('Back to ${page.album.title}', galleryUnder(mount, galleryAlbumPath(page.album.slug))),
    ];

/// The album list as a function returns it.
class const GalleryAlbumList({required final List<GalleryAlbumCard> albums}) {
  factory GalleryAlbumList.fromJson(Map<String, Object?> json) => GalleryAlbumList(albums: <GalleryAlbumCard>[
        for (final Object? card in (json['albums'] as List<Object?>? ?? const <Object?>[]))
          if (card is Map) GalleryAlbumCard.fromJson(card.cast<String, Object?>()),
      ]);

  Map<String, Object?> toJson() => <String, Object?>{
        'albums': <Object?>[for (final GalleryAlbumCard card in albums) card.toJson()],
      };
}

/// The gallery's paths for the site's sitemap, under the gallery (the server
/// puts them under the mount): the album list, then each album of [pages]
/// followed by each of its photo pages. [pages] are published albums only.
List<DVSitemapUrl> gallerySitemapEntries(Iterable<GalleryAlbumPage> pages) => <DVSitemapUrl>[
      const DVSitemapUrl('/'),
      for (final GalleryAlbumPage page in pages) ...<DVSitemapUrl>[
        DVSitemapUrl(galleryAlbumPath(page.album.slug)),
        for (final GalleryPhotoView photo in page.photos) DVSitemapUrl(galleryPhotoPath(page.album.slug, photo.id)),
      ],
    ];
