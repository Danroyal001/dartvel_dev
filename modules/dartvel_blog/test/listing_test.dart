// What a blog page shows. Which posts are live, their order and their paging
// are the database's (store.dart queries them); this is what is made of the
// page of posts it answers, for the Flutter page and the server document.
import 'package:dartvel_blog/src/listing.dart';
import 'package:dartvel_blog/src/views.dart';
import 'package:dartvel_core/dartvel.dart' show DVDocumentBlock;
import 'package:test/test.dart';

BlogPostView post(String slug, {int day = 1, String category = 'News', String tags = '', String author = 'Ada'}) =>
    BlogPostView(
      id: slug,
      slug: slug,
      title: 'Title $slug',
      summary: 'About $slug',
      body: 'First paragraph.\n\nSecond paragraph.',
      category: category,
      tags: tags,
      author: author,
      published: true,
      publishAt: DateTime.utc(2026, 12, day),
    );

void main() {
  final List<BlogPostView> shown = <BlogPostView>[
    post('new', day: 10, category: 'Guides & tips', tags: 'Dart, web', author: 'Grace Hopper'),
    post('old', day: 1, tags: 'dart'),
  ];

  group('blogListingPage', () {
    test('keeps the posts in the order the query gave, and the page it was asked for', () {
      final BlogListing listing = blogListingPage(shown, blogTitle: 'Blog', page: 2, pages: 3);
      expect(listing.posts.map((BlogPostView p) => p.slug), <String>['new', 'old']);
      expect(listing.heading, 'Blog');
      expect(listing.page, 2);
      expect(listing.pages, 3);
    });

    test('a filtered page is headed by what it is filtered on, as it is written', () {
      expect(blogListingPage(shown, blogTitle: 'Blog', filter: const BlogFilter.category('Guides & tips')).heading, 'Guides & tips');
      expect(blogListingPage(shown, blogTitle: 'Blog', filter: const BlogFilter.tag('Dart')).heading, 'Tagged Dart');
      expect(blogListingPage(shown, blogTitle: 'Blog', filter: const BlogFilter.author('Grace Hopper')).heading, 'Posts by Grace Hopper');
    });

    test('the side lists are the categories and tags of the posts shown, a tag once whatever its case', () {
      final BlogListing listing = blogListingPage(shown, blogTitle: 'Blog');
      expect(listing.categories, <String>['Guides & tips', 'News']);
      expect(listing.tags, <String>['Dart', 'web']);
    });

    test('a tag is listed in a post only as a whole tag', () {
      expect(blogHasTag('Dart, web', 'dart'), isTrue);
      expect(blogHasTag('Dartvel, web', 'dart'), isFalse);
      expect(blogHasTag('web,dart', 'Dart'), isTrue);
    });
  });

  group('addresses', () {
    test('category, tag and author pages carry the name as written, encoded, so the database finds it exactly', () {
      expect(blogCategoryPath('Guides & tips'), '/category/Guides%20%26%20tips');
      expect(blogTagPath('web'), '/tag/web');
      expect(blogAuthorPath('Grace Hopper'), '/author/Grace%20Hopper');
      expect(blogPathValue('Guides%20%26%20tips'), 'Guides & tips');
      expect(blogPathValue('Guides & tips'), 'Guides & tips');
      expect(blogPathValue('%E0%A4%A'), '%E0%A4%A');
    });

    test('blogUnder puts a path under the mount, the list page with no trailing slash, a query kept', () {
      expect(blogUnder('/journal', '/'), '/journal');
      expect(blogUnder('/journal/', '/posts/a'), '/journal/posts/a');
      expect(blogUnder('/journal', '/?page=2'), '/journal?page=2');
      expect(blogUnder('/', '/?page=2'), '/?page=2');
    });
  });

  group('documents', () {
    test("a listing's document links every post under the mount, in the order shown; the page title is the heading", () {
      final List<DVDocumentBlock> blocks = blogListingDocument(blogListingPage(shown, blogTitle: 'Blog'), mount: '/journal');
      expect(blocks.where((DVDocumentBlock b) => b.kind == 'heading' && b.text == 'Blog'), isEmpty);
      final List<DVDocumentBlock> links = blocks.where((DVDocumentBlock b) => b.kind == 'link').toList();
      expect(links.first.text, 'Title new');
      expect(links.first.href, '/journal/posts/new');
      expect(blocks.map((DVDocumentBlock b) => b.text), contains('About new'));
    });

    test('later pages link back and on', () {
      final List<DVDocumentBlock> blocks = blogListingDocument(
          blogListingPage(shown, blogTitle: 'Blog', page: 2, pages: 3, filter: const BlogFilter.tag('web')), mount: '/journal');
      final Map<String, String?> links = <String, String?>{
        for (final DVDocumentBlock b in blocks.where((DVDocumentBlock b) => b.kind == 'link')) b.text: b.href,
      };
      expect(links['Newer posts'], '/journal/tag/web?page=1');
      expect(links['Older posts'], '/journal/tag/web?page=3');
    });

    test("a post's document is its byline, every paragraph and its tags, under the page's own title", () {
      final List<DVDocumentBlock> blocks = blogPostDocument(shown.first, mount: '/');
      expect(blocks.where((DVDocumentBlock b) => b.kind == 'heading' && b.text == 'Title new'), isEmpty);
      expect(blocks.map((DVDocumentBlock b) => b.text), containsAll(<String>['First paragraph.', 'Second paragraph.', blogByline(shown.first)]));
      expect(blocks.where((DVDocumentBlock b) => b.kind == 'link').map((DVDocumentBlock b) => b.href),
          containsAll(<String>['/category/Guides%20%26%20tips', '/tag/Dart', '/tag/web', '/author/Grace%20Hopper']));
    });

    test('a post is keyed for other modules as blog/posts/<slug>', () {
      expect(blogPostRecord(post('new')), 'blog/posts/new');
    });

    test('the byline names the date, the author and the reading time', () {
      expect(blogByline(shown.first), '10 December 2026 · Grace Hopper · 1 min read');
    });
  });
}
