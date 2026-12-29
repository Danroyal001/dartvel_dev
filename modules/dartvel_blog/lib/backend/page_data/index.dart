// The server-rendered document of each blog page, written from the same
// listing the Flutter page draws: what a reader gets before the app takes
// over, what a crawler reads, what Ctrl+F finds in the first frame.
import 'package:dartvel_core/dartvel.dart';

import '../../src/listing.dart';
import '../../src/store.dart';
import '../../src/views.dart';

/// The mount the request came in under: its pattern less the module's own.
String _mountOf(DVPageRequest request, String own) {
  if (own == '/') return request.pattern;
  final String pattern = request.pattern;
  return pattern.endsWith(own) ? (pattern.length == own.length ? '/' : pattern.substring(0, pattern.length - own.length)) : '/';
}

int _page(DVPageRequest request) => int.tryParse(request.query['page'] ?? '') ?? 1;

Future<DVPageData> _list(DVPageRequest request, String own, String kind) async {
  final BlogListing listing = await blogListingFor(kind: kind, value: request.params['name'] ?? '', page: _page(request));
  if (kind != 'all' && listing.isEmpty) return DVPageData(title: listing.heading, visibility: DVPageVisibility.hidden);
  final String description = blogSetting('description', '');
  return DVPageData(
    title: listing.page > 1 ? '${listing.heading} (page ${listing.page})' : listing.heading,
    description: description.isEmpty ? null : description,
    document: blogListingDocument(listing, mount: _mountOf(request, own), description: description),
  );
}

final Map<String, DVPageDataResolver> dartvelRoutePageData = <String, DVPageDataResolver>{
  '/': (DVPageRequest request) => _list(request, '/', 'all'),
  '/category/:name': (DVPageRequest request) => _list(request, '/category/:name', 'category'),
  '/tag/:name': (DVPageRequest request) => _list(request, '/tag/:name', 'tag'),
  '/author/:name': (DVPageRequest request) => _list(request, '/author/:name', 'author'),
  '/posts/:slug': (DVPageRequest request) async {
    final BlogPostView? post = await blogLivePost(request.params['slug'] ?? '');
    if (post == null) return const DVPageData(title: 'Not found', visibility: DVPageVisibility.hidden);
    return DVPageData(
      title: post.title,
      description: post.teaser.isEmpty ? null : post.teaser,
      image: post.coverImage.isEmpty ? null : post.coverImage,
      document: <DVDocumentBlock>[
        ...blogPostDocument(post, mount: _mountOf(request, '/posts/:slug')),
        // What other modules say about the post (its approved comments).
        ...await dvRecordDocumentBlocks(blogPostRecord(post)),
      ],
      structuredData: <String, Object?>{
        '@context': 'https://schema.org',
        '@type': 'BlogPosting',
        'headline': post.title,
        if (post.teaser.isNotEmpty) 'description': post.teaser,
        if (post.publishAt != null) 'datePublished': post.publishAt!.toUtc().toIso8601String(),
        if (post.author.isNotEmpty) 'author': <String, Object?>{'@type': 'Person', 'name': post.author},
        if (post.coverImage.isNotEmpty) 'image': post.coverImage,
        if (post.tagList.isNotEmpty) 'keywords': post.tagList.join(', '),
      },
    );
  },
};

/// The blog's live pages, for the site's /sitemap.xml (under the mount).
Future<List<DVSitemapUrl>> dartvelSitemapEntries() => blogSitemapEntries();
