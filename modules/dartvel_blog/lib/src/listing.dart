/// What a blog page shows, worked out once for both renderings: the Flutter
/// page draws a [BlogListing], and the server-rendered document is written
/// from the same one, so the text a reader finds with Ctrl+F before the app
/// starts is the text the app then shows.
library;

import 'package:dartvel_core/dartvel.dart' show DVDocumentBlock;

import 'publishing.dart';
import 'views.dart';

/// Which posts a list page shows: every live one, or one category's, tag's
/// or author's, named by its slug.
class const BlogFilter._(final String kind, final String value) {
  const BlogFilter.all() : this._('all', '');
  const BlogFilter.category(String slug) : this._('category', slug);
  const BlogFilter.tag(String slug) : this._('tag', slug);
  const BlogFilter.author(String slug) : this._('author', slug);

  factory BlogFilter.named(String kind, String value) => switch (kind) {
        'category' => BlogFilter.category(value),
        'tag' => BlogFilter.tag(value),
        'author' => BlogFilter.author(value),
        _ => const BlogFilter.all(),
      };

  bool admits(BlogPostView post) => switch (kind) {
        'category' => blogSlug(post.category) == value,
        'tag' => post.tagList.any((String tag) => blogSlug(tag) == value),
        'author' => blogSlug(post.author) == value,
        _ => true,
      };
}

/// One page of a list.
class const BlogListing({
  required final String heading,
  required final List<BlogPostView> posts,
  final int page = 1,
  final int pages = 1,
  final List<String> categories = const <String>[],
  final List<String> tags = const <String>[],
  final String filterKind = 'all',
  final String filterValue = '',
}) {
  factory BlogListing.fromJson(Map<String, Object?> json) => BlogListing(
        heading: '${json['heading'] ?? ''}',
        posts: <BlogPostView>[
          for (final Object? post in (json['posts'] as List<Object?>? ?? const <Object?>[]))
            if (post is Map) BlogPostView.fromJson(post.cast<String, Object?>()),
        ],
        page: (json['page'] as num?)?.toInt() ?? 1,
        pages: (json['pages'] as num?)?.toInt() ?? 1,
        categories: <String>[for (final Object? c in (json['categories'] as List<Object?>? ?? const <Object?>[])) '$c'],
        tags: <String>[for (final Object? t in (json['tags'] as List<Object?>? ?? const <Object?>[])) '$t'],
        filterKind: '${json['filterKind'] ?? 'all'}',
        filterValue: '${json['filterValue'] ?? ''}',
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'heading': heading,
        'posts': <Object?>[for (final BlogPostView post in posts) post.toJson()],
        'page': page,
        'pages': pages,
        'categories': categories,
        'tags': tags,
        'filterKind': filterKind,
        'filterValue': filterValue,
      };

  bool get isEmpty => posts.isEmpty;
}

/// The live posts in [all], newest first.
List<BlogPostView> blogLivePosts(Iterable<BlogPostView> all, {required DateTime now}) {
  final List<BlogPostView> live = all.where((BlogPostView post) => post.isLiveAt(now)).toList()
    ..sort((BlogPostView a, BlogPostView b) {
      final DateTime at = a.publishAt ?? DateTime.utc(1970);
      final DateTime bt = b.publishAt ?? DateTime.utc(1970);
      final int byDate = bt.compareTo(at);
      return byDate != 0 ? byDate : a.title.compareTo(b.title);
    });
  return live;
}

/// Page [page] of the live posts [filter] admits, [perPage] to a page.
BlogListing blogListing(
  Iterable<BlogPostView> all, {
  required DateTime now,
  required String blogTitle,
  BlogFilter filter = const BlogFilter.all(),
  int page = 1,
  int perPage = 10,
}) {
  final List<BlogPostView> live = blogLivePosts(all, now: now);
  final List<BlogPostView> shown = live.where(filter.admits).toList();
  final int size = perPage < 1 ? 10 : perPage;
  final int pages = shown.isEmpty ? 1 : (shown.length / size).ceil();
  final int current = page < 1 ? 1 : (page > pages ? pages : page);
  final int start = (current - 1) * size;
  final List<BlogPostView> slice = shown.skip(start).take(size).toList();

  String? named(String Function(BlogPostView post) read, List<String> Function(BlogPostView post) many) {
    for (final BlogPostView post in live) {
      for (final String name in many(post)) {
        if (blogSlug(name) == filter.value) return name;
      }
    }
    return null;
  }

  final String heading = switch (filter.kind) {
    'category' => named((BlogPostView p) => p.category, (BlogPostView p) => <String>[p.category]) ?? filter.value,
    'tag' => 'Tagged ${named((BlogPostView p) => p.tags, (BlogPostView p) => p.tagList) ?? filter.value}',
    'author' => 'Posts by ${named((BlogPostView p) => p.author, (BlogPostView p) => <String>[p.author]) ?? filter.value}',
    _ => blogTitle,
  };

  final Set<String> seenTags = <String>{};
  final List<String> tags = <String>[];
  for (final BlogPostView post in live) {
    for (final String tag in post.tagList) {
      if (seenTags.add(tag.toLowerCase())) tags.add(tag);
    }
  }
  tags.sort((String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()));
  final List<String> categories = <String>{
    for (final BlogPostView post in live)
      if (post.category.isNotEmpty) post.category,
  }.toList()
    ..sort();

  return BlogListing(
    heading: heading,
    posts: slice,
    page: current,
    pages: pages,
    categories: categories,
    tags: tags,
    filterKind: filter.kind,
    filterValue: filter.value,
  );
}

