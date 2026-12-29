/// An album and a photo as the pages, the functions and the server-rendered
/// documents read them. The client's and the server's generated models are
/// two classes, so both are read into these through `toJson`.
library;

class const GalleryAlbumView({
  required final String id,
  required final String slug,
  required final String title,
  final String description = '',
  final String cover = '',
  final bool published = false,
  final int position = 0,
}) {
  factory GalleryAlbumView.fromJson(Map<String, Object?> json) => GalleryAlbumView(
        id: '${json['id'] ?? ''}',
        slug: '${json['slug'] ?? ''}',
        title: '${json['title'] ?? ''}',
        description: '${json['description'] ?? ''}',
        cover: '${json['cover'] ?? ''}',
        published: json['published'] == true || json['published'] == 1 || '${json['published']}' == 'true',
        position: (json['position'] as num?)?.toInt() ?? 0,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'slug': slug,
        'title': title,
        'description': description,
        'cover': cover,
        'published': published,
        'position': position,
      };
}

class const GalleryPhotoView({
  required final String id,
  required final String galleryAlbumId,
  required final String image,
  final String alt = '',
  final String caption = '',
  final int position = 0,
  final int? width,
  final int? height,
}) {
  factory GalleryPhotoView.fromJson(Map<String, Object?> json) => GalleryPhotoView(
        id: '${json['id'] ?? ''}',
        galleryAlbumId: '${json['galleryAlbumId'] ?? ''}',
        image: '${json['image'] ?? ''}',
        alt: '${json['alt'] ?? ''}',
        caption: '${json['caption'] ?? ''}',
        position: (json['position'] as num?)?.toInt() ?? 0,
        width: (json['width'] as num?)?.toInt(),
        height: (json['height'] as num?)?.toInt(),
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'galleryAlbumId': galleryAlbumId,
        'image': image,
        'alt': alt,
        'caption': caption,
        'position': position,
        if (width != null) 'width': width,
        if (height != null) 'height': height,
      };
}
