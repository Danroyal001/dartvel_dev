import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_blog/src/listing.dart';
import 'package:dartvel_blog/src/store.dart';

/// One page of the blog's list: every live post, or one category's, tag's
/// or author's (`kind` and the slug in `value`). Drafts and scheduled posts
/// are never in it.
@DVBackendFunction()
Future<BlogListing> _blogPosts({String kind = 'all', String value = '', int page = 1}) =>
    blogListingFor(kind: kind, value: value, page: page);