const List<String> _monthNames = <String>[
  'January', 'February', 'March', 'April', 'May', 'June', 'July',
  'August', 'September', 'October', 'November', 'December',
];

/// `10 December 2026`.
String blogDateLabel(DateTime date) => '${date.day} ${_monthNames[date.month - 1]} ${date.year}';

/// The line under a post's title: date, author, reading time.
String blogByline(BlogPostView post) => <String>[
      if (post.publishAt != null) blogDateLabel(post.publishAt!),
      if (post.author.isNotEmpty) post.author,
      '${blogReadingMinutes(post.body)} min read',
    ].join(' · ');

/// [own], a path of the module's (`/posts/x`), under [mount].
String blogUnder(String mount, String own) {
  final String base = mount == '/' ? '' : mount.replaceAll(RegExp(r'/+$'), '');
  if (base.isEmpty) return own;
  if (own == '/') return base;
  if (own.startsWith('/?')) return '$base${own.substring(1)}';
  return '$base$own';
}

String blogPostPath(BlogPostView post) => '/posts/${post.slug}';
String blogCategoryPath(String category) => '/category/${blogSlug(category)}';
String blogTagPath(String tag) => '/tag/${blogSlug(tag)}';
String blogAuthorPath(String author) => '/author/${blogSlug(author)}';

/// The server-rendered document of a list page.
List<DVDocumentBlock> blogListingDocument(BlogListing listing, {required String mount, String description = ''}) =>
    <DVDocumentBlock>[
      DVDocumentBlock.heading(listing.heading, level: 1),
      if (description.isNotEmpty && listing.filterKind == 'all') DVDocumentBlock.paragraph(description),
      if (listing.isEmpty) const DVDocumentBlock.paragraph('No posts yet.'),
      for (final BlogPostView post in listing.posts) ...<DVDocumentBlock>[
        DVDocumentBlock.link(post.title, blogUnder(mount, blogPostPath(post))),
        DVDocumentBlock.paragraph(blogByline(post)),
        if (post.teaser.isNotEmpty) DVDocumentBlock.paragraph(post.teaser),
      ],
      if (listing.page > 1) DVDocumentBlock.link('Newer posts', '${blogUnder(mount, _listPath(listing))}?page=${listing.page - 1}'),
      if (listing.page < listing.pages) DVDocumentBlock.link('Older posts', '${blogUnder(mount, _listPath(listing))}?page=${listing.page + 1}'),
      if (listing.categories.isNotEmpty) const DVDocumentBlock.heading('Categories'),
      for (final String category in listing.categories) DVDocumentBlock.link(category, blogUnder(mount, blogCategoryPath(category))),
      if (listing.tags.isNotEmpty) const DVDocumentBlock.heading('Tags'),
      for (final String tag in listing.tags) DVDocumentBlock.link(tag, blogUnder(mount, blogTagPath(tag))),
    ];

String _listPath(BlogListing listing) => switch (listing.filterKind) {
      'category' => '/category/${listing.filterValue}',
      'tag' => '/tag/${listing.filterValue}',
      'author' => '/author/${listing.filterValue}',
      _ => '/',
    };

/// The server-rendered document of a post's page.
List<DVDocumentBlock> blogPostDocument(BlogPostView post, {required String mount}) => <DVDocumentBlock>[
      DVDocumentBlock.heading(post.title, level: 1),
      DVDocumentBlock.paragraph(blogByline(post)),
      if (post.summary.isNotEmpty) DVDocumentBlock.paragraph(post.summary),
      for (final String paragraph in post.paragraphs) DVDocumentBlock.paragraph(paragraph),
      if (post.category.isNotEmpty) DVDocumentBlock.link(post.category, blogUnder(mount, blogCategoryPath(post.category))),
      for (final String tag in post.tagList) DVDocumentBlock.link(tag, blogUnder(mount, blogTagPath(tag))),
      if (post.author.isNotEmpty) DVDocumentBlock.link('More from ${post.author}', blogUnder(mount, blogAuthorPath(post.author))),
      DVDocumentBlock.link('All posts', blogUnder(mount, '/')),
    ];
