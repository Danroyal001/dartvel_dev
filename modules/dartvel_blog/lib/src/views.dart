/// A post as the pages, the feeds and the server-rendered documents read it.
///
/// The client's and the server's generated `Post` are two classes (one has
/// Flutter, one does not), so both are read into this through `toJson`, and
/// the backend functions send it as is.
library;

import 'publishing.dart';

class const BlogPostView({
  required final String id,
  required final String slug,
  required final String title,
  final String summary = '',
  final String body = '',
  final String coverImage = '',
  final String coverAlt = '',
  final String coverSource = 'network',
  final String category = '',
  final String tags = '',
  final String author = '',
  final bool published = false,
  final DateTime? publishAt,
}) {
  factory BlogPostView.fromJson(Map<String, Object?> json) {
    final Object? at = json['publishAt'];
    return BlogPostView(
      id: '${json['id'] ?? ''}',
      slug: '${json['slug'] ?? ''}',
      title: '${json['title'] ?? ''}',
      summary: '${json['summary'] ?? ''}',
      body: '${json['body'] ?? ''}',
      coverImage: _cover(json['cover'], 'reference') ?? '${json['coverImage'] ?? ''}',
      coverAlt: _cover(json['cover'], 'alt') ?? '${json['coverAlt'] ?? ''}',
      coverSource: _cover(json['cover'], 'source') ?? '${json['coverSource'] ?? 'network'}',
      category: '${json['category'] ?? ''}',
      tags: '${json['tags'] ?? ''}',
      author: '${json['author'] ?? ''}',
      published: json['published'] == true || json['published'] == 1 || '${json['published']}' == 'true',
      publishAt: at is DateTime ? at : (at == null ? null : DateTime.tryParse('$at')),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'slug': slug,
        'title': title,
        'summary': summary,
        'body': body,
        'coverImage': coverImage,
        'coverAlt': coverAlt,
        'coverSource': coverSource,
        'category': category,
        'tags': tags,
        'author': author,
        'published': published,
        'publishAt': publishAt?.toUtc().toIso8601String(),
      };

  /// A field of the model's cover (a DVImage as JSON), or null.
  static String? _cover(Object? cover, String field) {
    if (cover is! Map) return null;
    final Object? value = cover[field];
    return value == null ? null : '$value';
  }

  bool isLiveAt(DateTime now) => blogPostIsLive(published: published, publishAt: publishAt, now: now);

  List<String> get tagList => blogTags(tags);

  /// The body's paragraphs: blank lines separate them.
  List<String> get paragraphs => body
      .split(RegExp(r'\n\s*\n'))
      .map((String part) => part.trim())
      .where((String part) => part.isNotEmpty)
      .toList();

  /// The summary, or the body's first paragraph when there is none.
  String get teaser => summary.isNotEmpty ? summary : (paragraphs.isEmpty ? '' : paragraphs.first);
}
