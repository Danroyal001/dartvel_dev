/// What a blog page shows, worked out once for both renderings: the Flutter
/// page draws a [BlogListing], and the server-rendered document is written
/// from the same one, so the text a reader finds with Ctrl+F before the app
/// starts is the text the app then shows.
library;

import 'package:dartvel_core/dartvel.dart' show DVDocumentBlock;

import 'publishing.dart';
import 'views.dart';

/// Which posts a list page shows: every live one, or one category's, tag's
/// or author's, named as it is written on the posts.
class const BlogFilter._(final String kind, final String value) {
  const BlogFilter.all() : this._('all', '');
  const BlogFilter.category(String name) : this._('category', name);
  const BlogFilter.tag(String name) : this._('tag', name);
  const BlogFilter.author(String name) : this._('author', name);

  factory BlogFilter.named(String kind, String value) => switch (kind) {
        'category' => BlogFilter.category(value),
        'tag' => BlogFilter.tag(value),
        'author' => BlogFilter.author(value),
        _ => const BlogFilter.all(),
      };
}

/// Whether [tags], a post's comma-separated tags, has [tag] as a whole tag,
/// whatever its case.
bool blogHasTag(String tags, String tag) =>
    blogTags(tags).any((String each) => each.toLowerCase() == tag.trim().toLowerCase());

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

/// A page of a list, made of the [posts] the query answered for it, in its
/// order: the heading, and the categories and tags of those posts for the
/// side lists.
BlogListing blogListingPage(
  List<BlogPostView> posts, {
  required String blogTitle,
  BlogFilter filter = const BlogFilter.all(),
  int page = 1,
  int pages = 1,
}) {
  final String heading = switch (filter.kind) {
    'category' => filter.value,
    'tag' => 'Tagged ${filter.value}',
    'author' => 'Posts by ${filter.value}',
    _ => blogTitle,
  };
  final Set<String> seenTags = <String>{};
  final List<String> tags = <String>[
    for (final BlogPostView post in posts)
      for (final String tag in post.tagList)
        if (seenTags.add(tag.toLowerCase())) tag,
  ]..sort((String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()));
  final List<String> categories = <String>{
    for (final BlogPostView post in posts)
      if (post.category.isNotEmpty) post.category,
  }.toList()
    ..sort();
  return BlogListing(
    heading: heading,
    posts: posts,
    page: page,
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

/// The post's key for what other modules keep about it, such as its
/// comments: `blog/posts/<slug>`.
String blogPostRecord(BlogPostView post) => 'blog/posts/${post.slug}';

String blogCategoryPath(String category) => '/category/${Uri.encodeComponent(category)}';
String blogTagPath(String tag) => '/tag/${Uri.encodeComponent(tag)}';
String blogAuthorPath(String author) => '/author/${Uri.encodeComponent(author)}';

/// A name as a category, tag or author address carries it: decoded, or as it
/// came when it is not valid percent-encoding (a router that decoded it
/// already, or a mistyped address).
String blogPathValue(String raw) {
  try {
    return Uri.decodeComponent(raw);
  } on ArgumentError {
    return raw;
  } on FormatException {
    return raw;
  }
}

/// The server-rendered document of a list page.
List<DVDocumentBlock> blogListingDocument(BlogListing listing, {required String mount, String description = ''}) =>
    <DVDocumentBlock>[
      // No heading of its own: the page's title is the document's heading.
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
      'category' => blogCategoryPath(listing.filterValue),
      'tag' => blogTagPath(listing.filterValue),
      'author' => blogAuthorPath(listing.filterValue),
      _ => '/',
    };

/// The server-rendered document of a post's page.
List<DVDocumentBlock> blogPostDocument(BlogPostView post, {required String mount}) => <DVDocumentBlock>[
      // No heading of its own: the page's title is the document's heading.
      DVDocumentBlock.paragraph(blogByline(post)),
      if (post.summary.isNotEmpty) DVDocumentBlock.paragraph(post.summary),
      for (final String paragraph in post.paragraphs) DVDocumentBlock.paragraph(paragraph),
      if (post.category.isNotEmpty) DVDocumentBlock.link(post.category, blogUnder(mount, blogCategoryPath(post.category))),
      for (final String tag in post.tagList) DVDocumentBlock.link(tag, blogUnder(mount, blogTagPath(tag))),
      if (post.author.isNotEmpty) DVDocumentBlock.link('More from ${post.author}', blogUnder(mount, blogAuthorPath(post.author))),
      DVDocumentBlock.link('All posts', blogUnder(mount, '/')),
    ];
