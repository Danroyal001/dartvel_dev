import 'package:dartvel_core/dartvel.dart';

/// A blog post, written and scheduled in Studio's Data screen.
///
/// Off, `published` is a draft. On, it goes live at `publishAt` -- at once
/// when that is now or past, later when it is in the future (scheduled).
/// Until then the post's page answers 404, as one that does not exist.
/// `tags` is a comma-separated list. The module's own pages show it at
/// `<mount>/posts/<slug>`, so the model generates none.
@DVModel(schemaType: 'BlogPosting', generatePages: false)
@pragma('vm:entry-point')
class const _BlogPost({
  required final String id,
  required final String slug,
  @DVModel.pageTitle() required final String title,
  required final DateTime publishAt,
  final String summary = '',
  @DVModel.mainContent() final String body = '',
  @DVModel.featuredImage() final DVImage? cover,
  final String category = '',
  @DVModel.searchableField() final String tags = '',
  final String author = '',
  final bool published = false,
});
