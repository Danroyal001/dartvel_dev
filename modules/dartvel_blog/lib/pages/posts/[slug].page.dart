import 'package:flutter/widgets.dart';

import '../../dartvel_client/dartvel_client.dart';
import '../../src/views.dart';
import '../../src/widgets.dart';

/// One post, by its slug. A draft or a scheduled post is not found.
@DVPage(title: 'Post', record: BlogPost)
@pragma('vm:entry-point')
Widget _blogPostPage(BuildContext context) {
  final String slug = context.dvParams['slug'] ?? '';
  final DVSignal<BlogLoaded<BlogPostView>> loaded = blogLoad<BlogPostView>(
    context,
    slug,
    () => blogPost(slug: slug, fromJson: (Object? json) => BlogPostView.fromJson((json as Map).cast<String, Object?>())),
  );
  final BlogPostView? post = loaded.value.value;
  if (post == null) {
    return blogColumn(context, <Widget>[
      blogLink(context, 'All posts', '/', size: 14),
      blogNote(context, loaded.value.error),
    ]);
  }
  return blogPostView(context, post);
}
