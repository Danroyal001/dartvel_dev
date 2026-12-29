/// The blog's posts, read on the server. Imports no Flutter: the backend
/// functions and the page-data resolvers compile into the server.
library;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart' show DVRecordPreview;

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

/// The posts a reader may see at [now]: published, and due. Decided in the
/// database, as every other filter, order and page here is.
DVWhere<BlogPost> _live(DVRow<BlogPost> row, DateTime now) => row.published.isTrue & (row.publishAt <= now);

/// [filter]'s condition. A tag is matched as a whole tag in the
/// comma-separated list, with or without a space after each comma.
DVWhere<BlogPost>? _filtered(DVRow<BlogPost> row, BlogFilter filter) {
  final String value = filter.value.trim();
  return switch (filter.kind) {
    'category' => row.category.equals(value),
    'author' => row.author.equals(value),
    'tag' => row.tags.equals(value) |
        row.tags.startsWith('$value,') |
        row.tags.endsWith(',$value') |
        row.tags.endsWith(', $value') |
        row.tags.contains(',$value,') |
        row.tags.contains(', $value,'),
    _ => null,
  };
}

/// Newest first, then by title, so a page boundary never splits a tie
/// differently between two requests.
List<DVOrder<BlogPost>> _newestFirst(DVRow<BlogPost> row) => <DVOrder<BlogPost>>[row.publishAt.desc, row.title.asc];

DVQuery<BlogPost> _livePosts({BlogFilter filter = const BlogFilter.all()}) {
  final DateTime now = DateTime.now().toUtc();
  return BlogPost.where((DVRow<BlogPost> row) {
    final DVWhere<BlogPost> live = _live(row, now);
    final DVWhere<BlogPost>? only = _filtered(row, filter);
    return only == null ? live : live & only;
  }).orderBy(_newestFirst);
}

BlogPostView _view(BlogPost post) => BlogPostView.fromJson(post.toJson());

/// One page of a list, as the list pages and their documents show it.
Future<BlogListing> blogListingFor({String kind = 'all', String value = '', int page = 1}) async {
  final BlogFilter filter = BlogFilter.named(kind, blogPathValue(value));
  final int perPage = blogPerPage() < 1 ? 10 : blogPerPage();
  final DVQuery<BlogPost> query = _livePosts(filter: filter);
  final int total = await query.count();
  final int pages = total == 0 ? 1 : (total + perPage - 1) ~/ perPage;
  final int current = page < 1 ? 1 : (page > pages ? pages : page);
  final DVPaginator<BlogPost> shown = await query.paginate(page: current, perPage: perPage);
  // A tag found as a substring by a wider match is dropped here, not shown.
  final List<BlogPostView> posts = <BlogPostView>[
    for (final BlogPost post in shown.items)
      if (filter.kind != 'tag' || blogHasTag(post.tags, filter.value)) _view(post),
  ];
  return blogListingPage(posts, blogTitle: blogSetting('title', 'Blog'), filter: filter, page: current, pages: pages);
}

/// The live post at [slug], or null: a draft, a scheduled post and a missing
/// one are all null, so nothing tells them apart.
///
/// While a reviewer previews a post (Studio's Preview, a signed link) that
/// post is shown at its slug whether or not it is live yet -- no publish time,
/// one in the future, `published` off -- because seeing it before it is live
/// is what a preview is for. Only that post, and only for that request.
Future<BlogPostView?> blogLivePost(String slug) async {
  final DateTime now = DateTime.now().toUtc();
  final String? previewed = DVRecordPreview.current?.key;
  final BlogPost? post = await BlogPost.where((DVRow<BlogPost> row) =>
          row.slug.equals(slug) & (previewed == null ? _live(row, now) : (_live(row, now) | row.id.equals(previewed))))
      .firstOrNull();
  return post == null ? null : _view(post);
}

/// This site's address, for the absolute links a feed needs: the one its
/// pages' canonical links use (`dartvel.seo.siteUrl`, or the tenant's), else
/// the host the request was made for as the framework decides it --
/// `X-Forwarded-Host` only from a proxy `dartvel.server.trustedProxies`
/// trusts -- so a request naming another host cannot put it in the feed.
String blogOrigin(Request request) {
  final String? site = DVSiteAddress.current;
  if (site != null) return Uri.parse(site).origin;
  final String host = DVSessionScope.requestHost(request) ?? 'localhost';
  return '${DVSessionScope.requestSecure(request) ? 'https' : 'http'}://$host';
}

/// The feed of the newest live posts, at most [limit].
Future<BlogFeed> blogFeedFor(Request request, {int limit = 20}) async {
  final String origin = blogOrigin(request);
  final String mount = blogMount();
  final List<BlogPost> live = await _livePosts().limit(limit).all();
  return BlogFeed(
    title: blogSetting('title', 'Blog'),
    description: blogSetting('description', ''),
    siteUrl: origin,
    pageUrl: '$origin${blogUnder(mount, '/')}',
    rssUrl: '$origin/_dartvel/blog/rss.xml',
    atomUrl: '$origin/_dartvel/blog/atom.xml',
    entries: <BlogFeedEntry>[
      for (final BlogPostView post in live.map(_view))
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

/// The blog's live pages for the site's /sitemap.xml, as the module's own
/// paths (the server puts them under the mount): the list, every post with
/// its date, and every category, tag and author page. At most [limit] posts,
/// newest first: a sitemap file holds 50,000 addresses.
Future<List<DVSitemapUrl>> blogSitemapEntries({int limit = 10000}) async {
  final List<BlogPostView> live = (await _livePosts().limit(limit).all()).map(_view).toList();
  final Set<String> lists = <String>{};
  for (final BlogPostView post in live) {
    if (post.category.isNotEmpty) lists.add(blogCategoryPath(post.category));
    for (final String tag in post.tagList) {
      lists.add(blogTagPath(tag));
    }
    if (post.author.isNotEmpty) lists.add(blogAuthorPath(post.author));
  }
  return <DVSitemapUrl>[
    DVSitemapUrl('/', lastModified: live.isEmpty ? null : live.first.publishAt),
    for (final BlogPostView post in live) DVSitemapUrl(blogPostPath(post), lastModified: post.publishAt),
    for (final String path in lists.toList()..sort()) DVSitemapUrl(path),
  ];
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
