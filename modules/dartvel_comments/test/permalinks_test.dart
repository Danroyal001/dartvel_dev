// Each comment has a link of its own: `#comment-<id>` on the page it is on.
import 'package:dartvel_comments/src/document.dart';
import 'package:dartvel_comments/src/views.dart';
import 'package:test/test.dart';

CommentView comment(String id, {String parent = ''}) => CommentView(
      id: id,
      thread: 'blog/posts/rain',
      authorName: 'Name $id',
      body: 'First paragraph.\n\nSecond paragraph.',
      status: 'approved',
      parentId: parent,
      postedAt: DateTime.utc(2026, 12, 28, 10),
    );

void main() {
  test('the server-rendered document gives each comment its anchor, on the '
      'line that starts it', () {
    final String html = commentsDocument(<CommentView>[
      comment('a1'),
      comment('b2', parent: 'a1'),
    ]).map((b) => b.toHtml()).join('\n');

    expect(html, contains('<p id="comment-a1">Name a1 · '));
    expect(html, contains('<p id="comment-b2">Name b2 replied · '));
    // Once each: an id names one place.
    expect('id="comment-a1"'.allMatches(html).length, 1);
    expect(html, contains('<p>Second paragraph.</p>'));
  });

  test('a comment\'s link is the page it is on, at its anchor', () {
    expect(
      commentLink(Uri.parse('https://example.dev/blog/rain?ref=x#top'), comment('a1')),
      Uri.parse('https://example.dev/blog/rain?ref=x#comment-a1'),
    );
  });
}
