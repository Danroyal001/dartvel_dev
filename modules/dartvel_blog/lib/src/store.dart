/// The blog's posts, read on the server. Imports no Flutter: the backend
/// functions and the page-data resolvers compile into the server.
library;

import 'package:dartvel_core/dartvel.dart';

import '../dartvel_client/models_server.g.dart';
import 'feeds.dart';
import 'listing.dart';
import 'publishing.dart';
import 'views.dart';

/// The module as the parent registered it, when mounted.
DVModule? _module() => dvModuleRegistry.maybeGet('blog');

/// Where the parent serves the blog (`/blog`), `/` standing alone.
String blogMount() => _module()?.mountPath ?? '/';

String blogSetting(String key, String fallback) {
  final String? value = _module()?.settings.get<String>(key);
  return value == null || value.trim().isEmpty ? fallback : value.trim();
}

int blogPerPage() => _module()?.settings.get<int>('postsPerPage') ?? 10;

/// Every post, drafts and scheduled ones included, as views.
///
/// Reads them all and filters in Dart: a blog's posts are hundreds, not
/// millions, and the rules (live at `publishAt`, tags in a list) are the
/// same Dart the client and the tests run.
Future<List<BlogPostView>> blogAllPosts() async => <BlogPostView>[
      for (final BlogPost post in await BlogPost.all()) BlogPostView.fromJson(post.toJson()),
    ];

/// One page of a list, as the list pages and their documents show it.
Future<BlogListing> blogListingFor({String kind = 'all', String value = '', int page = 1}) async => blogListing(
      await blogAllPosts(),
      now: DateTime.now(),
      blogTitle: blogSetting('title', 'Blog'),
      filter: BlogFilter.named(kind, value),
      page: page,
      perPage: blogPerPage(),
    );

/// The live post at [slug], or null: a draft, a scheduled post and a missing
/// one are all null, so nothing tells them apart.
Future<BlogPostView?> blogLivePost(String slug) async {
  final DateTime now = DateTime.now();
  for (final BlogPostView post in await blogAllPosts()) {
    if (post.slug == slug && post.isLiveAt(now)) return post;
  }
  return null;
}

/// This site's address as the request reached it, for the absolute links
/// feeds and sitemaps need: behind a proxy, its forwarded scheme and host.
String blogOrigin(Request request) {
  final String scheme = request.headers.get('x-forwarded-proto')?.split(',').first.trim() ?? request.url.scheme;
  final String host = request.headers.get('x-forwarded-host')?.split(',').first.trim() ??
      request.headers.get('host') ??
      request.url.authority;
  return '${scheme.isEmpty ? 'https' : scheme}://$host';
}

/// The feed of the newest live posts, at most [limit].
Future<BlogFeed> blogFeedFor(Request request, {int limit = 20}) async {
  final String origin = blogOrigin(request);
  final String mount = blogMount();
  final List<BlogPostView> live = blogLivePosts(await blogAllPosts(), now: DateTime.now());
  return BlogFeed(
    title: blogSetting('title', 'Blog'),
    description: blogSetting('description', ''),
    siteUrl: origin,
    pageUrl: '$origin${blogUnder(mount, '/')}',
    rssUrl: '$origin/_dartvel/blog/rss.xml',
    atomUrl: '$origin/_dartvel/blog/atom.xml',
    entries: <BlogFeedEntry>[
      for (final BlogPostView post in live.take(limit))
        BlogFeedEntry(
          title: post.title,
          url: '$origin${blogUnder(mount, blogPostPath(post))}',
          published: post.publishAt ?? DateTime.utc(1970),
          summary: post.teaser,
          author: post.author,
          categories: <String>[if (post.category.isNotEmpty) post.category, ...post.tagList],
        ),
    ],
  );
}

/// The blog's live pages as a sitemap (sitemaps.org 0.9): the list, every
/// post, category, tag and author page, with each post's date as lastmod.
Future<String> blogSitemap(Request request) async {
  final String origin = blogOrigin(request);
  final String mount = blogMount();
  final List<BlogPostView> live = blogLivePosts(await blogAllPosts(), now: DateTime.now());
  final StringBuffer out = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8"?>\n')
    ..write('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n');
  void url(String path, [DateTime? modified]) {
    out.write('<url><loc>${blogXmlEscape('$origin${blogUnder(mount, path)}')}</loc>');
    if (modified != null) out.write('<lastmod>${blogRfc3339(modified)}</lastmod>');
    out.write('</url>\n');
  }

  url('/', live.isEmpty ? null : live.first.publishAt);
  final Set<String> lists = <String>{};
  for (final BlogPostView post in live) {
    url(blogPostPath(post), post.publishAt);
    if (post.category.isNotEmpty) lists.add(blogCategoryPath(post.category));
    for (final String tag in post.tagList) {
      lists.add(blogTagPath(tag));
    }
    if (post.author.isNotEmpty) lists.add(blogAuthorPath(post.author));
  }
  for (final String path in lists.toList()..sort()) {
    url(path);
  }
  out.write('</urlset>\n');
  return out.toString();
}

/// [slug] for a new post, made from [title] and unique among [taken].
String blogUniqueSlug(String title, Iterable<String> taken) {
  final Set<String> used = taken.toSet();
  final String base = blogSlug(title);
  if (!used.contains(base)) return base;
  for (int n = 2;; n++) {
    if (!used.contains('$base-$n')) return '$base-$n';
  }
}
