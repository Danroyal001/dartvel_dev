import 'package:dartvel_comments/src/rules.dart';
import 'package:dartvel_comments/src/views.dart';
import 'package:test/test.dart';

CommentRules rules({bool membersOnly = false, String moderation = 'hold', int maxLength = 2000}) =>
    CommentRules(membersOnly: membersOnly, moderation: moderation, maxLength: maxLength);

CommentView comment(String id, {String thread = 'blog/posts/rain', String status = 'approved', String parent = '', String userId = '', int minute = 0}) =>
    CommentView(
      id: id,
      thread: thread,
      authorName: 'Name $id',
      userId: userId,
      body: 'Body $id',
      status: status,
      parentId: parent,
      postedAt: DateTime.utc(2026, 12, 28, 10, minute),
    );

void main() {
  group('commentThreadIsValid', () {
    test('takes a record key: letters, digits and : / _ . -, up to 200', () {
      expect(commentThreadIsValid('blog/posts/rain'), isTrue);
      expect(commentThreadIsValid('Product:42'), isTrue);
      expect(commentThreadIsValid(''), isFalse);
      expect(commentThreadIsValid('a b'), isFalse);
      expect(commentThreadIsValid('<script>'), isFalse);
      expect(commentThreadIsValid('x' * 201), isFalse);
    });
  });

  group('CommentRules.check', () {
    test('a good comment from a guest is held when every comment is held', () async {
      final CommentCheck check = await rules().check(name: 'Ada', body: 'Lovely post', thread: 't', signedIn: false);
      expect(check.errors, isEmpty);
      expect(check.status, 'pending');
    });

    test('names each missing or too-long field, next to it', () async {
      final CommentCheck check = await rules(maxLength: 10).check(name: ' ', body: 'x' * 11, thread: 't', signedIn: false);
      expect(check.errors.keys, containsAll(<String>['name', 'body']));
      expect(check.errors['body'], contains('10'));
      expect(check.status, isNull);
    });

    test('members only: a guest is refused with a reason, a member is not', () async {
      final CommentCheck guest = await rules(membersOnly: true).check(name: 'Ada', body: 'Hi', thread: 't', signedIn: false);
      expect(guest.refusal, contains('Sign in'));
      expect(guest.status, isNull);
      expect((await rules(membersOnly: true).check(name: 'Ada', body: 'Hi', thread: 't', signedIn: true)).status, 'pending');
    });

    test("'members' moderation approves members at once and holds guests", () async {
      expect((await rules(moderation: 'members').check(name: 'A', body: 'Hi', thread: 't', signedIn: true)).status, 'approved');
      expect((await rules(moderation: 'members').check(name: 'A', body: 'Hi', thread: 't', signedIn: false)).status, 'pending');
      expect((await rules(moderation: 'none').check(name: 'A', body: 'Hi', thread: 't', signedIn: false)).status, 'approved');
    });

    test("the messages are the framework validator's, naming the field", () async {
      final CommentCheck check = await rules(maxLength: 10).check(name: '', body: 'x' * 11, thread: 't', signedIn: false);
      expect(check.errors['name'], startsWith('Your name'));
      expect(check.errors['body'], startsWith('Comment'));
    });

    test('an invalid thread is refused', () async {
      expect((await rules().check(name: 'A', body: 'Hi', thread: 'a b', signedIn: false)).refusal, isNotNull);
    });
  });

  group('forReader', () {
    test('a comment keeps its account id only for the reader who wrote it', () {
      final CommentView mine = comment('a', userId: 'u1');
      expect(mine.forReader('u1').userId, 'u1');
      expect(mine.forReader('u2').userId, '');
      expect(mine.forReader('').userId, '');
      expect(mine.forReader('u2').body, mine.body);
    });
  });

  group('commentsFor', () {
    final List<CommentView> all = <CommentView>[
      comment('a', minute: 1),
      comment('b', minute: 2, status: 'pending', userId: 'u1'),
      comment('c', minute: 3, status: 'spam'),
      comment('d', minute: 4, parent: 'a'),
      comment('e', minute: 5, parent: 'd'),
      comment('f', minute: 6, thread: 'other'),
      comment('g', minute: 0, status: 'rejected'),
    ];

    test('shows approved comments of the thread, oldest first, replies under their parent', () {
      final List<CommentView> shown = commentsFor(all, thread: 'blog/posts/rain');
      expect(shown.map((CommentView c) => c.id), <String>['a', 'd', 'e']);
      // One level of replies: a reply to a reply hangs under the first comment.
      expect(shown[1].parentId, 'a');
      expect(shown[2].parentId, 'a');
    });

    test('a member also sees their own held comment, marked so', () {
      final List<CommentView> shown = commentsFor(all, thread: 'blog/posts/rain', viewerId: 'u1');
      expect(shown.map((CommentView c) => c.id), <String>['a', 'd', 'e', 'b']);
      expect(shown.last.status, 'pending');
    });

    test('a reply whose parent is not shown stands on its own', () {
      final List<CommentView> shown = commentsFor(<CommentView>[comment('r', parent: 'gone')], thread: 'blog/posts/rain');
      expect(shown.single.parentId, '');
    });
  });

  test('every comment has its own anchor', () {
    expect(comment('a').anchor, 'comment-a');
  });
}
