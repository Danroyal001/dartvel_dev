import 'package:dartvel_cli/src/build/static_seo.dart';
import 'package:test/test.dart';

void main() {
  test('llms discovery uses sitemap privacy filters and page metadata', () {
    final text = dvLlmsTxt(
      title: 'Example',
      description: 'An app\nfor people',
      siteUrl: 'https://example.test',
      routes: ['/', '/docs/start', '/private', '/404', '/items/:id', '/hidden'],
      guarded: {'/private'},
      exclude: ['/hidden'],
      titles: {'/docs/start': 'Start'},
      descriptions: {'/docs/start': 'Get started'},
    );
    expect(text, startsWith('# Example\n\n> An app for people\n'));
    expect(
      text,
      contains('- [Start](https://example.test/docs/start): Get started'),
    );
    for (final secret in ['private', '/404', ':id', 'hidden']) {
      expect(text, isNot(contains(secret)));
    }
  });
}
