/// The blog's pages, drawn from the same [BlogListing] and [BlogPostView]
/// the server-rendered documents are written from. Every colour is the
/// application's theme, light or dark; nothing here has a palette of its own.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart' show Theme, ColorScheme, TextTheme;
import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';
import 'listing.dart';
import 'publishing.dart';
import 'views.dart';

/// [own], a path of the blog's (`/posts/x`), where the parent serves it.
String blogHref(String own) => DV.Modules.maybeGet('blog')?.resolve(own) ?? own;

/// What a page has fetched so far for [key].
class const BlogLoaded<T>({final T? value, final Object? error, final String key = ''});

/// Fetches once per [key] into a signal; a reply for a key that is no longer
/// current is dropped, so a slow answer never overwrites a newer one.
DVSignal<BlogLoaded<T>> blogLoad<T>(BuildContext context, String key, Future<T> Function() fetch) {
  final DVSignal<BlogLoaded<T>> state = context.signal<BlogLoaded<T>>(BlogLoaded<T>());
  if (state.value.key != key) {
    scheduleMicrotask(() async {
      if (state.read().key == key) return;
      state.value = BlogLoaded<T>(key: key, value: state.read().value);
      try {
        final T value = await fetch();
        if (state.read().key == key) state.value = BlogLoaded<T>(key: key, value: value);
      } catch (error) {
        if (state.read().key == key) state.value = BlogLoaded<T>(key: key, error: error);
      }
    });
  }
  return state;
}

/// The reading column every blog page sits in: bounded for comfortable lines
/// (DESIGN.md: 45-90 characters), with the outer margins of the scale.
Widget blogColumn(BuildContext context, List<Widget> children) => DVBox(
      DVBox.list(children, spacing: 24).modifier(const DVModifier().maxWidth(720).width(double.infinity)),
    ).modifier(const DVModifier().paddingSymmetric(horizontal: 16, vertical: 32).align(Alignment.topCenter));

TextTheme _text(BuildContext context) => Theme.of(context).textTheme;
ColorScheme _scheme(BuildContext context) => Theme.of(context).colorScheme;

Widget _muted(BuildContext context, String text) => DVText(text).modifier(
      const DVModifier().color(_scheme(context).onSurfaceVariant).fontSize(14).lineHeight(1.4),
    );

/// A link to another page of the blog, with [label] as its words and name.
Widget blogLink(BuildContext context, String label, String own, {double size = 15, FontWeight weight = FontWeight.w500}) =>
    DVNavLink(
      to: DVRouteTarget(blogHref(own)),
      padding: EdgeInsets.zero,
      child: DVText(label).modifier(const DVModifier().color(_scheme(context).primary).fontSize(size).fontWeight(weight).lineHeight(1.3)),
    );

/// A small rounded label linking to a category's or tag's page.
Widget blogChip(BuildContext context, String label, String own) => DVNavLink(
      to: DVRouteTarget(blogHref(own)),
      padding: EdgeInsets.zero,
      child: DVText(label).modifier(
        const DVModifier()
            .color(_scheme(context).onSecondaryContainer)
            .fontSize(13)
            .fontWeight(FontWeight.w600)
            .paddingSymmetric(horizontal: 12, vertical: 4)
            .backgroundColor(_scheme(context).secondaryContainer)
            .rounded(999),
      ),
    );

/// The note a page shows while its data is on its way, or why it is not: the
/// server's own words when it answered that nothing is there (a 404), so a
/// missing post is not reported as a failed connection.
Widget blogNote(BuildContext context, Object? error) => _muted(
      context,
      switch (error) {
        null => 'Loading posts…',
        DVBackendFunctionException(statusCode: 404, :final String message) when message.isNotEmpty => message,
        _ => 'The blog could not be loaded. Check your connection and try again.',
      },
    );

Widget _cover(BlogPostView post, {double? height}) => DVBox.image(
      DVImage.fromJson(<String, Object?>{'source': post.coverSource, 'reference': post.coverImage, 'alt': post.coverAlt})!,
      alt: post.coverAlt.isEmpty ? post.title : post.coverAlt,
      height: height,
      modifier: const DVModifier().rounded(12).clipContent(),
    );

/// One post in a list: its title (the link), byline, teaser and category.
Widget blogPostCard(BuildContext context, BlogPostView post) => DVBox.list(<Widget>[
      if (post.coverImage.isNotEmpty) _cover(post, height: 220),
      DVBox(blogLink(context, post.title, blogPostPath(post), size: 22, weight: FontWeight.w700))
          .modifier(const DVModifier().semanticHeading(2)),
      _muted(context, blogByline(post)),
      if (post.teaser.isNotEmpty)
        DVText(post.teaser).modifier(const DVModifier().color(_scheme(context).onSurface).fontSize(17).lineHeight(1.5)),
      if (post.category.isNotEmpty) DVBox.wrap(<Widget>[blogChip(context, post.category, blogCategoryPath(post.category))]),
    ], spacing: 8);

