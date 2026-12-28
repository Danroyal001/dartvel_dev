import 'package:dartvel_blog/src/listing.dart';
import 'package:dartvel_blog/src/views.dart';
import 'package:dartvel_core/dartvel.dart' show DVDocumentBlock;
import 'package:test/test.dart';

BlogPostView post(String slug, {int day = 1, bool published = true, String category = 'News', String tags = '', String author = 'Ada'}) =>
    BlogPostView(
      id: slug,
      slug: slug,
      title: 'Title $slug',
      summary: 'About $slug',
      body: 'First paragraph.\n\nSecond paragraph.',
      category: category,
      tags: tags,
      author: author,
      published: published,
      publishAt: DateTime.utc(2026, 12, day),
    );

void main() {
  final DateTime now = DateTime.utc(2026, 12, 20);
  final List<BlogPostView> posts = <BlogPostView>[
    post('old', day: 1, tags: 'dart'),
    post('new', day: 10, category: 'Guides', tags: 'Dart, web', author: 'Grace Hopper'),
    post('draft', day: 2, published: false),
    post('later', day: 25),
  ];

  group('blogListing', () {
    test('lists live posts newest first, never drafts or scheduled ones', () {
      final BlogListing listing = blogListing(posts, now: now, blogTitle: 'Blog');
      expect(listing.posts.map((BlogPostView p) => p.slug), <String>['new', 'old']);
      expect(listing.heading, 'Blog');
    });

    test('filters by category, tag (any case) and author, by their slugs', () {
      expect(blogListing(posts, now: now, blogTitle: 'Blog', filter: const BlogFilter.category('guides')).posts.single.slug, 'new');
      expect(blogListing(posts, now: now, blogTitle: 'Blog', filter: const BlogFilter.tag('dart')).posts.map((BlogPostView p) => p.slug), <String>['new', 'old']);
      final BlogListing byAuthor = blogListing(posts, now: now, blogTitle: 'Blog', filter: const BlogFilter.author('grace-hopper'));
      expect(byAuthor.posts.single.slug, 'new');
      expect(byAuthor.heading, 'Posts by Grace Hopper');
    });

    test('pages: the page asked for, how many there are, clamped to what exists', () {
      final List<BlogPostView> many = <BlogPostView>[for (int i = 1; i <= 12; i++) post('p$i', day: i)];
      final BlogListing second = blogListing(many, now: now, blogTitle: 'Blog', page: 2, perPage: 5);
      expect(second.page, 2);
      expect(second.pages, 3);
      expect(second.posts.map((BlogPostView p) => p.slug), <String>['p7', 'p6', 'p5', 'p4', 'p3']);
      expect(blogListing(many, now: now, blogTitle: 'Blog', page: 99, perPage: 5).page, 3);
    });

    test('collects the categories and tags of live posts for the side lists', () {
      final BlogListing listing = blogListing(posts, now: now, blogTitle: 'Blog');
      expect(listing.categories, <String>['Guides', 'News']);
      expect(listing.tags, <String>['Dart', 'web']);
    });
  });

  group('documents', () {
    test("a listing's document links every post under the mount, in the order shown", () {
      final List<DVDocumentBlock> blocks = blogListingDocument(blogListing(posts, now: now, blogTitle: 'Blog'), mount: '/journal');
      expect(blocks.first.kind, 'heading');
      expect(blocks.first.text, 'Blog');
      final List<DVDocumentBlock> links = blocks.where((DVDocumentBlock b) => b.kind == 'link').toList();
      expect(links.first.text, 'Title new');
      expect(links.first.href, '/journal/posts/new');
      expect(blocks.map((DVDocumentBlock b) => b.text), contains('About new'));
    });

    test("a post's document is its title, byline, every paragraph and its tags", () {
      final List<DVDocumentBlock> blocks = blogPostDocument(posts[1], mount: '/');
      expect(blocks.first.text, 'Title new');
      expect(blocks.map((DVDocumentBlock b) => b.text), containsAll(<String>[
        'First paragraph.',
        'Second paragraph.',
        blogByline(posts[1]),
      ]));
      expect(blocks.where((DVDocumentBlock b) => b.kind == 'link').map((DVDocumentBlock b) => b.href), containsAll(<String>['/category/guides', '/tag/dart', '/tag/web']));
    });

    test('blogUnder puts a path under the mount, the list page with no trailing slash, a query kept', () {
      expect(blogUnder('/journal', '/'), '/journal');
      expect(blogUnder('/journal/', '/posts/a'), '/journal/posts/a');
      expect(blogUnder('/journal', '/?page=2'), '/journal?page=2');
      expect(blogUnder('/', '/?page=2'), '/?page=2');
    });

    test('the byline names the date, the author and the reading time', () {
      expect(blogByline(posts[1]), '10 December 2026 · Grace Hopper · 1 min read');
    });
  });
}
