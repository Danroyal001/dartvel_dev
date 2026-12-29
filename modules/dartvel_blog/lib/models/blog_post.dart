import 'package:dartvel_core/dartvel.dart';

import '../src/rules.dart';

/// A blog post, written in Studio's Data screen through the content workflow
/// (`workflow: true`): drafted, reviewed by someone else, then published or
/// scheduled. Only a published version is a BlogPost record.
///
/// Off, `published` is a draft. On, it goes live at `publishAt` -- at once
/// when that is now or past, later when it is in the future (scheduled).
/// Until then the post's page answers 404, as one that does not exist.
/// `tags` is a comma-separated list. The module's own pages show it at
/// `<mount>/posts/<slug>`, so the model generates none. The slug and the
/// title are held to lib/src/rules.dart on every save.
@DVModel(schemaType: 'BlogPosting', generatePages: false, workflow: true)
@pragma('vm:entry-point')
class const _BlogPost({
  required final String id,
  @DVModel.validate(rules: blogSlugRules, messages: blogSlugMessages)
  required final String slug,
  @DVModel.pageTitle()
  @DVModel.validate(rules: blogTitleRules, messages: blogTitleMessages)
  required final String title,
  required final DateTime publishAt,
  final String summary = '',
  @DVModel.mainContent() final String body = '',
  @DVModel.featuredImage() final DVImage? cover,
  final String category = '',
  @DVModel.searchableField() final String tags = '',
  final String author = '',
  final bool published = false,
});
