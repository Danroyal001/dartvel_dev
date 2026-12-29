import 'package:dartvel_core/dartvel.dart';

/// An album, made in Studio's Data screen. Shown at `<mount>/albums/<slug>`
/// once `published` is on; until then it answers 404 like one that does not
/// exist. `position` orders the album list (lowest first). `cover` is a
/// picture's address -- chosen from Studio's Media library or pasted -- and
/// empty uses the album's first photo. The module's own pages show it, so the
/// model generates none.
@DVModel(schemaType: 'ImageGallery', generatePages: false)
@pragma('vm:entry-point')
class const _GalleryAlbum({
  required final String id,
  required final String slug,
  @DVModel.pageTitle() required final String title,
  @DVModel.mainContent() final String description = '',
  final String cover = '',
  final bool published = false,
  @DVModel.sortOrder() final int position = 0,
});
