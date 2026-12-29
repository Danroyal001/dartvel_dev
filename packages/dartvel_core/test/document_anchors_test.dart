// A place on a page can be linked to by an id of its own.
//
// `#comment-42` is how a reader shares one comment, and a server-rendered
// document had no ids on its blocks: the link opened at the top. A block can
// now carry an anchor, written as its element's id, and the find mirror and
// the page shell use the same id.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  group('a document block with an anchor', () {
    test('is written with that id', () {
      expect(
        const DVDocumentBlock.paragraph('Ada · 3 May', anchor: 'comment-42')
            .toHtml(),
        '<p id="comment-42">Ada · 3 May</p>',
      );
      expect(
        const DVDocumentBlock.heading('Replies', anchor: 'replies-1').toHtml(),
        '<h2 id="replies-1">Replies</h2>',
      );
      expect(
        const DVDocumentBlock.link('Read', '/posts/a', anchor: 'read').toHtml(),
        '<p id="read"><a href="/posts/a">Read</a></p>',
      );
    });

    test('keeps it through JSON, as page data is cached', () {
      final DVDocumentBlock read = DVDocumentBlock.fromJson(
          const DVDocumentBlock.paragraph('Hi', anchor: 'comment-1').toJson());
      expect(read.anchor, 'comment-1');
      expect(read.toHtml(), '<p id="comment-1">Hi</p>');
    });

    test('is written without an id that could break out of the attribute', () {
      for (final String bad in <String>[
        '" onmouseover="x',
        'a b',
        '',
        '1<2',
        "it's",
      ]) {
        expect(
          DVDocumentBlock.paragraph('Hi', anchor: bad).toHtml(),
          '<p>Hi</p>',
          reason: bad,
        );
      }
    });

    test('without one is written as before', () {
      expect(const DVDocumentBlock.paragraph('Hi').toHtml(), '<p>Hi</p>');
      expect(const DVDocumentBlock.paragraph('Hi').toJson().containsKey('anchor'),
          isFalse);
    });
  });

  group('the ids of a page', () {
    test('a block with an anchor is known by it, heading or not', () {
      final List<String?> ids = dvHeadingIds(const <DVFindBlock>[
        DVFindBlock('Comments', headingLevel: 2),
        DVFindBlock('Ada · 3 May', anchor: 'comment-42'),
        DVFindBlock('Nice post.'),
        DVFindBlock('Setup', headingLevel: 2, anchor: 'start'),
        DVFindBlock('Setup', headingLevel: 2),
      ]);
      expect(ids, <String?>['comments', 'comment-42', null, 'start', 'setup']);
    });
  });
}