/// A list page: heading, the posts, paging, then the categories and tags.
Widget blogListingView(BuildContext context, BlogListing listing, {String description = '', String own = '/'}) {
  final ColorScheme scheme = _scheme(context);
  return blogColumn(context, <Widget>[
    DVBox.list(<Widget>[
      DVText(listing.heading)
          .modifier(const DVModifier().semanticHeading(1).fontSize(36).fontWeight(FontWeight.w800).lineHeight(1.15).color(scheme.onSurface)),
      if (description.isNotEmpty && listing.filterKind == 'all')
        DVText(description).modifier(const DVModifier().fontSize(18).lineHeight(1.5).color(scheme.onSurfaceVariant)),
      DVBox.wrap(<Widget>[
        if (listing.filterKind != 'all') blogLink(context, 'All posts', '/', size: 14),
        DVNavLink.external('/_dartvel/blog/rss.xml',
            padding: EdgeInsets.zero,
            semanticLabel: 'RSS feed of every post',
            child: const DVText('RSS feed').modifier(const DVModifier().color(scheme.primary).fontSize(14).fontWeight(FontWeight.w500))),
      ], spacing: 16),
    ], spacing: 12),
    if (listing.isEmpty) _muted(context, 'No posts yet.'),
    for (final BlogPostView post in listing.posts) blogPostCard(context, post),
    if (listing.pages > 1)
      DVBox.wrap(<Widget>[
        if (listing.page > 1) blogLink(context, 'Newer posts', '$own?page=${listing.page - 1}'),
        _muted(context, 'Page ${listing.page} of ${listing.pages}'),
        if (listing.page < listing.pages) blogLink(context, 'Older posts', '$own?page=${listing.page + 1}'),
      ], spacing: 16),
    if (listing.categories.isNotEmpty)
      DVBox.list(<Widget>[
        const DVText('Categories').modifier(const DVModifier().semanticHeading(2).fontSize(15).fontWeight(FontWeight.w700).color(scheme.onSurface)),
        DVBox.wrap(<Widget>[for (final String category in listing.categories) blogChip(context, category, blogCategoryPath(category))], spacing: 8),
      ], spacing: 8),
    if (listing.tags.isNotEmpty)
      DVBox.list(<Widget>[
        const DVText('Tags').modifier(const DVModifier().semanticHeading(2).fontSize(15).fontWeight(FontWeight.w700).color(scheme.onSurface)),
        DVBox.wrap(<Widget>[for (final String tag in listing.tags) blogChip(context, tag, blogTagPath(tag))], spacing: 8),
      ], spacing: 8),
  ]);
}

/// A post's page.
Widget blogPostView(BuildContext context, BlogPostView post) {
  final ColorScheme scheme = _scheme(context);
  return blogColumn(context, <Widget>[
    blogLink(context, 'All posts', '/', size: 14),
    DVBox.list(<Widget>[
      if (post.category.isNotEmpty) DVBox.wrap(<Widget>[blogChip(context, post.category, blogCategoryPath(post.category))]),
      DVText(post.title)
          .modifier(const DVModifier().semanticHeading(1).fontSize(38).fontWeight(FontWeight.w800).lineHeight(1.15).color(scheme.onSurface)),
      _muted(context, blogByline(post)),
    ], spacing: 12),
    if (post.coverImage.isNotEmpty) _cover(post),
    if (post.summary.isNotEmpty)
      DVText(post.summary).modifier(const DVModifier().fontSize(20).lineHeight(1.5).color(scheme.onSurfaceVariant)),
    for (final String paragraph in post.paragraphs)
      DVText(paragraph).modifier(const DVModifier().fontSize(18).lineHeight(1.6).color(scheme.onSurface)),
    if (post.tagList.isNotEmpty)
      DVBox.wrap(<Widget>[for (final String tag in post.tagList) blogChip(context, tag, blogTagPath(tag))], spacing: 8),
    if (post.author.isNotEmpty) blogLink(context, 'More from ${post.author}', blogAuthorPath(post.author)),
    // What other modules add under a post (the comments, when that module
    // is on), without the blog knowing which.
    DVRecordSections(record: blogPostRecord(post)),
  ]);
}

/// A list page before its posts arrive, or when they could not be read:
/// already headed by what it lists, so the page is a document with a heading
/// from the first frame (and the build's capture, made with no backend, has
/// one too).
Widget blogListingWaiting(BuildContext context, {required String blogTitle, required BlogFilter filter, required Object? error}) {
  final String heading = blogListingPage(const <BlogPostView>[], blogTitle: blogTitle, filter: filter).heading;
  return blogColumn(context, <Widget>[
    DVText(heading)
        .modifier(const DVModifier().semanticHeading(1).fontSize(36).fontWeight(FontWeight.w800).lineHeight(1.15).color(_scheme(context).onSurface)),
    blogNote(context, error),
  ]);
}

/// A list page that loads its listing from the backend.
Widget blogListPage(BuildContext context, {required String kind, required String value, required String own}) {
  final int page = int.tryParse(context.dvQuery['page'] ?? '') ?? 1;
  final DVSignal<BlogLoaded<BlogListing>> loaded = blogLoad<BlogListing>(
    context,
    '$kind/$value/$page',
    () => blogPosts(
      kind: kind,
      value: value,
      page: page,
      fromJson: (Object? json) => BlogListing.fromJson((json as Map).cast<String, Object?>()),
    ),
  );
  final BlogListing? listing = loaded.value.value;
  if (listing == null) {
    return blogListingWaiting(context,
        blogTitle: DV.Modules.maybeGet('blog')?.settings.get<String>('title') ?? 'Blog',
        filter: BlogFilter.named(kind, blogPathValue(value)),
        error: loaded.value.error);
  }
  final String description = DV.Modules.maybeGet('blog')?.settings.get<String>('description') ?? '';
  return blogListingView(context, listing, description: description, own: own);
}

/// The slug-friendly name of [text], for building a page's own path.
String blogPathName(String text) => blogSlug(text);
