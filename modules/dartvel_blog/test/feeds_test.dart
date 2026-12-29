import 'package:dartvel_blog/src/feeds.dart';
import 'package:test/test.dart';

// The formats checked here are RSS 2.0 (https://www.rssboard.org/rss-specification,
// pubDate in RFC 822 with a four-digit year) and Atom (RFC 4287: feed id, title,
// updated and a self link; every entry an id, title, updated and alternate link).
void main() {
  final BlogFeed feed = BlogFeed(
    title: 'Field notes & news',
    description: 'What we learnt this week',
    siteUrl: 'https://example.com',
    pageUrl: 'https://example.com/blog',
    rssUrl: 'https://example.com/_dartvel/blog/rss.xml',
    atomUrl: 'https://example.com/_dartvel/blog/atom.xml',
    entries: <BlogFeedEntry>[
      BlogFeedEntry(
        title: 'Rain <and> shine',
        url: 'https://example.com/blog/posts/rain',
        summary: 'A "short" one',
        published: DateTime.utc(2026, 3, 5, 9, 4, 7),
        updated: DateTime.utc(2026, 3, 6, 10),
        author: 'Ada',
        categories: <String>['Weather', 'Notes'],
      ),
    ],
  );

  group('RSS 2.0', () {
    final String rss = blogRss(feed);

    test('is an RSS 2.0 channel with the blog title, link and description', () {
      expect(rss, startsWith('<?xml version="1.0" encoding="UTF-8"?>'));
      expect(rss, contains('<rss version="2.0"'));
      expect(rss, contains('<title>Field notes &amp; news</title>'));
      expect(rss, contains('<link>https://example.com/blog</link>'));
      expect(rss, contains('<description>What we learnt this week</description>'));
    });

    test('points at itself with atom:link rel=self, as the RSS Advisory Board recommends', () {
      expect(rss, contains('<atom:link href="https://example.com/_dartvel/blog/rss.xml" rel="self" type="application/rss+xml"/>'));
    });

    test('writes each post with an escaped title, a permalink guid and an RFC 822 date', () {
      expect(rss, contains('<title>Rain &lt;and&gt; shine</title>'));
      expect(rss, contains('<guid isPermaLink="true">https://example.com/blog/posts/rain</guid>'));
      expect(rss, contains('<pubDate>Thu, 05 Mar 2026 09:04:07 GMT</pubDate>'));
      expect(rss, contains('<description>A &quot;short&quot; one</description>'));
      expect(rss, contains('<category>Weather</category>'));
      expect(rss, contains('<dc:creator>Ada</dc:creator>'));
    });

    test('an empty blog is still a valid channel with no items', () {
      final String empty = blogRss(feed.copyWithEntries(const <BlogFeedEntry>[]));
      expect(empty, contains('<channel>'));
      expect(empty, isNot(contains('<item>')));
    });
  });

  group('Atom', () {
    final String atom = blogAtom(feed);

    test('is an Atom feed with an id, title, updated and a self link', () {
      expect(atom, contains('<feed xmlns="http://www.w3.org/2005/Atom">'));
      expect(atom, contains('<id>https://example.com/blog</id>'));
      expect(atom, contains('<title>Field notes &amp; news</title>'));
      expect(atom, contains('<link rel="self" href="https://example.com/_dartvel/blog/atom.xml"/>'));
      // The newest entry's update is the feed's.
      expect(atom, contains('<updated>2026-03-06T10:00:00Z</updated>'));
    });

    test('writes each entry with its id, link, dates, author and categories', () {
      expect(atom, contains('<id>https://example.com/blog/posts/rain</id>'));
      expect(atom, contains('<link rel="alternate" href="https://example.com/blog/posts/rain"/>'));
      expect(atom, contains('<published>2026-03-05T09:04:07Z</published>'));
      expect(atom, contains('<author><name>Ada</name></author>'));
      expect(atom, contains('<category term="Weather"/>'));
      expect(atom, contains('<summary>A &quot;short&quot; one</summary>'));
    });

    test('an entry with no author takes the blog title, since Atom requires one', () {
      final String noAuthor = blogAtom(feed.copyWithEntries(<BlogFeedEntry>[
        BlogFeedEntry(title: 'x', url: 'https://example.com/x', published: DateTime.utc(2026)),
      ]));
      expect(noAuthor, contains('<author><name>Field notes &amp; news</name></author>'));
    });
  });
}
