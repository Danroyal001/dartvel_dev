import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_blog/src/store.dart';
import 'package:dartvel_blog/src/views.dart';

/// A live post by its slug. A draft, a scheduled post and one that is not
/// there answer the same 404.
@DVBackendFunction()
Future<BlogPostView> _blogPost(String slug) async {
  final BlogPostView? post = await blogLivePost(slug);
  if (post == null) throw const DVRefusal('There is no post at this address.', status: 404);
  return post;
}
