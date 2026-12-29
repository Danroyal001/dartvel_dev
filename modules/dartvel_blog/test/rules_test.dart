// What a blog post must be before it is saved: a post with no slug, or one a
// URL cannot carry, would be listed and linked with no page of its own.
import 'package:dartvel_blog/src/rules.dart';
import 'package:test/test.dart';

void main() {
  Future<Map<String, String>> problems(String slug, String title) => blogPostProblems(slug: slug, title: title);

  test('a post needs a slug and a title', () async {
    final Map<String, String> found = await problems('', '');
    expect(found['slug'], 'Give the post a slug, like my-first-post.');
    expect(found['title'], 'Give the post a title.');
  });

  test('a slug is lowercase words joined by hyphens', () async {
    for (final String bad in <String>['Hello World', 'hello world', 'hello_world', '-hello', 'hello-', 'héllo', 'a/b', 'Hello']) {
      expect((await problems(bad, 'T'))['slug'], 'Use lowercase letters, digits and hyphens, like my-first-post.', reason: bad);
    }
    for (final String good in <String>['hello', 'hello-world', '2026-recap', 'a1-b2-c3']) {
      expect(await problems(good, 'T'), isEmpty, reason: good);
    }
  });

  test('the rules are the ones the data model declares', () {
    expect(blogSlugRules, isNotEmpty);
    expect(blogTitleRules, isNotEmpty);
  });
}
