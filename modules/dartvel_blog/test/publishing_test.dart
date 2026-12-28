import 'package:dartvel_blog/src/publishing.dart';
import 'package:test/test.dart';

void main() {
  final DateTime now = DateTime.utc(2026, 12, 28, 12);

  group('blogPostIsLive', () {
    test('a draft is never live', () {
      expect(blogPostIsLive(published: false, publishAt: null, now: now), isFalse);
      expect(blogPostIsLive(published: false, publishAt: now.subtract(const Duration(days: 1)), now: now), isFalse);
    });

    test('a published post with no date is live at once', () {
      expect(blogPostIsLive(published: true, publishAt: null, now: now), isTrue);
    });

    test('a scheduled post waits for its time, then is live', () {
      final DateTime at = now.add(const Duration(minutes: 1));
      expect(blogPostIsLive(published: true, publishAt: at, now: now), isFalse);
      expect(blogPostIsLive(published: true, publishAt: at, now: at), isTrue);
    });
  });

  group('blogTags', () {
    test('splits on commas, trims, drops empties and repeats, keeps first spelling', () {
      expect(blogTags(' Dart, flutter ,,dart, Web '), <String>['Dart', 'flutter', 'Web']);
      expect(blogTags(''), isEmpty);
    });
  });

  group('blogSlug', () {
    test('lowercases, keeps letters and digits, joins words with one hyphen', () {
      expect(blogSlug('  Hello, World! 2026  '), 'hello-world-2026');
      expect(blogSlug('Café & crème'), 'cafe-creme');
      expect(blogSlug('***'), 'post');
    });
  });

  group('blogReadingMinutes', () {
    test('counts about 200 words a minute, never less than one', () {
      expect(blogReadingMinutes(''), 1);
      expect(blogReadingMinutes(List<String>.filled(450, 'word').join(' ')), 3);
    });
  });
}
