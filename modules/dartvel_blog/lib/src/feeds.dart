/// RSS 2.0 and Atom (RFC 4287) for a blog. Pure: the backend functions hand
/// these the live posts and serve what they return.
library;

/// One post as a feed carries it.
class BlogFeedEntry {
  const BlogFeedEntry({
    required this.title,
    required this.url,
    required this.published,
    this.updated,
    this.summary = '',
    this.author = '',
    this.categories = const <String>[],
  });

  final String title;

  /// The post's own page, absolute. Also its id in both formats.
  final String url;
  final DateTime published;
  final DateTime? updated;
  final String summary;
  final String author;
  final List<String> categories;

  DateTime get lastChange => updated ?? published;
}

/// A blog's feed: the channel and its entries, newest first.
class BlogFeed {
  const BlogFeed({
    required this.title,
    required this.siteUrl,
    required this.pageUrl,
    required this.rssUrl,
    required this.atomUrl,
    this.description = '',
    this.entries = const <BlogFeedEntry>[],
  });

  final String title;
  final String description;
  final String siteUrl;

  /// The blog's own list page, absolute.
  final String pageUrl;
  final String rssUrl;
  final String atomUrl;
  final List<BlogFeedEntry> entries;

  BlogFeed copyWithEntries(List<BlogFeedEntry> entries) => BlogFeed(
        title: title,
        description: description,
        siteUrl: siteUrl,
        pageUrl: pageUrl,
        rssUrl: rssUrl,
        atomUrl: atomUrl,
        entries: entries,
      );
}

/// [text] safe inside an XML element or a double-quoted attribute.
String blogXmlEscape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

const List<String> _days = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const List<String> _months = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _two(int value) => value.toString().padLeft(2, '0');

/// RFC 822 with a four-digit year, in GMT, as RSS 2.0 asks.
String blogRfc822(DateTime time) {
  final DateTime utc = time.toUtc();
  return '${_days[utc.weekday - 1]}, ${_two(utc.day)} ${_months[utc.month - 1]} '
      '${utc.year} ${_two(utc.hour)}:${_two(utc.minute)}:${_two(utc.second)} GMT';
}

/// RFC 3339 in UTC, to the second, as Atom asks.
String blogRfc3339(DateTime time) {
  final DateTime utc = time.toUtc();
  return '${utc.year.toString().padLeft(4, '0')}-${_two(utc.month)}-${_two(utc.day)}'
      'T${_two(utc.hour)}:${_two(utc.minute)}:${_two(utc.second)}Z';
}

/// The blog as an RSS 2.0 document.
String blogRss(BlogFeed feed) {
  final StringBuffer out = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8"?>\n')
    ..write('<rss version="2.0" xmlns:atom="http://www.w3.org/2005/Atom" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/">\n<channel>\n')
    ..write('<title>${blogXmlEscape(feed.title)}</title>\n')
    ..write('<link>${blogXmlEscape(feed.pageUrl)}</link>\n')
    ..write('<description>${blogXmlEscape(feed.description.isEmpty ? feed.title : feed.description)}</description>\n')
    ..write('<atom:link href="${blogXmlEscape(feed.rssUrl)}" rel="self" type="application/rss+xml"/>\n');
  if (feed.entries.isNotEmpty) {
    out.write('<lastBuildDate>${blogRfc822(_newest(feed))}</lastBuildDate>\n');
  }
  for (final BlogFeedEntry entry in feed.entries) {
    out
      ..write('<item>\n')
      ..write('<title>${blogXmlEscape(entry.title)}</title>\n')
      ..write('<link>${blogXmlEscape(entry.url)}</link>\n')
      ..write('<guid isPermaLink="true">${blogXmlEscape(entry.url)}</guid>\n')
      ..write('<pubDate>${blogRfc822(entry.published)}</pubDate>\n');
    if (entry.summary.isNotEmpty) {
      out.write('<description>${blogXmlEscape(entry.summary)}</description>\n');
    }
    if (entry.author.isNotEmpty) {
      out.write('<dc:creator>${blogXmlEscape(entry.author)}</dc:creator>\n');
    }
    for (final String category in entry.categories) {
      out.write('<category>${blogXmlEscape(category)}</category>\n');
    }
    out.write('</item>\n');
  }
  out.write('</channel>\n</rss>\n');
  return out.toString();
}

DateTime _newest(BlogFeed feed) => feed.entries
    .map((BlogFeedEntry entry) => entry.lastChange)
    .reduce((DateTime a, DateTime b) => a.isAfter(b) ? a : b);

/// The blog as an Atom document.
String blogAtom(BlogFeed feed) {
  final DateTime updated = feed.entries.isEmpty ? DateTime.utc(1970) : _newest(feed);
  final StringBuffer out = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8"?>\n')
    ..write('<feed xmlns="http://www.w3.org/2005/Atom">\n')
    ..write('<id>${blogXmlEscape(feed.pageUrl)}</id>\n')
    ..write('<title>${blogXmlEscape(feed.title)}</title>\n');
  if (feed.description.isNotEmpty) {
    out.write('<subtitle>${blogXmlEscape(feed.description)}</subtitle>\n');
  }
  out
    ..write('<updated>${blogRfc3339(updated)}</updated>\n')
    ..write('<link rel="self" href="${blogXmlEscape(feed.atomUrl)}"/>\n')
    ..write('<link rel="alternate" href="${blogXmlEscape(feed.pageUrl)}"/>\n');
  for (final BlogFeedEntry entry in feed.entries) {
    final String author = entry.author.isEmpty ? feed.title : entry.author;
    out
      ..write('<entry>\n')
      ..write('<id>${blogXmlEscape(entry.url)}</id>\n')
      ..write('<title>${blogXmlEscape(entry.title)}</title>\n')
      ..write('<link rel="alternate" href="${blogXmlEscape(entry.url)}"/>\n')
      ..write('<published>${blogRfc3339(entry.published)}</published>\n')
      ..write('<updated>${blogRfc3339(entry.lastChange)}</updated>\n')
      ..write('<author><name>${blogXmlEscape(author)}</name></author>\n');
    if (entry.summary.isNotEmpty) {
      out.write('<summary>${blogXmlEscape(entry.summary)}</summary>\n');
    }
    for (final String category in entry.categories) {
      out.write('<category term="${blogXmlEscape(category)}"/>\n');
    }
    out.write('</entry>\n');
  }
  out.write('</feed>\n');
  return out.toString();
}
