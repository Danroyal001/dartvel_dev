import 'package:dartvel_blog/src/publishing.dart';
import 'package:test/test.dart';

void main() {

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
